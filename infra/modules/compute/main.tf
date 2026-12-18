locals {
  applications = {
    orders = {
      display_name = "Orders"
      path         = "/orders/"
      pool_id      = var.orders_backend_pool_id
    }
    inventory = {
      display_name = "Inventory"
      path         = "/inventory/"
      pool_id      = var.inventory_backend_pool_id
    }
  }
}

resource "azurerm_linux_virtual_machine_scale_set" "application" {
  for_each = local.applications

  name                            = "vmss-${each.key}-${var.name_suffix}"
  computer_name_prefix            = "p22${each.key}"
  resource_group_name             = var.resource_group_name
  location                        = var.location
  sku                             = "Standard_D2as_v7"
  instances                       = 2
  admin_username                  = var.vm_admin_username
  disable_password_authentication = true
  encryption_at_host_enabled      = true
  secure_boot_enabled             = true
  vtpm_enabled                    = true
  overprovision                   = false
  upgrade_mode                    = "Manual"
  zones                           = ["1", "2", "3"]
  user_data = base64encode(templatefile("${path.module}/cloud-init.yaml.tftpl", {
    app_name = each.value.display_name
    app_path = each.value.path
  }))
  tags = var.tags

  admin_ssh_key {
    username   = var.vm_admin_username
    public_key = var.vm_admin_ssh_public_key
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts-gen2"
    version   = "latest"
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
    disk_size_gb         = 32
  }

  network_interface {
    name    = "primary-nic"
    primary = true

    ip_configuration {
      name      = "primary-ip"
      primary   = true
      subnet_id = var.backend_subnet_id
      application_gateway_backend_address_pool_ids = [
        each.value.pool_id
      ]
    }
  }

  identity {
    type = "SystemAssigned"
  }
}
