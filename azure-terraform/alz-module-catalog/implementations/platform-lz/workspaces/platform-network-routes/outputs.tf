output "route_table_ids" {
  description = "Resolved parent IDs for review only; no parent ownership is transferred."
  value       = module.network_routes.route_table_ids
}
output "managed_routes" {
  description = "Central routing state's selected child-route inventory."
  value       = module.network_routes.managed_routes
}
