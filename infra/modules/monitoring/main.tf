resource "azurerm_log_analytics_workspace" "project" {
  name                         = "log-p22-${var.name_suffix}"
  location                     = var.location
  resource_group_name          = var.resource_group_name
  sku                          = "PerGB2018"
  retention_in_days            = 30
  daily_quota_gb               = 1
  local_authentication_enabled = false
  internet_ingestion_enabled   = false
  internet_query_enabled       = false
  tags                         = var.tags
}

resource "azurerm_monitor_diagnostic_setting" "application_gateway" {
  name                       = "diag-appgw-${var.name_suffix}"
  target_resource_id         = var.application_gateway_id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.project.id

  enabled_log {
    category = "ApplicationGatewayAccessLog"
  }

  enabled_log {
    category = "ApplicationGatewayFirewallLog"
  }

  enabled_log {
    category = "ApplicationGatewayPerformanceLog"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}

resource "azurerm_monitor_diagnostic_setting" "sql_orders" {
  name                       = "diag-sql-orders-${var.name_suffix}"
  target_resource_id         = var.orders_database_id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.project.id

  enabled_log {
    category = "SQLSecurityAuditEvents"
  }
}

resource "azurerm_monitor_diagnostic_setting" "sql_inventory" {
  name                       = "diag-sql-inventory-${var.name_suffix}"
  target_resource_id         = var.inventory_database_id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.project.id

  enabled_log {
    category = "SQLSecurityAuditEvents"
  }
}
