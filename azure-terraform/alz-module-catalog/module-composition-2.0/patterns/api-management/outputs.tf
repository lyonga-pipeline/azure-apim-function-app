output "id" { value = local.target_id }
output "gateway_url" { value = azurerm_api_management.this.gateway_url }
output "private_ip_addresses" { value = azurerm_api_management.this.private_ip_addresses }
output "application_delivery_contract" {
  value = { service_name = azurerm_api_management.this.name, resource_group_name = var.resource_group_name, api_policy_owner = "engineering-enablement" }
}
