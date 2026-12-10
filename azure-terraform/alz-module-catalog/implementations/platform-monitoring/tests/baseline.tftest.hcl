mock_provider "azurerm" {
  mock_data "azurerm_network_watcher" {
    defaults = { id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/NetworkWatcherRG/providers/Microsoft.Network/networkWatchers/NetworkWatcher_centralus" }
  }
  mock_data "azurerm_storage_account" {
    defaults = { id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/flow-rg/providers/Microsoft.Storage/storageAccounts/testflowlogs", location = "centralus" }
  }
  mock_resource "azurerm_monitor_action_group" {
    defaults = { id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/monitoring-rg/providers/Microsoft.Insights/actionGroups/test-route" }
  }
  mock_resource "azurerm_monitor_data_collection_rule" {
    defaults = { id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/monitoring-rg/providers/Microsoft.Insights/dataCollectionRules/test-dcr" }
  }
  mock_resource "azurerm_network_connection_monitor" {
    defaults = { id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/NetworkWatcherRG/providers/Microsoft.Network/networkWatchers/NetworkWatcher_centralus/connectionMonitors/test" }
  }
}
mock_provider "azurerm" {
  alias = "workspace"
  mock_data "azurerm_monitor_data_collection_rule" {
    defaults = {
      id           = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/management-rg/providers/Microsoft.Insights/dataCollectionRules/central-windows"
      destinations = [{ log_analytics = [{ name = "central-law", workspace_resource_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/management-rg/providers/Microsoft.OperationalInsights/workspaces/cus-prod-loganalytics-workspace" }] }]
      data_flow    = [{ streams = ["Microsoft-Event"], destinations = ["central-law"] }]
    }
  }
  mock_data "azurerm_log_analytics_workspace" {
    defaults = {
      id           = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/management-rg/providers/Microsoft.OperationalInsights/workspaces/cus-prod-loganalytics-workspace"
      workspace_id = "22222222-2222-2222-2222-222222222222"
      location     = "centralus"
    }
  }
}
variables {
  subscription_id     = "11111111-1111-1111-1111-111111111111"
  tenant_id           = "33333333-3333-3333-3333-333333333333"
  environment         = "prod"
  resource_group_name = "monitoring-rg"
  workspace           = { name = "cus-prod-loganalytics-workspace", resource_group_name = "management-rg", subscription_id = "11111111-1111-1111-1111-111111111111" }
  ownership_confirmed = true
  private_ingestion   = false
  tags                = { environment = "prod", application = "monitoring", owner = "platform", criticality_tier = "1" }
  action_groups = {
    page   = { name = "page", short_name = "page", emails = { oncall = "oncall@example.com" } }
    ticket = { name = "ticket", short_name = "ticket", emails = { ops = "ops@example.com" } }
    digest = { name = "digest", short_name = "digest", emails = { sre = "sre@example.com" } }
  }
}
run "baseline_disabled_until_validation" {
  command = plan
  assert {
    condition     = length(azurerm_monitor_action_group.route) == 3 && length(azurerm_application_insights_workbook.platform) == 7 && length(azurerm_monitor_data_collection_rule.profile) == 0
    error_message = "Baseline must create three routes and seven workbooks, but no unrequested agents/DCRs."
  }
  assert {
    condition     = !azurerm_monitor_activity_log_alert.service_health.enabled && length(module.native_metric_alerts) == 3
    error_message = "Alerts must not activate before telemetry validation."
  }
}
run "full_windows_and_linux_collection" {
  command = plan
  variables {
    collection_reviewed = true
    agents = {
      dc    = { virtual_machine_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/identity-rg/providers/Microsoft.Compute/virtualMachines/dc01", os_type = "Windows", profile = "domain_controller", memory_capacity_mb = 4096, identity_ready = true, install_ama = true, defender_onboarding_confirmed = true }
      linux = { virtual_machine_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/forwarders-rg/providers/Microsoft.Compute/virtualMachines/cef01", os_type = "Linux", profile = "cef_forwarder", identity_ready = true, existing_ama_confirmed = true, defender_onboarding_confirmed = true }
    }
  }
  assert {
    condition     = length(azurerm_monitor_data_collection_rule.profile) == 2 && length(azurerm_virtual_machine_extension.ama) == 1 && length(azurerm_monitor_data_collection_rule_association.vm) == 2
    error_message = "Reuse existing AMA while associating both VMs."
  }
  assert {
    condition     = contains(one(azurerm_monitor_data_collection_rule.profile["domain_controller"].data_flow).streams, "Microsoft-SecurityEvent") && contains(one(azurerm_monitor_data_collection_rule.profile["cef_forwarder"].data_flow).streams, "Microsoft-CommonSecurityLog")
    error_message = "SecurityEvent and CEF streams must route to their native tables."
  }
}
run "private_collection" {
  command = plan
  variables {
    collection_reviewed          = true
    private_ingestion            = true
    private_link_ready           = true
    manage_endpoint_associations = true
    data_collection_endpoint_id  = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/management-rg/providers/Microsoft.Insights/dataCollectionEndpoints/centralus-dce"
    agents = {
      dc = { virtual_machine_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/identity-rg/providers/Microsoft.Compute/virtualMachines/dc01", os_type = "Windows", profile = "windows", memory_capacity_mb = 4096, identity_ready = true, install_ama = true, defender_onboarding_confirmed = true }
    }
  }
  assert {
    condition     = length(azurerm_monitor_data_collection_rule_association.endpoint) == 1
    error_message = "Private agents need exactly one configuration endpoint association."
  }
}
run "vnet_flow_logging_not_nsg" {
  command = plan
  variables {
    flow_storage_exception_approved = true
    network_watcher                 = { name = "NetworkWatcher_centralus", resource_group_name = "NetworkWatcherRG" }
    flow_storage                    = { name = "testflowlogs", resource_group_name = "flow-rg" }
    flow_logs = {
      hub = { name = "hub-flow", virtual_network_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/hub-rg/providers/Microsoft.Network/virtualNetworks/hub", storage_region_reviewed = true, trusted_service_access_confirmed = true, no_existing_flow_log_confirmed = true }
    }
  }
  assert {
    condition     = azurerm_network_watcher_flow_log.vnet["hub"].version == 2 && one(azurerm_network_watcher_flow_log.vnet["hub"].traffic_analytics).interval_in_minutes == 10 && one(azurerm_network_watcher_flow_log.vnet["hub"].retention_policy).days == 90
    error_message = "Flow logs must use VNet v2, 10-minute analytics and 90-day raw retention."
  }
}
run "reuse_central_windows_events_without_duplicates" {
  command = plan
  variables {
    collection_reviewed        = true
    existing_windows_event_dcr = { name = "central-windows", resource_group_name = "management-rg", configuration_reviewed = true, manage_associations = true, expected_tables = ["Event"] }
    agents                     = { vm = { virtual_machine_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/identity-rg/providers/Microsoft.Compute/virtualMachines/dc01", os_type = "Windows", profile = "windows", memory_capacity_mb = 4096, identity_ready = true, existing_ama_confirmed = true, defender_onboarding_confirmed = true } }
  }
  assert {
    condition     = length(azurerm_monitor_data_collection_rule.profile["windows"].data_sources[0].windows_event_log) == 0 && length(azurerm_monitor_data_collection_rule_association.windows_events) == 1 && !contains(output.validation_inventory.agents.vm.expected_tables, "SecurityEvent")
    error_message = "Reuse the approved event DCR without local duplicate events or invented SecurityEvent expectations."
  }
}
run "policy_owns_external_event_associations" {
  command = plan
  variables {
    existing_windows_event_dcr = { name = "central-windows", resource_group_name = "management-rg", configuration_reviewed = true, expected_tables = ["Event"] }
  }
  assert {
    condition     = length(azurerm_monitor_data_collection_rule_association.windows_events) == 0
    error_message = "Policy ownership must not produce competing Terraform event associations."
  }
}
run "reject_unreviewed_external_dcr" {
  command = plan
  variables {
    existing_windows_event_dcr = { name = "central-windows", resource_group_name = "management-rg", configuration_reviewed = false, expected_tables = ["Event"] }
  }
  expect_failures = [terraform_data.windows_event_contract]
}
run "reject_external_dcr_missing_stream" {
  command = plan
  variables {
    existing_windows_event_dcr = { name = "central-windows", resource_group_name = "management-rg", configuration_reviewed = true, expected_tables = ["SecurityEvent"] }
  }
  expect_failures = [terraform_data.windows_event_contract]
}
run "reject_external_dcr_wrong_workspace" {
  command = plan
  variables {
    existing_windows_event_dcr = { name = "central-windows", resource_group_name = "management-rg", configuration_reviewed = true, expected_tables = ["Event"] }
  }
  override_data {
    target = data.azurerm_monitor_data_collection_rule.windows_events[0]
    values = {
      destinations = [{ log_analytics = [{ name = "wrong-law", workspace_resource_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/management-rg/providers/Microsoft.OperationalInsights/workspaces/wrong-law" }] }]
      data_flow    = [{ streams = ["Microsoft-Event"], destinations = ["wrong-law"] }]
    }
  }
  expect_failures = [terraform_data.windows_event_contract]
}
run "reject_unapproved_raw_flow_storage" {
  command = plan
  variables {
    network_watcher = { name = "NetworkWatcher_centralus", resource_group_name = "NetworkWatcherRG" }
    flow_storage    = { name = "testflowlogs", resource_group_name = "flow-rg" }
    flow_logs = {
      hub = { name = "hub-flow", virtual_network_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/hub-rg/providers/Microsoft.Network/virtualNetworks/hub", storage_region_reviewed = true, trusted_service_access_confirmed = true, no_existing_flow_log_confirmed = true }
    }
  }
  expect_failures = [terraform_data.deployment_contract]
}
run "connection_monitor_and_routing" {
  command = plan
  variables {
    enable_alerts       = true
    alert_routes_tested = true
    telemetry_validated = true
    collection_reviewed = true
    network_watcher     = { name = "NetworkWatcher_centralus", resource_group_name = "NetworkWatcherRG" }
    agents = {
      probe = { virtual_machine_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/probe-rg/providers/Microsoft.Compute/virtualMachines/probe01", os_type = "Windows", profile = "windows", memory_capacity_mb = 4096, identity_ready = true, existing_ama_confirmed = true, install_network_watcher = true, defender_onboarding_confirmed = true }
    }
    connection_paths = { er = { name = "er-onprem", source_agent_key = "probe", destination_address = "dc.example.internal", destination_port = 636 } }
  }
  assert {
    condition     = length(module.network_paths.connection_monitor_ids) == 1 && contains(keys(module.native_metric_alerts), "path-er") && contains(keys(module.native_metric_alerts), "availability-probe") && azurerm_monitor_activity_log_alert.resource_health.enabled
    error_message = "Monitor the path and VM availability through Sev1, independently from log ingestion."
  }
}
run "reject_unconfirmed_ownership" {
  command = plan
  variables { ownership_confirmed = false }
  expect_failures = [terraform_data.deployment_contract]
}
run "reject_untested_routes" {
  command = plan
  variables { enable_alerts = true }
  expect_failures = [terraform_data.deployment_contract]
}
run "reject_unapproved_retention" {
  command = plan
  variables {
    manage_table_retention = true
    table_retention        = { SecurityEvent = { analytics_days = 90, total_days = 2556 } }
  }
  expect_failures = [terraform_data.deployment_contract]
}
run "reject_nsg_target" {
  command = plan
  variables {
    flow_logs = { bad = { name = "nsg-flow", virtual_network_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/hub-rg/providers/Microsoft.Network/networkSecurityGroups/nsg", storage_region_reviewed = true, trusted_service_access_confirmed = true, no_existing_flow_log_confirmed = true } }
  }
  expect_failures = [var.flow_logs]
}
run "reject_wrong_os_profile" {
  command = plan
  variables {
    collection_reviewed = true
    agents              = { bad = { virtual_machine_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/identity-rg/providers/Microsoft.Compute/virtualMachines/dc01", os_type = "Linux", profile = "domain_controller", identity_ready = true, install_ama = true, defender_onboarding_confirmed = true } }
  }
  expect_failures = [var.agents]
}
run "common_security_selection_is_bounded" {
  command = plan
  assert {
    condition     = alltrue([for query in local.default_security_queries : length(regexall("EventID=", query)) <= 20]) && strcontains(join(" ", local.default_security_queries), "EventID=4769") && strcontains(join(" ", local.default_security_queries), "EventID=4776")
    error_message = "Security XPath must be bounded and include standard-mandated Kerberos/NTLM events."
  }
}
run "reject_missing_private_foundation" {
  command = plan
  variables {
    collection_reviewed = true
    private_ingestion   = true
    agents              = { dc = { virtual_machine_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/identity-rg/providers/Microsoft.Compute/virtualMachines/dc01", os_type = "Windows", profile = "windows", memory_capacity_mb = 4096, identity_ready = true, install_ama = true, defender_onboarding_confirmed = true } }
  }
  expect_failures = [terraform_data.deployment_contract]
}
run "reject_unreviewed_collection" {
  command = plan
  variables {
    agents = { dc = { virtual_machine_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/identity-rg/providers/Microsoft.Compute/virtualMachines/dc01", os_type = "Windows", profile = "windows", memory_capacity_mb = 4096, identity_ready = true, install_ama = true, defender_onboarding_confirmed = true } }
  }
  expect_failures = [terraform_data.deployment_contract]
}
run "reject_overlapping_cef_facilities" {
  command = plan
  variables { cef_facilities = ["auth", "*"] }
  expect_failures = [var.cef_facilities]
}
run "approved_table_retention" {
  command = plan
  variables {
    manage_table_retention = true
    retention_approved     = true
    table_retention        = { SecurityEvent = { analytics_days = 90, total_days = 2556 } }
  }
  assert {
    condition     = azurerm_log_analytics_workspace_table.retention["SecurityEvent"].total_retention_in_days == 2556
    error_message = "Apply only explicitly approved retention to the destination provider."
  }
}
run "dns_analytics_and_dc_probe" {
  command = plan
  variables {
    collection_reviewed = true
    dns_analytics       = { enabled = true, prerequisites_confirmed = true }
    dc_health_probe     = { enabled = true, execution_approved = true }
    agents              = { dc = { virtual_machine_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/identity-rg/providers/Microsoft.Compute/virtualMachines/dc01", os_type = "Windows", profile = "domain_controller", memory_capacity_mb = 4096, identity_ready = true, existing_ama_confirmed = true, defender_onboarding_confirmed = true } }
  }
  assert {
    condition     = contains(one(azurerm_monitor_data_collection_rule.profile["domain_controller"].data_flow).streams, "Microsoft-ASimDnsActivityLogs") && length(azurerm_virtual_machine_run_command.dc_probe) == 1 && contains(keys(local.log_alerts), "dc-replication-dc")
    error_message = "Collect ASIM DNS and monitor replication/DNS/probe silence for each explicitly enrolled DC."
  }
}
run "native_platform_profiles" {
  command = plan
  variables {
    platform_metric_profiles = {
      circuit = { kind = "expressroute", resource_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/network-rg/providers/Microsoft.Network/expressRouteCircuits/circuit", bandwidth_mbps = 1000 }
      kv      = { kind = "key_vault", resource_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/security-rg/providers/Microsoft.KeyVault/vaults/vault" }
    }
  }
  assert {
    condition     = local.platform_profile_alerts["profile-circuit-bitsinpersecond"].threshold == 800000000 && length(local.platform_profile_alerts) == 7
    error_message = "Generate circuit and vault metrics using actual circuit bandwidth and correct units."
  }
}
