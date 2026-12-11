variable "host_rbac_owner" {
  description = "Select the sole host-role writer; external assignments require an approved authorization-owner handoff."
  type        = string
  default     = "terraform"
  validation {
    condition     = contains(["terraform", "external"], var.host_rbac_owner)
    error_message = "host_rbac_owner must be terraform or external."
  }
}

resource "terraform_data" "composition_contract" {
  lifecycle {
    precondition {
      condition = alltrue([for binding in values(var.access_bindings) : !(
        binding.enabled && binding.identity_key == var.application.identity_key &&
        binding.resource_type == "storage" && binding.resource_key == var.application.host_storage_key &&
        contains(["Storage Blob Data Owner", "Storage Queue Data Contributor", "Storage Table Data Contributor"], binding.role)
      )])
      error_message = "Function host roles have one writer selected by host_rbac_owner; do not duplicate them in generic access_bindings."
    }
    precondition {
      condition = try(var.storage_accounts[var.application.host_storage_key].mode != "create" || alltrue([
        for service in ["blob", "queue", "table"] : contains(keys(var.storage_accounts[var.application.host_storage_key].private_endpoints), service)
      ]), false)
      error_message = "New private Function host storage requires blob, queue and table endpoints; reuse requires connectivity evidence from the existing owner."
    }
  }
}

output "composition_contract" {
  description = "Actual dependency/owner selection. External network and authorization owners still require handoff evidence."
  value = {
    dependencies          = module.services.composition_contract
    hosting_plan          = module.function.hosting_plan
    host                  = module.function.host_dependencies
    application_owner     = var.owner
    integration_subnet_id = var.application.integration_subnet_id
    endpoint_subnet_id    = var.application.private_endpoint_subnet_id
    application_insights  = module.function.application_insights
    runtime_verified      = false
  }
  depends_on = [terraform_data.composition_contract]
}
