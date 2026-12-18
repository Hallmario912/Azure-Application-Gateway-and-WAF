output "orders_vmss_id" {
  value = azurerm_linux_virtual_machine_scale_set.application["orders"].id
}

output "inventory_vmss_id" {
  value = azurerm_linux_virtual_machine_scale_set.application["inventory"].id
}
