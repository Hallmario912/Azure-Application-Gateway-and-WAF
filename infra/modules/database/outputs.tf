output "sql_server_id" {
  value = azurerm_mssql_server.project.id
}

output "sql_server_fqdn" {
  value = azurerm_mssql_server.project.fully_qualified_domain_name
}

output "orders_database_id" {
  value = azurerm_mssql_database.orders.id
}

output "inventory_database_id" {
  value = azurerm_mssql_database.inventory.id
}
