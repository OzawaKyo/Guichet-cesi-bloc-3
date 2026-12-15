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
  description = "Namespace du bus d'événements"
  type        = string
  default     = "guichet-kafka"
}

# --- Kafka ---
variable "image" {
  description = "Image Kafka officielle (mode KRaft, sans ZooKeeper)"
  type        = string
  default     = "apache/kafka:4.4.0"
}

variable "cluster_id" {
  description = "Identifiant du cluster KRaft (fixe : les données sur disque y sont liées)"
  type        = string
  default     = "XILIjOSVTPyCPXyyF11T0A"
}

variable "heap" {
  description = "Mémoire JVM de Kafka"
  type        = string
  default     = "384m"
}

variable "node" {
  description = "Nœud qui héberge Kafka (ses données sont sur son disque)"
  type        = string
  default     = "worker1"
}

variable "host_path" {
  description = "Dossier des données Kafka sur le nœud"
  type        = string
  default     = "/srv/guichet/kafka"
}
