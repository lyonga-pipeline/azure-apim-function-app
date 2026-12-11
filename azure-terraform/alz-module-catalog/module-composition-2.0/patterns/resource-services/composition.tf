output "composition_contract" {
  description = "Nonsecret dependency ownership and graph edges, not runtime connectivity or approval evidence."
  value = {
    schema_version = "1.0.0"
    writer         = var.owner
    dependencies = merge(
      { for key, entry in var.identities : "identity.${key}" => {
        id           = local.identity_contracts[key].id
        mode         = entry.mode
        owner        = entry.mode == "create" ? var.owner : entry.existing_owner
        managed_here = entry.mode == "create"
      } if entry.enabled },
      { for key, entry in var.storage_accounts : "storage.${key}" => {
        id           = local.access_scopes.storage[key]
        mode         = entry.mode
        owner        = entry.mode == "create" ? var.owner : entry.existing_owner
        managed_here = entry.mode == "create"
      } if entry.enabled },
      { for key, entry in var.key_vaults : "vault.${key}" => {
        id           = local.access_scopes.vault[key]
        mode         = entry.mode
        owner        = entry.mode == "create" ? var.owner : entry.existing_owner
        managed_here = entry.mode == "create"
      } if entry.enabled },
      { for key, entry in var.configuration_stores : "configuration.${key}" => {
        id           = local.access_scopes.configuration[key]
        mode         = entry.mode
        owner        = entry.mode == "create" ? var.owner : entry.existing_owner
        managed_here = entry.mode == "create"
      } if entry.enabled }
    )
    private_connections = merge(
      { for key, entry in local.storage_endpoints : "storage.${key}" => {
        endpoint_id         = module.storage_endpoint[key].id
        resource_reference  = "storage.${entry.storage_key}"
        subnet_id           = entry.subnet_id
        private_dns_zone_id = entry.private_dns_zone_id
        writer              = var.owner
      } },
      { for key, endpoint in module.vault_endpoint : "vault.${key}" => {
        endpoint_id         = endpoint.id
        resource_reference  = "vault.${key}"
        subnet_id           = var.key_vaults[key].private_endpoint.subnet_id
        private_dns_zone_id = var.key_vaults[key].private_endpoint.private_dns_zone_id
        writer              = var.owner
      } },
      { for key, endpoint in module.configuration_endpoint : "configuration.${key}" => {
        endpoint_id         = endpoint.id
        resource_reference  = "configuration.${key}"
        subnet_id           = var.configuration_stores[key].private_endpoint.subnet_id
        private_dns_zone_id = var.configuration_stores[key].private_endpoint.private_dns_zone_id
        writer              = var.owner
      } }
    )
    role_assignments = { for key, binding in var.access_bindings : key => {
      id                 = azurerm_role_assignment.application[key].id
      identity_reference = "identity.${binding.identity_key}"
      resource_reference = "${binding.resource_type}.${binding.resource_key}"
      role               = binding.role
      writer             = var.owner
    } if binding.enabled && local.binding_valid[key] }
    diagnostics = {
      selected_writer                   = var.monitoring.diagnostics_owner
      writer_workspace                  = var.monitoring.diagnostics_owner == "terraform" ? var.owner : null
      external_writer_evidence_required = var.monitoring.diagnostics_owner == "policy"
    }
    network_foundation_managed_here      = false
    private_dns_zones_managed_here       = false
    private_dns_zone_groups_managed_here = length(module.storage_endpoint) + length(module.vault_endpoint) + length(module.configuration_endpoint) > 0
    runtime_verified                     = false
    lifecycle = {
      create_owner        = "This state owns only enabled create-mode entries and explicitly declared child settings."
      existing_owner      = "Reuse is a lookup, not adoption; existing resources retain their recorded owner."
      destructive_changes = "Removing/disabling/rekeying a created entry or changing mode requires plan, retention and state-handoff review."
    }
  }
  depends_on = [terraform_data.ownership_contract, terraform_data.access_contract]
}
