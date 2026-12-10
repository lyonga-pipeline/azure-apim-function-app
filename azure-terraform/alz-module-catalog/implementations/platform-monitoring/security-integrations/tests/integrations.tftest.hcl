mock_provider "azurerm" {
  mock_data "azurerm_log_analytics_workspace" {
    defaults = { id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/management-rg/providers/Microsoft.OperationalInsights/workspaces/law", location = "centralus" }
  }
}
mock_provider "azapi" {}
variables {
  subscription_id                 = "11111111-1111-1111-1111-111111111111"
  tenant_id                       = "22222222-2222-2222-2222-222222222222"
  environment                     = "prod"
  workspace                       = { name = "law", resource_group_name = "management-rg" }
  ownership_confirmed             = true
  licensing_and_consent_confirmed = true
  existing_sentinel_confirmed     = true
}
run "reuse_sentinel_without_reonboarding" {
  command = plan
  assert {
    condition     = length(azurerm_sentinel_log_analytics_workspace_onboarding.workspace) == 0 && length(azurerm_resource_group_template_deployment.content) == 0
    error_message = "Do not adopt Sentinel or install unapproved content by default."
  }
}
run "native_connectors_and_ueba" {
  command = plan
  variables {
    connectors   = { entra = true, defender_xdr = true, microsoft_threat_intelligence = true, defender_cloud_subscriptions = ["11111111-1111-1111-1111-111111111111"] }
    ueba_enabled = true
  }
  assert {
    condition     = length(azurerm_sentinel_data_connector_microsoft_threat_protection.xdr) == 1 && length(azurerm_sentinel_data_connector_azure_security_center.defender_cloud) == 1 && length(azapi_resource.ueba) == 1
    error_message = "Explicitly selected integrations must be deployable without recreating the workspace."
  }
}
run "reject_unapproved_consent" {
  command = plan
  variables { licensing_and_consent_confirmed = false }
  expect_failures = [terraform_data.contract]
}
run "reject_changed_content_hash" {
  command = plan
  variables {
    content_packages = { invalid = { name = "invalid-package", version = "1.0.0", template_file = "tests/empty-template.json", sha256 = "0000000000000000000000000000000000000000000000000000000000000000" } }
  }
  expect_failures = [terraform_data.contract]
}
run "reject_unvalidated_detection" {
  command = plan
  variables {
    analytics_rules = { test = { display_name = "Test", description = "Approved test only", query = "SecurityEvent | take 1", severity = "High", enabled = true } }
  }
  expect_failures = [terraform_data.contract]
}
