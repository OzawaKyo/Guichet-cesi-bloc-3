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
  description = "Namespace propre au service notification"
  type        = string
  default     = "guichet-notification"
}

# --- API notification ---
variable "image" {
  description = "Image Docker du service notification"
  type        = string
  default     = "ghcr.io/ozawakyo/guichet-notification:0.1.0"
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
  description = "Nombre de pods (les partitions Kafka sont réparties entre eux)"
  type        = number
  default     = 1
}

variable "kafka_bootstrap_servers" {
  description = "Adresse Kafka (sortie bootstrap_servers du projet terraform/kafka)"
  type        = string
  default     = "kafka.guichet-kafka.svc.cluster.local:9092"
}

variable "front_url" {
  description = "URL publique du front, pour les liens des mails"
  type        = string
  default     = "http://172.16.119.11:30080"
}

variable "timezone" {
  description = "Fuseau horaire de l'application (heures affichées dans les mails)"
  type        = string
  default     = "Europe/Paris"
}

# --- Envoi des mails (SMTP) ---
variable "mail_from" {
  description = "Expéditeur des mails"
  type        = string
  default     = "Guichet <billetterie@guichet.local>"
}

variable "smtp_host" {
  description = "Serveur SMTP. null = Mailpit déployé dans le namespace (les mails sont capturés, rien ne sort)"
  type        = string
  default     = null
}

variable "smtp_port" {
  description = "Port SMTP (1025 pour Mailpit, 587 pour un SMTP réel en STARTTLS)"
  type        = number
  default     = 1025
}

variable "smtp_username" {
  description = "Identifiant SMTP (vide = pas d'authentification). À passer via TF_VAR_smtp_username"
  type        = string
  default     = ""
  sensitive   = true
}

variable "smtp_password" {
  description = "Mot de passe SMTP. À passer via TF_VAR_smtp_password"
  type        = string
  default     = ""
  sensitive   = true
}

variable "smtp_starttls" {
  description = "Chiffre la connexion SMTP (STARTTLS) : true pour un SMTP réel"
  type        = bool
  default     = false
}

# --- Mailpit (boîte mail de test avec interface web) ---
variable "mailpit_enabled" {
  description = "Déploie Mailpit : il reçoit les mails et les affiche dans une interface web"
  type        = bool
  default     = true
}

variable "mailpit_image" {
  description = "Image Mailpit"
  type        = string
  default     = "axllent/mailpit:v1.35.1"
}

variable "mailpit_node_port" {
  description = "NodePort de l'interface web Mailpit (null = ClusterIP uniquement)"
  type        = number
  default     = 30085
}

variable "node_ip" {
  description = "IP d'un nœud du cluster, pour afficher l'URL NodePort"
  type        = string
  default     = "172.16.119.10"
}
