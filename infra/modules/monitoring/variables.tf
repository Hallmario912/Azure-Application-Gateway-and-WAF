variable "name_suffix" {
  type = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "application_gateway_id" {
  type = string
}

variable "orders_database_id" {
  type = string
}

variable "inventory_database_id" {
  type = string
}

variable "tags" {
  type = map(string)
}
