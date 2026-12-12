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
  assert {
    condition     = output.recovery_configuration.health_extension.grace_period_seconds == 600 && output.recovery_configuration.health_extension.interval_seconds == 15 && output.recovery_configuration.health_extension.consecutive_probes == 3 && output.recovery_configuration.automatic_repairs.gracePeriod == "PT30M" && !output.recovery_configuration.live_recovery_verified
    error_message = "Health and repair grace periods must be separately reported without claiming verified recovery."
  }
}
run "custom_health_grace_does_not_change_repair_grace" {
  command = plan
  variables { health = { port = 8080, request_path = "/health", grace_period_seconds = 1200 } }
  assert {
    condition     = output.recovery_configuration.health_extension.grace_period_seconds == 1200 && output.recovery_configuration.automatic_repairs.gracePeriod == "PT30M"
    error_message = "The caller health grace must not be confused with the independent repair grace."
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

run "optional_application_telemetry_stays_off_for_existing_callers" {
  command = plan
  assert {
    condition     = length(module.application_observability) == 0 && output.application_insights == null
    error_message = "Existing callers must not acquire a second telemetry resource or owner."
  }
}
run "application_owned_insights_with_approved_defaults" {
  command = plan
  variables {
    tags = {
      application         = "Orders"
      owner               = "orders-team"
      source_repo         = "ado://Compeer/orders-app-infrastructure"
      created_on          = "2026-12-10"
      criticality_tier    = "tier-2"
      data_classification = "internal"
      lifecycle_state     = "active"
      cost_center         = "1000"
      gl_category         = "cloud-infrastructure"
      dr_tier             = "silver"
    }
    monitoring = {
      owner                      = "policy"
      log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.OperationalInsights/workspaces/central"
      application_insights = {
        enabled                     = true
        naming                      = { appcode = "orders", domain = "internal-apps", environment = "dev" }
        private_link_ready          = true
        entra_instrumentation_ready = true
        sampling_percentage         = 25
        daily_data_cap_gb           = 10
      }
    }
  }
  assert {
    condition     = length(module.application_observability) == 1 && output.application_insights.managed_here && output.application_insights.owner == var.owner && output.application_insights.workspace_id == var.monitoring.log_analytics_workspace_id
    error_message = "Application telemetry must belong to this workload state and the approved central LAW."
  }
  assert {
    condition     = !output.application_insights.private_connectivity_managed_here && !output.application_insights.instrumentation_managed_here
    error_message = "Creation must not claim central AMPLS ownership or successful runtime instrumentation."
  }
}
