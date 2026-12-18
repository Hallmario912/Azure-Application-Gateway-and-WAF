output "application_gateway_id" {
  value = azurerm_application_gateway.gateway.id
}

output "orders_backend_pool_id" {
  value = one([
    for pool in azurerm_application_gateway.gateway.backend_address_pool : pool.id
    if pool.name == "orders-backend"
  ])
}

output "inventory_backend_pool_id" {
  value = one([
    for pool in azurerm_application_gateway.gateway.backend_address_pool : pool.id
    if pool.name == "inventory-backend"
  ])
}

output "public_ip_address" {
  value = azurerm_public_ip.gateway.ip_address
}
