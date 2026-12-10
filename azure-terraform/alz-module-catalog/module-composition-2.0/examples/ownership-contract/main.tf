terraform {
  required_version = ">= 1.6, < 2.0"
}

variable "dependencies" {
  description = "Explicit dependency selection; metadata does not confer Azure access."
  type = map(object({
    mode           = string
    owner          = string
    existing_id    = optional(string)
    create_name    = optional(string)
    contract_major = optional(number, 1)
  }))

  validation {
    condition = alltrue([for dependency in values(var.dependencies) :
      contains(["create", "existing"], dependency.mode) &&
      trimspace(dependency.owner) != "" && dependency.contract_major == 1 &&
      (dependency.mode == "existing" ?
        (try(trimspace(dependency.existing_id) != "", false) && dependency.create_name == null) :
      (try(trimspace(dependency.create_name) != "", false) && dependency.existing_id == null))
    ])
    error_message = "Each dependency requires an owner, supported contract major and exactly one mode-appropriate ID or create name."
  }
}

variable "infrastructure_overrides" {
  description = "Allowlisted non-secret settings. Security controls cannot be overridden."
  type        = map(string)
  default     = {}
  validation {
    condition = alltrue([for key, value in var.infrastructure_overrides :
      contains(["capacity_profile", "runtime_version"], key) && trimspace(value) != ""
    ])
    error_message = "Only nonempty capacity_profile and runtime_version overrides are supported."
  }
  validation {
    condition     = contains(["standard", "high"], lookup(var.infrastructure_overrides, "capacity_profile", "standard"))
    error_message = "capacity_profile must be standard or high."
  }
}

variable "runtime_setting_keys" {
  description = "Application-owned key names only, never values or secrets."
  type        = set(string)
  default     = []
  validation {
    condition = length(setintersection(var.runtime_setting_keys, toset([
      "public_network_access_enabled", "minimum_tls_version", "capacity_profile", "runtime_version"
    ]))) == 0
    error_message = "Application runtime keys cannot overlap infrastructure or security settings."
  }
}

locals {
  effective_configuration = merge({
    capacity_profile = "standard"
    runtime_version  = "dotnet-isolated-8"
  }, var.infrastructure_overrides)
}

output "ownership_contract" {
  description = "Illustrative metadata only; no Azure resources are created or resolved."
  value = {
    version                 = "1.0.0"
    dependencies            = var.dependencies
    infrastructure_settings = local.effective_configuration
    application_owned_keys  = var.runtime_setting_keys
  }
}
