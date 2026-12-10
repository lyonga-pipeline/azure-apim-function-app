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

variable "service" {
  type = object({
    name                 = string
    publisher_name       = string
    publisher_email      = string
    capacity             = optional(number, 2)
    zones                = optional(list(string), ["1", "2"])
    subnet_id            = string
    identity_id          = string
    public_ip_address_id = optional(string)
  })
  validation {
    condition     = var.service.capacity >= 2 && var.service.capacity == floor(var.service.capacity) && length(distinct(var.service.zones)) >= 2 && var.service.capacity % length(var.service.zones) == 0
    error_message = "Classic Premium requires at least two zones and capacity divisible by zone count."
  }
}
