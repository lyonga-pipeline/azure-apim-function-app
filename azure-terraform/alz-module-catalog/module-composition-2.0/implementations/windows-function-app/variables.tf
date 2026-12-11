variable "name" { type = string }
variable "location" { type = string }
variable "resource_group_name" { type = string }
variable "owner" {
  type = string
  validation {
    condition     = trimspace(var.owner) != ""
    error_message = "Set the owning workload workspace."
  }
}
variable "tags" {
  type    = map(string)
  default = {}
}
variable "plan" {
  description = "Dedicated Windows hosting only. EP/Consumption require separate content-storage designs."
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
    condition = (contains(["create", "existing"], var.plan.mode) &&
      (var.plan.mode == "create" ? var.plan.existing_resource_group_name == null && var.plan.existing_owner == null :
    try(trimspace(var.plan.existing_resource_group_name) != "" && trimspace(var.plan.existing_owner) != "", false)))
    error_message = "Choose create or existing plan; existing requires its resource group and owner."
  }
  validation {
    condition = (contains(["P0v3", "P1v3", "P2v3", "P3v3"], var.plan.sku_name) &&
      var.plan.worker_count >= 1 && floor(var.plan.worker_count) == var.plan.worker_count &&
    (!var.plan.zone_balancing_enabled || var.plan.worker_count >= 2))
    error_message = "Use a supported dedicated Premium v3 SKU and positive integral capacity; zones require at least two workers."
  }
}
variable "host_storage" {
  description = "Existing dedicated host account or resource-services output. Never creates or adopts the account."
  type        = object({ id = string, name = string, resource_group_name = string, owner = string })
}
variable "identity" {
  description = "Application-specific identity contract. Reuse does not imply ownership of the identity."
  type        = object({ id = string, client_id = string, principal_id = string, owner = string })
}
variable "integration_subnet_id" {
  description = "Spoke-owned subnet delegated to Microsoft.Web/serverFarms, distinct from PE subnet."
  type        = string
}
variable "private_endpoint" {
  type = object({
    mode                = string
    name                = optional(string)
    subnet_id           = optional(string)
    private_dns_zone_id = optional(string)
    existing_id         = optional(string)
    existing_owner      = optional(string)
  })
  validation {
    condition = var.private_endpoint.mode == "create" ? (
      try(trimspace(var.private_endpoint.name) != "" && trimspace(var.private_endpoint.subnet_id) != "" &&
      trimspace(var.private_endpoint.private_dns_zone_id) != "", false) &&
      var.private_endpoint.existing_id == null && var.private_endpoint.existing_owner == null
      ) : (
      var.private_endpoint.mode == "existing" &&
      try(trimspace(var.private_endpoint.existing_id) != "" && trimspace(var.private_endpoint.existing_owner) != "", false) &&
      var.private_endpoint.name == null && var.private_endpoint.subnet_id == null && var.private_endpoint.private_dns_zone_id == null
    )
    error_message = "Create an app-owned endpoint or consume an existing owner/ID; do not mix the two."
  }
}
variable "monitoring" {
  description = "Reuse central LAW and application-specific Application Insights. Exactly one diagnostics writer."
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
    error_message = "diagnostics_owner must be terraform or policy."
  }
}
variable "runtime" {
  description = "Supported runtime-specific overrides, not an arbitrary site_config escape hatch."
  type = object({
    dotnet_version                    = optional(string, "v10.0")
    health_check_path                 = optional(string, "/api/health")
    health_check_eviction_time_in_min = optional(number, 5)
    route_all_enabled                 = optional(bool, true)
  })
  default = {}
}
variable "application_settings" {
  description = "Non-secret application settings and Key Vault references, fully owned by this Terraform root. Release-specific values belong in App Configuration, not concurrent portal writes."
  type        = map(string)
  default     = {}
  validation {
    condition = alltrue([for key in keys(var.application_settings) :
      !startswith(lower(key), "azurewebjobsstorage") &&
      !startswith(lower(key), "website_") &&
      !contains(["functions_worker_runtime", "functions_extension_version", "applicationinsights_connection_string", "applicationinsights_authentication_string", "appinsights_instrumentationkey"], lower(key))
    ])
    error_message = "Host/runtime/deployment settings are reserved; use typed inputs instead."
  }
}
variable "host_rbac_owner" {
  description = "terraform creates host roles; external means authorization workspace owns the complete assignment set."
  type        = string
  default     = "terraform"
  validation {
    condition     = contains(["terraform", "external"], var.host_rbac_owner)
    error_message = "host_rbac_owner must be terraform or external."
  }
}

variable "subscription_id" {
  description = "Explicit deployment subscription, not inferred from CLI defaults."
  type        = string
}
variable "deployment_tenant_id" {
  type = string
}
