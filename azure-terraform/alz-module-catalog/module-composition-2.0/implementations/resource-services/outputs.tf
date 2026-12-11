output "identities" {
  value = module.workload.identities
}

output "storage_accounts" {
  value = module.workload.storage_accounts
}

output "storage_data_protection" {
  description = "Configured protection for newly managed storage accounts, not recovery certification."
  value       = module.workload.storage_data_protection
}

output "key_vaults" {
  value = module.workload.key_vaults
}

output "private_endpoint_ids" {
  value = module.workload.private_endpoint_ids
}
output "configuration_stores" { value = module.workload.configuration_stores }
output "access_binding_ids" { value = module.workload.access_binding_ids }
output "storage_container_ids" { value = module.workload.storage_container_ids }
output "composition_contract" { value = module.workload.composition_contract }
