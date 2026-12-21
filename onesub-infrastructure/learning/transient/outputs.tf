output "resource_group_name" {
  value = azurerm_resource_group.learning.name
}

output "frontend_public_ip" {
  value = module.three_tier.frontend_public_ip
}

output "frontend_vmss_name" {
  value = module.three_tier.frontend_vmss_name
}

output "backend_vmss_name" {
  value = module.three_tier.backend_vmss_name
}

output "frontend_key_vault_name" {
  value = module.three_tier.frontend_key_vault_name
}

output "backend_key_vault_name" {
  value = module.three_tier.backend_key_vault_name
}

output "observability_key_vault_name" {
  value = module.three_tier.observability_key_vault_name
}

output "artifact_storage_account_name" {
  value = module.three_tier.artifact_storage_account_name
}

output "postgres_fqdn" {
  value = module.three_tier.postgres_fqdn
}

output "postgres_database_name" {
  value = module.three_tier.postgres_database_name
}

output "postgres_admin_username" {
  value = module.three_tier.postgres_admin_username
}

output "domain_name" {
  value = module.three_tier.domain_name
}

output "frontend_subnet_id" {
  value = module.three_tier.frontend_subnet_id
}

output "backend_subnet_id" {
  value = module.three_tier.backend_subnet_id
}
