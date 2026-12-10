output "environment_id" { value = local.environment_id }
output "environment_default_domain" { value = var.environment.mode == "create" ? azurerm_container_app_environment.this[0].default_domain : data.azurerm_container_app_environment.existing[0].default_domain }
output "environment_static_ip" { value = var.environment.mode == "create" ? azurerm_container_app_environment.this[0].static_ip_address : data.azurerm_container_app_environment.existing[0].static_ip_address }
output "application_ids" { value = { for k, v in azurerm_container_app.this : k => v.id } }
