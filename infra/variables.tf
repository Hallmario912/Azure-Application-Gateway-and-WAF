variable "subscription_id" {
  description = "Azure subscription ID for a future deployment."
  type        = string
}

variable "location" {
  description = "Azure region for the project resources."
  type        = string
  default     = "westus3"
}

variable "vm_admin_username" {
  description = "Linux VMSS administrator name. Password authentication is disabled."
  type        = string
  default     = "azureuser"
}

variable "vm_admin_ssh_public_key" {
  description = "SSH public key installed on the private VMSS instances. Never provide a private key."
  type        = string
}

variable "terraform_runner_public_ip_cidr" {
  description = "Current Terraform runner public IPv4 address as a single-address CIDR (for example, 203.0.113.10/32)."
  type        = string
}

variable "sql_tenant_id" {
  description = "Microsoft Entra tenant ID for the SQL administrator."
  type        = string
}

variable "sql_entra_admin_object_id" {
  description = "Object ID of the Microsoft Entra administrator for Azure SQL."
  type        = string
}

variable "sql_entra_admin_login" {
  description = "Display name of the Microsoft Entra SQL administrator."
  type        = string
}

variable "sql_security_alert_email" {
  description = "Email address that should receive Azure SQL security alerts."
  type        = string
}
