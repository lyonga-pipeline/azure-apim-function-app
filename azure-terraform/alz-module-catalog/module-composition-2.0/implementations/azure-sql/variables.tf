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
variable "server" {
  description = "Create an Entra-only logical server, or reuse one without taking ownership."
  type = object({
    mode                         = string
    name                         = string
    existing_resource_group_name = optional(string)
    existing_owner               = optional(string)
    administrator                = optional(object({ login_username = string, object_id = string, tenant_id = string }))
    private_endpoint             = optional(object({ name = string, subnet_id = string, private_dns_zone_id = string }))
  })
  validation {
    condition = var.server.mode == "create" ? (
      var.server.administrator != null && var.server.private_endpoint != null &&
      var.server.existing_owner == null && var.server.existing_resource_group_name == null
      ) : (var.server.mode == "existing" && var.server.administrator == null && var.server.private_endpoint == null &&
    try(trimspace(var.server.existing_resource_group_name) != "" && trimspace(var.server.existing_owner) != "", false))
    error_message = "Create requires Entra administrator and private endpoint; existing requires its RG/owner and no create configuration."
  }
}
variable "databases" {
  description = "Only databases owned by this workload state. Existing databases require reviewed import, not silent adoption."
  type = map(object({
    name                = string
    sku_name            = optional(string, "GP_Gen5_2")
    max_size_gb         = optional(number, 32)
    zone_redundant      = optional(bool, false)
    backup_storage_type = optional(string, "Geo")
    retention_days      = optional(number, 35)
    long_term_retention = optional(object({
      weekly_retention  = optional(string)
      monthly_retention = optional(string)
      yearly_retention  = optional(string)
      week_of_year      = optional(string)
    }))
  }))
  validation {
    condition = length(var.databases) > 0 && alltrue([for v in values(var.databases) :
      v.retention_days >= 1 && v.retention_days <= 35 && contains(["Geo", "GeoZone", "Local", "Zone"], v.backup_storage_type)
    ])
    error_message = "Declare at least one owned database with valid retention (1-35 days) and backup storage type."
  }
}
variable "monitoring" {
  type = object({ log_analytics_workspace_id = string, diagnostics_owner = string })
  validation {
    condition     = contains(["terraform", "policy"], var.monitoring.diagnostics_owner)
    error_message = "Select exactly one diagnostics writer: terraform or policy."
  }
}

variable "subscription_id" {
  description = "Explicit deployment subscription, not inferred from CLI defaults."
  type        = string
}
variable "deployment_tenant_id" {
  type = string
}
