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
  monitoring           = var.dependency_monitoring
}
module "workload" {
  source                         = "../../patterns/vmss-application"
  name                           = var.name
  location                       = var.location
  resource_group_id              = var.resource_group_id
  owner                          = var.owner
  tags                           = var.tags
  os_type                        = var.os_type
  admin_username                 = var.admin_username
  admin_password                 = var.admin_password
  ssh_public_key                 = var.ssh_public_key
  identity_id                    = module.services.identities[var.identity_key].id
  network                        = var.network
  releases                       = var.releases
  allow_scale_to_zero            = var.allow_scale_to_zero
  environment                    = var.environment
  application_state_externalized = var.application_state_externalized
  health                         = var.health
  monitoring                     = var.monitoring
  windows_license_type           = var.windows_license_type
}

resource "terraform_data" "resource_group_contract" {
  lifecycle {
    precondition {
      condition     = lower(basename(var.resource_group_id)) == lower(var.resource_group_name)
      error_message = "VMSS and application dependencies must use the same declared workload resource group."
    }
  }
}
output "application" { value = module.workload }
output "services" { value = module.services }
