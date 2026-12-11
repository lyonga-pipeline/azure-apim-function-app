output "identities" {
  value      = local.identity_contracts
  depends_on = [azurerm_role_assignment.application]
}
output "storage_data_protection" {
  description = "Created accounts only. Reused accounts require evidence from their owner."
  value       = { for key, account in module.storage : key => account.data_protection }
}
output "storage_accounts" {
  value = merge(
    { for k, v in module.storage : k => { id = v.id, name = v.name, resource_group_name = v.resource_group_name, owner = var.owner } },
    { for k, v in data.azurerm_storage_account.existing : k => { id = v.id, name = v.name, resource_group_name = v.resource_group_name, owner = var.storage_accounts[k].existing_owner } }
  )
  depends_on = [module.storage_endpoint, azurerm_role_assignment.application, azapi_resource.container]
}
output "key_vaults" {
  value = merge(
    { for k, v in module.vault : k => { id = v.id, vault_uri = v.vault_uri, owner = var.owner } },
    { for k, v in data.azurerm_key_vault.existing : k => { id = v.id, vault_uri = v.vault_uri, owner = var.key_vaults[k].existing_owner } }
  )
  depends_on = [module.vault_endpoint, azurerm_role_assignment.application]
}
output "private_endpoint_ids" {
  value = merge(
    { for k, v in module.storage_endpoint : "storage.${k}" => v.id },
    { for k, v in module.vault_endpoint : "vault.${k}" => v.id },
    { for k, v in module.configuration_endpoint : "configuration.${k}" => v.id }
  )
}
