output "resource_group_name" {
  value = azurerm_resource_group.workload.name
}

output "virtual_network_id" {
  value = azurerm_virtual_network.workload.id
}

output "gateway_subnet_id" {
  value = azurerm_subnet.gateway.id
}

output "backend_subnet_id" {
  value = azurerm_subnet.backend.id
}

output "private_endpoint_subnet_id" {
  value = azurerm_subnet.private_endpoints.id
}
