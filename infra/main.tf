resource "random_string" "suffix" {
  length  = 6
  lower   = true
  upper   = false
  numeric = true
  special = false
}

locals {
  name_suffix = random_string.suffix.result

  tags = {
    environment = "temporary"
    workload    = "project-22-app-gateway-waf"
    managed-by  = "terraform"
  }
}

module "network" {
  source = "./modules/network"

  name_suffix = local.name_suffix
  location    = var.location
  tags        = local.tags
}

module "gateway" {
  source = "./modules/gateway"

  name_suffix                     = local.name_suffix
  location                        = var.location
  resource_group_name             = module.network.resource_group_name
  gateway_subnet_id               = module.network.gateway_subnet_id
  tenant_id                       = var.sql_tenant_id
  terraform_runner_public_ip_cidr = var.terraform_runner_public_ip_cidr
  tags                            = local.tags
}

module "compute" {
  source = "./modules/compute"

  name_suffix               = local.name_suffix
  location                  = var.location
  resource_group_name       = module.network.resource_group_name
  backend_subnet_id         = module.network.backend_subnet_id
  vm_admin_username         = var.vm_admin_username
  vm_admin_ssh_public_key   = var.vm_admin_ssh_public_key
  orders_backend_pool_id    = module.gateway.orders_backend_pool_id
  inventory_backend_pool_id = module.gateway.inventory_backend_pool_id
  tags                      = local.tags
}

module "database" {
  source = "./modules/database"

  name_suffix                = local.name_suffix
  location                   = var.location
  resource_group_name        = module.network.resource_group_name
  private_endpoint_subnet_id = module.network.private_endpoint_subnet_id
  virtual_network_id         = module.network.virtual_network_id
  tenant_id                  = var.sql_tenant_id
  entra_admin_object_id      = var.sql_entra_admin_object_id
  entra_admin_login          = var.sql_entra_admin_login
  security_alert_email       = var.sql_security_alert_email
  tags                       = local.tags
}

module "monitoring" {
  source = "./modules/monitoring"

  name_suffix            = local.name_suffix
  location               = var.location
  resource_group_name    = module.network.resource_group_name
  application_gateway_id = module.gateway.application_gateway_id
  orders_database_id     = module.database.orders_database_id
  inventory_database_id  = module.database.inventory_database_id
  tags                   = local.tags
}
