data "tfe_outputs" "producer" {
  for_each     = { for key, value in var.producers : key => value if contains([for table in values(var.route_tables) : table.producer_key], key) }
  organization = each.value.organization
  workspace    = each.value.workspace
}

data "azapi_client_config" "current" {
  count = local.active ? 1 : 0
}

# The execution tenant alone does not prove the target subscription's tenant.
data "azapi_resource" "subscription" {
  for_each               = toset([for table in values(var.route_tables) : lower(table.subscription_id)])
  type                   = "Microsoft.Resources/subscriptions@2022-12-01"
  resource_id            = "/subscriptions/${each.key}"
  response_export_values = ["subscriptionId", "tenantId", "state"]
  lifecycle {
    precondition {
      condition     = contains([for id in var.allowed_subscription_ids : lower(id)], each.key)
      error_message = "Only approved target subscriptions may be inspected."
    }
  }
}

# Read the parent/route inventory, but never PUT a table or its route collection.
data "azapi_resource" "table" {
  for_each               = var.route_tables
  type                   = "Microsoft.Network/routeTables@2024-05-01"
  resource_id            = local.table_ids[each.key]
  response_export_values = ["properties.routes"]
  lifecycle {
    precondition {
      condition = (
        can(regex(local.table_id_pattern, local.table_ids[each.key])) &&
        try(lower(regex(local.table_id_pattern, local.table_ids[each.key])[0]) == lower(each.value.subscription_id), false) &&
        contains([for id in var.allowed_subscription_ids : lower(id)], lower(each.value.subscription_id)) &&
        (each.value.resource_id == null || try(lower(each.value.resource_id) == lower(local.table_ids[each.key]), false))
      )
      error_message = "Table ${each.key}: require a published route_table_ids[output_key] or explicit full table ID in the approved subscription. A supplied ID pin must match the producer."
    }
  }
}

resource "terraform_data" "inventory" {
  count = local.active ? 1 : 0
  lifecycle {
    precondition {
      condition = (
        var.deployment_controls.exclusive_ownership_verified && var.deployment_controls.shared_network_gate_verified &&
        trimspace(var.deployment_controls.approval_reference) != "" &&
        alltrue([for table in values(var.route_tables) : table.ownership_handoff_confirmed])
      )
      error_message = "Complete the route ownership handoff, scoped RBAC, approval and protected shared-network gate before adopting any table. Booleans only record external evidence."
    }
    precondition {
      condition = try(
        lower(data.azapi_client_config.current[0].tenant_id) == lower(var.tenant_id) &&
        alltrue([for id, subscription in data.azapi_resource.subscription :
          lower(subscription.output.subscriptionId) == id &&
          lower(subscription.output.tenantId) == lower(var.tenant_id) && subscription.output.state == "Enabled"
        ]), false
      )
      error_message = "Execution identity and every target subscription must match the approved tenant; returned subscription IDs must agree and subscription state must be Enabled."
    }
    precondition {
      condition = (
        alltrue([for table in values(var.route_tables) : alltrue([for set_key in table.route_sets : contains(keys(var.route_sets), set_key)])]) &&
        alltrue(flatten([for routes in values(var.route_sets) : [for route in values(routes) : route.next_hop_key == null ? true : contains(keys(var.next_hops), route.next_hop_key)]]))
      )
      error_message = "Every selected route set and named next hop must exist; misspellings must not silently remove routes."
    }
    precondition {
      condition = (
        length(distinct([for id in values(local.table_ids) : try(lower(id), "missing")])) == length(var.route_tables) &&
        alltrue([for names in values(local.names_by_table) : length(names) == length(distinct(names))]) &&
        alltrue([for prefixes in values(local.prefixes_by_table) : length(prefixes) == length(distinct(prefixes))])
      )
      error_message = "Each table ID may appear only once. Selected sets must have unique Azure route names and destination prefixes within each table."
    }
    precondition {
      condition = alltrue(flatten([for key, table in data.azapi_resource.table : [
        for existing in try(table.output.properties.routes == null ? [] : table.output.properties.routes, []) :
        contains(local.names_by_table[key], lower(existing.name)) ||
        !contains(local.prefixes_by_table[key], lower(existing.properties.addressPrefix))
      ]]))
      error_message = "An unrelated existing route already uses a requested destination. Reconcile ownership/names explicitly; the pattern will not overwrite or delete that route."
    }
  }
}

resource "azapi_resource" "route" {
  for_each  = local.routes
  type      = "Microsoft.Network/routeTables/routes@2024-05-01"
  parent_id = local.table_ids[each.value.table_key]
  name      = each.value.name
  body = { properties = merge({
    addressPrefix = each.value.address_prefix
    nextHopType   = each.value.next_hop_type
  }, each.value.next_hop_ip == null ? {} : { nextHopIpAddress = each.value.next_hop_ip }) }
  # Serialize child writes per table in this process, not across workspaces.
  locks                   = local.table_ids[each.value.table_key] == null ? [] : [lower(local.table_ids[each.value.table_key])]
  ignore_missing_property = false
  response_export_values  = ["properties.provisioningState"]
  depends_on              = [terraform_data.inventory]
  timeouts {
    create = "30m"
    update = "30m"
    delete = "30m"
  }
}
