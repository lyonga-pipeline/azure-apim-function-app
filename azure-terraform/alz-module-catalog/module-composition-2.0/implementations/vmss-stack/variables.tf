variable "name" {
  type = string
  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9-]{2,39}$", var.name))
    error_message = "Use a 3-40 character alphanumeric/hyphen VMSS base name starting with a letter."
  }
}
variable "location" { type = string }
variable "resource_group_id" {
  type = string
  validation {
    condition     = can(regex("(?i)^/subscriptions/[^/]+/resourceGroups/[^/]+$", var.resource_group_id))
    error_message = "Supply an existing resource group ARM ID."
  }
}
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
    error_message = "Select Windows or Linux."
  }
}
variable "admin_username" {
  type    = string
  default = "platformadmin"
}
variable "admin_password" {
  description = "Windows bootstrap credential from protected workspace input; not domain credentials. Stored in protected Terraform state. Linux uses SSH instead."
  type        = string
  sensitive   = true
  default     = null
}
variable "ssh_public_key" {
  type    = string
  default = null
}
variable "identity_key" {
  type = string
  validation {
    condition     = try(var.identities[var.identity_key].enabled, false)
    error_message = "identity_key must select an enabled create/reuse application identity."
  }
}
variable "network" {
  type = object({
    subnet_id                            = string
    network_security_group_id            = string
    application_gateway_backend_pool_ids = optional(set(string), [])
    load_balancer_backend_pool_ids       = optional(set(string), [])
  })
  validation {
    condition     = length(var.network.application_gateway_backend_pool_ids) + length(var.network.load_balancer_backend_pool_ids) > 0
    error_message = "Supply an existing App Gateway or internal load balancer backend pool; this pattern does not create ingress."
  }
}
variable "releases" {
  description = "Keep current and candidate keys during a staged rollout. Each release pins a gallery OS image and exactly one application bundle."
  type = map(object({
    image_version_id               = string
    gallery_application_version_id = string
    instances                      = optional(number, 2)
    sku                            = optional(string, "Standard_D4s_v5")
    zones                          = optional(set(string), ["1", "2"])
  }))
  validation {
    condition = length(var.releases) > 0 && alltrue([for k, v in var.releases :
      can(regex("^[a-z][a-z0-9-]{0,15}$", k)) &&
      can(regex("(?i)/providers/Microsoft.Compute/galleries/[^/]+/images/[^/]+/versions/[0-9]+\\.[0-9]+\\.[0-9]+$", v.image_version_id)) &&
      can(regex("(?i)/providers/Microsoft.Compute/galleries/[^/]+/applications/[^/]+/versions/[0-9]+\\.[0-9]+\\.[0-9]+$", v.gallery_application_version_id)) &&
      v.instances >= 0 && floor(v.instances) == v.instances && length(v.zones) >= 2 &&
      alltrue([for zone in v.zones : contains(["1", "2", "3"], zone)]) &&
      (v.instances == 0 || v.instances >= 2)
    ])
    error_message = "Use explicit gallery image/application semver IDs, at least two zones and either zero or at least two integral instances."
  }
}
variable "allow_scale_to_zero" {
  description = "Only for approved nonprod scheduled downtime; no implicit traffic-driven wake-up."
  type        = bool
  default     = false
}
variable "environment" {
  type = string
  validation {
    condition     = contains(["dev", "test", "uat", "nonprod", "prod"], var.environment)
    error_message = "Select an explicit supported environment."
  }
}
variable "application_state_externalized" {
  description = "Required workload readiness decision: persistent data/logs/session state must survive instance replacement."
  type        = bool
}
variable "health" {
  type = object({
    protocol             = optional(string, "http")
    port                 = number
    request_path         = string
    grace_period_seconds = optional(number, 600)
  })
  validation {
    condition     = contains(["http", "https"], var.health.protocol) && var.health.port > 0 && var.health.port <= 65535 && startswith(var.health.request_path, "/")
    error_message = "Provide an HTTP(S) application readiness endpoint and valid port."
  }
}
variable "monitoring" {
  description = "Image-baked security/Automox agents remain image-owned. AMA extension and DCR association have one named writer."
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
    log_analytics_workspace_id = optional(string)

    owner                   = string
    data_collection_rule_id = optional(string)
  })
  validation {
    condition     = var.monitoring.owner == "terraform" ? var.monitoring.data_collection_rule_id != null : var.monitoring.owner == "policy"
    error_message = "Select policy ownership or terraform with a DCR ID."
  }
}
variable "windows_license_type" {
  description = "Set Windows_Server only after licensing entitlement is confirmed."
  type        = string
  default     = "None"
  validation {
    condition     = contains(["None", "Windows_Server"], var.windows_license_type)
    error_message = "Select None or Windows_Server."
  }
}

variable "subscription_id" { type = string }
variable "deployment_tenant_id" { type = string }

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

variable "resource_group_name" { type = string }
variable "tenant_id" { type = string }
variable "dependency_monitoring" {
  type = object({ log_analytics_workspace_id = string, diagnostics_owner = string })
}
