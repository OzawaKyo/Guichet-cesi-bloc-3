locals {
  labels = {
    "app.kubernetes.io/name"      = "kafka"
    "app.kubernetes.io/component" = "event-bus"
  }

  common_labels = {
    "app.kubernetes.io/part-of"    = "guichet"
    "app.kubernetes.io/managed-by" = "terraform"
  }

  namespace = kubernetes_namespace_v1.this.metadata[0].name
  # Adresse annoncée aux clients : le nom DNS du service, joignable de tout le cluster.
  bootstrap = "kafka.${var.namespace}.svc.cluster.local:9092"
}

resource "kubernetes_namespace_v1" "this" {
  metadata {
    name   = var.namespace
    labels = local.common_labels
  }
}

resource "kubernetes_service_v1" "kafka" {
  metadata {
    name      = "kafka"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.labels)
  }

  spec {
    selector = local.labels

    port {
      name        = "kafka"
      port        = 9092
      target_port = "kafka"
    }
  }
}

# Kafka mono-nœud en mode KRaft (broker + contrôleur dans le même pod).
resource "kubernetes_stateful_set_v1" "kafka" {
  metadata {
    name      = "kafka"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.labels)
  }

  spec {
    service_name = kubernetes_service_v1.kafka.metadata[0].name
    replicas     = 1

    selector {
      match_labels = local.labels
    }

    template {
      metadata {
        labels = merge(local.common_labels, local.labels)
      }

      spec {
        # Sinon Kubernetes injecte KAFKA_PORT=tcp://… (service « kafka »), que l'image
        # transformerait en propriété Kafka invalide.
        enable_service_links = false

        node_selector = {
          "kubernetes.io/hostname" = var.node
        }

        # Le dossier hostPath est créé par root ; Kafka tourne en uid 1000.
        init_container {
          name    = "fix-permissions"
          image   = "busybox:1.37"
          command = ["sh", "-c", "chown -R 1000:1000 /var/lib/kafka/data"]

          volume_mount {
            name       = "data"
            mount_path = "/var/lib/kafka/data"
          }
        }

        container {
          name  = "kafka"
          image = var.image

          port {
            name           = "kafka"
            container_port = 9092
          }

          dynamic "env" {
            for_each = {
              CLUSTER_ID                                     = var.cluster_id
              KAFKA_NODE_ID                                  = "1"
              KAFKA_PROCESS_ROLES                            = "broker,controller"
              KAFKA_LISTENERS                                = "PLAINTEXT://:9092,CONTROLLER://:9093"
              KAFKA_ADVERTISED_LISTENERS                     = "PLAINTEXT://${local.bootstrap}"
              KAFKA_CONTROLLER_LISTENER_NAMES                = "CONTROLLER"
              KAFKA_LISTENER_SECURITY_PROTOCOL_MAP           = "CONTROLLER:PLAINTEXT,PLAINTEXT:PLAINTEXT"
              KAFKA_CONTROLLER_QUORUM_VOTERS                 = "1@localhost:9093"
              KAFKA_LOG_DIRS                                 = "/var/lib/kafka/data"
              KAFKA_OFFSETS_TOPIC_REPLICATION_FACTOR         = "1"
              KAFKA_TRANSACTION_STATE_LOG_REPLICATION_FACTOR = "1"
              KAFKA_TRANSACTION_STATE_LOG_MIN_ISR            = "1"
              KAFKA_GROUP_INITIAL_REBALANCE_DELAY_MS         = "0"
              KAFKA_LOG_RETENTION_HOURS                      = "168"
              KAFKA_HEAP_OPTS                                = "-Xms${var.heap} -Xmx${var.heap}"
            }
            content {
              name  = env.key
              value = env.value
            }
          }

          readiness_probe {
            tcp_socket {
              port = "kafka"
            }
            initial_delay_seconds = 10
            period_seconds        = 5
          }

          liveness_probe {
            tcp_socket {
              port = "kafka"
            }
            initial_delay_seconds = 60
            period_seconds        = 15
          }

          resources {
            requests = {
              cpu    = "200m"
              memory = "512Mi"
            }
            limits = {
              memory = "1Gi"
            }
          }

          volume_mount {
            name       = "data"
            mount_path = "/var/lib/kafka/data"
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
