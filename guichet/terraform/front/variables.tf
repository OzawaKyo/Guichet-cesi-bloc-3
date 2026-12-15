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
  description = "Namespace propre au front"
  type        = string
  default     = "guichet-front"
}

# --- Front Angular servi par nginx ---
variable "image" {
  description = "Image Docker du front"
  type        = string
  default     = "ghcr.io/ozawakyo/guichet-front:0.1.0"
}

# --- Registre d'images privé (GitHub Packages) ---
variable "registry_server" {
  description = "Registre d'images"
  type        = string
  default     = "ghcr.io"
}

variable "registry_username" {
  description = "Utilisateur du registre"
  type        = string
  default     = "OzawaKyo"
}

variable "registry_token" {
  description = "Token GitHub (read:packages). À passer via TF_VAR_registry_token ; null = pas de secret (image publique ou locale)"
  type        = string
  default     = null
  sensitive   = true
}

variable "image_pull_policy" {
  description = "IfNotPresent pour une image importée sur les nœuds, Always pour un registre"
  type        = string
  default     = "IfNotPresent"
}

variable "replicas" {
  description = "Nombre de pods nginx"
  type        = number
  default     = 2
}

variable "node_port" {
  description = "NodePort pour accéder au front depuis l'hôte"
  type        = number
  default     = 30080
}

variable "node_ip" {
  description = "IP d'un nœud du cluster, pour afficher l'URL NodePort"
  type        = string
  default     = "172.16.119.11"
}

# --- Services appelés par le front ---
variable "catalogue_url" {
  description = "URL interne du service catalogue, vers laquelle nginx relaie /api/"
  type        = string
  default     = "http://catalogue.guichet-catalogue.svc.cluster.local:8081"
}

variable "payment_url" {
  description = "URL interne du service paiement, vers laquelle nginx relaie /api/payments"
  type        = string
  default     = "http://payment.guichet-payment.svc.cluster.local:8083"
}

variable "reservation_url" {
  description = "URL interne du service réservation, vers laquelle nginx relaie /api/reservations"
  type        = string
  default     = "http://reservation.guichet-reservation.svc.cluster.local:8082"
}
