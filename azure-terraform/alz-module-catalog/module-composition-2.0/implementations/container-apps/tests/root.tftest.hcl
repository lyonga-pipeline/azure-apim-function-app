mock_provider "azurerm" {
  mock_resource "azurerm_container_app_environment" { defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.App/managedEnvironments/example" } }
  mock_data "azurerm_container_app_environment" { defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.App/managedEnvironments/shared", internal_load_balancer_enabled = true } }
}
run "root_wiring" {
  command = apply
  assert {
    condition     = module.workload.environment_id != null
    error_message = "Expected a deployable composition contract."
  }
}
