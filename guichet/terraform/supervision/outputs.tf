output "namespace" {
  value = local.namespace
}

output "internal_url" {
  description = "Adresse de Prometheus dans le cluster (pour Grafana, par exemple)"
  value       = "http://prometheus.${var.namespace}.svc.cluster.local:9090"
}

output "external_url" {
  description = "Interface web de Prometheus"
  value       = "http://${var.node_ip}:${var.node_port}"
}

output "grafana_url" {
  description = "Interface Grafana"
  value       = "http://${var.node_ip}:${var.grafana_node_port}"
}

output "grafana_admin_user" {
  value = var.grafana_admin_user
}

output "grafana_admin_password" {
  description = "terraform output -raw grafana_admin_password"
  value       = random_password.grafana_admin.result
  sensitive   = true
}

output "lab_url" {
  description = "Salle de contrôle (labo de pannes)"
  value       = var.lab_enabled ? local.lab_url : null
}
