locals {
  profiles         = toset([for agent in values(var.agents) : agent.profile])
  windows_counters = ["\\Processor(_Total)\\% Processor Time", "\\Memory\\Available MBytes", "\\LogicalDisk(*)\\% Free Space", "\\Network Interface(*)\\Bytes Total/sec"]
  linux_counters   = ["Processor(*)\\% Processor Time", "Memory(*)\\% Used Memory", "Logical Disk(*)\\% Free Space", "Network(*)\\Total Bytes Transmitted", "Network(*)\\Total Bytes Received"]
}

data "azurerm_monitor_data_collection_rule" "windows_events" {
  provider            = azurerm.workspace
  count               = var.existing_windows_event_dcr == null ? 0 : 1
  name                = var.existing_windows_event_dcr.name
  resource_group_name = var.existing_windows_event_dcr.resource_group_name
}

resource "terraform_data" "windows_event_contract" {
  count = var.existing_windows_event_dcr == null ? 0 : 1
  lifecycle {
    precondition {
      condition = var.existing_windows_event_dcr.configuration_reviewed && alltrue([
        for destination in data.azurerm_monitor_data_collection_rule.windows_events[0].destinations[0].log_analytics :
        lower(destination.workspace_resource_id) == lower(data.azurerm_log_analytics_workspace.destination.id)
      ]) && length(data.azurerm_monitor_data_collection_rule.windows_events[0].destinations[0].log_analytics) > 0
      error_message = "Review the central Windows DCR and ensure its Log Analytics destinations use the selected central LAW. Change the DCR in its owning state, not here."
    }
    precondition {
      condition = alltrue([for table in var.existing_windows_event_dcr.expected_tables :
        contains(flatten([for flow in data.azurerm_monitor_data_collection_rule.windows_events[0].data_flow : flow.streams]), "Microsoft-${table}")
      ])
      error_message = "External DCR must contain the declared Event/SecurityEvent streams; confirm transformations and destinations with its owner."
    }
    precondition {
      condition     = !contains(flatten([for flow in data.azurerm_monitor_data_collection_rule.windows_events[0].data_flow : flow.streams]), "Microsoft-Perf")
      error_message = "The external Windows DCR already collects Perf. Split ownership or remove that overlap in its owning configuration before adding local performance collection."
    }
  }
}

resource "azurerm_monitor_data_collection_rule_association" "windows_events" {
  for_each = { for key, vm in var.agents : key => vm
    if contains(["windows", "domain_controller"], vm.profile) && try(var.existing_windows_event_dcr.manage_associations, false)
  }
  name                    = "central-windows-events"
  target_resource_id      = each.value.virtual_machine_id
  data_collection_rule_id = data.azurerm_monitor_data_collection_rule.windows_events[0].id
  depends_on              = [terraform_data.windows_event_contract, azurerm_virtual_machine_extension.ama]
}

resource "azurerm_monitor_data_collection_rule" "profile" {
  for_each                    = local.profiles
  name                        = "${var.environment}-${each.key}-platform-dcr"
  resource_group_name         = var.resource_group_name
  location                    = var.location
  kind                        = contains(["windows", "domain_controller"], each.key) ? "Windows" : "Linux"
  data_collection_endpoint_id = var.data_collection_endpoint_id
  description                 = "Approved platform ${each.key} telemetry; no Defender sensor installation or DNS normalization implied."
  destinations {
    log_analytics {
      name                  = "environment-workspace"
      workspace_resource_id = data.azurerm_log_analytics_workspace.destination.id
    }
  }
  data_sources {
    performance_counter {
      name                          = "guest-performance"
      streams                       = ["Microsoft-Perf"]
      sampling_frequency_in_seconds = 60
      counter_specifiers            = contains(["windows", "domain_controller"], each.key) ? local.windows_counters : local.linux_counters
    }
    dynamic "windows_event_log" {
      for_each = contains(["windows", "domain_controller"], each.key) && var.existing_windows_event_dcr == null ? {
        operational = { streams = ["Microsoft-Event"], queries = each.key == "domain_controller" ? var.domain_controller_event_queries : var.windows_event_queries }
        security    = { streams = ["Microsoft-SecurityEvent"], queries = local.security_queries }
      } : {}
      content {
        name           = windows_event_log.key
        streams        = windows_event_log.value.streams
        x_path_queries = windows_event_log.value.queries
      }
    }
    dynamic "syslog" {
      for_each = contains(["linux", "cef_forwarder"], each.key) ? {
        authentication = { facilities = ["auth", "authpriv"], levels = ["Info", "Notice", "Warning", "Error", "Critical", "Alert", "Emergency"], stream = "Microsoft-Syslog" }
        system         = { facilities = ["daemon", "kern", "syslog"], levels = ["Warning", "Error", "Critical", "Alert", "Emergency"], stream = "Microsoft-Syslog" }
      } : {}
      content {
        name           = syslog.key
        facility_names = syslog.value.facilities
        log_levels     = syslog.value.levels
        streams        = [syslog.value.stream]
      }
    }
    dynamic "syslog" {
      for_each = each.key == "cef_forwarder" ? [1] : []
      content {
        name           = "panorama-cef"
        facility_names = var.cef_facilities
        log_levels     = ["Debug", "Info", "Notice", "Warning", "Error", "Critical", "Alert", "Emergency"]
        streams        = ["Microsoft-CommonSecurityLog"]
      }
    }
    dynamic "windows_event_log" {
      for_each = each.key == "domain_controller" && var.dc_health_probe.enabled ? [1] : []
      content {
        name           = "dc-health-probe"
        streams        = ["Microsoft-Event"]
        x_path_queries = ["Application!*[System[Provider[@Name='Compeer.PlatformMonitoring'] and (EventID=9100 or EventID=9101 or EventID=9102 or EventID=9103 or EventID=9104)]]"]
      }
    }
    dynamic "extension" {
      for_each = each.key == "domain_controller" && var.dns_analytics.enabled ? [1] : []
      content {
        name           = "windows-dns-analytics"
        extension_name = "MicrosoftDnsAgent"
        streams        = ["Microsoft-ASimDnsActivityLogs"]
        extension_json = jsonencode({ Filters = [for filter in var.dns_analytics.filters : {
          FilterName = filter.name
          Rules      = [for rule in filter.rules : { Field = rule.field, FieldValues = rule.values }]
        }] })
      }
    }
  }
  data_flow {
    streams      = concat(["Microsoft-Perf"], contains(["windows", "domain_controller"], each.key) ? (var.existing_windows_event_dcr == null ? ["Microsoft-Event", "Microsoft-SecurityEvent"] : []) : concat(["Microsoft-Syslog"], each.key == "cef_forwarder" ? ["Microsoft-CommonSecurityLog"] : []), each.key == "domain_controller" && var.dc_health_probe.enabled && var.existing_windows_event_dcr != null ? ["Microsoft-Event"] : [], each.key == "domain_controller" && var.dns_analytics.enabled ? ["Microsoft-ASimDnsActivityLogs"] : [])
    destinations = ["environment-workspace"]
  }
  tags       = var.tags
  depends_on = [azurerm_resource_group.monitoring, terraform_data.deployment_contract]
}

resource "azurerm_virtual_machine_extension" "ama" {
  for_each                   = { for key, vm in var.agents : key => vm if vm.install_ama }
  name                       = each.value.os_type == "Windows" ? "AzureMonitorWindowsAgent" : "AzureMonitorLinuxAgent"
  virtual_machine_id         = each.value.virtual_machine_id
  publisher                  = "Microsoft.Azure.Monitor"
  type                       = each.value.os_type == "Windows" ? "AzureMonitorWindowsAgent" : "AzureMonitorLinuxAgent"
  type_handler_version       = "1.0"
  auto_upgrade_minor_version = true
  automatic_upgrade_enabled  = true
  settings = jsonencode({ authentication = { managedIdentity = each.value.user_assigned_identity_id == null ? {} : {
    "identifier-name" = "mi_res_id", "identifier-value" = each.value.user_assigned_identity_id
  } } })
  tags       = var.tags
  depends_on = [terraform_data.deployment_contract]
}

resource "azurerm_monitor_data_collection_rule_association" "vm" {
  for_each                = var.agents
  name                    = "platform-${var.environment}-${each.value.profile}"
  target_resource_id      = each.value.virtual_machine_id
  data_collection_rule_id = azurerm_monitor_data_collection_rule.profile[each.value.profile].id
  depends_on              = [azurerm_virtual_machine_extension.ama]
}

resource "azurerm_monitor_data_collection_rule_association" "endpoint" {
  for_each                    = var.manage_endpoint_associations && var.data_collection_endpoint_id != null ? var.agents : {}
  name                        = "configurationAccessEndpoint"
  target_resource_id          = each.value.virtual_machine_id
  data_collection_endpoint_id = var.data_collection_endpoint_id
  depends_on                  = [terraform_data.deployment_contract]
}

resource "azurerm_virtual_machine_extension" "network_watcher" {
  for_each                   = { for key, vm in var.agents : key => vm if vm.install_network_watcher }
  name                       = each.value.os_type == "Windows" ? "AzureNetworkWatcherExtension" : "NetworkWatcherAgentLinux"
  virtual_machine_id         = each.value.virtual_machine_id
  publisher                  = "Microsoft.Azure.NetworkWatcher"
  type                       = each.value.os_type == "Windows" ? "NetworkWatcherAgentWindows" : "NetworkWatcherAgentLinux"
  type_handler_version       = "1.4"
  auto_upgrade_minor_version = true
  automatic_upgrade_enabled  = true
  tags                       = var.tags
  depends_on                 = [azurerm_virtual_machine_extension.ama, terraform_data.deployment_contract]
}
