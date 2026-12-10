module "workload" {
  source                = "../../patterns/windows-function-app"
  name                  = var.name
  location              = var.location
  resource_group_name   = var.resource_group_name
  owner                 = var.owner
  tags                  = var.tags
  plan                  = var.plan
  host_storage          = var.host_storage
  identity              = var.identity
  integration_subnet_id = var.integration_subnet_id
  private_endpoint      = var.private_endpoint
  monitoring            = var.monitoring
  runtime               = var.runtime
  application_settings  = var.application_settings
  host_rbac_owner       = var.host_rbac_owner
}
