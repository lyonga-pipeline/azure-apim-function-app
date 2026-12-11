variable "location" {
  type = string
}
variable "resource_group_name" {
  description = "Existing workload resource group, owned outside this pattern."
  type        = string
}
variable "tenant_id" {
  type = string
}
variable "owner" {
  description = "Workspace that owns resources created by this pattern."
  type        = string
  validation {
    condition     = trimspace(var.owner) != ""
    error_message = "An owning workspace is required."
  }
}
variable "tags" {
  type    = map(string)
  default = {}
}
variable "identities" {
  description = "Explicit create or existing mode. Reuse is a read-only Azure lookup."
  type = map(object({
    enabled                      = optional(bool, true)
    tags                         = optional(map(string), {})
    mode                         = string
    name                         = string
    existing_resource_group_name = optional(string)
    existing_owner               = optional(string)
  }))
  default = {}
  validation {
    condition = alltrue([for v in values(var.identities) :
      !v.enabled || (contains(["create", "existing"], v.mode) &&
        (v.mode == "create" ? v.existing_resource_group_name == null && v.existing_owner == null :
      try(trimspace(v.existing_resource_group_name) != "" && trimspace(v.existing_owner) != "", false)))
    ])
    error_message = "Select create, or existing with its resource group and owner; do not mix ownership modes."
  }
}
variable "storage_accounts" {
  type = map(object({
    enabled                         = optional(bool, true)
    tags                            = optional(map(string), {})
    manage_access                   = optional(bool, false)
    mode                            = string
    name                            = string
    existing_resource_group_name    = optional(string)
    existing_owner                  = optional(string)
    replication_type                = optional(string, "ZRS")
    blob_point_in_time_restore_days = optional(number)
    containers                      = optional(set(string), [])
    retention_days                  = optional(number, 30)
    private_endpoints = optional(map(object({
      name                = string
      subnet_id           = string
      private_dns_zone_id = string
    })), {})
  }))
  default = {}
  validation {
    condition = alltrue([for v in values(var.storage_accounts) :
      !v.enabled || (contains(["create", "existing"], v.mode) &&
        (v.mode == "create" ? v.existing_resource_group_name == null && v.existing_owner == null && length(v.private_endpoints) > 0 :
        try(trimspace(v.existing_resource_group_name) != "" && trimspace(v.existing_owner) != "" && length(v.private_endpoints) == 0 && length(v.containers) == 0, false)) &&
      alltrue([for service in keys(v.private_endpoints) : contains(["blob", "queue", "table", "file"], service)]))
    ])
    error_message = "Created storage requires private endpoints (blob/queue/table/file). Existing storage requires its owner/RG and no managed endpoints here."
  }
}
variable "key_vaults" {
  type = map(object({
    enabled                      = optional(bool, true)
    tags                         = optional(map(string), {})
    manage_access                = optional(bool, false)
    mode                         = string
    name                         = string
    existing_resource_group_name = optional(string)
    existing_owner               = optional(string)
    sku_name                     = optional(string, "standard")
    retention_days               = optional(number, 90)
    private_endpoint = optional(object({
      name                = string
      subnet_id           = string
      private_dns_zone_id = string
    }))
  }))
  default = {}
  validation {
    condition = alltrue([for v in values(var.key_vaults) :
      !v.enabled || (contains(["create", "existing"], v.mode) &&
        (v.mode == "create" ? v.existing_resource_group_name == null && v.existing_owner == null && v.private_endpoint != null :
      try(trimspace(v.existing_resource_group_name) != "" && trimspace(v.existing_owner) != "" && v.private_endpoint == null, false)))
    ])
    error_message = "Created vault requires an endpoint; existing vault requires its owner/RG and no managed endpoint here."
  }
}
variable "monitoring" {
  description = "Select the sole diagnostics writer. Terraform attaches created vaults and storage service logs to the existing central LAW."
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
  log_analytics_workspace_id = string, diagnostics_owner = string })
  validation {
    condition     = contains(["terraform", "policy"], var.monitoring.diagnostics_owner)
    error_message = "Select terraform or policy for diagnostics ownership."
  }
}
variable "configuration_stores" {
  description = "Optional nonsecret runtime configuration stores. EE/app delivery owns keys and feature flags."
  type = map(object({
    enabled                      = optional(bool, true)
    mode                         = string
    name                         = string
    existing_resource_group_name = optional(string)
    existing_owner               = optional(string)
    manage_access                = optional(bool, false)
    retention_days               = optional(number, 7)
    tags                         = optional(map(string), {})
    private_endpoint             = optional(object({ name = string, subnet_id = string, private_dns_zone_id = string }))
  }))
  default = {}
  validation {
    condition = alltrue([for v in values(var.configuration_stores) : !v.enabled || (
      v.mode == "create" ? v.existing_owner == null && v.existing_resource_group_name == null && v.private_endpoint != null && v.retention_days >= 1 && v.retention_days <= 7 :
      v.mode == "existing" && try(trimspace(v.existing_owner) != "" && trimspace(v.existing_resource_group_name) != "" && v.private_endpoint == null, false)
    )])
    error_message = "Created Standard App Configuration requires private connectivity and 1-7 day retention; reuse requires existing RG/owner and no managed endpoint."
  }
}
variable "access_bindings" {
  description = "Explicit per-application data access. No Owner, Contributor, role-administration or secret-value grants."
  type = map(object({
    enabled       = optional(bool, true)
    identity_key  = string
    resource_type = string
    resource_key  = string
    role          = string
  }))
  default = {}
  validation {
    condition = alltrue([for b in values(var.access_bindings) : !b.enabled || (
      b.resource_type == "storage" ? contains(["Storage Blob Data Reader", "Storage Blob Data Contributor", "Storage Queue Data Reader", "Storage Queue Data Contributor", "Storage Table Data Reader", "Storage Table Data Contributor"], b.role) :
      b.resource_type == "vault" ? b.role == "Key Vault Secrets User" :
      b.resource_type == "configuration" && b.role == "App Configuration Data Reader"
    )])
    error_message = "Choose supported storage data roles, Key Vault Secrets User or App Configuration Data Reader. Administrative and arbitrary scope grants are prohibited."
  }
}
variable "subscription_id" { type = string }
variable "deployment_tenant_id" { type = string }
variable "application" {
  type = object({
    name         = string
    os_type      = optional(string, "Windows")
    identity_key = string
    plan = object({
      mode                         = string
      name                         = string
      existing_resource_group_name = optional(string)
      existing_owner               = optional(string)
      sku_name                     = optional(string, "P1v3")
      worker_count                 = optional(number, 2)
      zone_balancing_enabled       = optional(bool, false)
    })
    integration_subnet_id                  = string
    private_endpoint                       = object({ name = string, subnet_id = string, private_dns_zone_id = string })
    application_insights_connection_string = optional(string)
    runtime = optional(object({
      stack                             = optional(string, "dotnet")
      dotnet_version                    = optional(string, "10.0")
      node_version                      = optional(string)
      python_version                    = optional(string)
      health_check_path                 = optional(string, "/health")
      health_check_eviction_time_in_min = optional(number, 5)
      route_all_enabled                 = optional(bool, true)
    }), {})
    settings = optional(map(string), {})
  })
  validation {
    condition     = try(var.identities[var.application.identity_key].enabled, false)
    error_message = "application.identity_key must select an enabled create/reuse identity."
  }
}
