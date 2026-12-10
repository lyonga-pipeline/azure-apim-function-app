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

variable "server" {
  type = object({
    name                         = string
    version                      = string
    sku_name                     = string
    storage_mb                   = optional(number, 32768)
    delegated_subnet_id          = string
    private_dns_zone_id          = string
    tenant_id                    = string
    administrator_object_id      = string
    administrator_name           = string
    administrator_type           = optional(string, "Group")
    primary_zone                 = string
    standby_zone                 = string
    backup_retention_days        = optional(number, 35)
    geo_redundant_backup_enabled = optional(bool, true)
    maintenance                  = object({ day_of_week = number, start_hour = number, start_minute = optional(number, 0) })
  })
  validation {
    condition     = var.server.primary_zone != var.server.standby_zone && var.server.backup_retention_days >= 7 && var.server.backup_retention_days <= 35 && startswith(var.server.sku_name, "GP_") && contains(["User", "Group", "ServicePrincipal"], var.server.administrator_type)
    error_message = "Use General Purpose, distinct HA zones, 7-35 day retention and a valid Entra administrator type."
  }
}
variable "databases" {
  type    = map(object({ name = string, charset = optional(string, "UTF8"), collation = optional(string, "en_US.utf8") }))
  default = {}
}
