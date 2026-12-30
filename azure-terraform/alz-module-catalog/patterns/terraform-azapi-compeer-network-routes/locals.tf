locals {
  active           = length(var.route_tables) > 0
  table_id_pattern = "(?i)^/subscriptions/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})/resourceGroups/[^/]+/providers/Microsoft\\.Network/routeTables/[^/]+$"
  producer_table_ids = {
    for key, table in var.route_tables : key => try(
      data.tfe_outputs.producer[table.producer_key].nonsensitive_values.route_table_ids[table.output_key], null
    )
  }
  table_ids = {
    for key, table in var.route_tables : key => table.producer_key == null ? table.resource_id : local.producer_table_ids[key]
  }
  # Keys depend only on reviewed inventory, never on unknown producer IDs.
  routes = merge({}, [for table_key, table in var.route_tables : merge({}, [
    for set_key in table.route_sets : {
      for route_key, route in lookup(var.route_sets, set_key, {}) : "${table_key}/${set_key}/${route_key}" => {
        table_key      = table_key
        name           = coalesce(route.name, route_key)
        address_prefix = route.address_prefix
        next_hop_type  = route.next_hop_type
        next_hop_ip    = route.next_hop_key == null ? route.next_hop_in_ip_address : lookup(var.next_hops, route.next_hop_key, null)
      }
    }
  ]...)]...)
  names_by_table = {
    for key in keys(var.route_tables) : key => [for route in values(local.routes) : lower(route.name) if route.table_key == key]
  }
  prefixes_by_table = {
    for key in keys(var.route_tables) : key => [for route in values(local.routes) : lower(route.address_prefix) if route.table_key == key]
  }
}
