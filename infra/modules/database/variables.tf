variable "name_suffix" {
  type = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "private_endpoint_subnet_id" {
  type = string
}

variable "virtual_network_id" {
  type = string
}

variable "tenant_id" {
  type = string
}

variable "entra_admin_object_id" {
  type = string
}

variable "entra_admin_login" {
  type = string
}

variable "security_alert_email" {
  type = string
}

variable "tags" {
  type = map(string)
}
