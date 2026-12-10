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

variable "account" {
  type = object({
    name              = string
    regions           = list(object({ location = string, zone_redundant = optional(bool, true) }))
    consistency_level = optional(string, "Session")
    backup_tier       = optional(string, "Continuous30Days")
    private_endpoint  = object({ name = string, subnet_id = string, private_dns_zone_id = string })
  })
  validation {
    condition     = length(var.account.regions) > 0 && length(distinct([for r in var.account.regions : r.location])) == length(var.account.regions) && contains(["Session", "Eventual", "ConsistentPrefix"], var.account.consistency_level) && contains(["Continuous7Days", "Continuous30Days"], var.account.backup_tier)
    error_message = "Provide unique ordered regions, supported consistency and continuous backup retention."
  }
}
variable "databases" {
  type = map(object({
    name           = string
    max_throughput = optional(number, 4000)
    containers = map(object({
      name                = string
      partition_key_paths = list(string)
      default_ttl         = optional(number, -1)
    }))
  }))
  default = {}
  validation {
    condition     = alltrue([for d in values(var.databases) : d.max_throughput >= 1000 && d.max_throughput % 1000 == 0 && alltrue([for c in values(d.containers) : length(c.partition_key_paths) > 0 && length(c.partition_key_paths) <= 3])])
    error_message = "Database autoscale throughput must be a multiple of 1000; containers need 1-3 partition paths."
  }
}
variable "access" {
  type    = map(object({ principal_id = string, role = string }))
  default = {}
  validation {
    condition     = alltrue([for a in values(var.access) : contains(["reader", "contributor"], a.role)])
    error_message = "Choose the Cosmos SQL data-plane reader or contributor role."
  }
}
