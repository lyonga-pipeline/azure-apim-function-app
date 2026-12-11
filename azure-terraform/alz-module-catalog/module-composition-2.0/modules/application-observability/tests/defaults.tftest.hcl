mock_provider "azurerm" {
  mock_resource "azurerm_application_insights" {
    defaults = { id = "/subscriptions/00000000-0000-4000-8000-000000000001/resourceGroups/orders-app/providers/Microsoft.Insights/components/orders-app" }
  }
  mock_data "azurerm_application_insights" {
    defaults = {
      id                = "/subscriptions/00000000-0000-4000-8000-000000000001/resourceGroups/foundation/providers/Microsoft.Insights/components/orders-existing"
      name              = "orders-existing"
      workspace_id      = "/subscriptions/00000000-0000-4000-8000-000000000001/resourceGroups/management/providers/Microsoft.OperationalInsights/workspaces/central"
      connection_string = "InstrumentationKey=00000000-0000-4000-8000-000000000002"
    }
  }
}
run "reject_malformed_publisher_uuid" {
  command = plan
  variables {
    publishers    = { app = "------------------------------------" }
    configuration = { enabled = true, naming = { appcode = "orders", domain = "internal-apps", environment = "dev" }, private_link_ready = true, entra_instrumentation_ready = true, manage_telemetry_access = false }
  }
  expect_failures = [terraform_data.contract]
}
run "reject_malformed_runtime_client_uuid" {
  command = plan
  variables { runtime_client_id = "not-a-client-id" }
  expect_failures = [var.runtime_client_id]
}
run "reject_duplicate_publisher_principals_case_insensitively" {
  command = plan
  variables {
    publishers    = { app = "aaaaaaaa-0000-4000-8000-000000000004" }
    configuration = { enabled = true, naming = { appcode = "orders", domain = "internal-apps", environment = "dev" }, private_link_ready = true, entra_instrumentation_ready = true, publisher_principal_ids = { another_label = "AAAAAAAA-0000-4000-8000-000000000004" } }
  }
  expect_failures = [terraform_data.contract]
}
run "reject_overriding_an_automatically_wired_identity" {
  command = plan
  variables {
    configuration = { enabled = true, naming = { appcode = "orders", domain = "internal-apps", environment = "dev" }, private_link_ready = true, entra_instrumentation_ready = true, publisher_principal_ids = { app = "00000000-0000-4000-8000-000000000005" } }
  }
  expect_failures = [terraform_data.contract]
}
run "matching_explicit_publisher_key_creates_only_one_grant" {
  command = plan
  variables {
    configuration = { enabled = true, naming = { appcode = "orders", domain = "internal-apps", environment = "dev" }, private_link_ready = true, entra_instrumentation_ready = true, publisher_principal_ids = { app = "00000000-0000-4000-8000-000000000004" } }
  }
  assert {
    condition     = length(azurerm_role_assignment.publisher) == 1
    error_message = "Identical explicit and resolved identity keys must not duplicate publisher grants."
  }
}
run "reject_unresolved_identity_selection" {
  command = plan
  variables {
    configuration = { enabled = true, naming = { appcode = "orders", domain = "internal-apps", environment = "dev" }, private_link_ready = true, entra_instrumentation_ready = true, telemetry_identity_keys = ["unresolved"] }
  }
  expect_failures = [terraform_data.contract]
}
run "external_runtime_rbac_owner_can_disable_grants" {
  command = plan
  variables {
    configuration = { enabled = true, naming = { appcode = "orders", domain = "internal-apps", environment = "dev" }, private_link_ready = true, entra_instrumentation_ready = true, manage_telemetry_access = false }
  }
  assert {
    condition     = length(module.component) == 1 && length(azurerm_role_assignment.publisher) == 0
    error_message = "An explicit separate runtime RBAC owner must not be duplicated."
  }
}
run "existing_owner_can_explicitly_delegate_component_grants" {
  command = plan
  variables {
    configuration = {
      enabled                          = true
      mode                             = "existing"
      existing                         = { id = "/subscriptions/00000000-0000-4000-8000-000000000001/resourceGroups/foundation/providers/Microsoft.Insights/components/orders-existing", owner = "foundation-owner", security_verified = true, evidence_reference = "OBS-existing-reviewed-delegation" }
      private_link_ready               = true
      entra_instrumentation_ready      = true
      manage_existing_telemetry_access = true
    }
  }
  assert {
    condition     = length(module.component) == 0 && !output.application_insights.managed_here && output.application_insights.owner == "foundation-owner" && length(azurerm_role_assignment.publisher) == 1 && azurerm_role_assignment.publisher["app"].scope == "/subscriptions/00000000-0000-4000-8000-000000000001/resourceGroups/foundation/providers/Microsoft.Insights/components/orders-existing"
    error_message = "Explicit delegation grants only component-scoped publishing and never adopts the component."
  }
  assert {
    condition     = output.application_insights.publisher_role_assignment_owner == var.owner && output.application_insights.owner == "foundation-owner" && output.application_insights.alert_owner == null
    error_message = "Component, publisher grants and optional alerts must retain separate explicit owners."
  }
}
run "reuse_rejects_unverified_security_attestation" {
  command = plan
  variables {
    configuration = {
      enabled                     = true
      mode                        = "existing"
      existing                    = { id = "/subscriptions/00000000-0000-4000-8000-000000000001/resourceGroups/foundation/providers/Microsoft.Insights/components/orders-existing", owner = "foundation-owner", security_verified = false, evidence_reference = "pending-review" }
      private_link_ready          = true
      entra_instrumentation_ready = true
    }
  }
  expect_failures = [var.configuration]
}
run "query_exception_does_not_authorize_public_ingestion" {
  command = plan
  variables {
    configuration = { enabled = true, naming = { appcode = "orders", domain = "internal-apps", environment = "dev" }, private_link_ready = true, entra_instrumentation_ready = true, internet_ingestion_enabled = true, approved_security_exception = { reference = "SEC-query-only", allow_public_query = true } }
  }
  expect_failures = [var.configuration]
}
variables {
  location                   = "centralus"
  resource_group_name        = "orders-app"
  owner                      = "orders-dev-app-infrastructure"
  runtime_client_id          = "00000000-0000-4000-8000-000000000003"
  publishers                 = { app = "00000000-0000-4000-8000-000000000004" }
  log_analytics_workspace_id = "/subscriptions/00000000-0000-4000-8000-000000000001/resourceGroups/management/providers/Microsoft.OperationalInsights/workspaces/central"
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
  configuration = {
    enabled                     = true
    naming                      = { appcode = "orders", domain = "internal-apps", environment = "dev" }
    private_link_ready          = true
    entra_instrumentation_ready = true
  }
}
run "secure_application_owned_defaults" {
  command = plan
  assert {
    condition     = length(module.component) == 1 && length(data.azurerm_application_insights.existing) == 0 && length(azurerm_role_assignment.publisher) == 1
    error_message = "Only the new app component and its explicit component-scoped publisher should be managed."
  }
  assert {
    condition     = module.component[0].security_configuration.local_authentication_disabled && module.component[0].security_configuration.ip_masking_enabled && module.component[0].security_configuration.daily_data_cap_notifications_enabled && !module.component[0].security_configuration.internet_ingestion_enabled && !module.component[0].security_configuration.internet_query_enabled && module.component[0].security_configuration.workspace_id == var.log_analytics_workspace_id
    error_message = "Workspace binding, Entra auth, IP masking and private-only defaults must remain secure."
  }
  assert {
    condition     = module.component[0].name == "${module.naming[0].stem}-appi" && module.tags[0].tags.environment == "dev" && length(module.tags[0].missing_mandatory) == 0
    error_message = "Naming and mandatory tags must come from platform helpers."
  }
  assert {
    condition     = output.authentication_string == "ClientId=00000000-0000-4000-8000-000000000003;Authorization=AAD" && output.application_insights.owner == var.owner && !output.application_insights.instrumentation_managed_here && !output.application_insights.private_connectivity_managed_here
    error_message = "Connection configuration is not a claim of instrumentation, private connectivity or central-platform ownership."
  }
}
run "workload_can_tune_sampling_cap_and_alerts" {
  command = plan
  variables {
    configuration = {
      enabled                     = true
      naming                      = { appcode = "orders", domain = "internal-apps", environment = "dev" }
      private_link_ready          = true
      entra_instrumentation_ready = true
      sampling_percentage         = 25
      daily_data_cap_gb           = 10
      alerts                      = { enabled = true, threshold = 20, severity = 1, frequency = "PT1M", window_size = "PT5M", action_group_ids = ["/subscriptions/00000000-0000-4000-8000-000000000001/resourceGroups/management/providers/Microsoft.Insights/actionGroups/enterprise"] }
    }
  }
  assert {
    condition     = module.component[0].security_configuration.sampling_percentage == 25 && module.component[0].security_configuration.daily_data_cap_in_gb == 10 && length(module.failed_requests) == 1
    error_message = "Approved app-specific tuning must be preserved without creating shared routing resources."
  }
  assert {
    condition     = output.application_insights.alert_owner == var.owner && output.application_insights.publisher_role_assignment_owner == var.owner
    error_message = "The creating workspace must own its alert and publishing grants, not the central LAW."
  }
}
run "reuse_does_not_adopt_or_grant_access" {
  command = plan
  variables {
    configuration = {
      enabled = true
      mode    = "existing"
      existing = {
        id                 = "/subscriptions/00000000-0000-4000-8000-000000000001/resourceGroups/foundation/providers/Microsoft.Insights/components/orders-existing"
        owner              = "foundation-owner"
        security_verified  = true
        evidence_reference = "OBS-existing-review"
      }
      private_link_ready          = true
      entra_instrumentation_ready = true
    }
  }
  assert {
    condition     = length(module.component) == 0 && length(module.failed_requests) == 0 && length(azurerm_role_assignment.publisher) == 0 && !output.application_insights.managed_here && output.application_insights.owner == "foundation-owner"
    error_message = "Reuse must be read-only by default and preserve the real existing owner."
  }
}
run "reuse_rejects_different_law" {
  command = plan
  variables {
    log_analytics_workspace_id = "/subscriptions/00000000-0000-4000-8000-000000000001/resourceGroups/management/providers/Microsoft.OperationalInsights/workspaces/another"
    configuration = {
      enabled                     = true
      mode                        = "existing"
      existing                    = { id = "/subscriptions/00000000-0000-4000-8000-000000000001/resourceGroups/foundation/providers/Microsoft.Insights/components/orders-existing", owner = "foundation-owner", security_verified = true, evidence_reference = "OBS-existing-review" }
      private_link_ready          = true
      entra_instrumentation_ready = true
    }
  }
  expect_failures = [terraform_data.contract]
}
run "no_private_path_no_creation" {
  command = plan
  variables {
    configuration = { enabled = true, naming = { appcode = "orders", domain = "internal-apps", environment = "dev" }, entra_instrumentation_ready = true }
  }
  expect_failures = [var.configuration]
}
run "no_entra_compatibility_no_creation" {
  command = plan
  variables {
    configuration = { enabled = true, naming = { appcode = "orders", domain = "internal-apps", environment = "dev" }, private_link_ready = true }
  }
  expect_failures = [var.configuration]
}
run "no_unapproved_public_access" {
  command = plan
  variables {
    configuration = { enabled = true, naming = { appcode = "orders", domain = "internal-apps", environment = "dev" }, private_link_ready = true, entra_instrumentation_ready = true, internet_ingestion_enabled = true }
  }
  expect_failures = [var.configuration]
}
run "no_unapproved_local_authentication" {
  command = plan
  variables {
    configuration = { enabled = true, naming = { appcode = "orders", domain = "internal-apps", environment = "dev" }, private_link_ready = true, local_authentication_enabled = true }
  }
  expect_failures = [var.configuration]
}
run "approved_compatibility_exception_is_explicit" {
  command = plan
  variables {
    configuration = { enabled = true, naming = { appcode = "orders", domain = "internal-apps", environment = "dev" }, private_link_ready = true, local_authentication_enabled = true, approved_security_exception = { reference = "SEC-approved-test", allow_local_authentication = true } }
  }
  assert {
    condition     = !module.component[0].security_configuration.local_authentication_disabled && output.authentication_string == null
    error_message = "A specifically approved compatibility exception is supported, never implicit."
  }
}
run "mandatory_tag_protection" {
  command = plan
  variables { tags = {} }
  expect_failures = [terraform_data.contract]
}
run "invalid_sampling_rejected" {
  command = plan
  variables {
    configuration = { enabled = true, naming = { appcode = "orders", domain = "internal-apps", environment = "dev" }, private_link_ready = true, entra_instrumentation_ready = true, sampling_percentage = 101 }
  }
  expect_failures = [var.configuration]
}
run "disabled_leaves_no_resources" {
  command = plan
  variables { configuration = {} }
  assert {
    condition     = length(module.component) == 0 && length(azurerm_role_assignment.publisher) == 0 && length(module.failed_requests) == 0 && output.application_insights.id == null
    error_message = "Optional telemetry must stay off without changing an existing owner."
  }
  assert {
    condition     = output.application_insights.alert_owner == null && output.application_insights.publisher_role_assignment_owner == null && length(output.application_insights.publisher_role_assignment_ids) == 0
    error_message = "Disabled telemetry must publish no phantom child owner or assignment."
  }
}
run "invalid_cap_rejected" {
  command = plan
  variables {
    configuration = { enabled = true, naming = { appcode = "orders", domain = "internal-apps", environment = "dev" }, private_link_ready = true, entra_instrumentation_ready = true, daily_data_cap_gb = 0 }
  }
  expect_failures = [var.configuration]
}
run "alerts_require_existing_routing" {
  command = plan
  variables {
    configuration = { enabled = true, naming = { appcode = "orders", domain = "internal-apps", environment = "dev" }, private_link_ready = true, entra_instrumentation_ready = true, alerts = { enabled = true } }
  }
  expect_failures = [var.configuration]
}
run "alert_window_must_cover_frequency" {
  command = plan
  variables {
    configuration = {
      enabled                     = true
      naming                      = { appcode = "orders", domain = "internal-apps", environment = "dev" }
      private_link_ready          = true
      entra_instrumentation_ready = true
      alerts                      = { enabled = true, frequency = "PT15M", window_size = "PT5M", action_group_ids = ["/subscriptions/00000000-0000-4000-8000-000000000001/resourceGroups/management/providers/Microsoft.Insights/actionGroups/enterprise"] }
    }
  }
  expect_failures = [terraform_data.contract]
}
run "publisher_scope_is_only_the_component" {
  command = apply
  assert {
    condition     = azurerm_role_assignment.publisher["app"].scope == module.component[0].id && azurerm_role_assignment.publisher["app"].role_definition_name == "Monitoring Metrics Publisher" && azurerm_role_assignment.publisher["app"].principal_id == var.publishers.app
    error_message = "Telemetry publishing must not grant central LAW or subscription access."
  }
}
