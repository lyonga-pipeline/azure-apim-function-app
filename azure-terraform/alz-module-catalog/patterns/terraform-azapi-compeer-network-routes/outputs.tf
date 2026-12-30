output "route_table_ids" {
  description = "Resolved existing parent IDs for review; these tables remain owned by their producers."
  value       = local.table_ids
}

output "managed_routes" {
  description = "Only the central state's owned child routes, keyed table/set/route. Provisioning success is not forwarding acceptance."
  value = { for key, route in azapi_resource.route : key => {
    id                     = route.id
    route_table_id         = route.parent_id
    name                   = route.name
    address_prefix         = local.routes[key].address_prefix
    next_hop_type          = local.routes[key].next_hop_type
    next_hop_in_ip_address = local.routes[key].next_hop_ip
  } }
}
