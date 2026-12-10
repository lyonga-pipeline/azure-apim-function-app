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
variable "namespace" {
  description = "Premium is required for the private endpoint baseline. Reused namespace remains externally owned."
  type = object({
    mode                         = string
    name                         = string
    existing_resource_group_name = optional(string)
    existing_owner               = optional(string)
    capacity                     = optional(number, 1)
    partitions                   = optional(number, 1)
    private_endpoint             = optional(object({ name = string, subnet_id = string, private_dns_zone_id = string }))
  })
  validation {
    condition = var.namespace.mode == "create" ? (
      var.namespace.private_endpoint != null && var.namespace.existing_resource_group_name == null && var.namespace.existing_owner == null
      ) : (var.namespace.mode == "existing" && var.namespace.private_endpoint == null &&
    try(trimspace(var.namespace.existing_resource_group_name) != "" && trimspace(var.namespace.existing_owner) != "", false))
    error_message = "Create requires an endpoint; existing requires its resource group and owner, without endpoint creation."
  }
  validation {
    condition     = contains([1, 2, 4], var.namespace.partitions) && contains([1, 2, 4, 8, 16], var.namespace.capacity) && var.namespace.capacity >= var.namespace.partitions
    error_message = "Select supported partition/capacity values and capacity at least the partition count."
  }
}
variable "queues" {
  type = map(object({
    name                                    = string
    max_delivery_count                      = optional(number, 10)
    lock_duration                           = optional(string, "PT1M")
    default_message_ttl                     = optional(string, "P14D")
    duplicate_detection_history_time_window = optional(string, "PT10M")
    requires_session                        = optional(bool, false)
  }))
  default = {}
}
variable "topics" {
  type = map(object({
    name                = string
    default_message_ttl = optional(string, "P14D")
  }))
  default = {}
}
variable "subscriptions" {
  type = map(object({
    name               = string
    topic_key          = string
    max_delivery_count = optional(number, 10)
    requires_session   = optional(bool, false)
    sql_filter         = optional(string)
  }))
  default = {}
}
variable "access" {
  description = "Optional entity/namespace RBAC. This state must be the sole assignment owner."
  type = map(object({
    principal_id = string
    role         = string
    queue_key    = optional(string)
    topic_key    = optional(string)
  }))
  default = {}
  validation {
    condition = alltrue([for v in values(var.access) :
      contains(["Azure Service Bus Data Sender", "Azure Service Bus Data Receiver"], v.role) &&
      !(v.queue_key != null && v.topic_key != null)
    ])
    error_message = "Use Sender or Receiver and at most one queue or topic scope."
  }
}
variable "monitoring" {
  type = object({ log_analytics_workspace_id = string, diagnostics_owner = string })
  validation {
    condition     = contains(["terraform", "policy"], var.monitoring.diagnostics_owner)
    error_message = "Select terraform or policy as diagnostics writer."
  }
}

variable "subscription_id" {
  description = "Explicit deployment subscription, not inferred from CLI defaults."
  type        = string
}
variable "deployment_tenant_id" {
  type = string
}
