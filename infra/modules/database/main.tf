resource "azurerm_mssql_server" "project" {
  # Retention is intentionally aligned with the approved 30-day plan.
  #checkov:skip=CKV_AZURE_24:Approved plan uses 30-day log retention for this portfolio workload.
  name                          = "sql-p22-${var.name_suffix}"
  resource_group_name           = var.resource_group_name
  location                      = var.location
  version                       = "12.0"
  minimum_tls_version           = "1.2"
  public_network_access_enabled = false
  tags                          = var.tags

  identity {
    type = "SystemAssigned"
  }

  azuread_administrator {
    login_username              = var.entra_admin_login
    object_id                   = var.entra_admin_object_id
    tenant_id                   = var.tenant_id
    azuread_authentication_only = true
  }
}

resource "azurerm_mssql_server_security_alert_policy" "project" {
  resource_group_name  = var.resource_group_name
  server_name          = azurerm_mssql_server.project.name
  state                = "Enabled"
  email_account_admins = true
  email_addresses      = [var.security_alert_email]
  retention_days       = 30
}

resource "azurerm_mssql_server_extended_auditing_policy" "project" {
  server_id              = azurerm_mssql_server.project.id
  enabled                = true
  log_monitoring_enabled = true
  retention_in_days      = 30

  audit_actions_and_groups = [
    "BATCH_COMPLETED_GROUP",
    "FAILED_DATABASE_AUTHENTICATION_GROUP",
    "SUCCESSFUL_DATABASE_AUTHENTICATION_GROUP"
  ]
}

resource "azurerm_mssql_elasticpool" "project" {
  name                = "epool-p22-${var.name_suffix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  server_name         = azurerm_mssql_server.project.name
  license_type        = "LicenseIncluded"
  max_size_gb         = 32
  zone_redundant      = false
  tags                = var.tags

  sku {
    name     = "BC_Gen5"
    tier     = "BusinessCritical"
    family   = "Gen5"
    capacity = 4
  }

  per_database_settings {
    min_capacity = 0.25
    max_capacity = 2
  }
}

resource "azurerm_mssql_database" "orders" {
  # Ledger is intentionally not enabled for this placeholder database; it is irreversible and adds cost.
  #checkov:skip=CKV_AZURE_224:Ledger is not required for the placeholder Orders database and is an irreversible opt-in.
  name            = "orders"
  server_id       = azurerm_mssql_server.project.id
  elastic_pool_id = azurerm_mssql_elasticpool.project.id
  zone_redundant  = false
  tags            = var.tags
}

resource "azurerm_mssql_database" "inventory" {
  # Ledger is intentionally not enabled for this placeholder database; it is irreversible and adds cost.
  #checkov:skip=CKV_AZURE_224:Ledger is not required for the placeholder Inventory database and is an irreversible opt-in.
  name            = "inventory"
  server_id       = azurerm_mssql_server.project.id
  elastic_pool_id = azurerm_mssql_elasticpool.project.id
  zone_redundant  = false
  tags            = var.tags
}

resource "azurerm_private_dns_zone" "sql" {
  name                = "privatelink.database.windows.net"
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "sql" {
  name                  = "sql-private-dns-link"
  resource_group_name   = var.resource_group_name
  private_dns_zone_name = azurerm_private_dns_zone.sql.name
  virtual_network_id    = var.virtual_network_id
  registration_enabled  = false
  tags                  = var.tags
}

resource "azurerm_private_endpoint" "sql" {
  name                = "pe-sql-p22-${var.name_suffix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.private_endpoint_subnet_id
  tags                = var.tags

  private_service_connection {
    name                           = "sql-private-link"
    private_connection_resource_id = azurerm_mssql_server.project.id
    subresource_names              = ["sqlServer"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "sql-private-dns"
    private_dns_zone_ids = [azurerm_private_dns_zone.sql.id]
  }
}
