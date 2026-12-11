mock_provider "azurerm" {
  mock_resource "azurerm_container_app_environment" { defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.App/managedEnvironments/example" } }
  mock_data "azurerm_container_app_environment" { defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.App/managedEnvironments/shared", internal_load_balancer_enabled = true } }
}
variables {
  location            = "centralus"
  resource_group_name = "example"
  owner               = "application-infrastructure-workspace"
  monitoring = {
    log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.OperationalInsights/workspaces/central"
    diagnostics_owner          = "terraform"
  }
  environment = {
    name                     = "example-prod-aca"
    infrastructure_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/virtualNetworks/spoke/subnets/containerapps"
  }
  applications = {
    orders = {
      name                  = "example-orders"
      identity_id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.ManagedIdentity/userAssignedIdentities/orders"
      registry_server       = "example.azurecr.io"
      image                 = "example.azurecr.io/orders@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
      target_port           = 8080
      health_path           = "/health"
      environment_variables = { ASPNETCORE_ENVIRONMENT = "Production" }
    }
  }
}
run "secure_baseline" {
  command = plan
  assert {
    condition     = azurerm_container_app_environment.this[0].internal_load_balancer_enabled && azurerm_container_app_environment.this[0].zone_redundancy_enabled && azurerm_container_app.this["orders"].template[0].min_replicas == 2
    error_message = "The secure baseline or composed child resources changed."
  }
}
run "policy_diagnostics" {
  command = plan
  variables { monitoring = { log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.OperationalInsights/workspaces/central", diagnostics_owner = "policy" } }
  assert {
    condition     = length(azurerm_container_app.this) == 1 && length(module.diagnostics) == 0
    error_message = "Policy ownership must not disable application creation."
  }
}
run "contract_edge_case" {
  command = plan
  variables { environment = { name = "shared", mode = "existing" } }
  expect_failures = [var.environment]
}
run "reuse_environment" {
  command = plan
  variables {
    environment = { name = "shared", mode = "existing", existing_resource_group_name = "example", existing_owner = "container-platform" }
  }
  assert {
    condition     = length(azurerm_container_app_environment.this) == 0 && length(module.diagnostics) == 0
    error_message = "Reuse must not manage a shared environment or its diagnostics."
  }
}
run "reject_mutable_image" {
  command = plan
  variables {
    applications = {
      bad = {
        name            = "bad"
        image           = "example.azurecr.io/orders:latest"
        identity_id     = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.ManagedIdentity/userAssignedIdentities/orders"
        registry_server = "example.azurecr.io"
        target_port     = 8080
        health_path     = "/health"
      }
    }
  }
  expect_failures = [var.applications]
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
      diagnostics_owner          = "policy"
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
