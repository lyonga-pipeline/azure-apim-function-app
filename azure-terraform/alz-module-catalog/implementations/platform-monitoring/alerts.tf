locals {
  prefix          = "${var.environment}-platform"
  severity_routes = { "0" = "page", "1" = "page", "2" = "ticket", "3" = "digest" }
  pipeline_alerts = {
    workspace_silent = {
      name        = "${local.prefix}-workspace-silent", severity = 0, evaluation_frequency = "PT5M", window_duration = "PT30M"
      description = "No records from expected platform tables for 15 minutes. A separate external canary must cover query/control-plane failure."
      query       = <<-KQL
        union isfuzzy=true Heartbeat, Perf, Event, Syslog, SecurityEvent, AzureActivity, CommonSecurityLog
        | where TimeGenerated > ago(15m)
        | summarize Records=count()
        | where Records == 0
      KQL
    }
    ingestion_delay = {
      name        = "${local.prefix}-ingestion-delay", severity = 2, evaluation_frequency = "PT5M", window_duration = "PT30M"
      description = "Platform telemetry p95 ingestion delay exceeds 15 minutes."
      query       = <<-KQL
        union isfuzzy=true Heartbeat, Perf, Event, Syslog, SecurityEvent, AzureActivity, CommonSecurityLog
        | where ingestion_time() > ago(15m)
        | extend DelayMinutes=datetime_diff('second', ingestion_time(), TimeGenerated) / 60.0
        | summarize DelayP95=percentile(DelayMinutes,95)
        | where DelayP95 > 15
      KQL
    }
    data_spike = {
      name        = "${local.prefix}-data-spike", severity = 2, evaluation_frequency = "PT30M", window_duration = "P2D"
      description = "Billable ingestion in the last 30 minutes exceeds the previous 47.5-hour average by 25%; tune after 30 days."
      query       = <<-KQL
        union isfuzzy=true Heartbeat, Perf, Event, Syslog, SecurityEvent, AzureActivity, CommonSecurityLog
        | where TimeGenerated > ago(48h)
        | summarize Current=sumif(_BilledSize, TimeGenerated > ago(30m)), Baseline=sumif(_BilledSize, TimeGenerated <= ago(30m)) / 95.0
        | where Baseline > 0 and Current > Baseline * 1.25
      KQL
    }
    data_drop = {
      name        = "${local.prefix}-data-drop", severity = 2, evaluation_frequency = "PT30M", window_duration = "P2D"
      description = "Billable ingestion in the last 30 minutes falls below the previous 47.5-hour average by 25%; tune after 30 days."
      query       = <<-KQL
        union isfuzzy=true Heartbeat, Perf, Event, Syslog, SecurityEvent, AzureActivity, CommonSecurityLog
        | where TimeGenerated > ago(48h)
        | summarize Current=sumif(_BilledSize, TimeGenerated > ago(30m)), Baseline=sumif(_BilledSize, TimeGenerated <= ago(30m)) / 95.0
        | where Baseline > 0 and Current < Baseline * 0.75
      KQL
    }
  }
  connector_alerts = { for key, source in var.connector_expectations : "connector-${key}" => {
    name        = "${local.prefix}-${key}-silent", severity = 1, evaluation_frequency = "PT5M", window_duration = "PT2H"
    description = "Expected source ${key} silent. Confirm the source is active, not merely that its connector resource exists."
    query       = <<-KQL
      ${source.table}
      | where TimeGenerated > ago(${source.silence_minutes}m)
      ${source.field == null ? "" : "| where tostring(${source.field}) == ${jsonencode(source.value)}"}
      | summarize Records=count()
      | where Records == 0
    KQL
  } }
  heartbeat_alerts = { for key, vm in var.agents : "heartbeat-${key}" => {
    name        = "${local.prefix}-${key}-heartbeat", severity = 1, evaluation_frequency = "PT1M", window_duration = "PT10M"
    description = "No AMA heartbeat for this enrolled VM for five minutes."
    query       = <<-KQL
      Heartbeat
      | where TimeGenerated > ago(5m) and tolower(_ResourceId) == ${jsonencode(lower(vm.virtual_machine_id))}
      | summarize Records=count()
      | where Records == 0
    KQL
  } }
  guest_alerts = merge({}, [for key, vm in var.agents : {
    "memory-${key}" = {
      name        = "${local.prefix}-${key}-memory", severity = 2, evaluation_frequency = "PT5M", window_duration = "PT15M"
      description = "Guest memory utilization exceeds 90% averaged over 15 minutes."
      query       = <<-KQL
        Perf
        | where TimeGenerated > ago(15m) and tolower(_ResourceId) == ${jsonencode(lower(vm.virtual_machine_id))}
        | where ObjectName == "Memory" and CounterName == ${jsonencode(vm.os_type == "Windows" ? "Available MBytes" : "% Used Memory")}
        | summarize Measured=avg(CounterValue)
        | extend Used=${vm.os_type == "Windows" ? "100.0 * (1.0 - Measured / ${coalesce(vm.memory_capacity_mb, 1)})" : "Measured"}
        | where Used > 90
      KQL
    }
    "disk-${key}" = {
      name        = "${local.prefix}-${key}-disk", severity = 2, evaluation_frequency = "PT5M", window_duration = "PT15M"
      description = "A guest disk has less than 15% free space averaged over 15 minutes. Includes NTDS volumes if present in Perf."
      query       = <<-KQL
        Perf
        | where TimeGenerated > ago(15m) and tolower(_ResourceId) == ${jsonencode(lower(vm.virtual_machine_id))}
        | where ObjectName in ("LogicalDisk", "Logical Disk") and CounterName == "% Free Space" and InstanceName != "_Total"
        | summarize Free=avg(CounterValue) by Computer, InstanceName
        | where Free < 15
      KQL
    }
  }]...)
  sentinel_alerts = var.enable_sentinel_health_alerts ? {
    playbook_failure = {
      name        = "${local.prefix}-playbook-failure", severity = 2, evaluation_frequency = "PT5M", window_duration = "PT30M"
      description = "Sentinel automation/playbook health failure. Enable Sentinel health before activation."
      query       = "SentinelHealth | where TimeGenerated > ago(15m) | where SentinelResourceType has_any ('Automation', 'Playbook') and Status =~ 'Failure'"
    }
  } : {}
  log_alerts = { for key, alert in merge(var.manage_workspace_alerts ? local.pipeline_alerts : {}, local.connector_alerts, local.heartbeat_alerts, local.guest_alerts, local.dc_alerts, local.sentinel_alerts, var.additional_log_alerts) : key => merge({
    aggregation = "Count", metric_measure_column = null, operator = "GreaterThan", threshold = 0, dimensions = {}, enabled = var.enable_alerts
  }, alert, { enabled = var.enable_alerts }) }
  vm_metrics = merge({}, [for key, vm in var.agents : {
    "cpu-${key}" = {
      name                 = "${local.prefix}-${key}-cpu", scopes = toset([vm.virtual_machine_id]), metric_namespace = "Microsoft.Compute/virtualMachines", metric_name = "Percentage CPU"
      aggregation          = "Average", operator = "GreaterThan", threshold = 85, severity = 2, frequency = "PT5M", window_size = "PT15M"
      target_resource_type = null, target_resource_location = null, dimensions = {}
    }
    "availability-${key}" = {
      name                 = "${local.prefix}-${key}-availability", scopes = toset([vm.virtual_machine_id]), metric_namespace = "Microsoft.Compute/virtualMachines", metric_name = "VmAvailabilityMetric"
      aggregation          = "Average", operator = "LessThan", threshold = 1, severity = 1, frequency = "PT1M", window_size = "PT5M"
      target_resource_type = null, target_resource_location = null, dimensions = {}
    }
  }]...)
  connection_metrics = { for key, path in var.connection_paths : "path-${key}" => {
    name                 = "${local.prefix}-${key}-path-failure", scopes = toset([module.network_paths.connection_monitor_ids[key]])
    metric_namespace     = "Microsoft.Network/networkWatchers/connectionMonitors", metric_name = "ChecksFailedPercent"
    aggregation          = "Average", operator = "GreaterThan", threshold = path.maximum_failed_percent, severity = 1, frequency = "PT1M", window_size = "PT5M"
    target_resource_type = null, target_resource_location = null, dimensions = {}
  } }
  workspace_metrics = var.manage_workspace_alerts ? {
    ingestion_volume = {
      name                 = "${local.prefix}-native-ingestion-stopped", scopes = toset([data.azurerm_log_analytics_workspace.destination.id]), metric_namespace = "Microsoft.OperationalInsights/workspaces", metric_name = "Ingestion Volume"
      aggregation          = "Count", operator = "LessThan", threshold = 1, severity = 0, frequency = "PT5M", window_size = "PT15M"
      target_resource_type = null, target_resource_location = null, dimensions = {}
    }
    ingestion_time = {
      name                 = "${local.prefix}-native-ingestion-delay", scopes = toset([data.azurerm_log_analytics_workspace.destination.id]), metric_namespace = "Microsoft.OperationalInsights/workspaces", metric_name = "Ingestion Time"
      aggregation          = "Average", operator = "GreaterThan", threshold = 900, severity = 2, frequency = "PT5M", window_size = "PT15M"
      target_resource_type = null, target_resource_location = null, dimensions = {}
    }
    query_availability = {
      name                 = "${local.prefix}-query-availability", scopes = toset([data.azurerm_log_analytics_workspace.destination.id]), metric_namespace = "Microsoft.OperationalInsights/workspaces", metric_name = "AvailabilityRate_Query"
      aggregation          = "Average", operator = "LessThan", threshold = 95, severity = 2, frequency = "PT5M", window_size = "PT15M"
      target_resource_type = null, target_resource_location = null, dimensions = {}
    }
  } : {}
  metric_alerts = merge(local.vm_metrics, local.connection_metrics, local.workspace_metrics, local.platform_profile_alerts, var.metric_alerts)
}

resource "terraform_data" "alert_names" {
  lifecycle {
    precondition {
      condition     = length(distinct([for alert in values(local.metric_alerts) : lower(alert.name)])) == length(local.metric_alerts) && length(distinct([for alert in values(local.log_alerts) : lower(alert.name)])) == length(local.log_alerts)
      error_message = "Alert names must be unique within each resource type, including custom and generated baselines."
    }
  }
}

module "alerts" {
  for_each                   = local.severity_routes
  source                     = "../../patterns/terraform-azurerm-compeer-platform-observability"
  resource_group_name        = var.resource_group_name
  location                   = var.location
  log_analytics_workspace_id = data.azurerm_log_analytics_workspace.destination.id
  action_group_ids           = [azurerm_monitor_action_group.route[each.value].id]
  log_alerts                 = { for key, alert in local.log_alerts : key => alert if var.telemetry_validated && alert.severity == tonumber(each.key) }
  tags                       = var.tags
  depends_on                 = [azurerm_resource_group.monitoring, terraform_data.deployment_contract, terraform_data.alert_names]
}

# Keep native alerts in state when disabled; pausing notification must not delete resources.
module "native_metric_alerts" {
  for_each                 = local.metric_alerts
  source                   = "../../modules/terraform-azurerm-compeer-monitor-metric-alert"
  name                     = each.value.name
  resource_group_name      = var.resource_group_name
  scopes                   = each.value.scopes
  target_resource_type     = each.value.target_resource_type
  target_resource_location = each.value.target_resource_location
  severity                 = each.value.severity
  frequency                = each.value.frequency
  window_size              = each.value.window_size
  enabled                  = var.enable_alerts
  criteria = { baseline = {
    metric_namespace       = each.value.metric_namespace
    metric_name            = each.value.metric_name
    aggregation            = each.value.aggregation
    operator               = each.value.operator
    threshold              = each.value.threshold
    dimensions             = each.value.dimensions
    skip_metric_validation = false
  } }
  actions    = { route = { action_group_id = azurerm_monitor_action_group.route[local.severity_routes[tostring(each.value.severity)]].id } }
  tags       = var.tags
  depends_on = [azurerm_resource_group.monitoring, terraform_data.deployment_contract, terraform_data.alert_names]
}

resource "azurerm_monitor_activity_log_alert" "service_health" {
  name                = "${local.prefix}-service-health"
  resource_group_name = var.resource_group_name
  location            = "global"
  scopes              = ["/subscriptions/${var.subscription_id}"]
  enabled             = var.enable_alerts
  criteria {
    category = "ServiceHealth"
    service_health {
      events    = ["Incident", "Security"]
      locations = ["Central US", "East US 2", "Global"]
    }
  }
  action { action_group_id = azurerm_monitor_action_group.route["ticket"].id }
  tags = var.tags
}

resource "azurerm_monitor_activity_log_alert" "resource_health" {
  name                = "${local.prefix}-resource-health"
  resource_group_name = var.resource_group_name
  location            = "global"
  scopes              = ["/subscriptions/${var.subscription_id}"]
  enabled             = var.enable_alerts
  criteria {
    category = "ResourceHealth"
    resource_health {
      current = ["Degraded", "Unavailable"]
    }
  }
  action { action_group_id = azurerm_monitor_action_group.route["ticket"].id }
  tags = var.tags
}
