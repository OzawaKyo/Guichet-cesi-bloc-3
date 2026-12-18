# --- Accès au cluster ---
variable "kubeconfig_path" {
  description = "Chemin du kubeconfig du cluster"
  type        = string
  default     = "~/.kube/config"
}

variable "kubeconfig_context" {
  description = "Contexte du kubeconfig à utiliser (null = contexte courant)"
  type        = string
  default     = null
}

variable "namespace" {
  description = "Namespace de la supervision"
  type        = string
  default     = "supervision"
}

# --- Prometheus ---
variable "prometheus_image" {
  description = "Image Prometheus"
  type        = string
  default     = "prom/prometheus:v3.17.0"
}

variable "node_exporter_image" {
  description = "Image node-exporter (métriques système de chaque nœud)"
  type        = string
  default     = "prom/node-exporter:v1.13.1"
}

variable "node" {
  description = "Nœud qui héberge Prometheus (le master : les workers manquent de mémoire)"
  type        = string
  default     = "master1"
}

variable "host_path" {
  description = "Dossier des données Prometheus sur le nœud"
  type        = string
  default     = "/srv/supervision/prometheus"
}

variable "retention_time" {
  description = "Durée de conservation des métriques"
  type        = string
  default     = "35d" # couvre la fenêtre SLO (30 jours) avec une marge
}

variable "retention_size" {
  description = "Taille maximale des données Prometheus"
  type        = string
  default     = "4GB"
}

variable "scrape_interval" {
  description = "Fréquence de collecte des métriques"
  type        = string
  default     = "30s"
}

variable "node_port" {
  description = "Port d'accès à l'interface Prometheus depuis l'extérieur du cluster"
  type        = number
  default     = 30090
}

variable "node_ip" {
  description = "IP d'un nœud, pour afficher l'URL externe"
  type        = string
  default     = "172.16.119.10"
}

# --- Grafana ---
variable "grafana_image" {
  description = "Image Grafana"
  type        = string
  default     = "grafana/grafana:13.4.0"
}

variable "grafana_host_path" {
  description = "Dossier des données Grafana sur le nœud"
  type        = string
  default     = "/srv/supervision/grafana"
}

variable "grafana_node_port" {
  description = "Port d'accès à Grafana depuis l'extérieur du cluster"
  type        = number
  default     = 30091
}

variable "grafana_admin_user" {
  description = "Identifiant administrateur Grafana"
  type        = string
  default     = "admin"
}

variable "grafana_anonymous_role" {
  description = "Rôle des visiteurs sans login (lecture seule uniquement)"
  type        = string
  default     = "Viewer"

  validation {
    # Sans login, n'importe qui sur le réseau y accède : jamais de droits d'écriture.
    condition     = var.grafana_anonymous_role == "Viewer"
    error_message = "L'accès anonyme est limité à Viewer (lecture seule)."
  }
}

# --- Objectifs de service (tableau « Guichet — SLO ») ---
variable "sla_availability" {
  description = "SLA : disponibilité garantie aux clients, en %, commune à tous les services (moins exigeante que les SLO)"
  type        = number
  default     = 99

  validation {
    condition     = var.sla_availability > 0 && var.sla_availability < 100
    error_message = "Le SLA doit être un pourcentage entre 0 et 100."
  }
}

variable "slo_services" {
  description = <<-EOT
    SLO interne par service :
      availability    : % de requêtes (ou de sondes, de messages Kafka, de mails) sans erreur
      latency_seconds : seuil de latence, palier publié par Spring (0.1, 0.3, 0.5 ou 1.0)
      latency_target  : % de requêtes plus rapides que ce seuil
  EOT
  type = map(object({
    availability    = number
    latency_seconds = optional(string)
    latency_target  = optional(number)
  }))
  default = {
    # Site statique : doit être le plus disponible, tout passe par lui.
    front = { availability = 99.9 }
    # Lectures en base, très fréquentes : on vise rapide.
    catalogue = { availability = 99.5, latency_seconds = "0.3", latency_target = 95 }
    # Écriture + appel au catalogue + base + Kafka : seuil plus large.
    reservation = { availability = 99.5, latency_seconds = "1.0", latency_target = 95 }
    # Dépend de l'API Stripe (externe) pour ouvrir la page de paiement.
    payment = { availability = 99.5, latency_seconds = "1.0", latency_target = 95 }
    # Un message perdu = un client qui a payé sans billet confirmé.
    kafka = { availability = 99.9 }
    # Mail au client à chaque étape : un mail perdu se rattrape (le billet reste sur le site).
    notification = { availability = 99.5 }
  }

  validation {
    condition     = alltrue([for name in ["front", "catalogue", "reservation", "payment", "kafka", "notification"] : contains(keys(var.slo_services), name)])
    error_message = "slo_services doit définir front, catalogue, reservation, payment, kafka et notification."
  }

  validation {
    # Le SLO interne doit être plus exigeant que le SLA promis : marge avant pénalités.
    condition     = alltrue([for s in values(var.slo_services) : s.availability > var.sla_availability && s.availability < 100])
    error_message = "Chaque SLO de disponibilité doit être strictement entre le SLA et 100 %."
  }

  validation {
    condition = alltrue([
      for s in values(var.slo_services) : s.latency_seconds == null || contains(["0.1", "0.3", "0.5", "1.0"], coalesce(s.latency_seconds, "0.5"))
    ])
    error_message = "latency_seconds : 0.1, 0.3, 0.5 ou 1.0 (paliers de management.metrics.distribution.slo)."
  }
}

variable "slo_window_days" {
  description = "Fenêtre de calcul des SLO, en jours"
  type        = number
  default     = 30
}

# --- Labo de pannes (lab.tf) ---
variable "lab_enabled" {
  description = "Déploie le labo de pannes (salle de contrôle web : couper/démarrer, trafic simulé, graphiques)"
  type        = bool
  default     = true
}

variable "lab_node_port" {
  description = "NodePort de la salle de contrôle du labo"
  type        = number
  default     = 30092
}

variable "lab_image" {
  description = "Image Python officielle qui exécute le script du labo"
  type        = string
  default     = "python:3.13-alpine"
}

variable "lab_traffic_enabled" {
  description = "Trafic simulé actif au démarrage (modifiable ensuite dans la page)"
  type        = bool
  default     = true
}

variable "lab_traffic_rate" {
  description = "Requêtes par seconde et par sonde au démarrage"
  type        = number
  default     = 1

  validation {
    condition     = var.lab_traffic_rate >= 0.2 && var.lab_traffic_rate <= 20
    error_message = "lab_traffic_rate doit être entre 0.2 et 20."
  }
}
