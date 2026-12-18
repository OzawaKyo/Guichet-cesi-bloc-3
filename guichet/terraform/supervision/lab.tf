# ---------------------------------------------------------------------------
# Labo de pannes : « salle de contrôle » web (hors Grafana) pour couper /
# démarrer les composants Guichet et voir réagir les indicateurs en direct.
#
# Un petit serveur Python (bibliothèque standard, script monté depuis une
# ConfigMap : aucune image à construire) :
#   - change le nombre de pods des Deployments/StatefulSets listés ci-dessous
#     (RBAC limité à ces objets précis) ;
#   - simule du trafic utilisateur à travers le front et mesure la
#     disponibilité « vue du client » (guichet_lab_probe_total) ;
#   - sert la page lab/index.html : boutons, indicateurs et graphiques, lus
#     dans Prometheus avec une liste fixe de requêtes (pas de relais ouvert).
# ---------------------------------------------------------------------------

locals {
  lab_labels = {
    "app.kubernetes.io/name"      = "guichet-lab"
    "app.kubernetes.io/component" = "chaos"
  }

  # Composants pilotables. replicas = nombre de pods remis par « Démarrer ».
  lab_targets = [
    { id = "front", label = "Site (nginx)", group = "front", group_label = "Front", namespace = "guichet-front", kind = "deployment", name = "front", replicas = 2 },
    { id = "catalogue", label = "API", group = "catalogue", group_label = "Catalogue", namespace = "guichet-catalogue", kind = "deployment", name = "catalogue", replicas = 2 },
    { id = "catalogue-db", label = "Base PostgreSQL", group = "catalogue", group_label = "Catalogue", namespace = "guichet-catalogue", kind = "statefulset", name = "catalogue-db", replicas = 1 },
    { id = "reservation", label = "API", group = "reservation", group_label = "Réservation", namespace = "guichet-reservation", kind = "deployment", name = "reservation", replicas = 2 },
    { id = "reservation-db", label = "Base PostgreSQL", group = "reservation", group_label = "Réservation", namespace = "guichet-reservation", kind = "statefulset", name = "reservation-db", replicas = 1 },
    { id = "payment", label = "API", group = "payment", group_label = "Paiement", namespace = "guichet-payment", kind = "deployment", name = "payment", replicas = 1 },
    { id = "payment-db", label = "Base PostgreSQL", group = "payment", group_label = "Paiement", namespace = "guichet-payment", kind = "statefulset", name = "payment-db", replicas = 1 },
    { id = "kafka", label = "Broker Kafka", group = "kafka", group_label = "Kafka", namespace = "guichet-kafka", kind = "statefulset", name = "kafka", replicas = 1 },
    { id = "notification", label = "Service mail", group = "notification", group_label = "Notification", namespace = "guichet-notification", kind = "deployment", name = "notification", replicas = 1 },
    { id = "mailpit", label = "Serveur SMTP (Mailpit)", group = "notification", group_label = "Notification", namespace = "guichet-notification", kind = "deployment", name = "mailpit", replicas = 1 },
  ]

  # Sondes : parcours d'un utilisateur, toujours à travers le front (nginx).
  # Réussite = réponse < 500 (le 404 de la sonde paiement prouve que le service répond).
  lab_front = "http://front.guichet-front.svc.cluster.local"
  lab_probes = [
    { id = "front", label = "Page d'accueil", url = "${local.lab_front}/" },
    { id = "catalogue", label = "Liste des événements", url = "${local.lab_front}/api/events" },
    { id = "reservation", label = "Places disponibles", url = "${local.lab_front}/api/reservations/availability/1" },
    { id = "payment", label = "Statut d'un paiement", url = "${local.lab_front}/api/payments/G-SONDE000" },
  ]

  lab_url = "http://${var.node_ip}:${var.lab_node_port}/"

  # SLI / SLO / SLA par service : MÊMES requêtes que le dashboard Grafana (slo.tf),
  # transmises au labo pour la salle de contrôle.
  lab_slo = {
    window_days = var.slo_window_days
    sla         = local.sla
    services = concat(
      [{
        id     = "front", name = "Front", journey = "Afficher le site"
        why    = "Le site est servi par nginx (sans métriques applicatives) : une minute compte comme disponible si au moins un pod front passe sa sonde readiness."
        slo    = local.front.slo, sli = local.front.sli[local.window], sli_1h = local.front.sli["1h"]
        volume = local.front.volume, volume_unit = "minutes mesurées", latency = null
        extras = [{ label = "Pods prêts", expr = local.front.ready, unit = "count" }]
      }],
      [for k in ["catalogue", "reservation", "payment"] : {
        id     = k, name = local.http[k].title, journey = local.http[k].journey, why = local.http[k].why
        slo    = local.http[k].slo, sli = "1 - ${local.http[k].err[local.window]}", sli_1h = "1 - ${local.http[k].err["1h"]}"
        volume = local.http[k].volume, volume_unit = "requêtes"
        latency = {
          label = "${local.http[k].lat_scope} < ${local.http[k].lat_label}", target = local.http[k].lat_target
          sli   = local.http[k].latency[local.window], sli_1h = local.http[k].latency["1h"]
        }
        extras = []
      }],
      [{
        id     = "kafka", name = "Kafka", journey = "Confirmer après paiement"
        why    = "Réservation et paiement s'échangent leurs événements par Kafka : un message en échec, c'est une confirmation qui n'arrive pas."
        slo    = local.kafka.slo, sli = "1 - ${local.kafka.err[local.window]}", sli_1h = "1 - ${local.kafka.err["1h"]}"
        volume = local.kafka.volume, volume_unit = "messages", latency = null
        extras = [{ label = "Retard actuel", expr = local.kafka.lag_now, unit = "messages" }]
      }],
      [{
        id     = "notification", name = "Notification", journey = "Recevoir ses billets par mail"
        why    = "Part des tentatives d'envoi acceptées par le serveur SMTP (Mailpit dans le cluster)."
        slo    = local.notif.slo, sli = "1 - ${local.notif.err[local.window]}", sli_1h = "1 - ${local.notif.err["1h"]}"
        volume = local.notif.sent, volume_unit = "mails envoyés", latency = null
        extras = [{ label = "Mails en échec", expr = "${local.notif.failed} or vector(0)", unit = "count" }]
      }],
    )
  }
}

resource "kubernetes_service_account_v1" "lab" {
  count = var.lab_enabled ? 1 : 0

  metadata {
    name      = "guichet-lab"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.lab_labels)
  }
}

# Droits limités aux objets listés (resourceNames) : lire, changer le nombre
# de pods, et redémarrer (annotation du template).
resource "kubernetes_cluster_role_v1" "lab" {
  count = var.lab_enabled ? 1 : 0

  metadata {
    name   = "guichet-lab"
    labels = merge(local.common_labels, local.lab_labels)
  }

  rule {
    api_groups     = ["apps"]
    resources      = ["deployments", "deployments/scale"]
    resource_names = distinct([for t in local.lab_targets : t.name if t.kind == "deployment"])
    verbs          = ["get", "patch"]
  }

  rule {
    api_groups     = ["apps"]
    resources      = ["statefulsets", "statefulsets/scale"]
    resource_names = distinct([for t in local.lab_targets : t.name if t.kind == "statefulset"])
    verbs          = ["get", "patch"]
  }
}

resource "kubernetes_cluster_role_binding_v1" "lab" {
  count = var.lab_enabled ? 1 : 0

  metadata {
    name   = "guichet-lab"
    labels = merge(local.common_labels, local.lab_labels)
  }

  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "ClusterRole"
    name      = kubernetes_cluster_role_v1.lab[0].metadata[0].name
  }

  subject {
    kind      = "ServiceAccount"
    name      = kubernetes_service_account_v1.lab[0].metadata[0].name
    namespace = local.namespace
  }
}

resource "kubernetes_config_map_v1" "lab" {
  count = var.lab_enabled ? 1 : 0

  metadata {
    name      = "guichet-lab"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.lab_labels)
  }

  data = {
    "chaos_lab.py" = file("${path.module}/lab/chaos_lab.py")
    "index.html"   = file("${path.module}/lab/index.html")
  }
}

resource "kubernetes_deployment_v1" "lab" {
  count = var.lab_enabled ? 1 : 0

  metadata {
    name      = "guichet-lab"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.lab_labels)
  }

  spec {
    replicas = 1

    selector {
      match_labels = local.lab_labels
    }

    template {
      metadata {
        labels = merge(local.common_labels, local.lab_labels)
        annotations = {
          # Redémarre le pod quand le script ou la page change.
          "supervision/script-sha" = sha256(join("", [
            file("${path.module}/lab/chaos_lab.py"),
            file("${path.module}/lab/index.html"),
          ]))
        }
      }

      spec {
        service_account_name = kubernetes_service_account_v1.lab[0].metadata[0].name

        # Sur le control-plane, avec Prometheus et Grafana : le labo reste
        # disponible quand on coupe des services sur les workers.
        node_selector = {
          "kubernetes.io/hostname" = var.node
        }

        toleration {
          key      = "node-role.kubernetes.io/control-plane"
          operator = "Exists"
          effect   = "NoSchedule"
        }

        container {
          name    = "lab"
          image   = var.lab_image
          command = ["python3", "-I", "/app/chaos_lab.py"]

          port {
            name           = "http"
            container_port = 8080
          }

          dynamic "env" {
            for_each = {
              PORT             = "8080"
              TARGETS          = jsonencode(local.lab_targets)
              PROBES           = jsonencode(local.lab_probes)
              TRAFFIC_ENABLED  = tostring(var.lab_traffic_enabled)
              TRAFFIC_RATE     = tostring(var.lab_traffic_rate)
              PYTHONUNBUFFERED = "1"
              SLO_DEFS         = jsonencode(local.lab_slo)
              PROMETHEUS_URL   = "http://${kubernetes_service_v1.prometheus.metadata[0].name}.${local.namespace}.svc:9090"
              GRAFANA_URL      = "http://${var.node_ip}:${var.grafana_node_port}/d/guichet-slo"
            }
            content {
              name  = env.key
              value = env.value
            }
          }

          readiness_probe {
            http_get {
              path = "/healthz"
              port = "http"
            }
            period_seconds = 5
          }

          liveness_probe {
            http_get {
              path = "/healthz"
              port = "http"
            }
            initial_delay_seconds = 10
            period_seconds        = 15
          }

          resources {
            requests = {
              cpu    = "20m"
              memory = "32Mi"
            }
            limits = {
              memory = "96Mi"
            }
          }

          security_context {
            run_as_non_root            = true
            run_as_user                = 65534
            allow_privilege_escalation = false
            read_only_root_filesystem  = true
            capabilities {
              drop = ["ALL"]
            }
          }

          volume_mount {
            name       = "script"
            mount_path = "/app"
            read_only  = true
          }
        }

        volume {
          name = "script"
          config_map {
            name = kubernetes_config_map_v1.lab[0].metadata[0].name
          }
        }
      }
    }
  }
}

resource "kubernetes_service_v1" "lab" {
  count = var.lab_enabled ? 1 : 0

  metadata {
    name      = "guichet-lab"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.lab_labels)
  }

  spec {
    type     = "NodePort"
    selector = local.lab_labels

    port {
      name        = "http"
      port        = 8080
      target_port = "http"
      node_port   = var.lab_node_port
    }
  }
}
