mock_provider "azapi" {
  mock_data "azapi_client_config" { defaults = { tenant_id = "cccccccc-cccc-cccc-cccc-cccccccccccc" } }
  mock_data "azapi_resource" { defaults = { output = { properties = { routes = [] } } } }
}
mock_provider "tfe" {}

override_data {
  target = module.network_routes.data.azapi_resource.subscription["aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"]
  values = { output = { subscriptionId = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", tenantId = "cccccccc-cccc-cccc-cccc-cccccccccccc", state = "Enabled" } }
}
override_data {
  target = module.network_routes.data.azapi_resource.subscription["bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"]
  values = { output = { subscriptionId = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb", tenantId = "cccccccc-cccc-cccc-cccc-cccccccccccc", state = "Enabled" } }
}
override_data {
  target = module.network_routes.data.azapi_resource.subscription["dddddddd-dddd-dddd-dddd-dddddddddddd"]
  values = { output = { subscriptionId = "dddddddd-dddd-dddd-dddd-dddddddddddd", tenantId = "cccccccc-cccc-cccc-cccc-cccccccccccc", state = "Enabled" } }
}

run "empty_new_workspace_is_inert" {
  command = plan
  assert {
    condition     = length(output.managed_routes) == 0 && length(output.route_table_ids) == 0
    error_message = "The default unapplied workspace must own no Azure resources."
  }
}

run "single_workspace_manages_three_subscriptions" {
  command = apply
  variables {
    tenant_id                 = "cccccccc-cccc-cccc-cccc-cccccccccccc"
    execution_subscription_id = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"
    allowed_subscription_ids  = ["aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb", "dddddddd-dddd-dddd-dddd-dddddddddddd"]
    producers = {
      hub      = { organization = "Compeer-Financial-Services", workspace = "hub" }
      orders   = { organization = "Compeer-Financial-Services", workspace = "orders" }
      payments = { organization = "Compeer-Financial-Services", workspace = "payments" }
    }
    route_tables = {
      hub      = { role = "hub", subscription_id = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", producer_key = "hub", output_key = "shared", route_sets = ["corporate"], ownership_handoff_confirmed = true }
      orders   = { role = "spoke", subscription_id = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb", producer_key = "orders", output_key = "app", route_sets = ["corporate"], ownership_handoff_confirmed = true }
      payments = { role = "spoke", subscription_id = "dddddddd-dddd-dddd-dddd-dddddddddddd", producer_key = "payments", output_key = "app", route_sets = ["corporate"], ownership_handoff_confirmed = true }
    }
    next_hops = { trust = "10.0.1.4" }
    route_sets = { corporate = {
      corp = { address_prefix = "172.16.0.0/12", next_hop_type = "VirtualAppliance", next_hop_key = "trust" }
    } }
    deployment_controls = { approval_reference = "TEST-NET-224929", exclusive_ownership_verified = true, shared_network_gate_verified = true }
  }
  override_data {
    target = module.network_routes.data.tfe_outputs.producer["hub"]
    values = { nonsensitive_values = { route_table_ids = { shared = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/hub/providers/Microsoft.Network/routeTables/shared" } } }
  }
  override_data {
    target = module.network_routes.data.tfe_outputs.producer["orders"]
    values = { nonsensitive_values = { route_table_ids = { app = "/subscriptions/bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb/resourceGroups/orders/providers/Microsoft.Network/routeTables/app" } } }
  }
  override_data {
    target = module.network_routes.data.tfe_outputs.producer["payments"]
    values = { nonsensitive_values = { route_table_ids = { app = "/subscriptions/dddddddd-dddd-dddd-dddd-dddddddddddd/resourceGroups/payments/providers/Microsoft.Network/routeTables/app" } } }
  }
  assert {
    condition = (
      length(output.managed_routes) == 3 &&
      output.managed_routes["hub/corporate/corp"].next_hop_in_ip_address == "10.0.1.4" &&
      output.managed_routes["orders/corporate/corp"].route_table_id != output.managed_routes["payments/corporate/corp"].route_table_id
    )
    error_message = "One apply must fan out a single route definition through the workspace-output adapter to three independent subscription scopes."
  }
}
