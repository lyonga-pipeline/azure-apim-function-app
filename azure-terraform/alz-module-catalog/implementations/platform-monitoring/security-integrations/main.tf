variable "subscription_id" { type = string }
variable "tenant_id" { type = string }
variable "environment" {
  type = string
  validation {
    condition     = contains(["prod", "nonprod"], var.environment)
    error_message = "Use separate production/nonproduction security states."
  }
}
variable "workspace" { type = object({ name = string, resource_group_name = string }) }
variable "ownership_confirmed" {
  type    = bool
  default = false
}
variable "licensing_and_consent_confirmed" {
  type    = bool
  default = false
}
variable "existing_sentinel_confirmed" {
  type    = bool
  default = false
}
variable "onboard_sentinel" {
  type    = bool
  default = false
}
variable "ueba_enabled" {
  type    = bool
  default = false
}
variable "connectors" {
  description = "Native connectors are opt-in and must not duplicate the existing SOC state. XDR connector alone does not enable every advanced-hunting table."
  type        = object({ entra = optional(bool, false), defender_xdr = optional(bool, false), microsoft_threat_intelligence = optional(bool, false), defender_cloud_subscriptions = optional(set(string), []) })
  default     = {}
}
variable "threat_feed_lookback_utc" {
  type    = string
  default = "2026-01-01T00:00:00Z"
  validation {
    condition     = can(formatdate("YYYY-MM-DD", var.threat_feed_lookback_utc))
    error_message = "Threat-feed lookback must be an explicit RFC3339 date, never timestamp()."
  }
}
variable "content_packages" {
  description = "Reviewed complete Content Hub ARM packages pinned by version, local file and SHA256; not merely contentPackage metadata."
  type        = map(object({ name = string, version = string, template_file = string, sha256 = string }))
  default     = {}
  validation {
    condition     = alltrue([for package in values(var.content_packages) : can(regex("^[a-fA-F0-9]{64}$", package.sha256)) && length(package.version) > 0])
    error_message = "Every Content Hub package requires an immutable version and SHA256 digest."
  }
}
variable "package_parameters" {
  description = "ARM parameters JSON keyed by package; supply secrets only through protected deployment variables. Do not output keys in ARM templates."
  type        = map(string)
  default     = {}
  sensitive   = true
}
variable "analytics_rules" {
  type = map(object({
    display_name     = string
    description      = string
    query            = string
    severity         = string
    template_guid    = optional(string)
    template_version = optional(string)
    query_frequency  = optional(string, "PT15M")
    query_period     = optional(string, "PT1H")
    threshold        = optional(number, 0)
    tactics          = optional(set(string), [])
    enabled          = optional(bool, false)
  }))
  default = {}
  validation {
    condition     = alltrue([for rule in values(var.analytics_rules) : contains(["High", "Medium", "Low", "Informational"], rule.severity) && length(trimspace(rule.query)) > 0 && ((rule.template_guid == null) == (rule.template_version == null))])
    error_message = "Rules require reviewed KQL and severity, with template GUID/version either both supplied or both omitted."
  }
}
variable "detections_validated" {
  type    = bool
  default = false
}
variable "evidence_exports" {
  description = "Opt-in new-data exports to an existing approved storage/EventHub destination. WORM must be configured on the destination by its owner."
  type        = map(object({ name = string, destination_resource_id = string, tables = set(string), destination_approved = bool }))
  default     = {}
}
variable "evidence_export_exception_approved" {
  description = "The LAW-first baseline does not deploy storage/EventHub exports without a separate approved compliance exception."
  type        = bool
  default     = false
}

data "azurerm_log_analytics_workspace" "destination" {
  name                = var.workspace.name
  resource_group_name = var.workspace.resource_group_name
}
resource "terraform_data" "contract" {
  lifecycle {
    precondition {
      condition     = length(var.evidence_exports) == 0 || var.evidence_export_exception_approved
      error_message = "LAW is the central receptor. Evidence exports require a separately approved exception."
    }
    precondition {
      condition     = var.ownership_confirmed && var.licensing_and_consent_confirmed && (var.onboard_sentinel || var.existing_sentinel_confirmed)
      error_message = "Confirm SOC ownership, licensing/consent and existing Sentinel or explicit onboarding. Do not re-onboard a workspace owned elsewhere."
    }
    precondition {
      condition     = !anytrue([for rule in values(var.analytics_rules) : rule.enabled]) || var.detections_validated
      error_message = "Validate actual tables, queries and incident routing before enabling detections."
    }
    precondition {
      condition     = alltrue([for package in values(var.content_packages) : try(filesha256(package.template_file) == lower(package.sha256) && can(jsondecode(file(package.template_file))), false)])
      error_message = "Content package file is missing, malformed or differs from the approved SHA256."
    }
    precondition {
      condition     = alltrue([for export in values(var.evidence_exports) : export.destination_approved && length(export.tables) > 0])
      error_message = "Approve export destination networking, supported tables and any immutable retention before enabling export."
    }
  }
}
resource "azurerm_sentinel_log_analytics_workspace_onboarding" "workspace" {
  count        = var.onboard_sentinel ? 1 : 0
  workspace_id = data.azurerm_log_analytics_workspace.destination.id
  depends_on   = [terraform_data.contract]
  lifecycle { prevent_destroy = true }
}
resource "azurerm_resource_group_template_deployment" "content" {
  for_each            = var.content_packages
  name                = each.value.name
  resource_group_name = var.workspace.resource_group_name
  deployment_mode     = "Incremental"
  template_content    = file(each.value.template_file)
  parameters_content  = lookup(var.package_parameters, each.key, "{}")
  lifecycle { prevent_destroy = true }
  depends_on = [terraform_data.contract, azurerm_sentinel_log_analytics_workspace_onboarding.workspace]
}
resource "azurerm_sentinel_data_connector_azure_active_directory" "entra" {
  count                      = var.connectors.entra ? 1 : 0
  name                       = uuidv5("url", "${data.azurerm_log_analytics_workspace.destination.id}/entra")
  log_analytics_workspace_id = data.azurerm_log_analytics_workspace.destination.id
  tenant_id                  = var.tenant_id
  depends_on                 = [terraform_data.contract, azurerm_sentinel_log_analytics_workspace_onboarding.workspace, azurerm_resource_group_template_deployment.content]
}
resource "azurerm_sentinel_data_connector_microsoft_threat_protection" "xdr" {
  count                      = var.connectors.defender_xdr ? 1 : 0
  name                       = uuidv5("url", "${data.azurerm_log_analytics_workspace.destination.id}/defender-xdr")
  log_analytics_workspace_id = data.azurerm_log_analytics_workspace.destination.id
  tenant_id                  = var.tenant_id
  depends_on                 = [terraform_data.contract, azurerm_sentinel_log_analytics_workspace_onboarding.workspace, azurerm_resource_group_template_deployment.content]
}
resource "azurerm_sentinel_data_connector_microsoft_threat_intelligence" "microsoft_ti" {
  count                                        = var.connectors.microsoft_threat_intelligence ? 1 : 0
  name                                         = uuidv5("url", "${data.azurerm_log_analytics_workspace.destination.id}/microsoft-ti")
  log_analytics_workspace_id                   = data.azurerm_log_analytics_workspace.destination.id
  tenant_id                                    = var.tenant_id
  microsoft_emerging_threat_feed_lookback_date = var.threat_feed_lookback_utc
  depends_on                                   = [terraform_data.contract, azurerm_sentinel_log_analytics_workspace_onboarding.workspace, azurerm_resource_group_template_deployment.content]
}
resource "azurerm_sentinel_data_connector_azure_security_center" "defender_cloud" {
  for_each                   = var.connectors.defender_cloud_subscriptions
  name                       = uuidv5("url", "${data.azurerm_log_analytics_workspace.destination.id}/defender-cloud/${each.key}")
  log_analytics_workspace_id = data.azurerm_log_analytics_workspace.destination.id
  subscription_id            = each.key
  depends_on                 = [terraform_data.contract, azurerm_sentinel_log_analytics_workspace_onboarding.workspace, azurerm_resource_group_template_deployment.content]
}
resource "azapi_resource" "ueba" {
  count      = var.ueba_enabled ? 1 : 0
  type       = "Microsoft.SecurityInsights/settings@2024-01-01-preview"
  name       = "Ueba"
  parent_id  = data.azurerm_log_analytics_workspace.destination.id
  body       = { kind = "Ueba", properties = { dataSources = ["AzureActivity", "SigninLogs", "AuditLogs", "SecurityEvent"] } }
  depends_on = [terraform_data.contract, azurerm_sentinel_log_analytics_workspace_onboarding.workspace]
}
resource "azapi_resource" "entity_analytics" {
  count      = var.ueba_enabled ? 1 : 0
  type       = "Microsoft.SecurityInsights/settings@2024-01-01-preview"
  name       = "EntityAnalytics"
  parent_id  = data.azurerm_log_analytics_workspace.destination.id
  body       = { kind = "EntityAnalytics", properties = { entityProviders = ["ActiveDirectory", "AzureActiveDirectory"] } }
  depends_on = [terraform_data.contract, azurerm_sentinel_log_analytics_workspace_onboarding.workspace]
}
resource "azurerm_sentinel_alert_rule_scheduled" "detection" {
  for_each                    = var.analytics_rules
  name                        = uuidv5("url", "${data.azurerm_log_analytics_workspace.destination.id}/detection/${each.key}")
  log_analytics_workspace_id  = data.azurerm_log_analytics_workspace.destination.id
  display_name                = each.value.display_name
  description                 = each.value.description
  severity                    = each.value.severity
  query                       = each.value.query
  query_frequency             = each.value.query_frequency
  query_period                = each.value.query_period
  trigger_operator            = "GreaterThan"
  trigger_threshold           = each.value.threshold
  tactics                     = each.value.tactics
  enabled                     = each.value.enabled
  alert_rule_template_guid    = each.value.template_guid
  alert_rule_template_version = each.value.template_version
  incident {
    create_incident_enabled = true
    grouping { enabled = false }
  }
  depends_on = [terraform_data.contract, azurerm_sentinel_log_analytics_workspace_onboarding.workspace, azurerm_resource_group_template_deployment.content]
}
resource "azurerm_log_analytics_data_export_rule" "evidence" {
  for_each                = var.evidence_exports
  name                    = each.value.name
  resource_group_name     = var.workspace.resource_group_name
  workspace_resource_id   = data.azurerm_log_analytics_workspace.destination.id
  destination_resource_id = each.value.destination_resource_id
  table_names             = each.value.tables
  enabled                 = true
  depends_on              = [terraform_data.contract]
}
output "security_contract" {
  value = {
    workspace_resource_id = data.azurerm_log_analytics_workspace.destination.id
    content_versions      = { for key, package in var.content_packages : key => { version = package.version, sha256 = package.sha256 } }
    analytics_rule_ids    = { for key, rule in azurerm_sentinel_alert_rule_scheduled.detection : key => rule.id }
    export_ids            = { for key, export in azurerm_log_analytics_data_export_rule.evidence : key => export.id }
  }
}
