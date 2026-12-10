locals {
  workbook_queries = {
    platform_health = {
      title = "Platform health overview"
      panels = {
        "VM heartbeat"           = "Heartbeat | summarize LastSeen=max(TimeGenerated) by Computer, _ResourceId | extend Healthy=LastSeen > ago(5m)"
        "Platform health events" = "AzureActivity | where CategoryValue in ('ResourceHealth', 'ServiceHealth') | project TimeGenerated, CategoryValue, ResourceId, ActivityStatusValue"
        "Native platform health" = "AzureMetrics | where MetricName in ('VmAvailabilityMetric','DipAvailability','VipAvailability','BgpAvailability','ArpAvailability') | summarize Health=min(Average) by ResourceId,MetricName,bin(TimeGenerated,5m)"
      }
    }
    identity = {
      title = "Identity and domain controllers"
      panels = {
        "Authentication and lockouts" = "SecurityEvent | where EventID in (4625,4740,4768,4769,4776) | summarize Events=count() by EventID, bin(TimeGenerated, 15m)"
        "Directory service errors"    = "Event | where EventLog == 'Directory Service' | summarize Events=count() by EventID, Computer"
        "AD and DNS probe state"      = "Event | where Source == 'Compeer.PlatformMonitoring' | summarize arg_max(TimeGenerated, *) by Computer,EventID | project TimeGenerated,Computer,EventID,RenderedDescription"
        "DNS analytical outcomes"     = "ASimDnsActivityLogs | summarize Queries=count() by EventResult,bin(TimeGenerated,15m)"
        "Guest performance"           = "Perf | where CounterName in ('% Processor Time','Available MBytes','% Free Space') | summarize Mean=avg(CounterValue) by Computer,CounterName,InstanceName,bin(TimeGenerated,15m)"
        "Entra risky sign-ins"        = "SigninLogs | where RiskLevelDuringSignIn in ('medium','high') | summarize Events=count() by RiskLevelDuringSignIn,bin(TimeGenerated,15m)"
      }
    }
    network = {
      title = "Network and connectivity"
      panels = {
        "Traffic analytics"    = "NTANetAnalytics | summarize Records=count() by bin(TimeGenerated, 15m)"
        "Connection tests"     = "NWConnectionMonitorTestResult | take 100"
        "ExpressRoute metrics" = "AzureMetrics | where MetricName in ('BgpAvailability','ArpAvailability','BitsInPerSecond','BitsOutPerSecond') | summarize Mean=avg(Average) by ResourceId,MetricName,bin(TimeGenerated,5m)"
        "DDoS attack state"    = "AzureMetrics | where MetricName == 'IfUnderDDoSAttack' | summarize Attack=max(Maximum) by ResourceId,bin(TimeGenerated,5m)"
        "DNS activity"         = "ASimDnsActivityLogs | summarize Queries=count() by EventResult,bin(TimeGenerated,15m)"
      }
    }
    firewall = {
      title = "Firewall Palo Alto"
      panels = {
        "Forwarding continuity"       = "CommonSecurityLog | summarize LastSeen=max(TimeGenerated), Events=count() by Computer, DeviceVendor, DeviceProduct"
        "Firewall actions"            = "CommonSecurityLog | summarize Events=count() by DeviceAction, Activity"
        "Firewall threats"            = "CommonSecurityLog | where DeviceVendor has 'Palo Alto' and LogSeverity in~ ('high','critical') | summarize Events=count() by Activity,LogSeverity"
        "VM and load-balancer health" = "AzureMetrics | where MetricName in ('VmAvailabilityMetric','Percentage CPU','DipAvailability','VipAvailability') | summarize Mean=avg(Average) by ResourceId,MetricName,bin(TimeGenerated,5m)"
        "Forwarding lag"              = "CommonSecurityLog | extend LagSeconds=datetime_diff('second',ingestion_time(),TimeGenerated) | summarize P95Lag=percentile(LagSeconds,95) by Computer,bin(TimeGenerated,15m)"
      }
    }
    cloudflare = {
      title = "Cloudflare edge"
      panels = {
        "Cloudflare delivery"     = "Cloudflare_CL | summarize Events=count() by bin(TimeGenerated, 15m)"
        "Connector Windows hosts" = "Heartbeat | where Computer has 'cft' or Computer has 'cf-connector' | summarize LastSeen=max(TimeGenerated) by Computer"
      }
    }
    security = {
      title = "Security posture and compliance"
      panels = {
        "Incidents"                = "SecurityIncident | summarize Incidents=dcount(IncidentNumber) by Severity, Status"
        "Control plane changes"    = "AzureActivity | where OperationNameValue has_any ('POLICYASSIGNMENTS', 'DIAGNOSTICSETTINGS', 'LOCKS') | project TimeGenerated, OperationNameValue, Caller, ActivityStatusValue"
        "Key Vault audit activity" = "AZKVAuditLogs | summarize Operations=count() by OperationName,ResultType,bin(TimeGenerated,15m)"
        "Defender recommendations" = "SecurityRecommendation | take 100"
        "Incident resolution"      = "SecurityIncident | summarize arg_max(TimeGenerated,*) by IncidentNumber | where Status == 'Closed' | summarize MeanResolutionMinutes=avg(datetime_diff('minute',ClosedTime,CreatedTime)) by Severity"
      }
    }
    pipeline = {
      title = "Observability pipeline and cost"
      panels = {
        "Ingestion volume"       = "Usage | where IsBillable == true | summarize GB=sum(Quantity)/1000 by DataType, bin(TimeGenerated, 1d)"
        "Query performance"      = "LAQueryLogs | summarize Queries=count(), MeanDurationMs=avg(DurationMs) by bin(TimeGenerated, 15m)"
        "Sentinel health"        = "SentinelHealth | summarize Events=count() by Status, SentinelResourceType"
        "Query response SLO"     = "LAQueryLogs | summarize P95Seconds=percentile(DurationMs,95)/1000.0 by bin(TimeGenerated,15m)"
        "Platform ingestion lag" = "union isfuzzy=true Heartbeat,Perf,Event,Syslog,SecurityEvent | extend LagMinutes=datetime_diff('second',ingestion_time(),TimeGenerated)/60.0 | summarize P95Minutes=percentile(LagMinutes,95) by Type,bin(TimeGenerated,15m)"
      }
    }
  }
}

resource "azurerm_application_insights_workbook" "platform" {
  for_each            = local.workbook_queries
  name                = uuidv5("url", "${var.subscription_id}/${var.environment}/${var.location}/platform-monitoring/${each.key}")
  display_name        = each.value.title
  resource_group_name = var.resource_group_name
  location            = var.location
  source_id           = lower(data.azurerm_log_analytics_workspace.destination.id)
  data_json = jsonencode({
    version = "Notebook/1.0"
    items = [for title, query in each.value.panels : {
      type = 3
      name = title
      content = {
        version                 = "KqlItem/1.0", title = title, query = lookup(var.workbook_query_overrides, "${each.key}/${title}", query)
        queryType               = 0, resourceType = "microsoft.operationalinsights/workspaces"
        crossComponentResources = [data.azurerm_log_analytics_workspace.destination.id]
        timeContext             = { durationMs = 86400000 }
      }
    }]
    isLocked = false
  })
  tags       = var.tags
  depends_on = [azurerm_resource_group.monitoring, terraform_data.deployment_contract]
}
