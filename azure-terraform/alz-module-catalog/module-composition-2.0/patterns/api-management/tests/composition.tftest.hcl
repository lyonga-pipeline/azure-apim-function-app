mock_provider "azurerm" {
  mock_resource "azurerm_api_management" { defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.ApiManagement/service/example" } }
}
variables {
  location            = "centralus"
  resource_group_name = "example"
  owner               = "application-infrastructure-workspace"
  monitoring = {
    log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.OperationalInsights/workspaces/central"
    diagnostics_owner          = "terraform"
  }
  service = {
    name            = "example-prod-apim"
    publisher_name  = "Example Platform"
    publisher_email = "platform@example.invalid"
    subnet_id       = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/virtualNetworks/spoke/subnets/apim"
    identity_id     = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.ManagedIdentity/userAssignedIdentities/apim"
  }
}
run "secure_baseline" {
  command = plan
  assert {
    condition     = azurerm_api_management.this.virtual_network_type == "Internal" && azurerm_api_management.this.sku_name == "Premium_2" && !azurerm_api_management.this.security[0].frontend_tls10_enabled
    error_message = "The secure baseline or composed child resources changed."
  }
}
run "policy_diagnostics" {
  command = plan
  variables { monitoring = { log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.OperationalInsights/workspaces/central", diagnostics_owner = "policy" } }
  assert {
    condition     = length(module.diagnostics) == 0
    error_message = "Terraform must not compete with policy diagnostic ownership."
  }
}
run "contract_edge_case" {
  command = plan
  variables { service = {
    name            = "example"
    publisher_name  = "Example"
    publisher_email = "team@example.invalid"
    capacity        = 1
    subnet_id       = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/virtualNetworks/spoke/subnets/apim"
    identity_id     = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.ManagedIdentity/userAssignedIdentities/apim"
  } }
  expect_failures = [var.service]
}
