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
