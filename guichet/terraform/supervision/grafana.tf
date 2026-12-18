locals {
  grafana_labels = {
    "app.kubernetes.io/name"      = "grafana"
    "app.kubernetes.io/component" = "dashboards"
  }

  prometheus_url = "http://prometheus.${var.namespace}.svc.cluster.local:9090"

  # Source de données provisionnée (uid fixe, utilisé par les tableaux de bord).
  grafana_datasources = yamlencode({
    apiVersion = 1
    datasources = [{
      name      = "Prometheus"
      uid       = "prometheus"
      type      = "prometheus"
      access    = "proxy"
      url       = local.prometheus_url
      isDefault = true
      editable  = false
    }]
  })

  grafana_dashboard_provider = yamlencode({
    apiVersion = 1
    providers = [{
      name                  = "guichet"
      folder                = "Guichet"
      type                  = "file"
      disableDeletion       = true
      allowUiUpdates        = false
      updateIntervalSeconds = 60
      options               = { path = "/var/lib/grafana/dashboards" }
    }]
  })

  # --- Tableaux de bord ------------------------------------------------------
  # Chaque panneau : titre, type, unité, position (x, y, w, h) et requêtes PromQL.
  # Les services Spring étiquettent leurs métriques avec « application ».
  dashboard_panels = {
    cluster = [
      { title = "Nœuds en ligne", type = "stat", unit = "none", x = 0, y = 0, w = 6, h = 4,
      targets = [{ expr = "count(up{job=\"node-exporter\"} == 1)", legend = "nœuds" }] },
      { title = "Services Spring en ligne", type = "stat", unit = "none", x = 6, y = 0, w = 6, h = 4,
      targets = [{ expr = "count(up{job=\"kubernetes-pods\"} == 1)", legend = "pods" }] },
      { title = "Mémoire des nœuds", type = "gauge", unit = "percent", x = 12, y = 0, w = 12, h = 4,
      targets = [{ expr = "100 * (1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)", legend = "{{node}}" }] },
      { title = "CPU par nœud", type = "timeseries", unit = "percent", x = 0, y = 4, w = 12, h = 8,
      targets = [{ expr = "100 * (1 - avg by (node) (rate(node_cpu_seconds_total{mode=\"idle\"}[5m])))", legend = "{{node}}" }] },
      { title = "Mémoire utilisée par nœud", type = "timeseries", unit = "bytes", x = 12, y = 4, w = 12, h = 8,
      targets = [{ expr = "node_memory_MemTotal_bytes - node_memory_MemAvailable_bytes", legend = "{{node}}" }] },
      { title = "Disque / utilisé", type = "timeseries", unit = "percent", x = 0, y = 12, w = 12, h = 8,
      targets = [{ expr = "100 * (1 - node_filesystem_avail_bytes{mountpoint=\"/\"} / node_filesystem_size_bytes{mountpoint=\"/\"})", legend = "{{node}}" }] },
      { title = "Réseau reçu / envoyé", type = "timeseries", unit = "Bps", x = 12, y = 12, w = 12, h = 8,
        targets = [
          { expr = "sum by (node) (rate(node_network_receive_bytes_total{device!~\"lo|veth.*|cni.*|flannel.*\"}[5m]))", legend = "{{node}} reçu" },
          { expr = "-sum by (node) (rate(node_network_transmit_bytes_total{device!~\"lo|veth.*|cni.*|flannel.*\"}[5m]))", legend = "{{node}} envoyé" },
      ] },
      { title = "Mémoire par pod", type = "timeseries", unit = "bytes", x = 0, y = 20, w = 12, h = 9,
      targets = [{ expr = "sum by (namespace, pod) (container_memory_working_set_bytes{namespace=~\"guichet-.*|supervision\", container!=\"\"})", legend = "{{pod}}" }] },
      { title = "CPU par pod", type = "timeseries", unit = "short", x = 12, y = 20, w = 12, h = 9,
      targets = [{ expr = "sum by (namespace, pod) (rate(container_cpu_usage_seconds_total{namespace=~\"guichet-.*|supervision\", container!=\"\"}[5m]))", legend = "{{pod}}" }] },
    ]

    services = [
      { title = "Requêtes / s", type = "timeseries", unit = "reqps", x = 0, y = 0, w = 12, h = 8,
      targets = [{ expr = "sum by (application) (rate(http_server_requests_seconds_count{uri!~\"/actuator.*\"}[5m]))", legend = "{{application}}" }] },
      { title = "Erreurs serveur (5xx) / s", type = "timeseries", unit = "reqps", x = 12, y = 0, w = 12, h = 8,
      targets = [{ expr = "sum by (application) (rate(http_server_requests_seconds_count{status=~\"5..\"}[5m]))", legend = "{{application}}" }] },
      { title = "Temps de réponse moyen", type = "timeseries", unit = "s", x = 0, y = 8, w = 12, h = 8,
      targets = [{ expr = "sum by (application) (rate(http_server_requests_seconds_sum{uri!~\"/actuator.*\"}[5m])) / sum by (application) (rate(http_server_requests_seconds_count{uri!~\"/actuator.*\"}[5m]))", legend = "{{application}}" }] },
      { title = "Requêtes / s par route", type = "timeseries", unit = "reqps", x = 12, y = 8, w = 12, h = 8,
      targets = [{ expr = "sum by (application, method, uri) (rate(http_server_requests_seconds_count{uri!~\"/actuator.*\"}[5m])) > 0", legend = "{{application}} {{method}} {{uri}}" }] },
      { title = "Mémoire JVM (heap) par pod", type = "timeseries", unit = "bytes", x = 0, y = 16, w = 12, h = 8,
      targets = [{ expr = "sum by (application, pod) (jvm_memory_used_bytes{area=\"heap\"})", legend = "{{pod}}" }] },
      { title = "Connexions base de données actives", type = "timeseries", unit = "none", x = 12, y = 16, w = 12, h = 8,
      targets = [{ expr = "sum by (application) (hikaricp_connections_active)", legend = "{{application}}" }] },
      { title = "Événements Kafka envoyés / s", type = "timeseries", unit = "short", x = 0, y = 24, w = 12, h = 8,
      targets = [{ expr = "sum by (application) (rate(spring_kafka_template_seconds_count[5m]))", legend = "{{application}}" }] },
      { title = "Événements Kafka consommés / s", type = "timeseries", unit = "short", x = 12, y = 24, w = 12, h = 8,
      targets = [{ expr = "sum by (application) (rate(spring_kafka_listener_seconds_count[5m]))", legend = "{{application}}" }] },
    ]
  }

  dashboard_titles = {
    cluster  = "Guichet — Cluster"
    services = "Guichet — Services"
  }

  dashboards = {
    for key, panels in local.dashboard_panels : "${key}.json" => jsonencode({
      uid           = "guichet-${key}"
      title         = local.dashboard_titles[key]
      tags          = ["guichet"]
      schemaVersion = 39
      editable      = false
      refresh       = "30s"
      time          = { from = "now-1h", to = "now" }
      panels = [
        for i, p in panels : {
          id         = i + 1
          type       = p.type
          title      = p.title
          gridPos    = { x = p.x, y = p.y, w = p.w, h = p.h }
          datasource = { type = "prometheus", uid = "prometheus" }
          fieldConfig = {
            defaults = merge(
              { unit = p.unit },
              p.unit == "percent" ? { min = 0, max = 100 } : {}
            )
            overrides = []
          }
          options = p.type == "timeseries" ? {
            legend  = { displayMode = "list", placement = "bottom", showLegend = true }
            tooltip = { mode = "multi", sort = "desc" }
          } : {}
          targets = [
            for j, t in p.targets : {
              refId        = substr("ABCDEFGH", j, 1)
              datasource   = { type = "prometheus", uid = "prometheus" }
              expr         = t.expr
              legendFormat = t.legend
            }
          ]
        }
      ]
    })
  }
}

# --- Mot de passe administrateur ---------------------------------------------

resource "random_password" "grafana_admin" {
  length  = 24
  special = false
}

resource "kubernetes_secret_v1" "grafana" {
  metadata {
    name      = "grafana-admin"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.grafana_labels)
  }

  data = {
    GF_SECURITY_ADMIN_USER     = var.grafana_admin_user
    GF_SECURITY_ADMIN_PASSWORD = random_password.grafana_admin.result
  }
}

# --- Provisioning : source Prometheus + tableaux de bord ---------------------

resource "kubernetes_config_map_v1" "grafana_provisioning" {
  metadata {
    name      = "grafana-provisioning"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.grafana_labels)
  }

  data = {
    "datasources.yaml" = local.grafana_datasources
    "dashboards.yaml"  = local.grafana_dashboard_provider
  }
}

resource "kubernetes_config_map_v1" "grafana_dashboards" {
  metadata {
    name      = "grafana-dashboards"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.grafana_labels)
  }

  data = merge(local.dashboards, local.slo_dashboard)
}

# --- Grafana -----------------------------------------------------------------

resource "kubernetes_service_v1" "grafana" {
  metadata {
    name      = "grafana"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.grafana_labels)
  }

  spec {
    type     = "NodePort"
    selector = local.grafana_labels

    port {
      name        = "http"
      port        = 3000
      target_port = "http"
      node_port   = var.grafana_node_port
    }
  }
}

resource "kubernetes_deployment_v1" "grafana" {
  metadata {
    name      = "grafana"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.grafana_labels)
  }

  spec {
    replicas = 1

    # Base SQLite sur le disque du nœud : une seule instance à la fois.
    strategy {
      type = "Recreate"
    }

    selector {
      match_labels = local.grafana_labels
    }

    template {
      metadata {
        labels = merge(local.common_labels, local.grafana_labels)
        annotations = {
          # Le provisioning n'est relu qu'au démarrage : redémarre si on le change.
          "supervision/provisioning-sha" = sha256(join("", [
            local.grafana_datasources,
            local.grafana_dashboard_provider,
          ]))
        }
      }

      spec {
        node_selector = {
          "kubernetes.io/hostname" = var.node
        }

        toleration {
          key      = "node-role.kubernetes.io/control-plane"
          operator = "Exists"
          effect   = "NoSchedule"
        }

        # Le dossier hostPath est créé par root ; Grafana tourne en uid 472.
        init_container {
          name    = "fix-permissions"
          image   = "busybox:1.37"
          command = ["sh", "-c", "chown -R 472:0 /var/lib/grafana"]

          volume_mount {
            name       = "data"
            mount_path = "/var/lib/grafana"
          }
        }

        container {
          name  = "grafana"
          image = var.grafana_image

          port {
            name           = "http"
            container_port = 3000
          }

          env_from {
            secret_ref {
              name = kubernetes_secret_v1.grafana.metadata[0].name
            }
          }

          dynamic "env" {
            for_each = {
              GF_USERS_ALLOW_SIGN_UP = "false"
              # Accès sans login ; le compte admin reste disponible via « Sign in ».
              GF_AUTH_ANONYMOUS_ENABLED                 = "true"
              GF_AUTH_ANONYMOUS_ORG_NAME                = "Main Org."
              GF_AUTH_ANONYMOUS_ORG_ROLE                = var.grafana_anonymous_role
              GF_ANALYTICS_REPORTING_ENABLED            = "false"
              GF_ANALYTICS_CHECK_FOR_UPDATES            = "false"
              GF_ANALYTICS_CHECK_FOR_PLUGIN_UPDATES     = "false"
              GF_DASHBOARDS_DEFAULT_HOME_DASHBOARD_PATH = "/var/lib/grafana/dashboards/services.json"
            }
            content {
              name  = env.key
              value = env.value
            }
          }

          readiness_probe {
            http_get {
              path = "/api/health"
              port = "http"
            }
            initial_delay_seconds = 10
            period_seconds        = 10
          }

          liveness_probe {
            http_get {
              path = "/api/health"
              port = "http"
            }
            initial_delay_seconds = 60
            period_seconds        = 15
          }

          resources {
            requests = {
              cpu    = "50m"
              memory = "128Mi"
            }
            limits = {
              memory = "512Mi"
            }
          }

          volume_mount {
            name       = "data"
            mount_path = "/var/lib/grafana"
          }

          volume_mount {
            name       = "provisioning"
            mount_path = "/etc/grafana/provisioning/datasources/datasources.yaml"
            sub_path   = "datasources.yaml"
            read_only  = true
          }

          volume_mount {
            name       = "provisioning"
            mount_path = "/etc/grafana/provisioning/dashboards/dashboards.yaml"
            sub_path   = "dashboards.yaml"
            read_only  = true
          }

          # Monté en dossier (sans subPath) : Grafana voit les mises à jour sans redémarrer.
          volume_mount {
            name       = "dashboards"
            mount_path = "/var/lib/grafana/dashboards"
            read_only  = true
          }
        }

        volume {
          name = "data"
          host_path {
            path = var.grafana_host_path
            type = "DirectoryOrCreate"
          }
        }

        volume {
          name = "provisioning"
          config_map {
            name = kubernetes_config_map_v1.grafana_provisioning.metadata[0].name
          }
        }

        volume {
          name = "dashboards"
          config_map {
            name = kubernetes_config_map_v1.grafana_dashboards.metadata[0].name
          }
        }
      }
    }
  }
}
