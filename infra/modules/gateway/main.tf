resource "azurerm_public_ip" "gateway" {
  name                = "pip-appgw-${var.name_suffix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = ["1", "2", "3"]
  tags                = var.tags
}

resource "azurerm_user_assigned_identity" "gateway" {
  name                = "id-appgw-${var.name_suffix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

data "azurerm_client_config" "current" {}

resource "azurerm_key_vault" "gateway" {
  name                       = "kv-p22-${var.name_suffix}"
  location                   = var.location
  resource_group_name        = var.resource_group_name
  tenant_id                  = var.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  soft_delete_retention_days = 90
  purge_protection_enabled   = true

  public_network_access_enabled = true

  network_acls {
    bypass                     = "AzureServices"
    default_action             = "Deny"
    ip_rules                   = [var.terraform_runner_public_ip_cidr]
    virtual_network_subnet_ids = [var.gateway_subnet_id]
  }

  tags = var.tags
}

resource "azurerm_role_assignment" "terraform_key_vault_certificates_officer" {
  scope                = azurerm_key_vault.gateway.id
  role_definition_name = "Key Vault Certificates Officer"
  principal_id         = data.azurerm_client_config.current.object_id
}

resource "azurerm_key_vault_certificate" "gateway" {
  name         = "project22-tls"
  key_vault_id = azurerm_key_vault.gateway.id
  tags         = var.tags

  depends_on = [
    azurerm_role_assignment.terraform_key_vault_certificates_officer
  ]

  certificate_policy {
    issuer_parameters {
      name = "Self"
    }

    key_properties {
      exportable = true
      key_size   = 2048
      key_type   = "RSA"
      reuse_key  = false
    }

    lifetime_action {
      action {
        action_type = "AutoRenew"
      }

      trigger {
        days_before_expiry = 30
      }
    }

    secret_properties {
      content_type = "application/x-pkcs12"
    }

    x509_certificate_properties {
      subject            = "CN=project22.local"
      validity_in_months = 12

      extended_key_usage = ["1.3.6.1.5.5.7.3.1"]
      key_usage = [
        "digitalSignature",
        "keyEncipherment",
        "dataEncipherment"
      ]

      subject_alternative_names {
        dns_names = ["project22.local"]
      }
    }
  }
}

resource "azurerm_role_assignment" "key_vault_secrets_user" {
  scope                = azurerm_key_vault.gateway.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.gateway.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_web_application_firewall_policy" "gateway" {
  # Microsoft Default Rule Set 2.1 is the approved ruleset; CKV_AZURE_135 only evaluates OWASP CRS.
  #checkov:skip=CKV_AZURE_135:Approved Microsoft Default Rule Set 2.1 is not evaluated by this OWASP-only check.
  name                = "waf-p22-${var.name_suffix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags

  policy_settings {
    enabled                     = true
    mode                        = "Prevention"
    request_body_check          = true
    file_upload_limit_in_mb     = 100
    max_request_body_size_in_kb = 128
  }

  managed_rules {
    managed_rule_set {
      type    = "Microsoft_DefaultRuleSet"
      version = "2.1"
    }
  }
}

resource "azurerm_application_gateway" "gateway" {
  name                = "agw-p22-${var.name_suffix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  zones               = ["1", "2", "3"]
  firewall_policy_id  = azurerm_web_application_firewall_policy.gateway.id
  http2_enabled       = true
  tags                = var.tags

  sku {
    name = "WAF_v2"
    tier = "WAF_v2"
  }

  autoscale_configuration {
    min_capacity = 2
    max_capacity = 3
  }

  gateway_ip_configuration {
    name      = "appgw-ip-config"
    subnet_id = var.gateway_subnet_id
  }

  frontend_port {
    name = "https-port"
    port = 443
  }

  frontend_ip_configuration {
    name                 = "public-frontend"
    public_ip_address_id = azurerm_public_ip.gateway.id
  }

  backend_address_pool {
    name = "orders-backend"
  }

  backend_address_pool {
    name = "inventory-backend"
  }

  probe {
    name                = "orders-health"
    protocol            = "Http"
    path                = "/healthz"
    host                = "127.0.0.1"
    interval            = 30
    timeout             = 5
    unhealthy_threshold = 3

    match {
      status_code = ["200-399"]
    }
  }

  probe {
    name                = "inventory-health"
    protocol            = "Http"
    path                = "/healthz"
    host                = "127.0.0.1"
    interval            = 30
    timeout             = 5
    unhealthy_threshold = 3

    match {
      status_code = ["200-399"]
    }
  }

  backend_http_settings {
    name                  = "orders-http"
    cookie_based_affinity = "Disabled"
    port                  = 80
    protocol              = "Http"
    request_timeout       = 30
    probe_name            = "orders-health"
  }

  backend_http_settings {
    name                  = "inventory-http"
    cookie_based_affinity = "Disabled"
    port                  = 80
    protocol              = "Http"
    request_timeout       = 30
    probe_name            = "inventory-health"
  }

  ssl_certificate {
    name                = "project22-tls"
    key_vault_secret_id = azurerm_key_vault_certificate.gateway.versionless_secret_id
  }

  http_listener {
    name                           = "https-listener"
    frontend_ip_configuration_name = "public-frontend"
    frontend_port_name             = "https-port"
    protocol                       = "Https"
    ssl_certificate_name           = "project22-tls"
  }

  url_path_map {
    name                               = "orders-inventory-paths"
    default_backend_address_pool_name  = "orders-backend"
    default_backend_http_settings_name = "orders-http"

    path_rule {
      name                       = "orders"
      paths                      = ["/orders/*"]
      backend_address_pool_name  = "orders-backend"
      backend_http_settings_name = "orders-http"
    }

    path_rule {
      name                       = "inventory"
      paths                      = ["/inventory/*"]
      backend_address_pool_name  = "inventory-backend"
      backend_http_settings_name = "inventory-http"
    }
  }

  request_routing_rule {
    name               = "https-path-routing"
    priority           = 100
    rule_type          = "PathBasedRouting"
    http_listener_name = "https-listener"
    url_path_map_name  = "orders-inventory-paths"
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.gateway.id]
  }

  ssl_policy {
    policy_type = "Predefined"
    policy_name = "AppGwSslPolicy20220101S"
  }

  depends_on = [
    azurerm_role_assignment.key_vault_secrets_user
  ]
}
