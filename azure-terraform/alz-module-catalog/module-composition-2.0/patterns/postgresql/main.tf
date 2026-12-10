locals {
  target_id = azurerm_postgresql_flexible_server.this.id
}
resource "azurerm_postgresql_flexible_server" "this" {
  name                          = var.server.name
  resource_group_name           = var.resource_group_name
  location                      = var.location
  version                       = var.server.version
  sku_name                      = var.server.sku_name
  storage_mb                    = var.server.storage_mb
  auto_grow_enabled             = true
  delegated_subnet_id           = var.server.delegated_subnet_id
  private_dns_zone_id           = var.server.private_dns_zone_id
  public_network_access_enabled = false
  zone                          = var.server.primary_zone
  backup_retention_days         = var.server.backup_retention_days
  geo_redundant_backup_enabled  = var.server.geo_redundant_backup_enabled
  authentication {
    active_directory_auth_enabled = true
    password_auth_enabled         = false
    tenant_id                     = var.server.tenant_id
  }
  high_availability {
    mode                      = "ZoneRedundant"
    standby_availability_zone = var.server.standby_zone
  }
  maintenance_window {
    day_of_week  = var.server.maintenance.day_of_week
    start_hour   = var.server.maintenance.start_hour
    start_minute = var.server.maintenance.start_minute
  }
  tags = merge(var.tags, { TerraformOwner = var.owner })
}
resource "azurerm_postgresql_flexible_server_active_directory_administrator" "this" {
  server_name         = azurerm_postgresql_flexible_server.this.name
  resource_group_name = var.resource_group_name
  tenant_id           = var.server.tenant_id
  object_id           = var.server.administrator_object_id
  principal_name      = var.server.administrator_name
  principal_type      = var.server.administrator_type
}
resource "azurerm_postgresql_flexible_server_database" "this" {
  for_each  = var.databases
  name      = each.value.name
  server_id = local.target_id
  charset   = each.value.charset
  collation = each.value.collation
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
