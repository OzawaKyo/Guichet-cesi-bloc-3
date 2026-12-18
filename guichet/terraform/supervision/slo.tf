# Tableau de bord « Guichet — SLO » : un SLI par service, chacun lié au parcours utilisateur
# qu'il protège, avec son SLO (objectif interne) et le SLA commun (engagement client).
#
#   Front        : minutes avec au moins un pod prêt (nginx statique, sans métriques applicatives)
#   Catalogue    : minutes servies × requêtes sans 5xx + lectures (GET) servies sous le seuil
#   Réservation  : minutes servies × requêtes sans 5xx + création de réservation sous le seuil
#   Paiement     : minutes servies × requêtes sans 5xx + ouverture du paiement Stripe sous le seuil
#   Kafka        : minutes servies × messages publiés et consommés sans erreur
#   Notification : minutes servies × tentatives d'envoi acceptées par le serveur SMTP
#
# « Minutes servies » (rules.tf) : part des minutes où au moins un pod du service était prêt.
# Sans elle, un service ARRÊTÉ ne publie plus de métriques et son SLI ne bougerait pas.
#
# Les requêtes /actuator (sondes, Prometheus) sont exclues : seul le trafic utilisateur compte.
# Les 4xx (saisie invalide, complet, introuvable…) ne sont pas des pannes : seules les 5xx
# consomment le budget. Sans trafic, aucun SLI n'est affiché (« Aucun trafic ») plutôt
# qu'un 100 % trompeur.

locals {
  sla    = var.sla_availability / 100
  window = "${var.slo_window_days}d"
  ds     = { type = "prometheus", uid = "prometheus" }

  minutes_in_window = var.slo_window_days * 24 * 60
  sla_downtime_min  = floor(local.minutes_in_window * (1 - local.sla) + 0.5)

  # --- Services HTTP (Spring Boot) --------------------------------------------
  http_defs = {
    catalogue = {
      title     = "Catalogue"
      journey   = "Consulter la programmation"
      why       = "Toutes les pages du site lisent le catalogue : s'il tombe, plus rien ne s'affiche. La latence porte sur les lectures (GET), c'est-à-dire la navigation."
      sel       = "application=\"catalogue\", uri!~\"/actuator.*\""
      lat_sel   = "application=\"catalogue\", method=\"GET\", uri!~\"/actuator.*\""
      lat_scope = "Lectures"
    }
    reservation = {
      title     = "Réservation"
      journey   = "Bloquer des places"
      why       = "Une 5xx ici, c'est un client qui veut acheter et n'y arrive pas. La latence porte sur la création de réservation (appel au catalogue + base + Kafka)."
      sel       = "application=\"reservation\", uri!~\"/actuator.*\""
      lat_sel   = "application=\"reservation\", method=\"POST\", uri=\"/api/reservations\""
      lat_scope = "Créations"
    }
    payment = {
      title     = "Paiement"
      journey   = "Payer sa réservation"
      why       = "Couvre l'ouverture du paiement, la confirmation au retour de Stripe et le webhook. La latence porte sur l'ouverture de la page Stripe (appel à l'API Stripe)."
      sel       = "application=\"payment\", uri!~\"/actuator.*\""
      lat_sel   = "application=\"payment\", method=\"POST\", uri=\"/api/payments/{reference}/checkout\""
      lat_scope = "Accès Stripe"
    }
  }

  http = {
    for k, d in local.http_defs : k => merge(d, {
      slo        = var.slo_services[k].availability / 100
      slo_pct    = var.slo_services[k].availability
      lat_target = coalesce(var.slo_services[k].latency_target, 95) / 100
      lat_pct    = coalesce(var.slo_services[k].latency_target, 95)
      lat_label  = tonumber(coalesce(var.slo_services[k].latency_seconds, "0.5")) >= 1 ? "${tonumber(coalesce(var.slo_services[k].latency_seconds, "0.5"))} s" : "${tonumber(coalesce(var.slo_services[k].latency_seconds, "0.5")) * 1000} ms"

      # Part d'erreurs serveur ; vide (donc « Aucun trafic ») s'il n'y a eu aucune requête.
      err = {
        for w in [local.window, "1h"] : w => "((sum(increase(http_server_requests_seconds_count{${d.sel}, status=~\"5..\"}[${w}])) or (sum(increase(http_server_requests_seconds_count{${d.sel}}[${w}])) * 0)) / (sum(increase(http_server_requests_seconds_count{${d.sel}}[${w}])) > 0))"
      }
      latency = {
        for w in [local.window, "1h"] : w => "sum(increase(http_server_requests_seconds_bucket{${d.lat_sel}, le=\"${coalesce(var.slo_services[k].latency_seconds, "0.5")}\"}[${w}])) / (sum(increase(http_server_requests_seconds_bucket{${d.lat_sel}, le=\"+Inf\"}[${w}])) > 0)"
      }
      volume = "round(sum(increase(http_server_requests_seconds_count{${d.sel}}[${local.window}])))"
    })
  }

  # --- Front : sondes readiness ----------------------------------------------------
  # Une minute est « servie » si au moins un pod front a réussi sa sonde readiness.
  # Un pod en démarrage n'est pas une panne tant qu'un autre répond : c'est ce que voit l'utilisateur.
  front_ok = "prober_probe_total{namespace=\"guichet-front\", probe_type=\"Readiness\", result=\"successful\"}"
  front = {
    slo     = var.slo_services.front.availability / 100
    slo_pct = var.slo_services.front.availability
    sli     = local.uptime.front
    volume  = "max(count_over_time(guichet:pod_ready:minute{service=\"front\"}[${local.window}]))"
    ready   = "count(increase(${local.front_ok}[1m]) > 0) or vector(0)"
  }

  # --- Kafka : chaîne asynchrone réservation ⇄ paiement -------------------------------
  # Le consommateur notification est exclu : ses échecs (SMTP) ont leur propre SLI ci-dessous.
  kafka_all = "{__name__=~\"spring_kafka_(listener|template)_seconds_count\", application!=\"notification\"}"
  kafka_bad = "{__name__=~\"spring_kafka_(listener|template)_seconds_count\", application!=\"notification\", result!=\"success\"}"
  kafka = {
    slo     = var.slo_services.kafka.availability / 100
    slo_pct = var.slo_services.kafka.availability
    err = {
      for w in [local.window, "1h"] : w => "((sum(increase(${local.kafka_bad}[${w}])) or (sum(increase(${local.kafka_all}[${w}])) * 0)) / (sum(increase(${local.kafka_all}[${w}])) > 0))"
    }
    by_consumer = "1 - ((sum by (application) (increase(spring_kafka_listener_seconds_count{result!=\"success\"}[${local.window}])) or (sum by (application) (increase(spring_kafka_listener_seconds_count[${local.window}])) * 0)) / (sum by (application) (increase(spring_kafka_listener_seconds_count[${local.window}])) > 0))"
    volume      = "round(sum(increase(${local.kafka_all}[${local.window}])))"
    # Le retard vaut NaN tant que le consommateur n'a rien lu : « >= 0 » écarte ces séries.
    lag     = "max by (application) (kafka_consumer_fetch_manager_records_lag_max >= 0)"
    lag_now = "max(kafka_consumer_fetch_manager_records_lag_max >= 0) or vector(0)"
  }

  # --- Notification : mails envoyés aux clients ------------------------------------------
  # notification_emails_total{type, result} : une tentative d'envoi = un échantillon.
  # Un échec suivi d'un nouvel essai réussi compte 1 échec + 1 envoi.
  notif_all = "notification_emails_total"
  notif_bad = "notification_emails_total{result=\"failed\"}"
  notif = {
    slo     = var.slo_services.notification.availability / 100
    slo_pct = var.slo_services.notification.availability
    err = {
      for w in [local.window, "1h"] : w => "((sum(increase(${local.notif_bad}[${w}])) or (sum(increase(${local.notif_all}[${w}])) * 0)) / (sum(increase(${local.notif_all}[${w}])) > 0))"
    }
    sent   = "round(sum(increase(notification_emails_total{result=\"sent\"}[${local.window}])))"
    failed = "round(sum(increase(${local.notif_bad}[${local.window}])))"
    types = [
      { type = "RESERVATION_CREATED", label = "Places bloquées (à payer)" },
      { type = "RESERVATION_CONFIRMED", label = "Billets confirmés" },
      { type = "RESERVATION_CANCELLED", label = "Annulations / expirations" },
    ]
  }

  # --- SLI combinés ---------------------------------------------------------------------------
  # Minutes servies (règle guichet:pod_ready:minute) × part de requêtes / messages réussis.
  # Une partie sans donnée compte pour 1 ; sans aucune des deux : pas de SLI (« Aucun trafic »).
  uptime = {
    for k in keys(local.availability_targets) : k => {
      for w in [local.window, "1h"] : w => "max(avg_over_time(guichet:pod_ready:minute{service=\"${k}\"}[${w}]))"
    }
  }
  success = merge(
    { for k, h in local.http : k => { for w, e in h.err : w => "(1 - ${e})" } },
    { kafka = { for w, e in local.kafka.err : w => "(1 - ${e})" } },
    { notification = { for w, e in local.notif.err : w => "(1 - ${e})" } },
  )
  sli = merge(
    { front = local.uptime.front },
    {
      for k, ok in local.success : k => {
        for w in [local.window, "1h"] : w => "(((${local.uptime[k][w]}) or vector(1)) * (${ok[w]} or vector(1)) and on() ((${local.uptime[k][w]}) or ${ok[w]}))"
      }
    },
  )

  # SLI de disponibilité (fenêtre SLO) de chaque service, dans l'ordre d'affichage.
  overview = [
    { name = "Front", slo = local.front.slo, sli = local.front.sli[local.window] },
    { name = "Catalogue", slo = local.http.catalogue.slo, sli = local.sli.catalogue[local.window] },
    { name = "Réservation", slo = local.http.reservation.slo, sli = local.sli.reservation[local.window] },
    { name = "Paiement", slo = local.http.payment.slo, sli = local.sli.payment[local.window] },
    { name = "Kafka", slo = local.kafka.slo, sli = local.sli.kafka[local.window] },
    { name = "Notification", slo = local.notif.slo, sli = local.sli.notification[local.window] },
  ]

  # --- Mise en forme ---------------------------------------------------------------------
  refs = ["A", "B", "C", "D", "E", "F", "G", "H"]

  # Rouge sous le SLA (pénalités), orange entre SLA et SLO, vert au-dessus du SLO.
  avail_thresholds = {
    for name, slo in merge(
      { for o in local.overview : o.name => o.slo },
      { for k, s in local.http : k => s.slo },
      { front = local.front.slo, kafka = local.kafka.slo, notification = local.notif.slo },
      ) : name => {
      mode  = "absolute"
      steps = [{ color = "red", value = null }, { color = "orange", value = local.sla }, { color = "green", value = slo }]
    }
  }
  budget_thresholds = {
    mode  = "absolute"
    steps = [{ color = "red", value = null }, { color = "orange", value = 0.25 }, { color = "green", value = 0.5 }]
  }
  stat_options = {
    reduceOptions = { calcs = ["lastNotNull"], fields = "", values = false }
    colorMode     = "background"
    graphMode     = "none"
    textMode      = "value"
    justifyMode   = "center"
  }
  neutral_stat = merge(local.stat_options, { colorMode = "value" })
  bar_options = {
    orientation   = "horizontal"
    namePlacement = "top"
    displayMode   = "gradient"
    showUnfilled  = true
    reduceOptions = { calcs = ["lastNotNull"], fields = "", values = false }
  }
  dashed = [
    { id = "custom.lineStyle", value = { fill = "dash", dash = [10, 10] } },
    { id = "custom.lineWidth", value = 1 },
  ]
  ts_options = { legend = { displayMode = "list", placement = "bottom", showLegend = true }, tooltip = { mode = "multi", sort = "desc" } }

  slo_intro = <<-EOT
    **SLI** (*indicateur*) : ce qu'on **mesure**, choisi pour chaque service selon le parcours qu'il sert (bandeaux ci-dessous). **SLO** (*objectif*) : la cible **interne**, propre à chaque service, sur ${var.slo_window_days} jours glissants. **SLA** (*accord*) : l'engagement **contractuel**, **${var.sla_availability} %** pour tous les services (au plus **${local.sla_downtime_min} min** de panne sur ${var.slo_window_days} jours) ; en dessous, des pénalités s'appliquent.

    **Budget d'erreur** : la part d'échecs que le SLO tolère encore. À 0 %, on gèle les mises en production du service concerné. Seules les erreurs serveur (5xx) comptent : un « complet » ou une saisie invalide n'est pas une panne. Le **volume** affiché à côté de chaque SLI dit s'il est significatif : 99 % sur 100 requêtes, c'est 1 seule erreur.

    🟢 au-dessus du SLO · 🟠 entre SLA et SLO · 🔴 sous le SLA
  EOT

  # --- Panneaux -----------------------------------------------------------------------------
  header_panels = [
    {
      type    = "text", title = "SLI, SLO, SLA : de quoi parle-t-on ?"
      gridPos = { x = 0, y = 0, w = 16, h = 7 }
      options = { mode = "markdown", content = local.slo_intro }
    },
    {
      type        = "stat", title = "Indisponibilité tolérée sur ${var.slo_window_days} jours", datasource = local.ds
      description = "Temps de panne complet que chaque objectif autorise sur la fenêtre."
      gridPos     = { x = 16, y = 0, w = 8, h = 7 }
      fieldConfig = { defaults = { unit = "suffix: min", decimals = 0, color = { mode = "fixed", fixedColor = "text" } }, overrides = [] }
      options     = merge(local.neutral_stat, { textMode = "value_and_name", justifyMode = "auto" })
      targets = concat(
        [for i, o in local.overview : {
          refId = local.refs[i], datasource = local.ds, instant = true, legendFormat = "${o.name} (${format("%g", o.slo * 100)} %)"
          expr  = "vector(${floor(local.minutes_in_window * (1 - o.slo) + 0.5)})"
        }],
        [{ refId = "Z", datasource = local.ds, instant = true, legendFormat = "SLA (${var.sla_availability} %)", expr = "vector(${local.sla_downtime_min})" }],
      )
    },
    {
      type    = "bargauge", title = "SLI de disponibilité par service (${var.slo_window_days} j)", datasource = local.ds
      gridPos = { x = 0, y = 7, w = 12, h = 7 }
      fieldConfig = {
        defaults = { unit = "percentunit", decimals = 3, min = local.sla - (1 - local.sla), max = 1, noValue = "Aucun trafic", mappings = [{ type = "special", options = { match = "null+nan", result = { text = "Aucun trafic", color = "#6e7079", index = 0 } } }] }
        overrides = [for o in local.overview : {
          matcher    = { id = "byName", options = o.name }
          properties = [{ id = "thresholds", value = local.avail_thresholds[o.name] }]
        }]
      }
      options = local.bar_options
      targets = [for i, o in local.overview : { refId = local.refs[i], datasource = local.ds, instant = true, legendFormat = o.name, expr = o.sli }]
    },
    {
      type        = "bargauge", title = "Budget d'erreur restant par service (${var.slo_window_days} j)", datasource = local.ds
      gridPos     = { x = 12, y = 7, w = 12, h = 7 }
      fieldConfig = { defaults = { unit = "percentunit", decimals = 1, min = 0, max = 1, thresholds = local.budget_thresholds, noValue = "Aucun trafic", mappings = [{ type = "special", options = { match = "null+nan", result = { text = "Aucun trafic", color = "#6e7079", index = 0 } } }] }, overrides = [] }
      options     = local.bar_options
      targets = [for i, o in local.overview : {
        refId = local.refs[i], datasource = local.ds, instant = true, legendFormat = o.name
        expr  = "1 - (1 - (${o.sli})) / ${1 - o.slo}"
      }]
    },
  ]

  # Front : y = 14
  front_panels = [
    { type = "row", title = "Front · Afficher le site (SLO ${local.front.slo_pct} %)", collapsed = false, gridPos = { x = 0, y = 14, w = 24, h = 1 }, panels = [] },
    {
      type        = "stat", title = "Disponibilité", datasource = local.ds
      description = "Part des minutes où au moins un pod nginx a réussi sa sonde readiness. Le front est statique : sans lui, aucun parcours n'est possible, d'où l'objectif le plus strict."
      gridPos     = { x = 0, y = 15, w = 4, h = 4 }
      fieldConfig = { defaults = { unit = "percentunit", decimals = 3, thresholds = local.avail_thresholds.front, noValue = "Pas encore mesuré", mappings = [{ type = "special", options = { match = "null+nan", result = { text = "Pas encore mesuré", color = "#6e7079", index = 0 } } }] }, overrides = [] }
      options     = local.stat_options
      targets     = [{ refId = "A", datasource = local.ds, instant = true, expr = local.front.sli[local.window] }]
    },
    {
      type        = "stat", title = "Budget restant", datasource = local.ds
      gridPos     = { x = 4, y = 15, w = 4, h = 4 }
      fieldConfig = { defaults = { unit = "percentunit", decimals = 1, thresholds = local.budget_thresholds, noValue = "—", mappings = [{ type = "special", options = { match = "null+nan", result = { text = "—", color = "#6e7079", index = 0 } } }] }, overrides = [] }
      options     = local.stat_options
      targets     = [{ refId = "A", datasource = local.ds, instant = true, expr = "1 - (1 - ${local.front.sli[local.window]}) / ${1 - local.front.slo}" }]
    },
    {
      type        = "stat", title = "Pods prêts maintenant", datasource = local.ds
      gridPos     = { x = 0, y = 19, w = 4, h = 4 }
      fieldConfig = { defaults = { decimals = 0, thresholds = { mode = "absolute", steps = [{ color = "red", value = null }, { color = "orange", value = 1 }, { color = "green", value = 2 }] } }, overrides = [] }
      options     = local.stat_options
      targets     = [{ refId = "A", datasource = local.ds, instant = true, expr = local.front.ready }]
    },
    {
      type        = "stat", title = "Minutes mesurées", datasource = local.ds
      gridPos     = { x = 4, y = 19, w = 4, h = 4 }
      fieldConfig = { defaults = { unit = "short", decimals = 0, color = { mode = "fixed", fixedColor = "text" }, noValue = "0", mappings = [{ type = "special", options = { match = "null+nan", result = { text = "0", color = "#6e7079", index = 0 } } }] }, overrides = [] }
      options     = local.neutral_stat
      targets     = [{ refId = "A", datasource = local.ds, instant = true, expr = local.front.volume }]
    },
    {
      type    = "timeseries", title = "Front : disponibilité glissante sur 1 h", datasource = local.ds
      gridPos = { x = 8, y = 15, w = 16, h = 8 }
      fieldConfig = {
        defaults = { unit = "percentunit", decimals = 2, max = 1, custom = { lineWidth = 2, spanNulls = true, axisSoftMin = 0.98 } }
        overrides = [
          { matcher = { id = "byName", options = "SLO" }, properties = concat([{ id = "color", value = { mode = "fixed", fixedColor = "green" } }], local.dashed) },
          { matcher = { id = "byName", options = "SLA" }, properties = concat([{ id = "color", value = { mode = "fixed", fixedColor = "red" } }], local.dashed) },
        ]
      }
      options = local.ts_options
      targets = [
        { refId = "A", datasource = local.ds, expr = local.front.sli["1h"], legendFormat = "Disponibilité" },
        { refId = "B", datasource = local.ds, expr = "vector(${local.front.slo})", legendFormat = "SLO" },
        { refId = "C", datasource = local.ds, expr = "vector(${local.sla})", legendFormat = "SLA" },
      ]
    },
  ]

  # Services HTTP : un bandeau de 9 de haut chacun, à partir de y = 23.
  http_order = ["catalogue", "reservation", "payment"]
  http_panels = flatten([
    for i, k in local.http_order : [
      {
        type    = "row", collapsed = false, panels = []
        title   = "${local.http[k].title} · ${local.http[k].journey} (SLO ${local.http[k].slo_pct} % · ${local.http[k].lat_pct} % < ${local.http[k].lat_label})"
        gridPos = { x = 0, y = 23 + i * 9, w = 24, h = 1 }
      },
      {
        type        = "stat", title = "Disponibilité", datasource = local.ds
        description = "Minutes où au moins un pod était prêt × requêtes sans erreur serveur (5xx), sur ${var.slo_window_days} jours. ${local.http[k].why}"
        gridPos     = { x = 0, y = 24 + i * 9, w = 4, h = 4 }
        fieldConfig = { defaults = { unit = "percentunit", decimals = 3, thresholds = local.avail_thresholds[k], noValue = "Aucun trafic", mappings = [{ type = "special", options = { match = "null+nan", result = { text = "Aucun trafic", color = "#6e7079", index = 0 } } }] }, overrides = [] }
        options     = local.stat_options
        targets     = [{ refId = "A", datasource = local.ds, instant = true, expr = local.sli[k][local.window] }]
      },
      {
        type        = "stat", title = "Budget restant", datasource = local.ds
        gridPos     = { x = 4, y = 24 + i * 9, w = 4, h = 4 }
        fieldConfig = { defaults = { unit = "percentunit", decimals = 1, thresholds = local.budget_thresholds, noValue = "—", mappings = [{ type = "special", options = { match = "null+nan", result = { text = "—", color = "#6e7079", index = 0 } } }] }, overrides = [] }
        options     = local.stat_options
        targets     = [{ refId = "A", datasource = local.ds, instant = true, expr = "1 - (1 - ${local.sli[k][local.window]}) / ${1 - local.http[k].slo}" }]
      },
      {
        type        = "stat", title = "${local.http[k].lat_scope} < ${local.http[k].lat_label}", datasource = local.ds
        description = "Part des requêtes (${lower(local.http[k].lat_scope)}) servies en moins de ${local.http[k].lat_label} ; objectif ${local.http[k].lat_pct} %."
        gridPos     = { x = 0, y = 28 + i * 9, w = 4, h = 4 }
        fieldConfig = {
          defaults = {
            unit       = "percentunit", decimals = 1, noValue = "Aucun trafic", mappings = [{ type = "special", options = { match = "null+nan", result = { text = "Aucun trafic", color = "#6e7079", index = 0 } } }]
            thresholds = { mode = "absolute", steps = [{ color = "red", value = null }, { color = "green", value = local.http[k].lat_target }] }
          }
          overrides = []
        }
        options = local.stat_options
        targets = [{ refId = "A", datasource = local.ds, instant = true, expr = local.http[k].latency[local.window] }]
      },
      {
        type        = "stat", title = "Requêtes mesurées", datasource = local.ds
        description = "Volume sur lequel portent les pourcentages : en dessous de quelques centaines de requêtes, une seule erreur pèse lourd."
        gridPos     = { x = 4, y = 28 + i * 9, w = 4, h = 4 }
        fieldConfig = { defaults = { unit = "short", decimals = 0, color = { mode = "fixed", fixedColor = "text" }, noValue = "0", mappings = [{ type = "special", options = { match = "null+nan", result = { text = "0", color = "#6e7079", index = 0 } } }] }, overrides = [] }
        options     = local.neutral_stat
        targets     = [{ refId = "A", datasource = local.ds, instant = true, expr = local.http[k].volume }]
      },
      {
        type    = "timeseries", title = "${local.http[k].title} : SLI glissants sur 1 h", datasource = local.ds
        gridPos = { x = 8, y = 24 + i * 9, w = 16, h = 8 }
        fieldConfig = {
          defaults = { unit = "percentunit", decimals = 2, max = 1, custom = { lineWidth = 2, spanNulls = true, axisSoftMin = 0.9 } }
          overrides = [
            { matcher = { id = "byName", options = "Disponibilité" }, properties = [{ id = "color", value = { mode = "fixed", fixedColor = "blue" } }] },
            { matcher = { id = "byName", options = "Latence" }, properties = [{ id = "color", value = { mode = "fixed", fixedColor = "purple" } }] },
            { matcher = { id = "byName", options = "SLO disponibilité" }, properties = concat([{ id = "color", value = { mode = "fixed", fixedColor = "blue" } }], local.dashed) },
            { matcher = { id = "byName", options = "SLO latence" }, properties = concat([{ id = "color", value = { mode = "fixed", fixedColor = "purple" } }], local.dashed) },
          ]
        }
        options = local.ts_options
        targets = [
          { refId = "A", datasource = local.ds, expr = local.sli[k]["1h"], legendFormat = "Disponibilité" },
          { refId = "B", datasource = local.ds, expr = local.http[k].latency["1h"], legendFormat = "Latence" },
          { refId = "C", datasource = local.ds, expr = "vector(${local.http[k].slo})", legendFormat = "SLO disponibilité" },
          { refId = "D", datasource = local.ds, expr = "vector(${local.http[k].lat_target})", legendFormat = "SLO latence" },
        ]
      },
    ]
  ])

  # Kafka : y = 50
  kafka_panels = [
    { type = "row", title = "Kafka · Confirmer la réservation après paiement (SLO ${local.kafka.slo_pct} %)", collapsed = false, gridPos = { x = 0, y = 50, w = 24, h = 1 }, panels = [] },
    {
      type        = "stat", title = "Messages sans erreur", datasource = local.ds
      description = "Messages publiés et consommés sans exception (réservation créée → paiement en attente ; paiement reçu → réservation confirmée). Un message en échec, c'est un client qui a payé sans billet confirmé : objectif très strict."
      gridPos     = { x = 0, y = 51, w = 4, h = 4 }
      fieldConfig = { defaults = { unit = "percentunit", decimals = 3, thresholds = local.avail_thresholds.kafka, noValue = "Aucun message", mappings = [{ type = "special", options = { match = "null+nan", result = { text = "Aucun message", color = "#6e7079", index = 0 } } }] }, overrides = [] }
      options     = local.stat_options
      targets     = [{ refId = "A", datasource = local.ds, instant = true, expr = local.sli.kafka[local.window] }]
    },
    {
      type        = "stat", title = "Budget restant", datasource = local.ds
      gridPos     = { x = 4, y = 51, w = 4, h = 4 }
      fieldConfig = { defaults = { unit = "percentunit", decimals = 1, thresholds = local.budget_thresholds, noValue = "—", mappings = [{ type = "special", options = { match = "null+nan", result = { text = "—", color = "#6e7079", index = 0 } } }] }, overrides = [] }
      options     = local.stat_options
      targets     = [{ refId = "A", datasource = local.ds, instant = true, expr = "1 - (1 - ${local.sli.kafka[local.window]}) / ${1 - local.kafka.slo}" }]
    },
    {
      type        = "stat", title = "Retard actuel (messages)", datasource = local.ds
      description = "Messages en attente de traitement : au-delà de quelques-uns, les confirmations arrivent en retard (le client voit « en cours de traitement »)."
      gridPos     = { x = 0, y = 55, w = 4, h = 4 }
      fieldConfig = { defaults = { decimals = 0, thresholds = { mode = "absolute", steps = [{ color = "green", value = null }, { color = "orange", value = 10 }, { color = "red", value = 100 }] } }, overrides = [] }
      options     = local.stat_options
      targets     = [{ refId = "A", datasource = local.ds, instant = true, expr = local.kafka.lag_now }]
    },
    {
      type        = "stat", title = "Messages mesurés", datasource = local.ds
      gridPos     = { x = 4, y = 55, w = 4, h = 4 }
      fieldConfig = { defaults = { unit = "short", decimals = 0, color = { mode = "fixed", fixedColor = "text" }, noValue = "0", mappings = [{ type = "special", options = { match = "null+nan", result = { text = "0", color = "#6e7079", index = 0 } } }] }, overrides = [] }
      options     = local.neutral_stat
      targets     = [{ refId = "A", datasource = local.ds, instant = true, expr = local.kafka.volume }]
    },
    {
      type        = "stat", title = "Traitement par consommateur (${var.slo_window_days} j)", datasource = local.ds
      description = "reservation : consomme les paiements (confirme ou annule). payment : consomme les réservations (prépare le paiement). notification : consomme les réservations (envoie les mails ; ses échecs SMTP sont suivis dans le bandeau Notification)."
      gridPos     = { x = 8, y = 51, w = 8, h = 8 }
      fieldConfig = { defaults = { unit = "percentunit", decimals = 3, min = local.sla - (1 - local.sla), max = 1, thresholds = local.avail_thresholds.kafka, noValue = "Aucun message", mappings = [{ type = "special", options = { match = "null+nan", result = { text = "Aucun message", color = "#6e7079", index = 0 } } }] }, overrides = [] }
      options     = merge(local.stat_options, { textMode = "value_and_name", justifyMode = "auto" })
      targets     = [{ refId = "A", datasource = local.ds, instant = true, expr = local.kafka.by_consumer, legendFormat = "Consommateur {{application}}" }]
    },
    {
      type        = "timeseries", title = "Retard des consommateurs", datasource = local.ds
      gridPos     = { x = 16, y = 51, w = 8, h = 8 }
      fieldConfig = { defaults = { unit = "short", decimals = 0, min = 0, custom = { lineWidth = 2, spanNulls = true, axisSoftMax = 10 } }, overrides = [] }
      options     = local.ts_options
      targets     = [{ refId = "A", datasource = local.ds, expr = local.kafka.lag, legendFormat = "{{application}}" }]
    },
  ]

  # Notification : y = 59
  notif_panels = [
    { type = "row", title = "Notification · Prévenir le client par mail (SLO ${local.notif.slo_pct} %)", collapsed = false, gridPos = { x = 0, y = 59, w = 24, h = 1 }, panels = [] },
    {
      type        = "stat", title = "Mails envoyés sans erreur", datasource = local.ds
      description = "Part des tentatives d'envoi acceptées par le serveur SMTP (Mailpit ou SMTP réel). Un échec est réessayé 5 fois (toutes les 5 s) : un SMTP qui redémarre coûte du budget sans perdre le mail. Objectif moins strict que Kafka : le billet reste consultable sur le site."
      gridPos     = { x = 0, y = 60, w = 4, h = 4 }
      fieldConfig = { defaults = { unit = "percentunit", decimals = 3, thresholds = local.avail_thresholds.notification, noValue = "Aucun mail", mappings = [{ type = "special", options = { match = "null+nan", result = { text = "Aucun mail", color = "#6e7079", index = 0 } } }] }, overrides = [] }
      options     = local.stat_options
      targets     = [{ refId = "A", datasource = local.ds, instant = true, expr = local.sli.notification[local.window] }]
    },
    {
      type        = "stat", title = "Budget restant", datasource = local.ds
      gridPos     = { x = 4, y = 60, w = 4, h = 4 }
      fieldConfig = { defaults = { unit = "percentunit", decimals = 1, thresholds = local.budget_thresholds, noValue = "—", mappings = [{ type = "special", options = { match = "null+nan", result = { text = "—", color = "#6e7079", index = 0 } } }] }, overrides = [] }
      options     = local.stat_options
      targets     = [{ refId = "A", datasource = local.ds, instant = true, expr = "1 - (1 - ${local.sli.notification[local.window]}) / ${1 - local.notif.slo}" }]
    },
    {
      type        = "stat", title = "Mails envoyés", datasource = local.ds
      gridPos     = { x = 0, y = 64, w = 4, h = 4 }
      fieldConfig = { defaults = { unit = "short", decimals = 0, color = { mode = "fixed", fixedColor = "text" }, noValue = "0", mappings = [{ type = "special", options = { match = "null+nan", result = { text = "0", color = "#6e7079", index = 0 } } }] }, overrides = [] }
      options     = local.neutral_stat
      targets     = [{ refId = "A", datasource = local.ds, instant = true, expr = local.notif.sent }]
    },
    {
      type        = "stat", title = "Échecs d'envoi", datasource = local.ds
      description = "Tentatives refusées ou sans réponse du serveur SMTP, nouveaux essais compris."
      gridPos     = { x = 4, y = 64, w = 4, h = 4 }
      fieldConfig = { defaults = { unit = "short", decimals = 0, noValue = "0", thresholds = { mode = "absolute", steps = [{ color = "green", value = null }, { color = "orange", value = 1 }, { color = "red", value = 10 }] }, mappings = [{ type = "special", options = { match = "null+nan", result = { text = "0", color = "green", index = 0 } } }] }, overrides = [] }
      options     = local.stat_options
      targets     = [{ refId = "A", datasource = local.ds, instant = true, expr = local.notif.failed }]
    },
    {
      type        = "stat", title = "Mails envoyés par type (${var.slo_window_days} j)", datasource = local.ds
      description = "Un mail à chaque étape de la réservation : places bloquées (lien pour payer), billets confirmés, annulation ou expiration."
      gridPos     = { x = 8, y = 60, w = 8, h = 8 }
      fieldConfig = { defaults = { unit = "short", decimals = 0, color = { mode = "fixed", fixedColor = "text" }, noValue = "0", mappings = [{ type = "special", options = { match = "null+nan", result = { text = "0", color = "#6e7079", index = 0 } } }] }, overrides = [] }
      options     = merge(local.neutral_stat, { textMode = "value_and_name", justifyMode = "auto" })
      targets = [for i, t in local.notif.types : {
        refId = local.refs[i], datasource = local.ds, instant = true, legendFormat = t.label
        expr  = "round(sum(increase(notification_emails_total{type=\"${t.type}\", result=\"sent\"}[${local.window}]))) or vector(0)"
      }]
    },
    {
      type    = "timeseries", title = "Envois par heure", datasource = local.ds
      gridPos = { x = 16, y = 60, w = 8, h = 8 }
      fieldConfig = {
        defaults = { unit = "short", decimals = 0, min = 0, custom = { lineWidth = 2, spanNulls = true, drawStyle = "bars", fillOpacity = 60, stacking = { mode = "normal", group = "A" } } }
        overrides = [
          { matcher = { id = "byName", options = "Envoyés" }, properties = [{ id = "color", value = { mode = "fixed", fixedColor = "green" } }] },
          { matcher = { id = "byName", options = "Échecs" }, properties = [{ id = "color", value = { mode = "fixed", fixedColor = "red" } }] },
        ]
      }
      options = local.ts_options
      targets = [
        { refId = "A", datasource = local.ds, interval = "1h", expr = "round(sum(increase(notification_emails_total{result=\"sent\"}[1h])))", legendFormat = "Envoyés" },
        { refId = "B", datasource = local.ds, interval = "1h", expr = "round(sum(increase(${local.notif_bad}[1h])))", legendFormat = "Échecs" },
      ]
    },
  ]

  # Alertes : y = 68
  burn = merge(
    { for k, s in local.http : s.title => "(1 - ${local.sli[k]["1h"]}) / ${1 - s.slo}" },
    {
      "Front"        = "(1 - ${local.front.sli["1h"]}) / ${1 - local.front.slo}"
      "Kafka"        = "(1 - ${local.sli.kafka["1h"]}) / ${1 - local.kafka.slo}"
      "Notification" = "(1 - ${local.sli.notification["1h"]}) / ${1 - local.notif.slo}"
    },
  )
  alert_panels = [
    { type = "row", title = "Alerte : vitesse de consommation des budgets", collapsed = false, gridPos = { x = 0, y = 68, w = 24, h = 1 }, panels = [] },
    {
      type        = "timeseries", title = "Burn rate sur 1 h, par service", datasource = local.ds
      description = "1 = le budget sera tout juste épuisé en fin de fenêtre. Au-delà de 14,4 sur 1 h, le budget de ${var.slo_window_days} jours partira en moins de 2 jours : il faut intervenir. Au-delà de 6, en moins de 5 jours."
      gridPos     = { x = 0, y = 69, w = 14, h = 8 }
      fieldConfig = {
        defaults = {
          unit   = "none", decimals = 1, min = 0
          custom = { lineWidth = 2, axisSoftMax = 20, thresholdsStyle = { mode = "dashed" } }
          thresholds = { mode = "absolute", steps = [
            { color = "transparent", value = null },
            { color = "orange", value = 6 },
            { color = "red", value = 14.4 },
          ] }
        }
        overrides = []
      }
      options = local.ts_options
      targets = [for i, name in keys(local.burn) : { refId = local.refs[i], datasource = local.ds, expr = local.burn[name], legendFormat = name }]
    },
    {
      type        = "bargauge", title = "Temps en ligne (au moins un pod joignable), ${var.slo_window_days} j", datasource = local.ds
      description = "Complète les SLI par requêtes : un service entièrement arrêté ne produit plus de métriques, donc plus d'erreurs comptées. Ici, on mesure le temps pendant lequel Prometheus a pu joindre au moins un pod du service."
      gridPos     = { x = 14, y = 69, w = 10, h = 8 }
      fieldConfig = { defaults = { unit = "percentunit", decimals = 3, min = 0.9, max = 1, thresholds = local.avail_thresholds.catalogue }, overrides = [] }
      options     = local.bar_options
      targets = [{
        refId = "A", datasource = local.ds, legendFormat = "{{app}}", instant = true
        expr  = "avg_over_time((max by (app) (up{job=\"kubernetes-pods\"}))[${local.window}:1m])"
      }]
    },
  ]

  slo_panels = [
    for i, p in concat(local.header_panels, local.front_panels, local.http_panels, local.kafka_panels, local.notif_panels, local.alert_panels) :
    merge(p, { id = i + 1 })
  ]

  slo_dashboard = {
    "slo.json" = jsonencode({
      uid           = "guichet-slo"
      title         = "Guichet — SLO"
      tags          = ["guichet", "slo"]
      schemaVersion = 39
      editable      = false
      refresh       = "1m"
      time          = { from = "now-24h", to = "now" }
      links = var.lab_enabled ? [
        { type = "link", title = "Salle de contrôle (pannes)", url = local.lab_url, icon = "bolt", targetBlank = true },
      ] : []
      panels = local.slo_panels
    })
  }
}
