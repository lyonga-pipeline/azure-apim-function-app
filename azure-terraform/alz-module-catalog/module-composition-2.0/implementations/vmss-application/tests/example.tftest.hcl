mock_provider "azapi" {}
mock_provider "azurerm" {}
variables {
  name              = "example-app"
  location          = "centralus"
  resource_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example"
  owner             = "application-infrastructure"
  environment       = "prod"
  admin_password    = "ExampleOnly-NotARealSecret-123!"
  identity_id       = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.ManagedIdentity/userAssignedIdentities/example-identity"
  network = {
    subnet_id                            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/virtualNetworks/example/subnets/application"
    network_security_group_id            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/networkSecurityGroups/application"
    application_gateway_backend_pool_ids = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/applicationGateways/example/backendAddressPools/application"]
  }
  releases = {
    current = {
      image_version_id               = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Compute/galleries/approved/images/windows2025/versions/1.0.0"
      gallery_application_version_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Compute/galleries/approved/applications/example/versions/1.0.0"
    }
  }
  application_state_externalized = true
  health                         = { port = 8080, request_path = "/health" }
  monitoring                     = { owner = "terraform", data_collection_rule_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Insights/dataCollectionRules/windows" }

  subscription_id      = "00000000-0000-0000-0000-000000000000"
  deployment_tenant_id = "00000000-0000-0000-0000-000000000001"
}
run "example_root" { command = plan }
