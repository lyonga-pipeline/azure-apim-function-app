locals {
  target_id  = azurerm_cosmosdb_account.this.id
  containers = merge({}, [for dk, d in var.databases : { for ck, c in d.containers : "${dk}/${ck}" => merge(c, { database_key = dk }) }]...)
}
resource "terraform_data" "region_contract" {
  lifecycle {
    precondition {
      condition     = lower(replace(var.location, " ", "")) == lower(replace(var.account.regions[0].location, " ", "")) && length(distinct([for region in var.account.regions : lower(replace(region.location, " ", ""))])) == length(var.account.regions)
      error_message = "The account location must match the first ordered write region, and regions must be unique after Azure name normalization."
    }
  }
}
resource "azurerm_cosmosdb_account" "this" {
  depends_on                            = [terraform_data.region_contract]
  name                                  = var.account.name
  resource_group_name                   = var.resource_group_name
  location                              = var.location
  offer_type                            = "Standard"
  kind                                  = "GlobalDocumentDB"
  public_network_access_enabled         = false
  local_authentication_enabled          = false
  access_key_metadata_writes_enabled    = false
  minimal_tls_version                   = "Tls12"
  automatic_failover_enabled            = length(var.account.regions) > 1
  multiple_write_locations_enabled      = false
  network_acl_bypass_for_azure_services = false
  consistency_policy { consistency_level = var.account.consistency_level }
  backup {
    type = "Continuous"
    tier = var.account.backup_tier
  }
  dynamic "geo_location" {
    for_each = var.account.regions
    content {
      location          = geo_location.value.location
      failover_priority = geo_location.key
      zone_redundant    = geo_location.value.zone_redundant
    }
  }
  tags = merge(var.tags, { TerraformOwner = var.owner })
}
resource "azurerm_cosmosdb_sql_database" "this" {
  for_each            = var.databases
  name                = each.value.name
  account_name        = azurerm_cosmosdb_account.this.name
  resource_group_name = var.resource_group_name
  autoscale_settings { max_throughput = each.value.max_throughput }
}
resource "azurerm_cosmosdb_sql_container" "this" {
  for_each              = local.containers
  name                  = each.value.name
  resource_group_name   = var.resource_group_name
  account_name          = azurerm_cosmosdb_account.this.name
  database_name         = azurerm_cosmosdb_sql_database.this[each.value.database_key].name
  partition_key_paths   = each.value.partition_key_paths
  partition_key_version = 2
  partition_key_kind    = length(each.value.partition_key_paths) > 1 ? "MultiHash" : "Hash"
  default_ttl           = each.value.default_ttl
}
resource "azurerm_cosmosdb_sql_role_assignment" "this" {
  for_each            = var.access
  resource_group_name = var.resource_group_name
  account_name        = azurerm_cosmosdb_account.this.name
  principal_id        = each.value.principal_id
  role_definition_id  = "${local.target_id}/sqlRoleDefinitions/00000000-0000-0000-0000-00000000000${each.value.role == "reader" ? "1" : "2"}"
  scope               = local.target_id
}
module "endpoint" {
  source              = "../../../modules/terraform-azurerm-compeer-private-endpoint"
  name                = var.account.private_endpoint.name
  resource_group_name = var.resource_group_name
  location            = var.location
  subnet_id           = var.account.private_endpoint.subnet_id
  private_service_connections = [{
    name                           = var.account.private_endpoint.name
    is_manual_connection           = false
    private_connection_resource_id = local.target_id
    subresource_names              = ["Sql"]
  }]
  private_dns_zone_group = [{ name = "default", private_dns_zone_ids = [var.account.private_endpoint.private_dns_zone_id] }]
  tags                   = merge(var.tags, { TerraformOwner = var.owner })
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
