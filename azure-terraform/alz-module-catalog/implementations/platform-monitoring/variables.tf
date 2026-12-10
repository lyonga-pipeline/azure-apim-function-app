variable "subscription_id" { type = string }
variable "tenant_id" { type = string }
variable "environment" {
  type = string
  validation {
    condition     = contains(["prod", "nonprod"], var.environment)
    error_message = "Deploy separate states for prod and nonprod."
  }
}
variable "location" {
  type    = string
  default = "centralus"
  validation {
    condition     = contains(["centralus", "eastus2"], var.location)
    error_message = "Telemetry must remain in the approved US regions."
  }
}
variable "resource_group_name" { type = string }
variable "create_resource_group" {
  type    = bool
  default = true
}
variable "tags" {
  type = map(string)
  validation {
    condition     = alltrue([for key in ["environment", "application", "owner", "criticality_tier"] : try(length(trimspace(var.tags[key])) > 0, false)]) && try(var.tags.environment == var.environment, false)
    error_message = "Supply mandatory platform tags, including matching environment, application, owner and criticality_tier."
  }
}
variable "workspace" {
  description = "Reference the single central LAW used by Azure-native telemetry and Sentinel. Reuse it across environment states; this root never creates or adopts it."
  type = object({
    name                = string
    resource_group_name = string
    subscription_id     = string
  })
}
variable "cross_region_workspace_approved" {
  description = "Explicit data-residency/cost approval when a regional collection deployment sends to the shared LAW in another region."
  type        = bool
  default     = false
}
variable "ownership_confirmed" {
  description = "Confirm these extensions, DCRs, alerts and flow logs are not owned by another state or policy."
  type        = bool
  default     = false
}
variable "enable_alerts" {
  type    = bool
  default = false
}
variable "manage_workspace_alerts" {
  description = "True only in the central monitoring state. Satellite subscription roots set false to avoid duplicate workspace alerts."
  type        = bool
  default     = true
}
variable "alert_routes_tested" {
  type    = bool
  default = false
}
variable "telemetry_validated" {
  type    = bool
  default = false
}
variable "action_groups" {
  description = "Required routes: page (Sev0/1), ticket (Sev2), digest (Sev3). Use authenticated secure webhooks for ITSM."
  type = map(object({
    name       = string
    short_name = string
    emails     = optional(map(string), {})
    webhooks = optional(map(object({
      uri            = string
      aad_object_id  = string
      aad_tenant_id  = string
      aad_identifier = string
    })), {})
  }))
  validation {
    condition = alltrue([for key in ["page", "ticket", "digest"] : contains(keys(var.action_groups), key)]) && alltrue([for group in values(var.action_groups) :
      length(group.short_name) <= 12 && length(group.short_name) > 0 && length(group.emails) + length(group.webhooks) > 0 &&
      alltrue([for hook in values(group.webhooks) : startswith(hook.uri, "https://") && !strcontains(hook.uri, "?")])
    ])
    error_message = "Provide page/ticket/digest routes, short names <=12 characters and real receivers. Webhooks must use HTTPS/AAD, not query-string secrets."
  }
}
variable "agents" {
  description = "Existing Azure VMs only. VM owner attaches/enables managed identity; never install AMA twice."
  type = map(object({
    virtual_machine_id                 = string
    os_type                            = string
    profile                            = string
    memory_capacity_mb                 = optional(number)
    identity_ready                     = bool
    user_assigned_identity_id          = optional(string)
    install_ama                        = optional(bool, false)
    existing_ama_confirmed             = optional(bool, false)
    install_network_watcher            = optional(bool, false)
    existing_network_watcher_confirmed = optional(bool, false)
    defender_onboarding_confirmed      = optional(bool, false)
  }))
  default = {}
  validation {
    condition = length(distinct([for vm in values(var.agents) : lower(vm.virtual_machine_id)])) == length(var.agents) && alltrue([for vm in values(var.agents) :
      vm.identity_ready && (vm.install_ama || vm.existing_ama_confirmed) && vm.defender_onboarding_confirmed &&
      (vm.os_type == "Windows" ? try(vm.memory_capacity_mb >= 512, false) : true) &&
      contains(["windows", "domain_controller", "linux", "cef_forwarder"], vm.profile) &&
      (contains(["windows", "domain_controller"], vm.profile) ? vm.os_type == "Windows" : vm.os_type == "Linux") &&
      can(regex("(?i)^/subscriptions/${var.subscription_id}/resourceGroups/[^/]+/providers/Microsoft.Compute/virtualMachines/[^/]+$", vm.virtual_machine_id))
    ])
    error_message = "Each unique VM needs OS/profile, identity, AMA ownership and Defender onboarding. Windows needs actual memory_capacity_mb for physical memory alerts. Deploy per target subscription."
  }
}
variable "data_collection_endpoint_id" {
  description = "Existing regional DCE. Required when private_ingestion=true."
  type        = string
  default     = null
}
variable "private_ingestion" {
  type    = bool
  default = true
}
variable "private_link_ready" {
  description = "DCE and workspace are in AMPLS; private DNS, routing and agent access are tested."
  type        = bool
  default     = false
}
variable "manage_endpoint_associations" {
  type    = bool
  default = false
}
variable "existing_endpoint_associations_confirmed" {
  type    = bool
  default = false
}
variable "windows_event_queries" {
  type    = list(string)
  default = ["System!*[System[(Level=1 or Level=2 or Level=3)]]"]
}
variable "existing_windows_event_dcr" {
  description = "Reuse the centrally owned Windows event DCR in the workspace subscription. Never duplicate its event streams locally. Policy may own its VM associations."
  type = object({
    name                   = string
    resource_group_name    = string
    configuration_reviewed = bool
    manage_associations    = optional(bool, false)
    expected_tables        = set(string)
  })
  default = null
  validation {
    condition = var.existing_windows_event_dcr == null ? true : (
      length(var.existing_windows_event_dcr.expected_tables) > 0 &&
      alltrue([for table in var.existing_windows_event_dcr.expected_tables : contains(["Event", "SecurityEvent"], table)])
    )
    error_message = "Declare the actual Event and/or SecurityEvent tables collected by the approved external DCR."
  }
}
variable "flow_storage_exception_approved" {
  description = "Explicit network/security approval for Azure's mandatory raw VNet-flow storage, not a general log archive or Logpush destination."
  type        = bool
  default     = false
}
variable "domain_controller_event_queries" {
  type    = list(string)
  default = ["System!*[System[(Level=1 or Level=2 or Level=3)]]", "Directory Service!*[System[(Level=1 or Level=2 or Level=3)]]", "DNS Server!*[System[(Level=1 or Level=2 or Level=3)]]"]
}
variable "security_event_queries" {
  description = "Optional approved XPath override; null uses Microsoft Common event IDs plus the standard's additional Kerberos/NTLM IDs, split into bounded XPath queries."
  type        = list(string)
  default     = null
  validation {
    condition     = var.security_event_queries == null ? true : length(var.security_event_queries) > 0 && alltrue([for query in var.security_event_queries : length(trimspace(query)) > 0])
    error_message = "Supply non-empty XPath queries or null for the default Common event selection."
  }
}
variable "collection_reviewed" {
  description = "Security Ops approved XPath/facilities, volumes and no duplicate Sentinel/Policy DCR ingestion."
  type        = bool
  default     = false
}
variable "cef_facilities" {
  type    = list(string)
  default = ["local4"]
  validation {
    condition     = length(var.cef_facilities) > 0 && alltrue([for facility in var.cef_facilities : contains(["local0", "local1", "local2", "local3", "local4", "local5", "local6", "local7"], facility)])
    error_message = "Use explicit local0-local7 CEF facilities, separate from system/auth Syslog."
  }
}
variable "dns_analytics" {
  description = "AMA MicrosoftDnsAgent ASIM collection for enrolled DCs. Filters are exclusions, not inclusions."
  type = object({
    enabled                 = optional(bool, false)
    prerequisites_confirmed = optional(bool, false)
    filters                 = optional(list(object({ name = string, rules = list(object({ field = string, values = list(string) })) })), [])
  })
  default = {}
  validation {
    condition     = !var.dns_analytics.enabled || var.dns_analytics.prerequisites_confirmed
    error_message = "Confirm the Sentinel DNS solution, enabled DNS analytical channel, supported OS and ingestion volume before enabling ASIM."
  }
}
variable "dc_health_probe" {
  description = "Protected scheduled Windows probe for replication and DNS service state on enrolled DCs."
  type        = object({ enabled = optional(bool, false), execution_approved = optional(bool, false) })
  default     = {}
  validation {
    condition     = !var.dc_health_probe.enabled || var.dc_health_probe.execution_approved
    error_message = "DC probe installation requires approved SYSTEM execution and the ActiveDirectory PowerShell module."
  }
}
variable "network_watcher" {
  description = "Reuse the existing subscription/region watcher unless creation is explicitly required."
  type = object({
    name                = string
    resource_group_name = string
    create              = optional(bool, false)
  })
  default = null
}
variable "flow_storage" {
  description = "Dedicated existing StorageV2 account in this subscription/region; do not share its lifecycle policy."
  type = object({
    name                = string
    resource_group_name = string
  })
  default = null
}
variable "flow_logs" {
  type = map(object({
    name                             = string
    virtual_network_id               = string
    storage_region_reviewed          = bool
    trusted_service_access_confirmed = bool
    no_existing_flow_log_confirmed   = bool
  }))
  default = {}
  validation {
    condition = length(distinct([for log in values(var.flow_logs) : lower(log.virtual_network_id)])) == length(var.flow_logs) && alltrue([for log in values(var.flow_logs) :
      log.storage_region_reviewed && log.trusted_service_access_confirmed && log.no_existing_flow_log_confirmed &&
      can(regex("(?i)^/subscriptions/${var.subscription_id}/resourceGroups/[^/]+/providers/Microsoft.Network/virtualNetworks/[^/]+$", log.virtual_network_id))
    ])
    error_message = "Flow targets must be unique VNets in the target subscription, without an existing flow-log owner; verify storage region and trusted-service access."
  }
}
variable "flow_retention_days" {
  type    = number
  default = 90
  validation {
    condition     = var.flow_retention_days >= 1 && var.flow_retention_days <= 365
    error_message = "Raw flow retention must be 1-365 days."
  }
}
variable "connection_paths" {
  description = "Real probes: ER to onprem endpoint, SDWAN path endpoint, spoke to hub endpoint. These test reachability, not appliance BGP state."
  type = map(object({
    name                   = string
    source_agent_key       = string
    destination_address    = string
    destination_port       = number
    frequency_seconds      = optional(number, 60)
    round_trip_time_ms     = optional(number, 100)
    maximum_failed_percent = optional(number, 10)
  }))
  default = {}
}
variable "metric_alerts" {
  description = "Additional native metric alerts, e.g. ExpressRoute BGP/ARP and firewall LB probes. Metric names must be discovered on actual resource types."
  type = map(object({
    name                     = string
    scopes                   = set(string)
    metric_namespace         = string
    metric_name              = string
    aggregation              = string
    operator                 = string
    threshold                = number
    target_resource_type     = optional(string)
    target_resource_location = optional(string)
    severity                 = optional(number, 2)
    frequency                = optional(string, "PT5M")
    window_size              = optional(string, "PT15M")
    dimensions               = optional(map(object({ name = string, operator = optional(string, "Include"), values = list(string) })), {})
  }))
  default = {}
  validation {
    condition     = alltrue([for alert in values(var.metric_alerts) : contains([0, 1, 2, 3], alert.severity)])
    error_message = "Sev4 is dashboard-only, not a notifying alert."
  }
}
variable "platform_metric_profiles" {
  description = "Repeatable native baselines for actual platform resource IDs. ExpressRoute bandwidth is the provisioned circuit bandwidth, not an estimate."
  type        = map(object({ kind = string, resource_id = string, bandwidth_mbps = optional(number) }))
  default     = {}
  validation {
    condition = alltrue([for profile in values(var.platform_metric_profiles) :
      contains(["expressroute", "firewall_vm", "load_balancer", "key_vault", "logic_app", "ddos_ip"], profile.kind) &&
      can(regex("(?i)^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/", profile.resource_id)) &&
      (profile.kind == "expressroute" ? try(profile.bandwidth_mbps > 0, false) : true)
    ])
    error_message = "Select a supported resource profile and real Azure ID; ExpressRoute requires its actual positive bandwidth_mbps."
  }
}
variable "connector_expectations" {
  description = "Explicit table plus optional field/value per critical source; create separate expectations for forwarder hosts to detect loss of redundancy."
  type = map(object({
    table           = string
    field           = optional(string)
    value           = optional(string)
    silence_minutes = optional(number, 30)
  }))
  default = {}
  validation {
    condition = alltrue([for source in values(var.connector_expectations) :
      can(regex("^[A-Za-z][A-Za-z0-9_]*$", source.table)) && (source.field == null ? source.value == null : can(regex("^[A-Za-z][A-Za-z0-9_]*$", source.field)) && source.value != null) &&
      source.silence_minutes >= 5 && source.silence_minutes <= 120
    ])
    error_message = "Provide a valid KQL table/column and paired field/value, with silence threshold 5-120 minutes."
  }
}
variable "enable_sentinel_health_alerts" {
  description = "Enable only after the Sentinel owner enabled SentinelHealth and validated Logic Apps health ingestion."
  type        = bool
  default     = false
}
variable "additional_log_alerts" {
  description = "Reviewed resource-specific KQL (AD replication, DNS, Panorama, Cloudflare and policy) with explicit ownership."
  type = map(object({
    name                 = string
    description          = string
    query                = string
    severity             = number
    evaluation_frequency = optional(string, "PT5M")
    window_duration      = optional(string, "PT30M")
  }))
  default = {}
  validation {
    condition     = alltrue([for alert in values(var.additional_log_alerts) : contains([0, 1, 2, 3], alert.severity) && length(trimspace(alert.query)) > 0])
    error_message = "Additional alerts need a query and severity 0-3."
  }
}
variable "manage_table_retention" {
  type    = bool
  default = false
}
variable "retention_approved" {
  type    = bool
  default = false
}
variable "table_retention" {
  description = "Explicit opt-in existing tables; proposed 7-year periods are NOT silently imposed. Import existing Terraform ownership first."
  type = map(object({
    analytics_days = number
    total_days     = number
  }))
  default = {}
  validation {
    condition = alltrue([for retention in values(var.table_retention) :
      retention.analytics_days >= 30 && retention.analytics_days <= 730 && floor(retention.analytics_days) == retention.analytics_days &&
      retention.total_days >= retention.analytics_days && floor(retention.total_days) == retention.total_days &&
      (retention.total_days <= 730 || contains([1095, 1460, 1826, 2191, 2556, 2922, 3288, 3653, 4018, 4383], retention.total_days))
    ])
    error_message = "Analytics must be 30-730 whole days. Total must be >= analytics and <=730 days or a supported long-term value (seven years = 2556)."
  }
}
variable "workbook_query_overrides" {
  description = "Use workbook-key/panel-title to substitute the actual deployed Cloudflare/solution table schema without editing source."
  type        = map(string)
  default     = {}
}
