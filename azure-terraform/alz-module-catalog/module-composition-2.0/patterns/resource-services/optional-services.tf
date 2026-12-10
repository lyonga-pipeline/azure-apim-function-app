variable "configuration_stores" {
  description = "Optional nonsecret runtime configuration stores. EE/app delivery owns keys and feature flags."
  type = map(object({
    enabled                      = optional(bool, true)
    mode                         = string
    name                         = string
    existing_resource_group_name = optional(string)
    existing_owner               = optional(string)
    manage_access                = optional(bool, false)
    retention_days               = optional(number, 7)
    tags                         = optional(map(string), {})
    private_endpoint             = optional(object({ name = string, subnet_id = string, private_dns_zone_id = string }))
  }))
  default = {}
  validation {
    condition = alltrue([for v in values(var.configuration_stores) : !v.enabled || (
      v.mode == "create" ? v.existing_owner == null && v.existing_resource_group_name == null && v.private_endpoint != null && v.retention_days >= 1 && v.retention_days <= 7 :
      v.mode == "existing" && try(trimspace(v.existing_owner) != "" && trimspace(v.existing_resource_group_name) != "" && v.private_endpoint == null, false)
    )])
    error_message = "Created Standard App Configuration requires private connectivity and 1-7 day retention; reuse requires existing RG/owner and no managed endpoint."
  }
}
data "azurerm_app_configuration" "existing" {
  for_each            = { for k, v in var.configuration_stores : k => v if v.enabled && v.mode == "existing" }
  name                = each.value.name
  resource_group_name = each.value.existing_resource_group_name
}
module "configuration" {
  source                                = "../../../modules/terraform-azurerm-compeer-app-configuration"
  for_each                              = { for k, v in var.configuration_stores : k => v if v.enabled && v.mode == "create" }
  app_config_name                       = each.value.name
  resource_group_name                   = var.resource_group_name
  location                              = var.location
  app_config_sku                        = "standard"
  app_config_local_auth                 = false
  app_config_public_access              = "Disabled"
  app_config_purge_protection           = true
  app_config_soft_delete_retention_days = each.value.retention_days
  app_config_tags                       = merge(var.tags, each.value.tags, { TerraformOwner = var.owner })
}
module "configuration_endpoint" {
  source              = "../../../modules/terraform-azurerm-compeer-private-endpoint"
  for_each            = { for k, v in var.configuration_stores : k => v if v.enabled && v.mode == "create" }
  name                = each.value.private_endpoint.name
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = each.value.private_endpoint.subnet_id
  private_service_connections = [{
    name                           = each.value.private_endpoint.name
    is_manual_connection           = false
    private_connection_resource_id = module.configuration[each.key].id
    subresource_names              = ["configurationStores"]
  }]
  private_dns_zone_group = [{ name = "default", private_dns_zone_ids = [each.value.private_endpoint.private_dns_zone_id] }]
  tags                   = local.tags
}
output "configuration_stores" {
  value = merge(
    { for k, v in module.configuration : k => { id = v.id, endpoint = v.endpoint, owner = var.owner } },
    { for k, v in data.azurerm_app_configuration.existing : k => { id = v.id, endpoint = v.endpoint, owner = var.configuration_stores[k].existing_owner } }
  )
  depends_on = [module.configuration_endpoint, azurerm_role_assignment.application]
}
