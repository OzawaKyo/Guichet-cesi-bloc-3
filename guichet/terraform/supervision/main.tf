locals {
  common_labels = {
    "app.kubernetes.io/part-of"    = "supervision"
    "app.kubernetes.io/managed-by" = "terraform"
  }

  prometheus_labels = {
    "app.kubernetes.io/name"      = "prometheus"
    "app.kubernetes.io/component" = "monitoring"
  }

  node_exporter_labels = {
    "app.kubernetes.io/name"      = "node-exporter"
    "app.kubernetes.io/component" = "exporter"
  }

  namespace = kubernetes_namespace_v1.this.metadata[0].name

  prometheus_config = templatefile("${path.module}/prometheus.yml.tftpl", {
    scrape_interval = var.scrape_interval
    namespace       = var.namespace
    lab_enabled     = var.lab_enabled
  })
}

resource "kubernetes_namespace_v1" "this" {
  metadata {
    name   = var.namespace
    labels = local.common_labels
  }
}

# --- Droits de lecture sur le cluster (découverte des cibles) --------------

resource "kubernetes_service_account_v1" "prometheus" {
  metadata {
    name      = "prometheus"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.prometheus_labels)
  }
}

resource "kubernetes_cluster_role_v1" "prometheus" {
  metadata {
    name   = "supervision-prometheus"
    labels = merge(local.common_labels, local.prometheus_labels)
  }

  rule {
    api_groups = [""]
    resources  = ["nodes", "nodes/metrics", "services", "endpoints", "pods"]
    verbs      = ["get", "list", "watch"]
  }

  rule {
    api_groups = ["discovery.k8s.io"]
    resources  = ["endpointslices"]
    verbs      = ["get", "list", "watch"]
  }

  rule {
    non_resource_urls = ["/metrics", "/metrics/cadvisor"]
    verbs             = ["get"]
  }
}

resource "kubernetes_cluster_role_binding_v1" "prometheus" {
  metadata {
    name   = "supervision-prometheus"
    labels = merge(local.common_labels, local.prometheus_labels)
  }

  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "ClusterRole"
    name      = kubernetes_cluster_role_v1.prometheus.metadata[0].name
  }

  subject {
    kind      = "ServiceAccount"
    name      = kubernetes_service_account_v1.prometheus.metadata[0].name
    namespace = local.namespace
  }
}

# --- Prometheus ---------------------------------------------------------------

resource "kubernetes_config_map_v1" "prometheus" {
  metadata {
    name      = "prometheus-config"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.prometheus_labels)
  }

  data = {
    "prometheus.yml" = local.prometheus_config
    "rules.yml"      = local.prometheus_rules
  }
}

resource "kubernetes_service_v1" "prometheus" {
  metadata {
    name      = "prometheus"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.prometheus_labels)
  }

  spec {
    type     = "NodePort"
    selector = local.prometheus_labels

    port {
      name        = "http"
      port        = 9090
      target_port = "http"
      node_port   = var.node_port
    }
  }
}

# Une seule instance : ses données sont sur le disque du nœud (hostPath).
resource "kubernetes_deployment_v1" "prometheus" {
  metadata {
    name      = "prometheus"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.prometheus_labels)
  }

  spec {
    replicas = 1

    # Deux Prometheus ne peuvent pas partager le même dossier de données.
    strategy {
      type = "Recreate"
    }

    selector {
      match_labels = local.prometheus_labels
    }

    template {
      metadata {
        labels = merge(local.common_labels, local.prometheus_labels)
        annotations = {
          # Redémarre Prometheus quand la configuration change.
          "supervision/config-sha" = sha256("${local.prometheus_config}${local.prometheus_rules}")
        }
      }

      spec {
        service_account_name = kubernetes_service_account_v1.prometheus.metadata[0].name

        node_selector = {
          "kubernetes.io/hostname" = var.node
        }

        # Autorise le placement sur le master (réservé au control-plane par défaut).
        toleration {
          key      = "node-role.kubernetes.io/control-plane"
          operator = "Exists"
          effect   = "NoSchedule"
        }

        # Le dossier hostPath est créé par root ; Prometheus tourne en nobody (65534).
        init_container {
          name    = "fix-permissions"
          image   = "busybox:1.37"
          command = ["sh", "-c", "chown -R 65534:65534 /prometheus"]

          volume_mount {
            name       = "data"
            mount_path = "/prometheus"
          }
        }

        container {
          name  = "prometheus"
          image = var.prometheus_image
          args = [
            "--config.file=/etc/prometheus/prometheus.yml",
            "--storage.tsdb.path=/prometheus",
            "--storage.tsdb.retention.time=${var.retention_time}",
            "--storage.tsdb.retention.size=${var.retention_size}",
            "--web.enable-lifecycle",
          ]

          port {
            name           = "http"
            container_port = 9090
          }

          readiness_probe {
            http_get {
              path = "/-/ready"
              port = "http"
            }
            initial_delay_seconds = 5
            period_seconds        = 10
          }

          liveness_probe {
            http_get {
              path = "/-/healthy"
              port = "http"
            }
            initial_delay_seconds = 30
            period_seconds        = 15
          }

          resources {
            requests = {
              cpu    = "100m"
              memory = "384Mi"
            }
            limits = {
              memory = "1Gi"
            }
          }

          volume_mount {
            name       = "config"
            mount_path = "/etc/prometheus"
            read_only  = true
          }

          volume_mount {
            name       = "data"
            mount_path = "/prometheus"
          }
        }

        volume {
          name = "config"
          config_map {
            name = kubernetes_config_map_v1.prometheus.metadata[0].name
          }
        }

        volume {
          name = "data"
          host_path {
            path = var.host_path
            type = "DirectoryOrCreate"
          }
        }
      }
    }
  }
}

# --- node-exporter : un pod par nœud ----------------------------------------

resource "kubernetes_service_v1" "node_exporter" {
  metadata {
    name      = "node-exporter"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.node_exporter_labels)
  }

  spec {
    cluster_ip = "None"
    selector   = local.node_exporter_labels

    port {
      name        = "metrics"
      port        = 9100
      target_port = "metrics"
    }
  }
}

resource "kubernetes_daemon_set_v1" "node_exporter" {
  metadata {
    name      = "node-exporter"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.node_exporter_labels)
  }

  spec {
    selector {
      match_labels = local.node_exporter_labels
    }

    template {
      metadata {
        labels = merge(local.common_labels, local.node_exporter_labels)
      }

      spec {
        # Voit le réseau et les processus de la VM, pas ceux du pod.
        host_network = true
        host_pid     = true

        # Tourne aussi sur le master.
        toleration {
          operator = "Exists"
        }

        container {
          name  = "node-exporter"
          image = var.node_exporter_image
          args = [
            "--path.rootfs=/host",
            "--web.listen-address=:9100",
            "--collector.filesystem.mount-points-exclude=^/(dev|proc|sys|run|var/lib/kubelet/.+|var/lib/containerd/.+)($|/)",
          ]

          port {
            name           = "metrics"
            container_port = 9100
          }

          security_context {
            run_as_non_root = true
            run_as_user     = 65534
          }

          resources {
            requests = {
              cpu    = "20m"
              memory = "32Mi"
            }
            limits = {
              memory = "64Mi"
            }
          }

          volume_mount {
            name              = "root"
            mount_path        = "/host"
            read_only         = true
            mount_propagation = "HostToContainer"
          }
        }

        volume {
          name = "root"
          host_path {
            path = "/"
          }
        }
      }
    }
  }
}
