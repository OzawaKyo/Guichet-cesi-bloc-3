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
  description = "Namespace propre au service réservation"
  type        = string
  default     = "guichet-reservation"
}

# --- API réservation ---
variable "image" {
  description = "Image Docker du service réservation"
  type        = string
  default     = "ghcr.io/ozawakyo/guichet-reservation:0.1.0"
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
  description = "Nombre de pods de l'API"
  type        = number
  default     = 2
}

variable "node_port" {
  description = "NodePort pour exposer l'API hors du cluster (null = ClusterIP uniquement)"
  type        = number
  default     = 30082
}

variable "node_ip" {
  description = "IP d'un nœud du cluster, pour afficher l'URL NodePort"
  type        = string
  default     = "172.16.119.11"
}

variable "catalogue_url" {
  description = "URL interne du service catalogue (vérification des événements, prix, capacité)"
  type        = string
  default     = "http://catalogue.guichet-catalogue.svc.cluster.local:8081"
}

variable "kafka_bootstrap_servers" {
  description = "Adresse Kafka (sortie bootstrap_servers du projet terraform/kafka)"
  type        = string
  default     = "kafka.guichet-kafka.svc.cluster.local:9092"
}

variable "cors_allowed_origins" {
  description = "Origines autorisées en CORS (le front passe par son proxy nginx, donc même origine)"
  type        = string
  default     = "http://localhost:4200"
}

# --- Base PostgreSQL du service réservation ---
variable "db_image" {
  description = "Image PostgreSQL"
  type        = string
  default     = "postgres:16-alpine"
}

variable "db_name" {
  description = "Nom de la base"
  type        = string
  default     = "reservation"
}

variable "db_user" {
  description = "Utilisateur PostgreSQL"
  type        = string
  default     = "guichet"
}

variable "db_node" {
  description = "Nœud qui héberge la base (les données sont stockées sur son disque)"
  type        = string
  default     = "worker2"
}

variable "db_host_path" {
  description = "Dossier des données PostgreSQL sur le nœud"
  type        = string
  default     = "/srv/guichet/reservation-db"
}

variable "timezone" {
  description = "Fuseau horaire de l'application (heures affichées aux utilisateurs)"
  type        = string
  default     = "Europe/Paris"
}
