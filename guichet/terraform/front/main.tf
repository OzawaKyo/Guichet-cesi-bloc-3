locals {
  labels = {
    "app.kubernetes.io/name"      = "front"
    "app.kubernetes.io/component" = "web"
  }

  common_labels = {
    "app.kubernetes.io/part-of"    = "guichet"
    "app.kubernetes.io/managed-by" = "terraform"
  }

  namespace = kubernetes_namespace_v1.this.metadata[0].name

  nginx_conf = templatefile("${path.module}/nginx.conf.tftpl", {
    dns_ip          = data.kubernetes_service_v1.kube_dns.spec[0].cluster_ip
    catalogue_url   = var.catalogue_url
    reservation_url = var.reservation_url
    payment_url     = var.payment_url
  })
}

# IP du DNS du cluster, utilisée par nginx pour résoudre les services.
data "kubernetes_service_v1" "kube_dns" {
  metadata {
    name      = "kube-dns"
    namespace = "kube-system"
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

resource "kubernetes_config_map_v1" "nginx" {
  metadata {
    name      = "front-nginx"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.labels)
  }

  data = {
    "default.conf" = local.nginx_conf
  }
}

resource "kubernetes_deployment_v1" "front" {
  metadata {
    name      = "front"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.labels)
  }

  spec {
    replicas = var.replicas

    selector {
      match_labels = local.labels
    }

    template {
      metadata {
        labels = merge(local.common_labels, local.labels)
        # Redéploie les pods quand la config nginx change.
        annotations = {
          "guichet/nginx-conf-sha" = sha256(local.nginx_conf)
        }
      }

      spec {
        dynamic "image_pull_secrets" {
          for_each = kubernetes_secret_v1.registry
          content {
            name = image_pull_secrets.value.metadata[0].name
          }
        }

        container {
          name              = "nginx"
          image             = var.image
          image_pull_policy = var.image_pull_policy

          port {
            name           = "http"
            container_port = 8080
          }

          volume_mount {
            name       = "nginx-conf"
            mount_path = "/etc/nginx/conf.d/default.conf"
            sub_path   = "default.conf"
            read_only  = true
          }

          liveness_probe {
            http_get {
              path = "/healthz"
              port = "http"
            }
            period_seconds = 10
          }

          readiness_probe {
            http_get {
              path = "/healthz"
              port = "http"
            }
            period_seconds = 5
          }

          resources {
            requests = {
              cpu    = "50m"
              memory = "32Mi"
            }
            limits = {
              memory = "128Mi"
            }
          }

          security_context {
            run_as_non_root            = true
            allow_privilege_escalation = false
          }
        }

        volume {
          name = "nginx-conf"
          config_map {
            name = kubernetes_config_map_v1.nginx.metadata[0].name
          }
        }
      }
    }
  }
}

resource "kubernetes_service_v1" "front" {
  metadata {
    name      = "front"
    namespace = local.namespace
    labels    = merge(local.common_labels, local.labels)
  }

  spec {
    type     = "NodePort"
    selector = local.labels

    port {
      name        = "http"
      port        = 80
      target_port = "http"
      node_port   = var.node_port
    }
  }
}
