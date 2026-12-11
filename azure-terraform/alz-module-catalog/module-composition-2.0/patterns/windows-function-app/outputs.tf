output "application" {
  value = {
    id                     = module.function.id
    name                   = module.function.name
    default_hostname       = module.function.default_hostname
    owner                  = var.owner
    private_endpoint_id    = var.private_endpoint.mode == "create" ? module.endpoint[0].id : var.private_endpoint.existing_id
    private_endpoint_owner = var.private_endpoint.mode == "create" ? var.owner : var.private_endpoint.existing_owner
    contract_version       = "1.0.0"
  }
}

output "hosting_plan" {
  value = {
    id           = local.plan_id
    mode         = var.plan.mode
    owner        = var.plan.mode == "create" ? var.owner : var.plan.existing_owner
    managed_here = var.plan.mode == "create"
  }
}

output "host_dependencies" {
  value = {
    storage  = var.host_storage
    identity = var.identity
    role_assignments = {
      writer_mode                       = var.host_rbac_owner
      writer_workspace                  = var.host_rbac_owner == "terraform" ? var.owner : null
      external_writer_evidence_required = var.host_rbac_owner == "external"
      ids                               = { for role, assignment in azurerm_role_assignment.host : role => assignment.id }
    }
  }
}
