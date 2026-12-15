output "namespace" {
  description = "Namespace du front"
  value       = local.namespace
}

output "url" {
  description = "URL du front depuis l'hôte (via NodePort, valable sur n'importe quel nœud)"
  value       = "http://${var.node_ip}:${var.node_port}"
}
