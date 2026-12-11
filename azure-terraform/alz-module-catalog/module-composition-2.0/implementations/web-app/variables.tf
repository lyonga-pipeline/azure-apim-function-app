variable "name" { type = string }
variable "location" { type = string }
variable "resource_group_name" { type = string }
variable "owner" {
  type = string
  validation {
    condition     = trimspace(var.owner) != ""
    error_message = "Identify the single owning infrastructure workspace."
  }
}
variable "tags" {
  type    = map(string)
  default = {}
}
variable "os_type" {
  type    = string
  default = "Windows"
  validation {
    condition     = contains(["Windows", "Linux"], var.os_type)
    error_message = "os_type must be Windows or Linux."
  }
}
variable "plan" {
  type = object({
    mode                         = string
    name                         = string
    existing_resource_group_name = optional(string)
    existing_owner               = optional(string)
    sku_name                     = optional(string, "P1v3")
    worker_count                 = optional(number, 2)
    zone_balancing_enabled       = optional(bool, false)
  })
  validation {
    condition = var.plan.mode == "create" ? (
      var.plan.existing_resource_group_name == null && var.plan.existing_owner == null
    ) : (var.plan.mode == "existing" && try(trimspace(var.plan.existing_resource_group_name) != "" && trimspace(var.plan.existing_owner) != "", false))
    error_message = "Select create or existing with RG and owner."
  }
  validation {
    condition     = contains(["P0v3", "P1v3", "P2v3", "P3v3"], var.plan.sku_name) && var.plan.worker_count >= 1 && floor(var.plan.worker_count) == var.plan.worker_count
    error_message = "Use dedicated Premium v3 with positive integral worker_count."
  }
}
variable "identity" {
  type = object({ id = string, client_id = string, principal_id = string, owner = string })
}
variable "integration_subnet_id" { type = string }
variable "private_endpoint" {
  description = "App-owned endpoint; shared subnet and DNS zone remain network-owned."
  type        = object({ name = string, subnet_id = string, private_dns_zone_id = string })
}
variable "monitoring" {
  type = object({
    application_insights = optional(object({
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
    }), {})
    application_insights_connection_string = optional(string)
    log_analytics_workspace_id             = string
    diagnostics_owner                      = string
  })
  validation {
    condition     = !(var.monitoring.application_insights.enabled && var.monitoring.application_insights_connection_string != null)
    error_message = "Choose app-owned telemetry or a legacy connection string, not both."
  }
  validation {
    condition     = contains(["terraform", "policy"], var.monitoring.diagnostics_owner)
    error_message = "Select one diagnostics writer: terraform or policy."
  }
}
variable "runtime" {
  description = "Built-in runtime: dotnet or node on Windows/Linux, python on Linux. Versions must be supported by Azure and the application."
  type = object({
    stack                             = optional(string, "dotnet")
    node_version                      = optional(string)
    python_version                    = optional(string)
    dotnet_version                    = optional(string, "10.0")
    health_check_path                 = optional(string, "/health")
    health_check_eviction_time_in_min = optional(number, 5)
    route_all_enabled                 = optional(bool, true)
  })
  default = {}
  validation {
    condition     = contains(["dotnet", "node", "python"], var.runtime.stack) && (var.runtime.stack == "node" ? var.runtime.node_version != null : var.runtime.node_version == null) && (var.runtime.stack == "python" ? var.runtime.python_version != null : var.runtime.python_version == null)
    error_message = "Choose dotnet, node or python and set only the matching optional version."
  }
}
variable "application_settings" {
  description = "Non-secret settings/Key Vault references; Terraform owns the complete map. Application pipeline owns code and external App Configuration values."
  type        = map(string)
  default     = {}
  validation {
    condition = alltrue([for k in keys(var.application_settings) :
      !startswith(lower(k), "website_") && !contains(["applicationinsights_connection_string", "applicationinsights_authentication_string", "appinsights_instrumentationkey"], lower(k))
    ])
    error_message = "Deployment and monitoring settings are reserved."
  }
}

variable "subscription_id" {
  description = "Explicit deployment subscription, not inferred from CLI defaults."
  type        = string
}
variable "deployment_tenant_id" {
  type = string
}
