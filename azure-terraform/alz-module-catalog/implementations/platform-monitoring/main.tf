data "azurerm_log_analytics_workspace" "destination" {
  provider            = azurerm.workspace
  name                = var.workspace.name
  resource_group_name = var.workspace.resource_group_name
}

resource "azurerm_resource_group" "monitoring" {
  count    = var.create_resource_group ? 1 : 0
  name     = var.resource_group_name
  location = var.location
  tags     = var.tags
}

resource "terraform_data" "deployment_contract" {
  input = { environment = var.environment, workspace_id = data.azurerm_log_analytics_workspace.destination.id }
  lifecycle {
    precondition {
      condition     = var.ownership_confirmed
      error_message = "Confirm ownership before deploying: do not duplicate existing management, policy, Sentinel or VM-owned resources."
    }
    precondition {
      condition     = data.azurerm_log_analytics_workspace.destination.location == var.location || var.cross_region_workspace_approved
      error_message = "Approve cross-region routing/residency/cost before sending regional telemetry to the central LAW; do not create another environment LAW."
    }
    precondition {
      condition     = !var.enable_alerts || (var.alert_routes_tested && var.telemetry_validated)
      error_message = "Enable alerts only after telemetry and action-group delivery are tested."
    }
    precondition {
      condition     = length(var.agents) == 0 || var.collection_reviewed
      error_message = "Approve event collection and check for overlapping DCRs before enrolling VMs."
    }
    precondition {
      condition     = length(var.agents) == 0 || !var.private_ingestion || (var.data_collection_endpoint_id != null && var.private_link_ready && (var.manage_endpoint_associations || var.existing_endpoint_associations_confirmed))
      error_message = "Private AMA needs a regional DCE, AMPLS/private DNS readiness and one explicit configuration-endpoint association owner."
    }
    precondition {
      condition     = length(var.flow_logs) == 0 || (var.network_watcher != null && var.flow_storage != null && var.flow_storage_exception_approved)
      error_message = "VNet flow logs require a watcher and raw storage. Approve this network-specific exception explicitly; LAW remains the central analytics destination."
    }
    precondition {
      condition = length(var.connection_paths) == 0 || (var.network_watcher != null && alltrue([for path in values(var.connection_paths) :
        try(var.agents[path.source_agent_key].install_network_watcher || var.agents[path.source_agent_key].existing_network_watcher_confirmed, false)
      ]))
      error_message = "Every path needs an enrolled VM source with a Network Watcher extension and a regional watcher."
    }
    precondition {
      condition     = !var.manage_table_retention || (var.retention_approved && length(var.table_retention) > 0)
      error_message = "Table retention is opt-in and requires Compliance approval and an explicit table list."
    }
  }
}

resource "azurerm_monitor_action_group" "route" {
  for_each            = var.action_groups
  name                = each.value.name
  resource_group_name = var.resource_group_name
  short_name          = each.value.short_name
  enabled             = true
  dynamic "email_receiver" {
    for_each = each.value.emails
    content {
      name                    = email_receiver.key
      email_address           = email_receiver.value
      use_common_alert_schema = true
    }
  }
  dynamic "webhook_receiver" {
    for_each = each.value.webhooks
    content {
      name                    = webhook_receiver.key
      service_uri             = webhook_receiver.value.uri
      use_common_alert_schema = true
      aad_auth {
        object_id      = webhook_receiver.value.aad_object_id
        tenant_id      = webhook_receiver.value.aad_tenant_id
        identifier_uri = webhook_receiver.value.aad_identifier
      }
    }
  }
  tags       = var.tags
  depends_on = [azurerm_resource_group.monitoring, terraform_data.deployment_contract]
}

resource "azurerm_log_analytics_workspace_table" "retention" {
  provider                = azurerm.workspace
  for_each                = var.manage_table_retention ? var.table_retention : {}
  workspace_id            = data.azurerm_log_analytics_workspace.destination.id
  name                    = each.key
  retention_in_days       = each.value.analytics_days
  total_retention_in_days = each.value.total_days
  depends_on              = [terraform_data.deployment_contract]
}
