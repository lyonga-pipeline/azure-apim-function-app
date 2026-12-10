locals { target_id = azurerm_api_management.this.id }
resource "azurerm_api_management" "this" {
  name                 = var.service.name
  resource_group_name  = var.resource_group_name
  location             = var.location
  publisher_name       = var.service.publisher_name
  publisher_email      = var.service.publisher_email
  sku_name             = "Premium_${var.service.capacity}"
  zones                = var.service.zones
  virtual_network_type = "Internal"
  public_ip_address_id = var.service.public_ip_address_id
  // Classic internal mode retains Azure management connectivity; gateway ingress is private.
  public_network_access_enabled = true
  virtual_network_configuration { subnet_id = var.service.subnet_id }
  identity {
    type         = "UserAssigned"
    identity_ids = [var.service.identity_id]
  }
  protocols { http2_enabled = true }
  security {
    backend_ssl30_enabled  = false
    backend_tls10_enabled  = false
    backend_tls11_enabled  = false
    frontend_ssl30_enabled = false
    frontend_tls10_enabled = false
    frontend_tls11_enabled = false
  }
  sign_in { enabled = false }
  sign_up {
    enabled = false
    terms_of_service {
      enabled          = false
      consent_required = false
    }
  }
  tenant_access { enabled = false }
  tags = merge(var.tags, { TerraformOwner = var.owner })
}
module "diagnostics" {
  source                     = "../../../modules/terraform-azurerm-compeer-diagnostic-settings"
  count                      = var.monitoring.diagnostics_owner == "terraform" ? 1 : 0
  name                       = "central-law"
  target_resource_id         = local.target_id
  log_analytics_workspace_id = var.monitoring.log_analytics_workspace_id
  logs                       = { all = { category_group = "allLogs" } }
  metrics                    = { all = { category = "AllMetrics" } }
}
