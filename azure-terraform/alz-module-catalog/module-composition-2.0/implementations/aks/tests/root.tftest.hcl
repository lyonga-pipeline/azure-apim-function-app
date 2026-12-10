mock_provider "azurerm" {
  mock_resource "azurerm_kubernetes_cluster" {
    defaults = {
      id               = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.ContainerService/managedClusters/example"
      kubelet_identity = [{ client_id = "00000000-0000-0000-0000-000000000003", object_id = "00000000-0000-0000-0000-000000000004", user_assigned_identity_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.ManagedIdentity/userAssignedIdentities/kubelet" }]
    }
  }
}
run "root_wiring" {
  command = apply
  assert {
    condition     = module.workload.id != null
    error_message = "Expected a deployable composition contract."
  }
}
