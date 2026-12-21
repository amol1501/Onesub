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
  value = local.artifact_storage_account_name
}

output "frontend_key_vault_name" {
  value = local.frontend_key_vault_name
}

output "backend_key_vault_name" {
  value = azurerm_key_vault.backend.name
}

output "observability_key_vault_name" {
  value = local.observability_key_vault_name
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

output "frontend_subnet_id" {
  value = azurerm_subnet.frontend.id
}

output "backend_subnet_id" {
  value = azurerm_subnet.backend.id
}
