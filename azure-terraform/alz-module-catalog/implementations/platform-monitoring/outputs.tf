output "monitoring_contract" {
  value = {
    contract_version            = "1.0.0"
    environment                 = var.environment
    workspace_resource_id       = data.azurerm_log_analytics_workspace.destination.id
    workspace_id                = data.azurerm_log_analytics_workspace.destination.workspace_id
    data_collection_rule_ids    = { for key, rule in azurerm_monitor_data_collection_rule.profile : key => rule.id }
    windows_event_dcr_id        = try(data.azurerm_monitor_data_collection_rule.windows_events[0].id, null)
    action_group_ids            = { for key, group in azurerm_monitor_action_group.route : key => group.id }
    data_collection_endpoint_id = var.data_collection_endpoint_id
    network_watcher_id          = local.watcher_id
    flow_log_ids                = { for key, log in azurerm_network_watcher_flow_log.vnet : key => log.id }
    connection_monitor_ids      = module.network_paths.connection_monitor_ids
    log_alert_ids               = merge([for alerts in values(module.alerts) : alerts.log_alert_ids]...)
    metric_alert_ids            = { for key, alert in module.native_metric_alerts : key => alert.id }
    alerts_enabled              = var.enable_alerts
  }
}

output "validation_inventory" {
  description = "Nonsecret input for scripts/validate_monitoring.py; contains metadata only, not log records."
  value = {
    workspace_id          = data.azurerm_log_analytics_workspace.destination.workspace_id
    workspace_resource_id = data.azurerm_log_analytics_workspace.destination.id
    agents = { for key, agent in var.agents : key => {
      virtual_machine_id     = agent.virtual_machine_id
      expected_tables        = distinct(concat(contains(["windows", "domain_controller"], agent.profile) ? concat(["Heartbeat", "Perf"], var.existing_windows_event_dcr == null ? ["Event", "SecurityEvent"] : tolist(var.existing_windows_event_dcr.expected_tables), agent.profile == "domain_controller" && var.dc_health_probe.enabled ? ["Event"] : []) : concat(["Heartbeat", "Perf", "Syslog"], agent.profile == "cef_forwarder" ? ["CommonSecurityLog"] : []), agent.profile == "domain_controller" && var.dns_analytics.enabled ? ["ASimDnsActivityLogs"] : []))
      expected_perf_counters = agent.os_type == "Windows" ? ["% Processor Time", "Available MBytes", "% Free Space", "Bytes Total/sec"] : ["% Processor Time", "% Used Memory", "% Free Space", "Total Bytes Transmitted", "Total Bytes Received"]
    } }
    expected_sources       = var.connector_expectations
    flow_log_ids           = { for key, log in azurerm_network_watcher_flow_log.vnet : key => log.id }
    connection_monitor_ids = module.network_paths.connection_monitor_ids
    connection_thresholds  = { for key, path in var.connection_paths : key => path.maximum_failed_percent }
    action_group_ids       = { for key, group in azurerm_monitor_action_group.route : key => group.id }
    alert_queries          = { for key, alert in local.log_alerts : key => alert.query }
  }
}
