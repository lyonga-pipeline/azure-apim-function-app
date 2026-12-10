resource "azurerm_network_watcher" "regional" {
  count               = try(var.network_watcher.create, false) ? 1 : 0
  name                = var.network_watcher.name
  resource_group_name = var.network_watcher.resource_group_name
  location            = var.location
  tags                = var.tags
  depends_on          = [azurerm_resource_group.monitoring, terraform_data.deployment_contract]
}
data "azurerm_network_watcher" "regional" {
  count               = var.network_watcher == null ? 0 : (var.network_watcher.create ? 0 : 1)
  name                = var.network_watcher.name
  resource_group_name = var.network_watcher.resource_group_name
}
data "azurerm_storage_account" "flow" {
  count               = var.flow_storage == null ? 0 : 1
  name                = var.flow_storage.name
  resource_group_name = var.flow_storage.resource_group_name
}
locals {
  watcher_id             = var.network_watcher == null ? null : (var.network_watcher.create ? azurerm_network_watcher.regional[0].id : data.azurerm_network_watcher.regional[0].id)
  watcher_name           = try(var.network_watcher.name, null)
  watcher_resource_group = try(var.network_watcher.resource_group_name, null)
}

# Direct ownership is for explicit onboarding only; do not enroll a VNet also covered by a DeployIfNotExists flow-log policy.
resource "azurerm_network_watcher_flow_log" "vnet" {
  for_each             = var.flow_logs
  name                 = each.value.name
  network_watcher_name = local.watcher_name
  resource_group_name  = local.watcher_resource_group
  location             = var.location
  target_resource_id   = each.value.virtual_network_id
  storage_account_id   = try(data.azurerm_storage_account.flow[0].id, null)
  enabled              = true
  version              = 2
  retention_policy {
    enabled = true
    days    = var.flow_retention_days
  }
  traffic_analytics {
    enabled               = true
    workspace_id          = data.azurerm_log_analytics_workspace.destination.workspace_id
    workspace_region      = data.azurerm_log_analytics_workspace.destination.location
    workspace_resource_id = data.azurerm_log_analytics_workspace.destination.id
    interval_in_minutes   = 10
  }
  tags       = var.tags
  depends_on = [azurerm_network_watcher.regional, terraform_data.deployment_contract]
  lifecycle {
    precondition {
      condition     = try(data.azurerm_storage_account.flow[0].location == var.location, false)
      error_message = "Flow storage must be in the VNet/Network Watcher region."
    }
  }
}

module "network_paths" {
  source                     = "../../patterns/terraform-azurerm-compeer-platform-observability"
  resource_group_name        = var.resource_group_name
  location                   = var.location
  log_analytics_workspace_id = data.azurerm_log_analytics_workspace.destination.id
  connection_monitors = { for key, path in var.connection_paths : key => {
    name                       = path.name
    network_watcher_id         = local.watcher_id
    source_virtual_machine_id  = try(var.agents[path.source_agent_key].virtual_machine_id, null)
    destination_address        = path.destination_address
    destination_port           = path.destination_port
    source_agent_ready         = try(var.agents[path.source_agent_key].install_network_watcher || var.agents[path.source_agent_key].existing_network_watcher_confirmed, false)
    frequency_seconds          = path.frequency_seconds
    maximum_round_trip_time_ms = path.round_trip_time_ms
    maximum_failed_percent     = path.maximum_failed_percent
  } }
  tags       = var.tags
  depends_on = [azurerm_virtual_machine_extension.network_watcher, terraform_data.deployment_contract]
}
