module "workload" {
  monitoring           = var.monitoring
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
}
provider "azapi" {
  subscription_id = var.subscription_id
  tenant_id       = var.deployment_tenant_id
}
