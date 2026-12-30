policy "central-network-routes" {
  query             = "data.compeer.network_routes.deny"
  enforcement_level = "mandatory"
}
