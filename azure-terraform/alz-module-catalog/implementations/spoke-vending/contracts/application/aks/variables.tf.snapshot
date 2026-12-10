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

variable "cluster" {
  type = object({
    name                    = string
    dns_prefix              = string
    kubernetes_version      = string
    identity_id             = string
    kubelet_identity        = object({ id = string, client_id = string, object_id = string })
    private_dns_zone_id     = string
    admin_group_object_ids  = list(string)
    tenant_id               = string
    node_subnet_id          = string
    system_vm_size          = optional(string, "Standard_D4s_v5")
    system_node_count       = optional(number, 3)
    zones                   = optional(list(string), ["1", "2", "3"])
    service_cidr            = string
    pod_cidr                = string
    dns_service_ip          = string
    node_os_upgrade_channel = optional(string, "NodeImage")
    node_os_maintenance = object({
      day_of_week = optional(string, "Sunday")
      start_time  = optional(string, "02:00")
      utc_offset  = optional(string, "+00:00")
      duration    = optional(number, 4)
    })
  })
  validation {
    condition     = var.cluster.system_node_count >= 3 && length(distinct(var.cluster.zones)) >= 2 && length(var.cluster.admin_group_object_ids) > 0 && can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+$", var.cluster.kubernetes_version)) && contains(["NodeImage", "SecurityPatch"], var.cluster.node_os_upgrade_channel)
    error_message = "Use a pinned Kubernetes patch version, >=3 system nodes, >=2 zones, approved admin groups and a supported managed node upgrade channel."
  }
}
variable "user_pools" {
  type = map(object({
    name        = string
    vm_size     = string
    node_count  = optional(number, 3)
    subnet_id   = string
    zones       = optional(list(string), ["1", "2", "3"])
    node_labels = optional(map(string), {})
    node_taints = optional(list(string), [])
  }))
  validation {
    condition     = length(var.user_pools) > 0 && alltrue([for p in values(var.user_pools) : p.node_count >= 2 && length(distinct(p.zones)) >= 2])
    error_message = "Declare at least one user pool with >=2 nodes across >=2 zones."
  }
}
