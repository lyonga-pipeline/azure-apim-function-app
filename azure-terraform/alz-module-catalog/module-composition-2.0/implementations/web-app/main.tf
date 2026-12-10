module "workload" {
  source                = "../../patterns/web-app"
  name                  = var.name
  location              = var.location
  resource_group_name   = var.resource_group_name
  owner                 = var.owner
  tags                  = var.tags
  os_type               = var.os_type
  plan                  = var.plan
  identity              = var.identity
  integration_subnet_id = var.integration_subnet_id
  private_endpoint      = var.private_endpoint
  monitoring            = var.monitoring
  runtime               = var.runtime
  application_settings  = var.application_settings
}
