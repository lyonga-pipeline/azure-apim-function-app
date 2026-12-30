mock_provider "azapi" {
  mock_data "azapi_client_config" { defaults = { tenant_id = "cccccccc-cccc-cccc-cccc-cccccccccccc" } }
  mock_data "azapi_resource" { defaults = { output = { properties = { routes = [] } } } }
}
mock_provider "tfe" {
  mock_data "tfe_outputs" {
    defaults = { nonsensitive_values = { route_table_ids = {
      app = "/subscriptions/bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb/resourceGroups/app/providers/Microsoft.Network/routeTables/app"
    } } }
  }
}
override_data {
  target = data.azapi_resource.subscription["bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"]
  values = { output = { subscriptionId = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb", tenantId = "cccccccc-cccc-cccc-cccc-cccccccccccc", state = "Enabled" } }
}
variables {
  tenant_id                = "cccccccc-cccc-cccc-cccc-cccccccccccc"
  allowed_subscription_ids = ["bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"]
  deployment_controls      = { approval_reference = "TEST-NET-224929", exclusive_ownership_verified = true, shared_network_gate_verified = true }
  producers                = { orders = { organization = "Compeer-Financial-Services", workspace = "orders-network" } }
  route_tables = { orders_app = {
    role         = "spoke", subscription_id = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"
    producer_key = "orders", output_key = "app", route_sets = ["egress"], ownership_handoff_confirmed = true
  } }
  route_sets = { egress = { default = { address_prefix = "0.0.0.0/0", next_hop_type = "VirtualAppliance", next_hop_in_ip_address = "10.0.1.4" } } }
}
run "table_id_is_read_from_existing_workspace_public_output" {
  command = plan
  assert {
    condition = (
      azapi_resource.route["orders_app/egress/default"].parent_id == data.tfe_outputs.producer["orders"].nonsensitive_values.route_table_ids.app &&
      data.tfe_outputs.producer["orders"].workspace == "orders-network"
    )
    error_message = "Producer workspace owns the table; central workspace must resolve only its published ID."
  }
}
run "contradictory_explicit_pin_is_rejected" {
  command = plan
  variables { route_tables = { orders_app = {
    role         = "spoke", subscription_id = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"
    producer_key = "orders", output_key = "app", route_sets = ["egress"], ownership_handoff_confirmed = true
    resource_id  = "/subscriptions/bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb/resourceGroups/wrong/providers/Microsoft.Network/routeTables/wrong"
  } } }
  expect_failures = [data.azapi_resource.table["orders_app"]]
}
run "per_table_handoff_is_required" {
  command = plan
  variables { route_tables = { orders_app = {
    role         = "spoke", subscription_id = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"
    producer_key = "orders", output_key = "app", route_sets = ["egress"]
  } } }
  expect_failures = [terraform_data.inventory]
}

run "missing_output_map_is_rejected" {
  command = plan
  override_data {
    target = data.tfe_outputs.producer["orders"]
    values = { nonsensitive_values = {} }
  }
  expect_failures = [data.azapi_resource.table["orders_app"]]
}
run "missing_output_key_is_rejected" {
  command = plan
  variables { route_tables = { orders_app = {
    role         = "spoke", subscription_id = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"
    producer_key = "orders", output_key = "not-published", route_sets = ["egress"], ownership_handoff_confirmed = true
  } } }
  expect_failures = [data.azapi_resource.table["orders_app"]]
}
run "unapproved_producer_is_rejected" {
  command = plan
  variables { producers = {} }
  expect_failures = [var.route_tables]
}
run "producer_id_in_different_subscription_is_rejected" {
  command = plan
  override_data {
    target = data.tfe_outputs.producer["orders"]
    values = { nonsensitive_values = { route_table_ids = {
      app = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/hub/providers/Microsoft.Network/routeTables/shared"
    } } }
  }
  expect_failures = [data.azapi_resource.table["orders_app"]]
}
