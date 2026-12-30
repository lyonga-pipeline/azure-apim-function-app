variable "tenant_id" {
  description = "Approved tenant for the central execution identity and all target subscriptions."
  type        = string
  default     = null
}

variable "allowed_subscription_ids" {
  description = "Explicit subscription allowlist. Full target IDs still determine each ARM request scope."
  type        = set(string)
  default     = []
  nullable    = false
  validation {
    condition     = alltrue([for id in var.allowed_subscription_ids : can(regex("(?i)^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", id))])
    error_message = "Allowed subscriptions must be UUIDs."
  }
}

variable "producers" {
  description = "Approved HCP workspace readers, keyed once per existing table owner; only public outputs are read."
  type        = map(object({ organization = string, workspace = string }))
  default     = {}
  nullable    = false
  validation {
    condition     = alltrue([for p in values(var.producers) : trimspace(p.organization) != "" && trimspace(p.workspace) != ""])
    error_message = "Each producer needs an organization and workspace name."
  }
}

variable "route_tables" {
  description = "Approved existing tables. Use producer_key/output_key to read route_table_ids, or a full resource_id for an external owner. An optional ID alongside a producer is a checked pin. Removing keys is teardown, not suspension."
  type = map(object({
    role                        = string
    subscription_id             = string
    producer_key                = optional(string)
    output_key                  = optional(string)
    resource_id                 = optional(string)
    route_sets                  = set(string)
    ownership_handoff_confirmed = optional(bool, false)
  }))
  default  = {}
  nullable = false
  validation {
    condition = alltrue([for key, table in var.route_tables :
      can(regex("^[a-zA-Z0-9_-]+$", key)) && contains(["hub", "spoke"], table.role) &&
      can(regex("(?i)^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", table.subscription_id)) &&
      ((table.producer_key != null && table.output_key != null) || (table.producer_key == null && table.output_key == null && table.resource_id != null))
    ])
    error_message = "Use stable alphanumeric/underscore/hyphen table keys, hub/spoke roles, subscription UUIDs, and either a producer_key/output_key pair or an explicit resource_id."
  }
  validation {
    condition     = alltrue([for table in values(var.route_tables) : table.producer_key == null ? true : contains(keys(var.producers), table.producer_key)])
    error_message = "Every table producer_key must select an explicitly approved producers entry."
  }
}

variable "next_hops" {
  description = "Named verified IPv4 appliance/LB frontend addresses, shared by route sets (not health or forwarding evidence)."
  type        = map(string)
  default     = {}
  nullable    = false
  validation {
    condition     = alltrue([for ip in values(var.next_hops) : can(cidrnetmask("${ip}/32"))])
    error_message = "Named next hops must be IPv4 addresses."
  }
}

variable "route_sets" {
  description = "Reusable route maps, selected by tables. Route keys default to Azure names; optional name preserves existing names during import. Set keys/route keys are stable state identities."
  type = map(map(object({
    name                   = optional(string)
    address_prefix         = string
    next_hop_type          = string
    next_hop_in_ip_address = optional(string)
    next_hop_key           = optional(string)
  })))
  default  = {}
  nullable = false
  validation {
    condition = alltrue(flatten([for set_key, routes in var.route_sets : [for key, route in routes :
      can(regex("^[a-zA-Z0-9_-]+$", set_key)) && can(regex("^[a-zA-Z0-9_-]+$", key)) &&
      can(regex("^[a-zA-Z0-9]([a-zA-Z0-9_.-]{0,78}[a-zA-Z0-9_])?$", coalesce(route.name, key))) &&
      contains(["VirtualAppliance", "VirtualNetworkGateway", "Internet", "VnetLocal", "None"], route.next_hop_type)
    ]]))
    error_message = "Use stable set/route keys, Azure route names (1-80 characters), and one of the five supported next-hop types."
  }
  validation {
    condition = alltrue(flatten([for routes in values(var.route_sets) : [for route in values(routes) :
      (route.next_hop_type == "VirtualAppliance" ?
        ((route.next_hop_in_ip_address != null) != (route.next_hop_key != null)) :
      (route.next_hop_in_ip_address == null && route.next_hop_key == null)) &&
      (route.next_hop_in_ip_address == null ? true : can(cidrnetmask("${route.next_hop_in_ip_address}/32")))
    ]]))
    error_message = "VirtualAppliance requires exactly one IPv4 next-hop IP or named next_hop_key; all other hop types must omit both."
  }
  validation {
    condition = alltrue(flatten([for routes in values(var.route_sets) : [for route in values(routes) :
      can(cidrhost(route.address_prefix, 0)) ?
      try(split("/", route.address_prefix)[0] == cidrhost(route.address_prefix, 0), false) :
      can(regex("^[A-Za-z][A-Za-z0-9]*(\\.[A-Za-z0-9]+)*$", route.address_prefix))
    ]]))
    error_message = "Destinations must be canonical network CIDRs or Azure service-tag identifiers. Tag availability and service-specific restrictions need Azure/network validation."
  }
}

variable "deployment_controls" {
  description = "Recorded approvals, not a replacement for protected plan review or a cross-workspace network gate."
  type = object({
    approval_reference           = string
    exclusive_ownership_verified = bool
    shared_network_gate_verified = bool
  })
  default = { approval_reference = "", exclusive_ownership_verified = false, shared_network_gate_verified = false }
}
