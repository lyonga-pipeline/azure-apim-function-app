mock_provider "azapi" {
  mock_data "azapi_client_config" { defaults = { tenant_id = "cccccccc-cccc-cccc-cccc-cccccccccccc" } }
  mock_data "azapi_resource" { defaults = { output = { properties = { routes = [] } } } }
}
mock_provider "tfe" {}

override_data {
  target = data.azapi_resource.subscription["aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"]
  values = { output = { subscriptionId = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", tenantId = "cccccccc-cccc-cccc-cccc-cccccccccccc", state = "Enabled" } }
}
override_data {
  target = data.azapi_resource.subscription["bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"]
  values = { output = { subscriptionId = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb", tenantId = "cccccccc-cccc-cccc-cccc-cccccccccccc", state = "Enabled" } }
}

variables {
  tenant_id                = "cccccccc-cccc-cccc-cccc-cccccccccccc"
  allowed_subscription_ids = ["aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"]
  deployment_controls      = { approval_reference = "TEST-NET-224929", exclusive_ownership_verified = true, shared_network_gate_verified = true }
  next_hops                = { trust = "10.0.1.4" }
  route_tables = {
    hub = {
      role        = "hub", subscription_id = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"
      resource_id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/hub/providers/Microsoft.Network/routeTables/shared"
      route_sets  = ["corporate"], ownership_handoff_confirmed = true
    }
    spoke = {
      role        = "spoke", subscription_id = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"
      resource_id = "/subscriptions/bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb/resourceGroups/app/providers/Microsoft.Network/routeTables/app"
      route_sets  = ["corporate"], ownership_handoff_confirmed = true
    }
  }
  route_sets = {
    corporate = {
      corp = { address_prefix = "172.16.0.0/12", next_hop_type = "VirtualAppliance", next_hop_key = "trust" }
    }
  }
}

run "one_set_fans_out_across_hub_and_spoke_subscriptions" {
  command = apply
  override_data {
    target = data.azapi_resource.table["spoke"]
    values = { output = { properties = { routes = [
      { name = "unrelated", properties = { addressPrefix = "192.168.0.0/24", nextHopType = "None" } }
    ] } } }
  }
  assert {
    condition = (
      length(azapi_resource.route) == 2 &&
      azapi_resource.route["hub/corporate/corp"].parent_id == var.route_tables.hub.resource_id &&
      azapi_resource.route["spoke/corporate/corp"].parent_id == var.route_tables.spoke.resource_id &&
      azapi_resource.route["spoke/corporate/corp"].body.properties.nextHopIpAddress == "10.0.1.4" &&
      !contains(keys(output.managed_routes), "spoke/corporate/unrelated")
    )
    error_message = "One shared set must target two subscriptions without adopting unrelated existing routes."
  }
  assert {
    condition = alltrue([for route in values(azapi_resource.route) :
      route.type == "Microsoft.Network/routeTables/routes@2024-05-01" && length(route.locks) == 1 &&
      route.locks[0] == lower(route.parent_id) && !can(route.body.properties.routes) && !can(route.body.properties.disableBgpRoutePropagation)
    ])
    error_message = "Only route children may be written, serialized per parent; never a table, BGP setting or collection."
  }
}

run "prefix_and_next_hop_change_keep_child_identity" {
  command = plan
  variables {
    next_hops = { trust = "10.0.1.5" }
    route_sets = { corporate = {
      corp = { address_prefix = "172.20.0.0/16", next_hop_type = "VirtualAppliance", next_hop_key = "trust" }
    } }
  }
  assert {
    condition = alltrue([for key, route in azapi_resource.route :
      route.name == "corp" && route.body.properties.addressPrefix == "172.20.0.0/16" &&
      route.body.properties.nextHopIpAddress == "10.0.1.5" &&
      route.id == run.one_set_fans_out_across_hub_and_spoke_subscriptions.managed_routes[key].id
    ])
    error_message = "Prefix/next-hop updates must keep the same child ID and stable inventory keys."
  }
}

run "new_route_is_added_once_for_both_tables" {
  command = plan
  variables {
    route_sets = { corporate = {
      corp  = { address_prefix = "172.16.0.0/12", next_hop_type = "VirtualAppliance", next_hop_key = "trust" }
      extra = { address_prefix = "192.168.64.0/18", next_hop_type = "VirtualAppliance", next_hop_key = "trust" }
    } }
  }
  assert {
    condition     = length(azapi_resource.route) == 4 && contains(keys(azapi_resource.route), "hub/corporate/extra") && contains(keys(azapi_resource.route), "spoke/corporate/extra")
    error_message = "One route-set edit must add the new route to both existing table selections."
  }
}

run "all_five_hop_types_omit_unused_ip_fields" {
  command = plan
  variables {
    route_sets = { corporate = {
      appliance = { address_prefix = "10.40.0.0/16", next_hop_type = "VirtualAppliance", next_hop_in_ip_address = "10.0.1.4" }
      gateway   = { address_prefix = "10.50.0.0/16", next_hop_type = "VirtualNetworkGateway" }
      local     = { address_prefix = "10.60.0.0/16", next_hop_type = "VnetLocal" }
      internet  = { address_prefix = "AzureMonitor", next_hop_type = "Internet" }
      drop      = { address_prefix = "192.168.0.0/16", next_hop_type = "None" }
    } }
  }
  assert {
    condition = length(azapi_resource.route) == 10 && alltrue([for route in values(azapi_resource.route) :
      (route.body.properties.nextHopType == "VirtualAppliance") == can(route.body.properties.nextHopIpAddress)
    ])
    error_message = "All five next hops must work; nextHopIpAddress must be absent, not null, on non-appliance routes."
  }
}

run "empty_inventory_has_no_azure_resources_or_reads" {
  command = plan
  variables { route_tables = {} }
  assert {
    condition     = length(azapi_resource.route) == 0 && length(data.azapi_resource.table) == 0 && length(data.azapi_resource.subscription) == 0 && length(data.azapi_client_config.current) == 0
    error_message = "An unapplied empty root must be inert. Emptying an adopted root remains destructive teardown."
  }
}

run "unapproved_ownership_is_rejected" {
  command = plan
  variables { deployment_controls = { approval_reference = "NET-1", exclusive_ownership_verified = false, shared_network_gate_verified = true } }
  expect_failures = [terraform_data.inventory]
}
run "missing_network_gate_is_rejected" {
  command = plan
  variables { deployment_controls = { approval_reference = "NET-1", exclusive_ownership_verified = true, shared_network_gate_verified = false } }
  expect_failures = [terraform_data.inventory]
}
run "wrong_tenant_is_rejected" {
  command = plan
  variables { tenant_id = "eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee" }
  expect_failures = [terraform_data.inventory]
}
run "unapproved_subscription_is_rejected" {
  command = plan
  variables { allowed_subscription_ids = ["aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"] }
  expect_failures = [data.azapi_resource.table["spoke"], data.azapi_resource.subscription["bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"]]
}
run "missing_appliance_ip_is_rejected" {
  command = plan
  variables { route_sets = { corporate = { corp = { address_prefix = "10.0.0.0/8", next_hop_type = "VirtualAppliance" } } } }
  expect_failures = [var.route_sets]
}
run "non_appliance_ip_is_rejected" {
  command = plan
  variables { route_sets = { corporate = { corp = { address_prefix = "10.0.0.0/8", next_hop_type = "None", next_hop_in_ip_address = "10.0.1.4" } } } }
  expect_failures = [var.route_sets]
}
run "two_appliance_ip_sources_are_rejected" {
  command = plan
  variables { route_sets = { corporate = { corp = { address_prefix = "10.0.0.0/8", next_hop_type = "VirtualAppliance", next_hop_key = "trust", next_hop_in_ip_address = "10.0.1.4" } } } }
  expect_failures = [var.route_sets]
}
run "unknown_named_next_hop_is_rejected" {
  command = plan
  variables { next_hops = {} }
  expect_failures = [terraform_data.inventory]
}
run "invalid_ip_is_rejected" {
  command = plan
  variables { next_hops = { trust = "999.0.1.4" } }
  expect_failures = [var.next_hops]
}
run "invalid_prefix_is_rejected" {
  command = plan
  variables { route_sets = { corporate = { corp = { address_prefix = "10.0.0.0/99", next_hop_type = "None" } } } }
  expect_failures = [var.route_sets]
}
run "noncanonical_prefix_is_rejected" {
  command = plan
  variables { route_sets = { corporate = { corp = { address_prefix = "10.20.0.1/16", next_hop_type = "None" } } } }
  expect_failures = [var.route_sets]
}
run "invalid_hop_is_rejected" {
  command = plan
  variables { route_sets = { corporate = { corp = { address_prefix = "10.0.0.0/8", next_hop_type = "VNet Local" } } } }
  expect_failures = [var.route_sets]
}
run "unknown_route_set_is_rejected_not_silently_dropped" {
  command = plan
  variables { route_sets = {} }
  expect_failures = [terraform_data.inventory]
}
run "duplicate_route_destinations_are_rejected" {
  command = plan
  variables {
    route_sets = { corporate = {
      corp  = { address_prefix = "10.0.0.0/8", next_hop_type = "None" }
      other = { address_prefix = "10.0.0.0/8", next_hop_type = "Internet" }
    } }
  }
  expect_failures = [terraform_data.inventory]
}
run "duplicate_azure_names_are_rejected" {
  command = plan
  variables {
    route_sets = { corporate = {
      corp  = { name = "same", address_prefix = "10.0.0.0/8", next_hop_type = "None" }
      other = { name = "SAME", address_prefix = "172.16.0.0/12", next_hop_type = "Internet" }
    } }
  }
  expect_failures = [terraform_data.inventory]
}
run "unrelated_destination_collision_is_rejected" {
  command = plan
  override_data {
    target = data.azapi_resource.table["spoke"]
    values = { output = { properties = { routes = [
      { name = "another-owner", properties = { addressPrefix = "172.16.0.0/12" } }
    ] } } }
  }
  expect_failures = [terraform_data.inventory]
}
run "owned_existing_name_is_available_for_explicit_import" {
  command = plan
  override_data {
    target = data.azapi_resource.table["spoke"]
    values = { output = { properties = { routes = [
      { name = "corp", properties = { addressPrefix = "172.16.0.0/12" } }
    ] } } }
  }
  assert {
    condition     = azapi_resource.route["spoke/corporate/corp"].name == "corp"
    error_message = "Preserve the approved existing name for import; the test does not auto-adopt existing Azure resources."
  }
}

run "appliance_to_drop_removes_old_next_hop_ip" {
  command = plan
  variables { route_sets = { corporate = { corp = { address_prefix = "172.16.0.0/12", next_hop_type = "None" } } } }
  assert {
    condition = alltrue([for route in values(azapi_resource.route) :
      route.body.properties.nextHopType == "None" && !can(route.body.properties.nextHopIpAddress)
    ])
    error_message = "Changing hop type must not retain the appliance IP in the requested body."
  }
}
run "empty_azure_route_list_is_supported" {
  command = plan
  override_data {
    target = data.azapi_resource.table["spoke"]
    values = { output = { properties = { routes = null } } }
  }
  assert {
    condition     = length(azapi_resource.route) == 2
    error_message = "An empty Azure route list may be null; it must not crash the inventory guard."
  }
}
run "invalid_route_name_is_rejected" {
  command = plan
  variables { route_sets = { corporate = { corp = { name = "bad/name", address_prefix = "172.16.0.0/12", next_hop_type = "None" } } } }
  expect_failures = [var.route_sets]
}
run "same_table_under_two_keys_is_rejected_case_insensitively" {
  command = plan
  variables { route_tables = {
    one = {
      role        = "hub", subscription_id = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"
      resource_id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/hub/providers/Microsoft.Network/routeTables/shared"
      route_sets  = ["corporate"], ownership_handoff_confirmed = true
    }
    two = {
      role        = "hub", subscription_id = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"
      resource_id = "/subscriptions/AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA/resourceGroups/HUB/providers/Microsoft.Network/routeTables/SHARED"
      route_sets  = ["corporate"], ownership_handoff_confirmed = true
    }
  } }
  expect_failures = [terraform_data.inventory]
}

run "subscription_in_another_tenant_is_rejected" {
  command = plan
  override_data {
    target = data.azapi_resource.subscription["bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"]
    values = { output = { subscriptionId = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb", tenantId = "eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee", state = "Enabled" } }
  }
  expect_failures = [terraform_data.inventory]
}
run "subscription_metadata_id_must_agree" {
  command = plan
  override_data {
    target = data.azapi_resource.subscription["bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"]
    values = { output = { subscriptionId = "eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee", tenantId = "cccccccc-cccc-cccc-cccc-cccccccccccc", state = "Enabled" } }
  }
  expect_failures = [terraform_data.inventory]
}
run "disabled_subscription_is_rejected" {
  command = plan
  override_data {
    target = data.azapi_resource.subscription["bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"]
    values = { output = { subscriptionId = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb", tenantId = "cccccccc-cccc-cccc-cccc-cccccccccccc", state = "Disabled" } }
  }
  expect_failures = [terraform_data.inventory]
}
run "missing_subscription_tenant_metadata_is_rejected" {
  command = plan
  override_data {
    target = data.azapi_resource.subscription["bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"]
    values = { output = { subscriptionId = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb", state = "Enabled" } }
  }
  expect_failures = [terraform_data.inventory]
}
