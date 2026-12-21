terraform {
  required_version = ">= 1.5.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.117"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "azurerm" {
  features {}

  subscription_id = var.subscription_id
}

locals {
  resource_group_name  = "onesub-learning-transient-rg"
  virtual_network_name = "onesub-learning-transient-vnet"

  tags = {
    application = "OneSub"
    environment = "transient"
    managed_by  = "terraform"
  }
}

resource "azurerm_resource_group" "learning" {
  name     = local.resource_group_name
  location = var.location
  tags     = local.tags
}

resource "azurerm_virtual_network" "learning" {
  name                = local.virtual_network_name
  location            = azurerm_resource_group.learning.location
  resource_group_name = azurerm_resource_group.learning.name
  address_space       = ["10.40.0.0/16"]
  tags                = local.tags
}

module "three_tier" {
  source = "../../modules/three-tier"

  resource_group_name                  = azurerm_resource_group.learning.name
  location                             = azurerm_resource_group.learning.location
  virtual_network_name                 = azurerm_virtual_network.learning.name
  tags                                 = local.tags
  name_prefix                          = "onesub-lrn"
  key_vault_name_prefix                = "onesub-lrn"
  artifact_storage_account_name        = var.shared_artifact_storage_account_name
  artifact_storage_resource_group_name = var.shared_resource_group_name
  artifact_container_name              = var.shared_artifact_container_name
  shared_key_vault_name                = var.shared_key_vault_name
  shared_key_vault_resource_group_name = var.shared_resource_group_name
  admin_cidr                           = var.admin_cidr
  ssh_public_key                       = var.ssh_public_key
  ssh_public_key_path                  = var.ssh_public_key_path
  domain_name                          = var.domain_name
  dynatrace_otlp_endpoint              = var.dynatrace_otlp_endpoint
  frontend_vm_size                     = var.frontend_vm_size
  backend_vm_size                      = var.backend_vm_size
  postgres_admin_username              = var.postgres_admin_username
  postgres_admin_password              = var.postgres_admin_password
  postgres_sku_name                    = var.postgres_sku_name
  postgres_storage_mb                  = var.postgres_storage_mb
  business_hours_start_hour            = var.business_hours_start_hour
  business_hours_stop_hour             = var.business_hours_stop_hour
  business_hours_stop_minute           = var.business_hours_stop_minute
}
