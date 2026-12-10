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
