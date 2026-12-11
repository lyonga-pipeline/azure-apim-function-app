variable "location" { type = string }
variable "resource_group_name" { type = string }
variable "owner" { type = string }
variable "log_analytics_workspace_id" {
  description = "Approved central platform-management output. Application settings cannot override this binding."
  type        = string
  validation {
    condition     = can(regex("(?i)^/subscriptions/[0-9a-f-]{36}/resourceGroups/[^/]+/providers/Microsoft[.]OperationalInsights/workspaces/[^/]+$", var.log_analytics_workspace_id))
    error_message = "Supply the approved workspace-based central Log Analytics ARM ID."
  }
}
variable "tags" {
  type    = map(string)
  default = {}
}
variable "runtime_client_id" {
  description = "User-assigned runtime identity client ID, never a deployment principal."
  type        = string
  default     = null
  validation {
    condition     = var.runtime_client_id == null || can(regex("(?i)^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.runtime_client_id))
    error_message = "Supply the runtime identity's client UUID, not an ARM resource ID or credential. IAM must verify that it belongs to the intended runtime identity."
  }
}
variable "publishers" {
  description = "Stable keys and runtime principal IDs; grants stay at this component's scope."
  type        = map(string)
  default     = {}
}
variable "configuration" {
  type = object({
    enabled                          = optional(bool, false)
    mode                             = optional(string, "create")
    naming                           = optional(object({ appcode = string, domain = string, environment = string }))
    existing                         = optional(object({ id = string, owner = string, security_verified = bool, evidence_reference = string }))
    sampling_percentage              = optional(number, 100)
    daily_data_cap_gb                = optional(number, 5)
    private_link_ready               = optional(bool, false)
    entra_instrumentation_ready      = optional(bool, false)
    local_authentication_enabled     = optional(bool, false)
    internet_ingestion_enabled       = optional(bool, false)
    internet_query_enabled           = optional(bool, false)
    approved_security_exception      = optional(object({ reference = string, allow_local_authentication = optional(bool, false), allow_public_ingestion = optional(bool, false), allow_public_query = optional(bool, false) }))
    publisher_principal_ids          = optional(map(string), {})
    telemetry_identity_keys          = optional(set(string), [])
    manage_telemetry_access          = optional(bool, true)
    manage_existing_telemetry_access = optional(bool, false)
    alerts = optional(object({
      enabled          = optional(bool, false)
      threshold        = optional(number, 10)
      severity         = optional(number, 2)
      frequency        = optional(string, "PT5M")
      window_size      = optional(string, "PT5M")
      action_group_ids = optional(set(string), [])
    }), {})
  })
  default = {}
  validation {
    condition = !var.configuration.enabled || (
      contains(["create", "existing"], var.configuration.mode) &&
      (var.configuration.mode == "create" ? var.configuration.existing == null && var.configuration.naming != null : try(
        trimspace(var.configuration.existing.owner) != "" && var.configuration.existing.security_verified &&
        trimspace(var.configuration.existing.evidence_reference) != "" &&
      can(regex("(?i)^/subscriptions/[0-9a-f-]{36}/resourceGroups/[^/]+/providers/Microsoft[.]Insights/components/[^/]+$", var.configuration.existing.id)), false)) &&
      (var.configuration.alerts.enabled ? var.configuration.naming != null : true) &&
      var.configuration.sampling_percentage > 0 && var.configuration.sampling_percentage <= 100 &&
      var.configuration.daily_data_cap_gb > 0 &&
      (var.configuration.local_authentication_enabled || var.configuration.entra_instrumentation_ready) &&
      ((var.configuration.internet_ingestion_enabled && var.configuration.internet_query_enabled) || var.configuration.private_link_ready) &&
      (!var.configuration.manage_existing_telemetry_access || var.configuration.mode == "existing")
    )
    error_message = "Select create with naming, or read-only existing with owner/security evidence; provide positive cap/sampling, verified Entra instrumentation and private connectivity readiness."
  }
  validation {
    condition = !var.configuration.enabled || (
      (!var.configuration.local_authentication_enabled || try(var.configuration.approved_security_exception.allow_local_authentication && trimspace(var.configuration.approved_security_exception.reference) != "", false)) &&
      (!var.configuration.internet_ingestion_enabled || try(var.configuration.approved_security_exception.allow_public_ingestion && trimspace(var.configuration.approved_security_exception.reference) != "", false)) &&
      (!var.configuration.internet_query_enabled || try(var.configuration.approved_security_exception.allow_public_query && trimspace(var.configuration.approved_security_exception.reference) != "", false))
    )
    error_message = "Local authentication and public ingestion/query each require their specific approved security exception and reference."
  }
  validation {
    condition = !var.configuration.enabled || !var.configuration.alerts.enabled || (
      var.configuration.alerts.threshold > 0 &&
      contains([0, 1, 2, 3, 4], var.configuration.alerts.severity) &&
      contains(["PT1M", "PT5M", "PT15M", "PT30M", "PT1H"], var.configuration.alerts.frequency) &&
      contains(["PT1M", "PT5M", "PT15M", "PT30M", "PT1H", "PT6H", "PT12H", "P1D"], var.configuration.alerts.window_size) &&
      length(var.configuration.alerts.action_group_ids) > 0 &&
      alltrue([for id in var.configuration.alerts.action_group_ids : can(regex("(?i)^/subscriptions/[0-9a-f-]{36}/resourceGroups/[^/]+/providers/Microsoft[.]Insights/actionGroups/[^/]+$", id))])
    )
    error_message = "Enabled alerts need valid thresholds, severity/frequency/window and existing approved action-group IDs."
  }
}
