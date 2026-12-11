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
