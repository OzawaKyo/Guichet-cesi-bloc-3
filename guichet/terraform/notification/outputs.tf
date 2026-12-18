output "namespace" {
  description = "Namespace du service notification"
  value       = local.namespace
}

output "smtp_host" {
  description = "Serveur SMTP utilisé par le service"
  value       = "${local.smtp_host}:${var.smtp_port}"
}

output "mailpit_url" {
  description = "Interface web Mailpit (mails envoyés), depuis l'hôte"
  value       = var.mailpit_enabled && var.mailpit_node_port != null ? "http://${var.node_ip}:${var.mailpit_node_port}" : null
}
