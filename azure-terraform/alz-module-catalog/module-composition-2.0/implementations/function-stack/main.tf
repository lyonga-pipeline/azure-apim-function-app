provider "azurerm" {
  features {}
  subscription_id = var.subscription_id
  tenant_id       = var.deployment_tenant_id
}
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
module "function" {
  source                = "../../patterns/windows-function-app"
  name                  = var.application.name
  location              = var.location
  resource_group_name   = var.resource_group_name
  owner                 = var.owner
  tags                  = var.tags
  plan                  = var.hosting_plan == null ? { mode = "create", name = var.application.plan_name } : var.hosting_plan
  host_storage          = module.services.storage_accounts[var.application.host_storage_key]
  identity              = module.services.identities[var.application.identity_key]
  integration_subnet_id = var.application.integration_subnet_id
  private_endpoint = {
    mode                = "create"
    name                = var.application.private_endpoint_name
    subnet_id           = var.application.private_endpoint_subnet_id
    private_dns_zone_id = var.application.app_service_private_dns_zone_id
  }
  monitoring           = merge(var.monitoring, { application_insights_connection_string = var.application.application_insights_connection_string })
  runtime              = var.runtime
  application_settings = var.application_settings
  host_rbac_owner      = var.host_rbac_owner
}
output "application" { value = module.function.application }
output "services" {
  value = {
    identities              = module.services.identities
    storage_accounts        = module.services.storage_accounts
    storage_data_protection = module.services.storage_data_protection
    storage_container_ids   = module.services.storage_container_ids
    private_endpoint_ids    = module.services.private_endpoint_ids
    key_vaults              = module.services.key_vaults
    configuration_stores    = module.services.configuration_stores
    access_binding_ids      = module.services.access_binding_ids
    composition_contract    = module.services.composition_contract
  }
}
provider "azapi" {
  subscription_id = var.subscription_id
  tenant_id       = var.deployment_tenant_id
}
