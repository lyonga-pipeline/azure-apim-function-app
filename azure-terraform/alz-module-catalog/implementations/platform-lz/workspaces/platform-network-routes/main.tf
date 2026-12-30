module "network_routes" {
  source                   = "../../../../patterns/terraform-azapi-compeer-network-routes"
  tenant_id                = var.tenant_id
  allowed_subscription_ids = var.allowed_subscription_ids
  producers                = var.producers
  route_tables             = var.route_tables
  route_sets               = var.route_sets
  next_hops                = var.next_hops
  deployment_controls      = var.deployment_controls
}
