output "namespace" {
  description = "Namespace du service réservation"
  value       = local.namespace
}

output "internal_url" {
  description = "URL de l'API dans le cluster (à donner au front)"
  value       = "http://${kubernetes_service_v1.api.metadata[0].name}.${local.namespace}.svc.cluster.local:8082"
}

output "external_url" {
  description = "URL de l'API depuis l'hôte (via NodePort)"
  value       = var.node_port == null ? null : "http://${var.node_ip}:${var.node_port}/api/reservations/availability/1"
}

output "db_password" {
  description = "Mot de passe PostgreSQL généré (terraform output -raw db_password)"
  value       = random_password.db.result
  sensitive   = true
}
