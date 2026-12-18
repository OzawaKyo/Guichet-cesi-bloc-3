# Tableau de bord « Guichet — SLO » : SLI mesurés, SLO (objectif interne), SLA (engagement client).
#
#   SLI disponibilité = requêtes sans erreur serveur (5xx) / toutes les requêtes
#   SLI latence       = requêtes servies en moins de slo_latency_seconds / toutes les requêtes
#   Budget d'erreur   = part d'erreurs que le SLO autorise encore sur la fenêtre
#
# Les requêtes /actuator (sondes Kubernetes, Prometheus) sont exclues : seul le trafic
# utilisateur compte. Les erreurs 4xx (saisie invalide, introuvable…) ne sont pas des
# pannes : seules les 5xx consomment le budget.

locals {
  slo       = var.slo_availability / 100
  sla       = var.sla_availability / 100
  slo_lat   = var.slo_latency_target / 100
  window    = "${var.slo_window_days}d"
  lat_label = "${tonumber(var.slo_latency_seconds) * 1000} ms"

  # Minutes d'indisponibilité tolérées sur la fenêtre.
  slo_downtime_min = floor(var.slo_window_days * 24 * 60 * (1 - local.slo) + 0.5)
  sla_downtime_min = floor(var.slo_window_days * 24 * 60 * (1 - local.sla) + 0.5)

  req = "http_server_requests_seconds_count{uri!~\"/actuator.*\"}"
  err = "http_server_requests_seconds_count{uri!~\"/actuator.*\", status=~\"5..\"}"
  # Les paliers (_bucket) ne servent qu'à la latence : dénominateur = palier +Inf, pour ne
  # compter que les requêtes mesurées avec histogramme.
  fast = "http_server_requests_seconds_bucket{uri!~\"/actuator.*\", le=\"${var.slo_latency_seconds}\"}"
  all  = "http_server_requests_seconds_bucket{uri!~\"/actuator.*\", le=\"+Inf\"}"

  # Disponibilité sur une fenêtre [w] : globale, puis par service. Sans trafic : 100 %.
  sli_avail = {
    for w in [local.window, "1h"] : w => "(1 - ((sum(increase(${local.err}[${w}])) or vector(0)) / (sum(increase(${local.req}[${w}])) > 0))) or vector(1)"
  }
  sli_avail_by_app = {
    for w in [local.window, "1h"] : w => "1 - ((sum by (application) (increase(${local.err}[${w}])) or (sum by (application) (increase(${local.req}[${w}])) * 0)) / (sum by (application) (increase(${local.req}[${w}])) > 0))"
  }
  sli_latency = {
    for w in [local.window, "1h"] : w => "(sum(increase(${local.fast}[${w}])) / (sum(increase(${local.all}[${w}])) > 0)) or vector(1)"
  }
  sli_latency_by_app = {
    for w in [local.window, "1h"] : w => "sum by (application) (increase(${local.fast}[${w}])) / (sum by (application) (increase(${local.all}[${w}])) > 0)"
  }
  burn_rate = {
    for w in ["1h", "6h"] : w => "((sum(rate(${local.err}[${w}])) or vector(0)) / (sum(rate(${local.req}[${w}])) > 0) or vector(0)) / ${1 - local.slo}"
  }

  ds = { type = "prometheus", uid = "prometheus" }

  # Couleurs : rouge sous le SLA (pénalités), orange entre SLA et SLO, vert au-dessus du SLO.
  avail_thresholds = {
    mode = "absolute"
    steps = [
      { color = "red", value = null },
      { color = "orange", value = local.sla },
      { color = "green", value = local.slo },
    ]
  }
  latency_thresholds = {
    mode  = "absolute"
    steps = [{ color = "red", value = null }, { color = "green", value = local.slo_lat }]
  }
  budget_thresholds = {
    mode = "absolute"
    steps = [
      { color = "red", value = null },
      { color = "orange", value = 0.25 },
      { color = "green", value = 0.5 },
    ]
  }

  stat_options = {
    reduceOptions = { calcs = ["lastNotNull"], fields = "", values = false }
    colorMode     = "background"
    graphMode     = "none"
    textMode      = "value_and_name"
    justifyMode   = "center"
  }

  slo_intro = <<-EOT
    **SLI** (*indicateur*) : ce qu'on **mesure**. Ici, la part des requêtes utilisateur traitées sans erreur serveur (5xx), et la part servies en moins de ${local.lat_label}.

    **SLO** (*objectif*) : la cible **interne** de l'équipe : **${var.slo_availability} %** de disponibilité et **${var.slo_latency_target} %** des requêtes en moins de ${local.lat_label}, sur ${var.slo_window_days} jours glissants. Soit au plus **${local.slo_downtime_min} min** d'indisponibilité.

    **SLA** (*accord*) : l'**engagement contractuel** envers les clients : **${var.sla_availability} %** de disponibilité (au plus **${local.sla_downtime_min} min** de panne sur ${var.slo_window_days} jours). En dessous, des pénalités s'appliquent. Le SLO est plus strict que le SLA pour garder une marge.

    **Budget d'erreur** : les ${format("%.1f", 100 - var.slo_availability)} % d'échecs que le SLO tolère. À 0 %, on gèle les mises en production pour se concentrer sur la fiabilité. 🟢 au-dessus du SLO · 🟠 entre SLA et SLO · 🔴 sous le SLA
  EOT

  slo_panels = [
    {
      id      = 1, type = "text", title = "SLI, SLO, SLA : de quoi parle-t-on ?"
      gridPos = { x = 0, y = 0, w = 24, h = 6 }
      options = { mode = "markdown", content = local.slo_intro }
    },

    # --- Synthèse sur la fenêtre SLO ----------------------------------------
    {
      id          = 2, type = "stat", title = "SLI disponibilité (${var.slo_window_days} j)", datasource = local.ds
      gridPos     = { x = 0, y = 6, w = 6, h = 5 }
      fieldConfig = { defaults = { unit = "percentunit", decimals = 3, thresholds = local.avail_thresholds }, overrides = [] }
      options     = local.stat_options
      targets     = [{ refId = "A", datasource = local.ds, expr = local.sli_avail[local.window], legendFormat = "Mesuré", instant = true }]
    },
    {
      id          = 3, type = "stat", title = "Objectifs de disponibilité", datasource = local.ds
      gridPos     = { x = 6, y = 6, w = 6, h = 5 }
      fieldConfig = { defaults = { unit = "percentunit", decimals = 1, color = { mode = "fixed", fixedColor = "text" } }, overrides = [] }
      options     = merge(local.stat_options, { colorMode = "value" })
      targets = [
        { refId = "A", datasource = local.ds, expr = "vector(${local.slo})", legendFormat = "SLO (interne)", instant = true },
        { refId = "B", datasource = local.ds, expr = "vector(${local.sla})", legendFormat = "SLA (contrat)", instant = true },
      ]
    },
    {
      id          = 4, type = "stat", title = "Budget d'erreur restant (${var.slo_window_days} j)", datasource = local.ds
      gridPos     = { x = 12, y = 6, w = 6, h = 5 }
      fieldConfig = { defaults = { unit = "percentunit", decimals = 1, thresholds = local.budget_thresholds }, overrides = [] }
      options     = local.stat_options
      targets = [{
        refId = "A", datasource = local.ds, legendFormat = "Restant", instant = true
        expr  = "1 - (1 - (${local.sli_avail[local.window]})) / ${1 - local.slo}"
      }]
    },
    {
      id          = 5, type = "stat", title = "SLI latence < ${local.lat_label} (${var.slo_window_days} j)", datasource = local.ds
      gridPos     = { x = 18, y = 6, w = 6, h = 5 }
      fieldConfig = { defaults = { unit = "percentunit", decimals = 2, thresholds = local.latency_thresholds }, overrides = [] }
      options     = local.stat_options
      targets     = [{ refId = "A", datasource = local.ds, expr = local.sli_latency[local.window], legendFormat = "Objectif ${var.slo_latency_target} %", instant = true }]
    },

    # --- Par service ----------------------------------------------------------
    {
      id          = 6, type = "bargauge", title = "Disponibilité par service (${var.slo_window_days} j)", datasource = local.ds
      gridPos     = { x = 0, y = 11, w = 8, h = 8 }
      fieldConfig = { defaults = { unit = "percentunit", decimals = 3, min = local.sla - (1 - local.sla), max = 1, thresholds = local.avail_thresholds }, overrides = [] }
      options     = { orientation = "horizontal", displayMode = "gradient", showUnfilled = true, reduceOptions = { calcs = ["lastNotNull"], fields = "", values = false } }
      targets     = [{ refId = "A", datasource = local.ds, expr = local.sli_avail_by_app[local.window], legendFormat = "{{application}}", instant = true }]
    },
    {
      id          = 7, type = "bargauge", title = "Budget d'erreur restant par service", datasource = local.ds
      gridPos     = { x = 8, y = 11, w = 8, h = 8 }
      fieldConfig = { defaults = { unit = "percentunit", decimals = 1, min = 0, max = 1, thresholds = local.budget_thresholds }, overrides = [] }
      options     = { orientation = "horizontal", displayMode = "gradient", showUnfilled = true, reduceOptions = { calcs = ["lastNotNull"], fields = "", values = false } }
      targets = [{
        refId = "A", datasource = local.ds, legendFormat = "{{application}}", instant = true
        expr  = "1 - (1 - (${local.sli_avail_by_app[local.window]})) / ${1 - local.slo}"
      }]
    },
    {
      id          = 8, type = "bargauge", title = "Latence < ${local.lat_label} par service (${var.slo_window_days} j)", datasource = local.ds
      gridPos     = { x = 16, y = 11, w = 8, h = 8 }
      fieldConfig = { defaults = { unit = "percentunit", decimals = 2, min = 0.8, max = 1, thresholds = local.latency_thresholds, noValue = "Pas encore mesuré (images ≥ 0.5.0)" }, overrides = [] }
      options     = { orientation = "horizontal", displayMode = "gradient", showUnfilled = true, reduceOptions = { calcs = ["lastNotNull"], fields = "", values = false } }
      targets     = [{ refId = "A", datasource = local.ds, expr = local.sli_latency_by_app[local.window], legendFormat = "{{application}}", instant = true }]
    },

    # --- Évolution ------------------------------------------------------------
    {
      id      = 9, type = "timeseries", title = "Disponibilité glissante sur 1 h, comparée au SLO et au SLA", datasource = local.ds
      gridPos = { x = 0, y = 19, w = 24, h = 9 }
      fieldConfig = {
        defaults = { unit = "percentunit", decimals = 2, max = 1, custom = { lineWidth = 2, spanNulls = true } }
        overrides = [
          for name, color in { "SLO" = "green", "SLA" = "red" } : {
            matcher                  = { id = "byName", options = name }
            properties = [
              { id = "color", value = { mode = "fixed", fixedColor = color } },
              { id = "custom.lineStyle", value = { fill = "dash", dash = [10, 10] } },
              { id = "custom.lineWidth", value = 1 },
            ]
          }
        ]
      }
      options = { legend = { displayMode = "list", placement = "bottom", showLegend = true }, tooltip = { mode = "multi", sort = "desc" } }
      targets = [
        { refId = "A", datasource = local.ds, expr = local.sli_avail_by_app["1h"], legendFormat = "{{application}}" },
        { refId = "B", datasource = local.ds, expr = "vector(${local.slo})", legendFormat = "SLO" },
        { refId = "C", datasource = local.ds, expr = "vector(${local.sla})", legendFormat = "SLA" },
      ]
    },
    {
      id          = 10, type = "timeseries", title = "Vitesse de consommation du budget (burn rate)", datasource = local.ds
      description = "1 = le budget sera tout juste épuisé en fin de fenêtre. Au-delà de 14,4 sur 1 h (ou 6 sur 6 h), le budget de ${var.slo_window_days} jours partira en moins de 2 jours (ou 5 jours) : il faut agir."
      gridPos     = { x = 0, y = 28, w = 12, h = 8 }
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
      options = { legend = { displayMode = "list", placement = "bottom", showLegend = true }, tooltip = { mode = "multi", sort = "desc" } }
      targets = [
        { refId = "A", datasource = local.ds, expr = local.burn_rate["1h"], legendFormat = "sur 1 h" },
        { refId = "B", datasource = local.ds, expr = local.burn_rate["6h"], legendFormat = "sur 6 h" },
      ]
    },
    {
      id      = 11, type = "timeseries", title = "Requêtes servies en moins de ${local.lat_label} (sur 1 h)", datasource = local.ds
      gridPos = { x = 12, y = 28, w = 12, h = 8 }
      fieldConfig = {
        defaults = { unit = "percentunit", decimals = 1, max = 1, custom = { lineWidth = 2, spanNulls = true } }
        overrides = [{
          matcher = { id = "byName", options = "SLO" }
          properties = [
            { id = "color", value = { mode = "fixed", fixedColor = "green" } },
            { id = "custom.lineStyle", value = { fill = "dash", dash = [10, 10] } },
            { id = "custom.lineWidth", value = 1 },
          ]
        }]
      }
      options = { legend = { displayMode = "list", placement = "bottom", showLegend = true }, tooltip = { mode = "multi", sort = "desc" } }
      targets = [
        { refId = "A", datasource = local.ds, expr = local.sli_latency_by_app["1h"], legendFormat = "{{application}}" },
        { refId = "B", datasource = local.ds, expr = "vector(${local.slo_lat})", legendFormat = "SLO" },
      ]
    },

    # --- Disponibilité vue par les sondes --------------------------------------
    {
      id          = 12, type = "bargauge", title = "Temps en ligne (au moins un pod prêt), ${var.slo_window_days} j", datasource = local.ds
      description = "Complète le SLI par requêtes : un service entièrement arrêté ne produit plus de métriques, donc plus d'erreurs comptées. Ici, on mesure le temps pendant lequel Prometheus a pu joindre au moins un pod du service."
      gridPos     = { x = 0, y = 36, w = 12, h = 7 }
      fieldConfig = { defaults = { unit = "percentunit", decimals = 3, min = 0.9, max = 1, thresholds = local.avail_thresholds }, overrides = [] }
      options     = { orientation = "horizontal", displayMode = "gradient", showUnfilled = true, reduceOptions = { calcs = ["lastNotNull"], fields = "", values = false } }
      targets = [{
        refId = "A", datasource = local.ds, legendFormat = "{{app}}", instant = true
        expr  = "avg_over_time((max by (app) (up{job=\"kubernetes-pods\"}))[${local.window}:1m])"
      }]
    },
    {
      id          = 13, type = "stat", title = "Indisponibilité tolérée sur ${var.slo_window_days} jours", datasource = local.ds
      gridPos     = { x = 12, y = 36, w = 12, h = 7 }
      fieldConfig = { defaults = { unit = "suffix: min", decimals = 0, color = { mode = "fixed", fixedColor = "text" } }, overrides = [] }
      options     = merge(local.stat_options, { colorMode = "value" })
      targets = [
        { refId = "A", datasource = local.ds, expr = "vector(${local.slo_downtime_min})", legendFormat = "SLO ${var.slo_availability} %", instant = true },
        { refId = "B", datasource = local.ds, expr = "vector(${local.sla_downtime_min})", legendFormat = "SLA ${var.sla_availability} %", instant = true },
      ]
    },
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
      panels        = local.slo_panels
    })
  }
}
