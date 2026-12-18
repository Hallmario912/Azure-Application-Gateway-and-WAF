output "resource_group_name" {
  description = "Name of the Terraform-managed project resource group."
  value       = module.network.resource_group_name
}

output "application_gateway_public_ip" {
  description = "Public IPv4 address for the HTTPS Application Gateway frontend."
  value       = module.gateway.public_ip_address
}

output "orders_vmss_id" {
  description = "Resource ID of the private Orders VM scale set."
  value       = module.compute.orders_vmss_id
}

output "inventory_vmss_id" {
  description = "Resource ID of the private Inventory VM scale set."
  value       = module.compute.inventory_vmss_id
}

output "sql_server_fqdn" {
  description = "Private Azure SQL server DNS name."
  value       = module.database.sql_server_fqdn
}
