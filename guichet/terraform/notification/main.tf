locals {
  # Collecte des métriques par Prometheus (namespace supervision).
  prometheus_annotations = {
    "prometheus.io/scrape" = "true"
    "prometheus.io/path"   = "/actuator/prometheus"
    "prometheus.io/port"   = "8084"
  }

  common_labels = {
    "app.kubernetes.io/part-of"    = "guichet"
    "app.kubernetes.io/managed-by" = "terraform"
  }

  api_labels = {
    "app.kubernetes.io/name"      = "notification"
    "app.kubernetes.io/component" = "api"
  }

  mailpit_labels = {
    "app.kubernetes.io/name"      = "mailpit"
    "app.kubernetes.io/component" = "mail"
  }

  namespace = kubernetes_namespace_v1.this.metadata[0].name

  # Sans SMTP fourni, les mails vont dans Mailpit.
  smtp_host = coalesce(var.smtp_host, "mailpit.${var.namespace}.svc.cluster.local")
  smtp_auth = nonsensitive(var.smtp_username != "")
}

check "smtp_configured" {
  assert {
    condition     = var.mailpit_enabled || var.smtp_host != null
    error_message = "Sans Mailpit (mailpit_enabled = false), il faut un serveur SMTP (smtp_host)."
  }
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

# Identifiants SMTP (vides avec Mailpit).
resource "kubernetes_secret_v1" "smtp" {
  metadata {
    name      = "notification-smtp"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.api_labels)
  }

  data = {
    SMTP_USERNAME = var.smtp_username
    SMTP_PASSWORD = var.smtp_password
  }
}

# ---------------------------------------------------------------------------
# Mailpit : faux serveur SMTP + interface web pour lire les mails envoyés
# ---------------------------------------------------------------------------

resource "kubernetes_deployment_v1" "mailpit" {
  count = var.mailpit_enabled ? 1 : 0

  metadata {
    name      = "mailpit"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.mailpit_labels)
  }

  spec {
    replicas = 1

    selector {
      match_labels = local.mailpit_labels
    }

    template {
      metadata {
        labels = merge(local.common_labels, local.mailpit_labels)
      }

      spec {
        container {
          name  = "mailpit"
          image = var.mailpit_image

          port {
            name           = "smtp"
            container_port = 1025
          }

          port {
            name           = "http"
            container_port = 8025
          }

          # Garde les 500 derniers mails (stockés dans le pod : perdus à son redémarrage).
          env {
            name  = "MP_MAX_MESSAGES"
            value = "500"
          }

          env {
            name  = "TZ"
            value = var.timezone
          }

          readiness_probe {
            http_get {
              path = "/readyz"
              port = "http"
            }
            period_seconds = 10
          }

          liveness_probe {
            http_get {
              path = "/livez"
              port = "http"
            }
            period_seconds = 20
          }

          resources {
            requests = {
              cpu    = "20m"
              memory = "32Mi"
            }
            limits = {
              memory = "128Mi"
            }
          }

          security_context {
            allow_privilege_escalation = false
          }
        }
      }
    }
  }
}

# SMTP, accessible seulement dans le cluster.
resource "kubernetes_service_v1" "mailpit" {
  count = var.mailpit_enabled ? 1 : 0

  metadata {
    name      = "mailpit"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.mailpit_labels)
  }

  spec {
    selector = local.mailpit_labels

    port {
      name        = "smtp"
      port        = 1025
      target_port = "smtp"
    }
  }
}

# Interface web, exposée en NodePort pour lire les mails depuis l'hôte.
resource "kubernetes_service_v1" "mailpit_ui" {
  count = var.mailpit_enabled ? 1 : 0

  metadata {
    name      = "mailpit-ui"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.mailpit_labels)
  }

  spec {
    type     = var.mailpit_node_port == null ? "ClusterIP" : "NodePort"
    selector = local.mailpit_labels

    port {
      name        = "http"
      port        = 8025
      target_port = "http"
      node_port   = var.mailpit_node_port
    }
  }
}

# ---------------------------------------------------------------------------
# Service Spring Boot : lit guichet.reservations et envoie les mails
# ---------------------------------------------------------------------------

resource "kubernetes_deployment_v1" "api" {
  metadata {
    name      = "notification"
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
          # Redémarre les pods quand les identifiants SMTP changent.
          "guichet/smtp-secret-sha" = nonsensitive(sha256("${var.smtp_username}${var.smtp_password}"))
        })
      }

      spec {
        dynamic "image_pull_secrets" {
          for_each = kubernetes_secret_v1.registry
          content {
            name = image_pull_secrets.value.metadata[0].name
          }
        }

        container {
          name              = "notification"
          image             = var.image
          image_pull_policy = var.image_pull_policy

          port {
            name           = "http"
            container_port = 8084
          }

          env {
            name  = "KAFKA_BOOTSTRAP_SERVERS"
            value = var.kafka_bootstrap_servers
          }

          env {
            name  = "FRONT_URL"
            value = var.front_url
          }

          env {
            name  = "MAIL_FROM"
            value = var.mail_from
          }

          env {
            name  = "SMTP_HOST"
            value = local.smtp_host
          }

          env {
            name  = "SMTP_PORT"
            value = tostring(var.smtp_port)
          }

          env {
            name  = "SMTP_AUTH"
            value = tostring(local.smtp_auth)
          }

          env {
            name  = "SMTP_STARTTLS"
            value = tostring(var.smtp_starttls)
          }

          env_from {
            secret_ref {
              name = kubernetes_secret_v1.smtp.metadata[0].name
            }
          }

          env {
            name  = "JAVA_TOOL_OPTIONS"
            value = "-XX:MaxRAMPercentage=75"
          }

          # Les dates des événements Kafka sont sans fuseau : la JVM doit être
          # à l'heure des utilisateurs pour les mails.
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
              cpu    = "100m"
              memory = "256Mi"
            }
            limits = {
              memory = "512Mi"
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

  depends_on = [kubernetes_deployment_v1.mailpit]
}

resource "kubernetes_service_v1" "api" {
  metadata {
    name      = "notification"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.api_labels)
  }

  spec {
    selector = local.api_labels

    port {
      name        = "http"
      port        = 8084
      target_port = "http"
    }
  }
}
