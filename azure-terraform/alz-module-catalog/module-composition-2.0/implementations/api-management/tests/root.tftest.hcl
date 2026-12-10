mock_provider "azurerm" {
  mock_resource "azurerm_api_management" { defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.ApiManagement/service/example" } }
}
run "root_wiring" {
  command = apply
  assert {
    condition     = module.workload.id != null
    error_message = "Expected a deployable composition contract."
  }
}
