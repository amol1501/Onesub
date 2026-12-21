output "resource_group_name" {
  value = azurerm_resource_group.shared.name
}

output "artifact_storage_account_name" {
  value = azurerm_storage_account.artifacts.name
}

output "artifact_container_name" {
  value = azurerm_storage_container.artifacts.name
}

output "shared_key_vault_name" {
  value = azurerm_key_vault.shared.name
}
