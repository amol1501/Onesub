output "frontend_public_ip" {
  value = azurerm_public_ip.three_tier.ip_address
}

output "backend_internal_load_balancer_ip" {
  value = azurerm_lb.backend.frontend_ip_configuration[0].private_ip_address
}

output "postgres_fqdn" {
  value = azurerm_postgresql_flexible_server.onesub.fqdn
}

output "postgres_database_name" {
  value = azurerm_postgresql_flexible_server_database.onesub.name
}

output "artifact_storage_account_name" {
  value = azurerm_storage_account.artifacts.name
}

output "frontend_key_vault_name" {
  value = azurerm_key_vault.frontend.name
}

output "backend_key_vault_name" {
  value = azurerm_key_vault.backend.name
}

output "observability_key_vault_name" {
  value = azurerm_key_vault.observability.name
}

output "domain_name" {
  value = var.domain_name
}

output "postgres_admin_username" {
  value = var.postgres_admin_username
}

output "frontend_vmss_name" {
  value = azurerm_linux_virtual_machine_scale_set.frontend.name
}

output "backend_vmss_name" {
  value = azurerm_linux_virtual_machine_scale_set.backend.name
}

output "log_analytics_workspace_name" {
  value = azurerm_log_analytics_workspace.onesub.name
}

output "backend_stopped_alert_rule_name" {
  value = azurerm_monitor_scheduled_query_rules_alert.backend_stopped.name
}

output "database_unavailable_alert_rule_name" {
  value = azurerm_monitor_scheduled_query_rules_alert.database_unavailable.name
}

output "payment_endpoint_alert_rule_name" {
  value = azurerm_monitor_scheduled_query_rules_alert.payment_endpoint_5xx.name
}
