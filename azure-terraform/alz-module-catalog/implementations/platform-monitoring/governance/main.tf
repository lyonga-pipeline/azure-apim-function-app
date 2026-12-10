terraform {
  required_version = ">= 1.11.4, < 2.0.0"
  required_providers { azurerm = { source = "hashicorp/azurerm", version = "~> 4.81.0" } }
}
provider "azurerm" {
  features {}
  subscription_id                 = var.subscription_id
  tenant_id                       = var.tenant_id
  resource_provider_registrations = "none"
}
variable "subscription_id" { type = string }
variable "tenant_id" { type = string }
variable "management_group_id" { type = string }
variable "ownership_confirmed" {
  type    = bool
  default = false
}
variable "assignments" {
  description = "Approved existing initiatives/definitions, with their actual parameter schemas. Never assign duplicates over platform-policy."
  type = map(object({
    name                 = string
    policy_definition_id = string
    parameters_json      = string
    not_scopes           = optional(set(string), [])
    enforce              = optional(bool, true)
  }))
  default = {}
  validation {
    condition = alltrue([for assignment in values(var.assignments) :
      length(assignment.name) <= 24 && can(jsondecode(assignment.parameters_json)) &&
      can(regex("/providers/Microsoft.Authorization/policy(Set)?Definitions/", assignment.policy_definition_id))
    ])
    error_message = "Use actual policy/initiative IDs and valid JSON parameters, with assignment names <=24 characters."
  }
}
variable "central_logging" {
  description = "Opt-in built-in LAW diagnostics and Windows DCR policies. Reuse the platform-policy state if it already owns these assignments."
  type = object({
    workspace_resource_id  = string
    windows_event_dcr_id   = string
    configuration_reviewed = bool
    locations              = optional(set(string), ["centralus"])
    diagnostic_locations   = optional(set(string), ["*"])
    resource_types         = optional(set(string), ["*"])
    not_scopes             = optional(set(string), [])
  })
  default = null
}
locals {
  central_assignments = var.central_logging == null ? {} : {
    central_diagnostics = {
      name                 = "central-law-diagnostics"
      policy_definition_id = "/providers/Microsoft.Authorization/policySetDefinitions/0884adba-2312-4468-abeb-5422caed1038"
      parameters_json = jsonencode({
        effect               = { value = "DeployIfNotExists" }
        logAnalytics         = { value = var.central_logging.workspace_resource_id }
        resourceLocationList = { value = var.central_logging.diagnostic_locations }
        resourceTypeList     = { value = var.central_logging.resource_types }
      })
      not_scopes = var.central_logging.not_scopes
      enforce    = true
    }
    central_windows_events = {
      name                 = "central-windows-events"
      policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/244efd75-0d92-453c-b9a3-7d73ca36ed52"
      parameters_json = jsonencode({
        effect                    = { value = "DeployIfNotExists" }
        dcrResourceId             = { value = var.central_logging.windows_event_dcr_id }
        resourceType              = { value = "Microsoft.Insights/dataCollectionRules" }
        listOfApplicableLocations = { value = var.central_logging.locations }
        scopeToSupportedImages    = { value = true }
      })
      not_scopes = var.central_logging.not_scopes
      enforce    = true
    }
  }
  effective_assignments = merge(var.assignments, local.central_assignments)
}
variable "role_bindings" {
  type    = map(object({ assignment_key = string, scope = string, role_definition_id = string }))
  default = {}
}
variable "remediations" {
  description = "Opt-in existing-resource remediation. Change the name for a new batch; never timestamp names."
  type        = map(object({ name = string, assignment_key = string, policy_definition_reference_id = optional(string) }))
  default     = {}
}
resource "terraform_data" "ownership" {
  lifecycle {
    precondition {
      condition = var.central_logging == null ? true : (
        var.central_logging.configuration_reviewed &&
        can(regex("(?i)/providers/Microsoft.OperationalInsights/workspaces/[^/]+$", var.central_logging.workspace_resource_id)) &&
        can(regex("(?i)/providers/Microsoft.Insights/dataCollectionRules/[^/]+$", var.central_logging.windows_event_dcr_id)) &&
        length(var.central_logging.locations) > 0 && length(var.central_logging.diagnostic_locations) > 0 && length(var.central_logging.resource_types) > 0 &&
        !anytrue([for key in keys(local.central_assignments) : contains(keys(var.assignments), key)]) &&
        alltrue([for key in keys(local.central_assignments) : contains([for binding in values(var.role_bindings) : binding.assignment_key], key)])
      )
      error_message = "Central logging needs reviewed LAW/DCR IDs, locations/types, explicit policy-identity role bindings and no duplicate assignment keys. Verify the DCR routes to this LAW in its owning state."
    }
    precondition {
      condition     = var.ownership_confirmed
      error_message = "Confirm governance ownership and actual definition parameters before assigning monitoring policies."
    }
    precondition {
      condition     = alltrue([for binding in values(var.role_bindings) : contains(keys(local.effective_assignments), binding.assignment_key)]) && alltrue([for remediation in values(var.remediations) : contains(keys(local.effective_assignments), remediation.assignment_key)])
      error_message = "Role bindings and remediations must reference known assignment keys."
    }
  }
}
resource "azurerm_management_group_policy_assignment" "monitoring" {
  for_each             = local.effective_assignments
  name                 = each.value.name
  management_group_id  = var.management_group_id
  policy_definition_id = each.value.policy_definition_id
  parameters           = each.value.parameters_json
  not_scopes           = each.value.not_scopes
  enforce              = each.value.enforce
  location             = "centralus"
  identity { type = "SystemAssigned" }
  depends_on = [terraform_data.ownership]
}
resource "azurerm_role_assignment" "policy" {
  for_each                         = var.role_bindings
  scope                            = each.value.scope
  role_definition_id               = each.value.role_definition_id
  principal_id                     = azurerm_management_group_policy_assignment.monitoring[each.value.assignment_key].identity[0].principal_id
  principal_type                   = "ServicePrincipal"
  skip_service_principal_aad_check = true
}
resource "azurerm_management_group_policy_remediation" "monitoring" {
  for_each                       = var.remediations
  name                           = each.value.name
  management_group_id            = var.management_group_id
  policy_assignment_id           = azurerm_management_group_policy_assignment.monitoring[each.value.assignment_key].id
  policy_definition_reference_id = each.value.policy_definition_reference_id
  parallel_deployments           = 5
  failure_percentage             = 0.1
  depends_on                     = [azurerm_role_assignment.policy]
  lifecycle {
    precondition {
      condition     = !strcontains(local.effective_assignments[each.value.assignment_key].policy_definition_id, "/policySetDefinitions/") || each.value.policy_definition_reference_id != null
      error_message = "An initiative remediation requires its actual policy definition reference ID."
    }
  }
}
output "assignment_ids" { value = { for key, assignment in azurerm_management_group_policy_assignment.monitoring : key => assignment.id } }
