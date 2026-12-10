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
}
run "windows" {
  command = plan
  assert {
    condition     = azapi_resource.scale_set["current"].body.properties.virtualMachineProfile.applicationProfile.galleryApplications[0].treatFailureAsDeploymentFailure
    error_message = "Gallery application failures must fail deployment."
  }
  assert {
    condition     = azapi_resource.scale_set["current"].body.properties.orchestrationMode == "Uniform" && azapi_resource.scale_set["current"].body.sku.capacity == 2
    error_message = "Expected replaceable VMSS hosts with resilient default capacity."
  }
}
run "linux" {
  command = plan
  variables {
    os_type        = "Linux"
    admin_password = null
    ssh_public_key = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQCexample"
    monitoring     = { owner = "policy" }
  }
  assert {
    condition     = azapi_resource.scale_set["current"].body.properties.virtualMachineProfile.osProfile.linuxConfiguration.disablePasswordAuthentication && length(azurerm_monitor_data_collection_rule_association.this) == 0
    error_message = "Linux uses SSH and must not duplicate policy-owned monitoring."
  }
}
run "reject_latest_image" {
  command = plan
  variables {
    releases = { current = {
      image_version_id               = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Compute/galleries/approved/images/windows2025/versions/latest"
      gallery_application_version_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Compute/galleries/approved/applications/example/versions/1.0.0"
    } }
  }
  expect_failures = [var.releases]
}
run "reject_unexternalized_state" {
  command = plan
  variables { application_state_externalized = false }
  expect_failures = [terraform_data.contract]
}
run "reject_production_zero" {
  command = plan
  variables {
    allow_scale_to_zero = true
    releases = { current = {
      image_version_id               = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Compute/galleries/approved/images/windows2025/versions/1.0.0"
      gallery_application_version_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Compute/galleries/approved/applications/example/versions/1.0.0"
      instances                      = 0
    } }
  }
  expect_failures = [terraform_data.contract]
}
run "staged_rollout" {
  command = plan
  variables {
    releases = {
      current = {
        image_version_id               = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Compute/galleries/approved/images/windows2025/versions/1.0.0"
        gallery_application_version_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Compute/galleries/approved/applications/example/versions/1.0.0"
      }
      candidate = {
        image_version_id               = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Compute/galleries/approved/images/windows2025/versions/1.0.1"
        gallery_application_version_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Compute/galleries/approved/applications/example/versions/1.0.1"
      }
    }
  }
  assert {
    condition     = length(azapi_resource.scale_set) == 2
    error_message = "Keep current while provisioning candidate for health validation."
  }
}
