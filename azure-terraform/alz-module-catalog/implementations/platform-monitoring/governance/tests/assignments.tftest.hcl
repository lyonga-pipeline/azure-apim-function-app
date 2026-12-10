mock_provider "azurerm" {
  mock_resource "azurerm_management_group_policy_assignment" {
    defaults = {
      id       = "/providers/Microsoft.Management/managementGroups/test/providers/Microsoft.Authorization/policyAssignments/test"
      identity = [{ type = "SystemAssigned", principal_id = "33333333-3333-3333-3333-333333333333", tenant_id = "22222222-2222-2222-2222-222222222222" }]
    }
  }
}
variables {
  subscription_id     = "11111111-1111-1111-1111-111111111111"
  tenant_id           = "22222222-2222-2222-2222-222222222222"
  management_group_id = "/providers/Microsoft.Management/managementGroups/test"
  ownership_confirmed = true
  assignments = {
    diagnostics = {
      name                 = "platform-diagnostics"
      policy_definition_id = "/providers/Microsoft.Authorization/policySetDefinitions/11111111-1111-1111-1111-111111111111"
      parameters_json      = "{}"
    }
  }
}
run "assign_without_automatic_remediation" {
  command = plan
  assert {
    condition     = length(azurerm_management_group_policy_assignment.monitoring) == 1 && length(azurerm_management_group_policy_remediation.monitoring) == 0
    error_message = "Do not remediate existing production resources without an explicit batch."
  }
}
run "central_law_and_existing_windows_dcr_policies" {
  command = plan
  variables {
    assignments = {}
    central_logging = {
      workspace_resource_id  = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/management-rg/providers/Microsoft.OperationalInsights/workspaces/central-law"
      windows_event_dcr_id   = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/management-rg/providers/Microsoft.Insights/dataCollectionRules/windows-events"
      configuration_reviewed = true
    }
    role_bindings = {
      diag = { assignment_key = "central_diagnostics", scope = "/providers/Microsoft.Management/managementGroups/test", role_definition_id = "/providers/Microsoft.Authorization/roleDefinitions/749f88d5-cbae-40b8-bcfc-e573ddc772fa" }
      dcr  = { assignment_key = "central_windows_events", scope = "/providers/Microsoft.Management/managementGroups/test", role_definition_id = "/providers/Microsoft.Authorization/roleDefinitions/749f88d5-cbae-40b8-bcfc-e573ddc772fa" }
    }
  }
  assert {
    condition     = length(azurerm_management_group_policy_assignment.monitoring) == 2 && jsondecode(azurerm_management_group_policy_assignment.monitoring["central_diagnostics"].parameters).logAnalytics.value == var.central_logging.workspace_resource_id && jsondecode(azurerm_management_group_policy_assignment.monitoring["central_windows_events"].parameters).dcrResourceId.value == var.central_logging.windows_event_dcr_id
    error_message = "Policies must point resource logs to the selected LAW and Windows VMs to the existing DCR."
  }
}
run "reject_unowned_assignments" {
  command = plan
  variables { ownership_confirmed = false }
  expect_failures = [terraform_data.ownership]
}
run "reject_unreviewed_central_policies" {
  command = plan
  variables {
    central_logging = {
      workspace_resource_id  = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/management-rg/providers/Microsoft.OperationalInsights/workspaces/central-law"
      windows_event_dcr_id   = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/management-rg/providers/Microsoft.Insights/dataCollectionRules/windows-events"
      configuration_reviewed = false
    }
  }
  expect_failures = [terraform_data.ownership]
}
run "reject_missing_initiative_reference" {
  command = plan
  variables { remediations = { first = { name = "batch-01", assignment_key = "diagnostics" } } }
  expect_failures = [azurerm_management_group_policy_remediation.monitoring["first"]]
}
