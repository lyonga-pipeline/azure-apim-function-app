output "identities" {
  value = module.workload.identities
}

output "storage_accounts" {
  value = module.workload.storage_accounts
}

output "key_vaults" {
  value = module.workload.key_vaults
}

output "private_endpoint_ids" {
  value = module.workload.private_endpoint_ids
}
output "configuration_stores" { value = module.workload.configuration_stores }
output "access_binding_ids" { value = module.workload.access_binding_ids }
