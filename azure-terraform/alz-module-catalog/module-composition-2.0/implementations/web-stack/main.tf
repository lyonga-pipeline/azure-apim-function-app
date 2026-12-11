module "services" {
  source               = "../../patterns/resource-services"
  location             = var.location
  resource_group_name  = var.resource_group_name
  tenant_id            = var.tenant_id
  owner                = var.owner
  tags                 = var.tags
  identities           = var.identities
  storage_accounts     = var.storage_accounts
  key_vaults           = var.key_vaults
  configuration_stores = var.configuration_stores
  access_bindings      = var.access_bindings
  monitoring           = merge(var.monitoring, { application_insights = { enabled = false } })
}
module "application" {
  source                = "../../patterns/web-app"
  name                  = var.application.name
  os_type               = var.application.os_type
  location              = var.location
  resource_group_name   = var.resource_group_name
  owner                 = var.owner
  tags                  = var.tags
  plan                  = var.application.plan
  identity              = module.services.identities[var.application.identity_key]
  integration_subnet_id = var.application.integration_subnet_id
  private_endpoint      = var.application.private_endpoint
  monitoring            = merge(var.monitoring, { application_insights_connection_string = var.application.application_insights_connection_string })
  runtime               = var.application.runtime
  application_settings  = var.application.settings
}
output "application" { value = module.application }
output "services" { value = module.services }
