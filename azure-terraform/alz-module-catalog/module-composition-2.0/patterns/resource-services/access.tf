variable "access_bindings" {
  description = "Explicit per-application data access. No Owner, Contributor, role-administration or secret-value grants."
  type = map(object({
    enabled       = optional(bool, true)
    identity_key  = string
    resource_type = string
    resource_key  = string
    role          = string
  }))
  default = {}
  validation {
    condition = alltrue([for b in values(var.access_bindings) : !b.enabled || (
      b.resource_type == "storage" ? contains(["Storage Blob Data Reader", "Storage Blob Data Contributor", "Storage Queue Data Reader", "Storage Queue Data Contributor", "Storage Table Data Reader", "Storage Table Data Contributor"], b.role) :
      b.resource_type == "vault" ? b.role == "Key Vault Secrets User" :
      b.resource_type == "configuration" && b.role == "App Configuration Data Reader"
    )])
    error_message = "Choose supported storage data roles, Key Vault Secrets User or App Configuration Data Reader. Administrative and arbitrary scope grants are prohibited."
  }
}
locals {
  identity_contracts = merge(
    { for k, v in module.identity : k => { id = v.id, client_id = v.client_id, principal_id = v.principal_id, owner = var.owner } },
    { for k, v in data.azurerm_user_assigned_identity.existing : k => { id = v.id, client_id = v.client_id, principal_id = v.principal_id, owner = var.identities[k].existing_owner } }
  )
  access_resources = {
    storage       = var.storage_accounts
    vault         = var.key_vaults
    configuration = var.configuration_stores
  }
  access_scopes = {
    storage       = merge({ for k, v in module.storage : k => v.id }, { for k, v in data.azurerm_storage_account.existing : k => v.id })
    vault         = merge({ for k, v in module.vault : k => v.id }, { for k, v in data.azurerm_key_vault.existing : k => v.id })
    configuration = merge({ for k, v in module.configuration : k => v.id }, { for k, v in data.azurerm_app_configuration.existing : k => v.id })
  }
  binding_valid = { for k, b in var.access_bindings : k => try(
    var.identities[b.identity_key].enabled &&
    local.access_resources[b.resource_type][b.resource_key].enabled &&
    (local.access_resources[b.resource_type][b.resource_key].mode == "create" || local.access_resources[b.resource_type][b.resource_key].manage_access),
    false
  ) }
}
resource "terraform_data" "access_contract" {
  lifecycle {
    precondition {
      condition     = alltrue([for k, b in var.access_bindings : !b.enabled || local.binding_valid[k]])
      error_message = "Access must reference enabled declared resources/identities. Reused resources require explicit manage_access=true agreed with their owner."
    }
    precondition {
      condition     = length(distinct([for b in values(var.access_bindings) : "${b.identity_key}/${b.resource_type}/${b.resource_key}/${b.role}" if b.enabled])) == length([for b in values(var.access_bindings) : b if b.enabled])
      error_message = "Do not declare duplicate role bindings under different keys."
    }
  }
}
resource "azurerm_role_assignment" "application" {
  for_each             = { for k, b in var.access_bindings : k => b if b.enabled && local.binding_valid[k] }
  scope                = local.access_scopes[each.value.resource_type][each.value.resource_key]
  principal_id         = local.identity_contracts[each.value.identity_key].principal_id
  principal_type       = "ServicePrincipal"
  role_definition_name = each.value.role
  depends_on           = [terraform_data.access_contract]
}
output "access_binding_ids" {
  value = { for k, v in azurerm_role_assignment.application : k => v.id }
}
