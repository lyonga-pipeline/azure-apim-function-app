locals {
  tags      = merge(var.tags, { TerraformOwner = var.owner })
  server_id = var.server.mode == "create" ? module.server[0].id : data.azurerm_mssql_server.existing[0].id
}
data "azurerm_mssql_server" "existing" {
  count               = var.server.mode == "existing" ? 1 : 0
  name                = var.server.name
  resource_group_name = var.server.existing_resource_group_name
}
module "server" {
  source                        = "../../../modules/terraform-azurerm-compeer-mssql-server"
  count                         = var.server.mode == "create" ? 1 : 0
  name                          = var.server.name
  resource_group_name           = var.resource_group_name
  location                      = var.location
  mssql_server_version          = "12.0"
  minimum_tls_version           = "1.2"
  public_network_access_enabled = false
  identity                      = { type = "SystemAssigned" }
  azuread_administrator         = merge(var.server.administrator, { azuread_authentication_only = true })
  tags                          = local.tags
}
module "database" {
  source                              = "../../../modules/terraform-azurerm-compeer-mssql-database"
  for_each                            = var.databases
  name                                = each.value.name
  server_id                           = local.server_id
  sku_name                            = each.value.sku_name
  max_size_gb                         = each.value.max_size_gb
  zone_redundant                      = each.value.zone_redundant
  storage_account_type                = each.value.backup_storage_type
  transparent_data_encryption_enabled = true
  short_term_retention_policy         = { retention_days = each.value.retention_days }
  long_term_retention_policy          = each.value.long_term_retention
  tags                                = local.tags
}
module "endpoint" {
  source              = "../../../modules/terraform-azurerm-compeer-private-endpoint"
  count               = var.server.mode == "create" ? 1 : 0
  name                = var.server.private_endpoint.name
  resource_group_name = var.resource_group_name
  location            = var.location
  subnet_id           = var.server.private_endpoint.subnet_id
  private_service_connections = [{
    name                           = var.server.private_endpoint.name
    is_manual_connection           = false
    private_connection_resource_id = local.server_id
    subresource_names              = ["sqlServer"]
  }]
  private_dns_zone_group = [{ name = "default", private_dns_zone_ids = [var.server.private_endpoint.private_dns_zone_id] }]
  tags                   = local.tags
}
module "diagnostics" {
  source                     = "../../../modules/terraform-azurerm-compeer-diagnostic-settings"
  for_each                   = var.monitoring.diagnostics_owner == "terraform" ? var.databases : {}
  name                       = "central-law"
  target_resource_id         = module.database[each.key].id
  log_analytics_workspace_id = var.monitoring.log_analytics_workspace_id
  logs                       = { all = { category_group = "allLogs" } }
  metrics                    = { all = { category = "AllMetrics" } }
}
