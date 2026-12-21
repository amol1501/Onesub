variable "subscription_id" {
  description = "Azure subscription used for persistent learning resources."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-fA-F-]{36}$", var.subscription_id))
    error_message = "Set subscription_id to an Azure subscription UUID."
  }
}

variable "location" {
  description = "Azure region for persistent learning resources."
  type        = string
  default     = "centralindia"
}

variable "admin_cidr" {
  description = "Jenkins public IPv4 address in /32 CIDR form."
  type        = string

  validation {
    condition     = can(cidrhost(var.admin_cidr, 0)) && can(regex("^([0-9]{1,3}\\.){3}[0-9]{1,3}/32$", var.admin_cidr))
    error_message = "admin_cidr must be one valid IPv4 address with a /32 suffix."
  }
}

variable "allowed_subnet_ids" {
  description = "Transient application subnet IDs temporarily allowed to use shared storage and Key Vault."
  type        = list(string)
  default     = []
}

variable "artifact_container_name" {
  description = "Private Blob container preserved between learning runs."
  type        = string
  default     = "onesub-artifacts"
}
