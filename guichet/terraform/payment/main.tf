locals {
  # Collecte des métriques par Prometheus (namespace supervision).
  prometheus_annotations = {
    "prometheus.io/scrape" = "true"
    "prometheus.io/path"   = "/actuator/prometheus"
    "prometheus.io/port"   = "8083"
  }

  common_labels = {
    "app.kubernetes.io/part-of"    = "guichet"
    "app.kubernetes.io/managed-by" = "terraform"
  }

  api_labels = {
    "app.kubernetes.io/name"      = "payment"
    "app.kubernetes.io/component" = "api"
  }

  db_labels = {
    "app.kubernetes.io/name"      = "payment-db"
    "app.kubernetes.io/component" = "database"
  }

  namespace = kubernetes_namespace_v1.this.metadata[0].name
  db_host   = kubernetes_service_v1.db.metadata[0].name
}

# Secret de connexion au registre privé, créé seulement si un token est fourni.
resource "kubernetes_secret_v1" "registry" {
  count = nonsensitive(var.registry_token != null) ? 1 : 0

  metadata {
    name      = "registry-pull"
    namespace = local.namespace
    labels    = local.common_labels
  }

  type = "kubernetes.io/dockerconfigjson"

  data = {
    ".dockerconfigjson" = jsonencode({
      auths = {
        (var.registry_server) = {
          username = var.registry_username
          password = var.registry_token
          auth     = base64encode("${var.registry_username}:${var.registry_token}")
        }
      }
    })
  }
}

resource "kubernetes_namespace_v1" "this" {
  metadata {
    name   = var.namespace
    labels = local.common_labels
  }
}

# ---------------------------------------------------------------------------
# PostgreSQL (une base dédiée au service paiement)
# ---------------------------------------------------------------------------

resource "random_password" "db" {
  length  = 24
  special = false
}

resource "kubernetes_secret_v1" "db" {
  metadata {
    name      = "payment-db"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.db_labels)
  }

  data = {
    POSTGRES_DB       = var.db_name
    POSTGRES_USER     = var.db_user
    POSTGRES_PASSWORD = random_password.db.result
  }
}

resource "kubernetes_secret_v1" "stripe" {
  metadata {
    name      = "payment-stripe"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.api_labels)
  }

  data = {
    STRIPE_SECRET_KEY      = var.stripe_secret_key
    STRIPE_PUBLISHABLE_KEY = var.stripe_publishable_key
    STRIPE_WEBHOOK_SECRET  = var.stripe_webhook_secret
  }
}

resource "kubernetes_service_v1" "db" {
  metadata {
    name      = "payment-db"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.db_labels)
  }

  spec {
    selector = local.db_labels

    port {
      name        = "postgres"
      port        = 5432
      target_port = "postgres"
    }
  }
}

resource "kubernetes_stateful_set_v1" "db" {
  metadata {
    name      = "payment-db"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.db_labels)
  }

  spec {
    service_name = kubernetes_service_v1.db.metadata[0].name
    replicas     = 1

    selector {
      match_labels = local.db_labels
    }

    template {
      metadata {
        labels = merge(local.common_labels, local.db_labels)
      }

      spec {
        # Pas de StorageClass sur ce cluster kubeadm : les données vivent
        # dans un dossier du nœud, donc la base reste toujours sur ce nœud.
        node_selector = {
          "kubernetes.io/hostname" = var.db_node
        }

        container {
          name  = "postgres"
          image = var.db_image

          port {
            name           = "postgres"
            container_port = 5432
          }

          env_from {
            secret_ref {
              name = kubernetes_secret_v1.db.metadata[0].name
            }
          }

          env {
            name  = "PGDATA"
            value = "/var/lib/postgresql/data/pgdata"
          }

          readiness_probe {
            exec {
              command = ["sh", "-c", "pg_isready -U \"$POSTGRES_USER\" -d \"$POSTGRES_DB\""]
            }
            period_seconds = 5
          }

          liveness_probe {
            exec {
              command = ["sh", "-c", "pg_isready -U \"$POSTGRES_USER\" -d \"$POSTGRES_DB\""]
            }
            initial_delay_seconds = 30
            period_seconds        = 10
          }

          resources {
            requests = {
              cpu    = "100m"
              memory = "128Mi"
            }
            limits = {
              memory = "512Mi"
            }
          }

          volume_mount {
            name       = "data"
            mount_path = "/var/lib/postgresql/data"
          }
        }

        volume {
          name = "data"
          host_path {
            path = var.db_host_path
            type = "DirectoryOrCreate"
          }
        }
      }
    }
  }
}

# ---------------------------------------------------------------------------
# API Spring Boot du service paiement
# ---------------------------------------------------------------------------

resource "kubernetes_deployment_v1" "api" {
  metadata {
    name      = "payment"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.api_labels)
  }

  spec {
    replicas = var.replicas

    # Workers à court de mémoire : on arrête un ancien pod avant d'en créer un
    # nouveau (pas de pod en plus pendant la mise à jour).
    strategy {
      type = "RollingUpdate"
      rolling_update {
        max_surge       = "0"
        max_unavailable = "1"
      }
    }

    selector {
      match_labels = local.api_labels
    }

    template {
      metadata {
        labels = merge(local.common_labels, local.api_labels)
        annotations = merge(local.prometheus_annotations, {
          "guichet/stripe-secret-sha" = nonsensitive(sha256("${var.stripe_secret_key}${var.stripe_publishable_key}${var.stripe_webhook_secret}"))
        })
      }

      spec {
        dynamic "image_pull_secrets" {
          for_each = kubernetes_secret_v1.registry
          content {
            name = image_pull_secrets.value.metadata[0].name
          }
        }

        # Attend que PostgreSQL réponde avant de lancer l'API (Flyway migre au démarrage).
        init_container {
          name    = "wait-db"
          image   = var.db_image
          command = ["sh", "-c", "until pg_isready -h ${local.db_host} -p 5432; do echo 'attente de PostgreSQL...'; sleep 2; done"]
        }

        container {
          name              = "payment"
          image             = var.image
          image_pull_policy = var.image_pull_policy

          port {
            name           = "http"
            container_port = 8083
          }

          env {
            name  = "DB_URL"
            value = "jdbc:postgresql://${local.db_host}:5432/${var.db_name}"
          }

          env {
            name = "DB_USER"
            value_from {
              secret_key_ref {
                name = kubernetes_secret_v1.db.metadata[0].name
                key  = "POSTGRES_USER"
              }
            }
          }

          env {
            name = "DB_PASSWORD"
            value_from {
              secret_key_ref {
                name = kubernetes_secret_v1.db.metadata[0].name
                key  = "POSTGRES_PASSWORD"
              }
            }
          }

          env {
            name  = "KAFKA_BOOTSTRAP_SERVERS"
            value = var.kafka_bootstrap_servers
          }

          env {
            name  = "FRONT_URL"
            value = var.front_url
          }

          env_from {
            secret_ref {
              name = kubernetes_secret_v1.stripe.metadata[0].name
            }
          }

          env {
            name  = "CORS_ALLOWED_ORIGINS"
            value = var.cors_allowed_origins
          }

          env {
            name  = "JAVA_TOOL_OPTIONS"
            value = "-XX:MaxRAMPercentage=75"
          }

          # Les dates (délai de paiement, création…) sont stockées sans fuseau :
          # la JVM doit être à l'heure des utilisateurs, pas en UTC.
          env {
            name  = "TZ"
            value = var.timezone
          }

          # Spring Boot active /actuator/health/liveness et /readiness sur Kubernetes.
          startup_probe {
            http_get {
              path = "/actuator/health/liveness"
              port = "http"
            }
            period_seconds    = 5
            failure_threshold = 36
          }

          liveness_probe {
            http_get {
              path = "/actuator/health/liveness"
              port = "http"
            }
            period_seconds = 10
          }

          readiness_probe {
            http_get {
              path = "/actuator/health/readiness"
              port = "http"
            }
            period_seconds = 5
          }

          resources {
            requests = {
              cpu    = "200m"
              memory = "384Mi"
            }
            limits = {
              memory = "768Mi"
            }
          }

          security_context {
            run_as_non_root            = true
            allow_privilege_escalation = false
          }
        }
      }
    }
  }

  depends_on = [kubernetes_stateful_set_v1.db]
}

resource "kubernetes_service_v1" "api" {
  metadata {
    name      = "payment"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.api_labels)
  }

  spec {
    type     = var.node_port == null ? "ClusterIP" : "NodePort"
    selector = local.api_labels

    port {
      name        = "http"
      port        = 8083
      target_port = "http"
      node_port   = var.node_port
    }
  }
}
