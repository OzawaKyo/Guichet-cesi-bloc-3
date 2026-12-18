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
  default     = "7d"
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
