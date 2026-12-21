variable "subscription_id" {
  description = "Azure subscription used exclusively for this learning environment."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-fA-F-]{36}$", var.subscription_id))
    error_message = "Set subscription_id to an Azure subscription UUID."
  }
}

variable "location" {
  description = "Azure region for the learning environment."
  type        = string
  default     = "centralindia"
}

variable "shared_resource_group_name" {
  description = "Resource group containing persistent learning storage and Key Vault."
  type        = string
  default     = "onesub-learning-shared-rg"
}

variable "shared_artifact_storage_account_name" {
  description = "Persistent artifact storage account provisioned by the shared Terraform root."
  type        = string
}

variable "shared_artifact_container_name" {
  description = "Persistent private artifact container."
  type        = string
  default     = "onesub-artifacts"
}

variable "shared_key_vault_name" {
  description = "Persistent learning Key Vault for Dynatrace and TLS secrets."
  type        = string
}

variable "admin_cidr" {
  description = "Jenkins public IPv4 address in /32 CIDR form for administrative allowlists."
  type        = string

  validation {
    condition     = can(cidrhost(var.admin_cidr, 0)) && can(regex("^([0-9]{1,3}\\.){3}[0-9]{1,3}/32$", var.admin_cidr))
    error_message = "admin_cidr must be one valid IPv4 address with a /32 suffix."
  }
}

variable "ssh_public_key" {
  description = "Public SSH key installed on the learning VMs."
  type        = string
  sensitive   = true
}

variable "ssh_public_key_path" {
  description = "Fallback path for the SSH public key."
  type        = string
  default     = "~/.ssh/id_rsa.pub"
}

variable "domain_name" {
  description = "Dedicated hostname for the ephemeral learning deployment."
  type        = string
  default     = "learn.onesub.in"

  validation {
    condition     = can(regex("^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+$", var.domain_name))
    error_message = "domain_name must be a valid fully-qualified domain name."
  }
}

variable "dynatrace_otlp_endpoint" {
  description = "Dynatrace SaaS OTLP base endpoint used by the backend."
  type        = string
  default     = "https://gtd34727.live.dynatrace.com/api/v2/otlp"

  validation {
    condition     = can(regex("^https://[a-z0-9-]+\\.live\\.dynatrace\\.com/api/v2/otlp$", var.dynatrace_otlp_endpoint))
    error_message = "dynatrace_otlp_endpoint must be a Dynatrace SaaS OTLP HTTPS endpoint."
  }
}

variable "frontend_vm_size" {
  description = "Low-cost VM size for the learning frontend."
  type        = string
  default     = "Standard_B1s"
}

variable "backend_vm_size" {
  description = "Low-cost VM size for the learning backend."
  type        = string
  default     = "Standard_B1ms"
}

variable "postgres_admin_username" {
  description = "Administrator login for the learning PostgreSQL server."
  type        = string
  default     = "onesubadmin"
}

variable "postgres_admin_password" {
  description = "Administrator password supplied from Jenkins credentials."
  type        = string
  sensitive   = true
}

variable "postgres_sku_name" {
  description = "Low-cost PostgreSQL Flexible Server SKU; availability depends on Azure quota and region."
  type        = string
  default     = "B_Standard_B1ms"
}

variable "postgres_storage_mb" {
  description = "PostgreSQL storage allocation in MiB."
  type        = number
  default     = 32768

  validation {
    condition     = var.postgres_storage_mb >= 32768
    error_message = "PostgreSQL Flexible Server requires at least 32768 MiB of storage."
  }
}

variable "business_hours_start_hour" {
  description = "Scale the learning VMSS instances up at this India Standard Time hour."
  type        = number
  default     = 8
}

variable "business_hours_stop_hour" {
  description = "Scale the learning VMSS instances down at this India Standard Time hour."
  type        = number
  default     = 23
}

variable "business_hours_stop_minute" {
  description = "Minute past the stop hour when the learning VMSS instances scale to zero."
  type        = number
  default     = 30
}
