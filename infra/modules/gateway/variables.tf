variable "name_suffix" {
  type = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "gateway_subnet_id" {
  type = string
}

variable "tenant_id" {
  type = string
}

variable "terraform_runner_public_ip_cidr" {
  type = string
}

variable "tags" {
  type = map(string)
}
