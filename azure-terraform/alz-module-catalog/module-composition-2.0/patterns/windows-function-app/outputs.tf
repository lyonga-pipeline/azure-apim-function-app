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
