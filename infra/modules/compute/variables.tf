variable "name_suffix" {
  type = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "backend_subnet_id" {
  type = string
}

variable "vm_admin_username" {
  type = string
}

variable "vm_admin_ssh_public_key" {
  type = string
}

variable "orders_backend_pool_id" {
  type = string
}

variable "inventory_backend_pool_id" {
  type = string
}

variable "tags" {
  type = map(string)
}
