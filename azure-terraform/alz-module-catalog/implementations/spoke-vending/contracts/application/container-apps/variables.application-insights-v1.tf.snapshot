variable "location" { type = string }
variable "resource_group_name" { type = string }
variable "owner" {
  type = string
  validation {
    condition     = length(trimspace(var.owner)) > 0
    error_message = "A named infrastructure owner is required."
  }
}
variable "tags" {
  type    = map(string)
  default = {}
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
    log_analytics_workspace_id = string
    diagnostics_owner          = optional(string, "terraform")
  })
  validation {
    condition     = contains(["terraform", "policy"], var.monitoring.diagnostics_owner)
    error_message = "Diagnostics must have exactly one selected owner: terraform or policy."
  }
}

variable "environment" {
  type = object({
    name                         = string
    mode                         = optional(string, "create")
    existing_resource_group_name = optional(string)
    existing_owner               = optional(string)
    infrastructure_subnet_id     = optional(string)
  })
  validation {
    condition     = var.environment.mode == "create" ? var.environment.infrastructure_subnet_id != null : (var.environment.mode == "existing" && var.environment.existing_resource_group_name != null && try(length(trimspace(var.environment.existing_owner)) > 0, false))
    error_message = "Create requires a delegated subnet; reuse requires existing resource group and named owner."
  }
}
variable "applications" {
  type = map(object({
    name                  = string
    identity_id           = string
    image                 = string
    registry_server       = string
    target_port           = number
    cpu                   = optional(number, 0.5)
    memory                = optional(string, "1Gi")
    min_replicas          = optional(number, 2)
    max_replicas          = optional(number, 10)
    health_path           = string
    liveness_path         = optional(string, "/health/live")
    startup_path          = optional(string, "/health/startup")
    environment_variables = optional(map(string), {})
    secret_references     = optional(map(object({ key_vault_secret_id = string, environment_variable = string })), {})
  }))
  validation {
    condition = length(var.applications) > 0 && alltrue([for a in values(var.applications) :
      can(regex("@sha256:[a-f0-9]{64}$", a.image)) &&
      startswith(a.image, "${a.registry_server}/") &&
      alltrue([for path in [a.health_path, a.liveness_path, a.startup_path] : startswith(path, "/")]) &&
      a.min_replicas >= 2 && a.max_replicas >= a.min_replicas &&
      a.target_port >= 1 && a.target_port <= 65535 &&
      length(setintersection(toset(keys(a.environment_variables)), toset([for s in values(a.secret_references) : s.environment_variable]))) == 0 &&
      length(distinct([for s in values(a.secret_references) : s.environment_variable])) == length(a.secret_references)
    ])
    error_message = "Applications need registry-matching digest pins, health paths, valid ports, >=2 minimum replicas, max>=min and nonoverlapping environment/secret names."
  }
}
