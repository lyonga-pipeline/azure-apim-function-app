output "application" {
  value = {
    id                  = local.app_id
    name                = var.name
    default_hostname    = var.os_type == "Windows" ? module.windows[0].default_hostname : module.linux[0].default_hostname
    private_endpoint_id = module.endpoint.id
    owner               = var.owner
    contract_version    = "1.0.0"
  }
}
