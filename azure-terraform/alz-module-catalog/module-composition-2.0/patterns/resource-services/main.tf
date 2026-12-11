locals {
  tags = merge(var.tags, { TerraformOwner = var.owner })
  storage_endpoints = merge({}, [for key, account in var.storage_accounts : {
    for service, endpoint in account.private_endpoints : "${key}.${service}" => merge(endpoint, { storage_key = key, service = service })
  } if account.enabled && account.mode == "create"]...)
}

data "azurerm_user_assigned_identity" "existing" {
  for_each            = { for k, v in var.identities : k => v if v.enabled && v.mode == "existing" }
  name                = each.value.name
  resource_group_name = each.value.existing_resource_group_name
}
data "azurerm_storage_account" "existing" {
  for_each            = { for k, v in var.storage_accounts : k => v if v.enabled && v.mode == "existing" }
  name                = each.value.name
  resource_group_name = each.value.existing_resource_group_name
}
data "azurerm_key_vault" "existing" {
  for_each            = { for k, v in var.key_vaults : k => v if v.enabled && v.mode == "existing" }
  name                = each.value.name
  resource_group_name = each.value.existing_resource_group_name
}

module "identity" {
  source              = "../../../modules/terraform-azurerm-compeer-user-assigned-identity"
  for_each            = { for k, v in var.identities : k => v if v.enabled && v.mode == "create" }
  name                = each.value.name
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = merge(var.tags, each.value.tags, { TerraformOwner = var.owner })
}
module "storage" {
  source                          = "../../modules/private-storage-account"
  for_each                        = { for k, v in var.storage_accounts : k => v if v.enabled && v.mode == "create" }
  name                            = each.value.name
  location                        = var.location
  resource_group_name             = var.resource_group_name
  account_replication_type        = each.value.replication_type
  retention_days                  = each.value.retention_days
  blob_point_in_time_restore_days = each.value.blob_point_in_time_restore_days
  tags                            = merge(var.tags, each.value.tags, { TerraformOwner = var.owner })
}
module "vault" {
  source                        = "../../../modules/terraform-azurerm-compeer-key-vault"
  for_each                      = { for k, v in var.key_vaults : k => v if v.enabled && v.mode == "create" }
  name                          = each.value.name
  location                      = var.location
  resource_group_name           = var.resource_group_name
  tenant_id                     = var.tenant_id
  sku_name                      = each.value.sku_name
  soft_delete_retention_days    = each.value.retention_days
  purge_protection_enabled      = true
  rbac_authorization_enabled    = true
  public_network_access_enabled = false
  network_acls                  = { default_action = "Deny", bypass = "None" }
  tags                          = merge(var.tags, each.value.tags, { TerraformOwner = var.owner })
}
module "storage_endpoint" {
  source              = "../../../modules/terraform-azurerm-compeer-private-endpoint"
  for_each            = local.storage_endpoints
  name                = each.value.name
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = each.value.subnet_id
  private_service_connections = [{
    name                           = each.value.name
    is_manual_connection           = false
    private_connection_resource_id = module.storage[each.value.storage_key].id
    subresource_names              = [each.value.service]
  }]
  private_dns_zone_group = [{ name = "default", private_dns_zone_ids = [each.value.private_dns_zone_id] }]
  tags                   = local.tags
}
module "vault_endpoint" {
  source              = "../../../modules/terraform-azurerm-compeer-private-endpoint"
  for_each            = { for k, v in var.key_vaults : k => v if v.enabled && v.mode == "create" && v.private_endpoint != null }
  name                = each.value.private_endpoint.name
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = each.value.private_endpoint.subnet_id
  private_service_connections = [{
    name                           = each.value.private_endpoint.name
    is_manual_connection           = false
    private_connection_resource_id = module.vault[each.key].id
    subresource_names              = ["vault"]
  }]
  private_dns_zone_group = [{ name = "default", private_dns_zone_ids = [each.value.private_endpoint.private_dns_zone_id] }]
  tags                   = local.tags
}
