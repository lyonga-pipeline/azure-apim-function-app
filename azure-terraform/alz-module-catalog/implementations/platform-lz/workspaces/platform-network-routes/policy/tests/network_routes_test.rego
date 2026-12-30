package compeer.network_routes

import rego.v1

sample_run := {"is_destroy": false, "refresh": true, "refresh_only": false, "workspace": {"auto_apply": false}}

sample_after := {
	"type": "Microsoft.Network/routeTables/routes@2024-05-01",
	"parent_id": "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/hub/providers/Microsoft.Network/routeTables/shared",
	"name": "corp",
	"body": {"properties": {"addressPrefix": "172.16.0.0/12", "nextHopType": "VirtualAppliance", "nextHopIpAddress": "10.0.1.4"}},
}

sample_route := {
	"address": "module.network_routes.azapi_resource.route[\"hub/corporate/corp\"]",
	"type": "azapi_resource",
	"provider_name": "registry.terraform.io/azure/azapi",
	"mode": "managed",
	"change": {"actions": ["create"], "before": null, "after": sample_after, "after_unknown": {"id": true, "output": true}},
}

sample_plan(resources) := {
	"format_version": "1.2", "complete": true, "errored": false,
	"planned_values": {"root_module": {}}, "resource_changes": resources,
}

change_route(change) := object.union(sample_route, {
	"change": object.union(object.remove(sample_route.change, object.keys(change)), change),
})

test_creation_passes if {
	count(deny) == 0 with input as sample_plan([sample_route])
}

test_hcp_wrapped_creation_passes if {
	count(deny) == 0 with input as {"plan": sample_plan([sample_route]), "run": sample_run}
}

test_update_passes if {
	resource := change_route({"actions": ["update"], "before": sample_after})
	count(deny) == 0 with input as sample_plan([resource])
}

test_noop_and_import_plan_passes if {
	resource := change_route({"actions": ["no-op"], "before": sample_after, "importing": {"id": "approved-existing-child"}})
	count(deny) == 0 with input as sample_plan([resource])
}

test_empty_unapplied_workspace_passes if {
	count(deny) == 0 with input as sample_plan([])
}

test_inventory_guard_creation_passes if {
	resource := {
		"address": "module.network_routes.terraform_data.inventory[0]", "type": "terraform_data",
		"provider_name": "terraform.io/builtin/terraform", "mode": "managed", "change": {"actions": ["create"]},
	}
	count(deny) == 0 with input as sample_plan([resource])
}

test_readonly_data_passes if {
	resource := {
		"address": "module.network_routes.data.azapi_resource.table[\"hub\"]", "type": "azapi_resource",
		"provider_name": "registry.terraform.io/azure/azapi", "mode": "data", "change": {"actions": ["read"]},
	}
	count(deny) == 0 with input as sample_plan([resource])
}

test_delete_is_blocked_even_if_inventory_was_emptied if {
	resource := change_route({"actions": ["delete"], "before": sample_after, "after": null})
	count(deny) > 0 with input as sample_plan([resource])
}

test_destroy_before_create_replacement_is_blocked if {
	resource := change_route({"actions": ["delete", "create"], "before": sample_after})
	count(deny) > 0 with input as sample_plan([resource])
}

test_create_before_destroy_replacement_is_blocked if {
	resource := change_route({"actions": ["create", "delete"], "before": sample_after})
	count(deny) > 0 with input as sample_plan([resource])
}

test_forget_is_blocked if {
	resource := change_route({"actions": ["forget"], "before": sample_after, "after": null})
	count(deny) > 0 with input as sample_plan([resource])
}

test_parent_table_disguised_under_child_address_is_blocked if {
	after := object.union(sample_after, {"type": "Microsoft.Network/routeTables@2024-05-01"})
	resource := change_route({"after": after})
	count(deny) > 0 with input as sample_plan([resource])
}

test_previous_parent_cannot_be_changed_to_child if {
	before := object.union(sample_after, {"type": "Microsoft.Network/routeTables@2024-05-01"})
	resource := change_route({"actions": ["update"], "before": before})
	count(deny) > 0 with input as sample_plan([resource])
}

test_parent_table_ownership_is_blocked_even_when_noop if {
	resource := object.union(sample_route, {"type": "azurerm_route_table", "change": {"actions": ["no-op"]}})
	count(deny) > 0 with input as sample_plan([resource])
}

test_subnet_association_write_is_blocked if {
	resource := object.union(sample_route, {"type": "azurerm_subnet_route_table_association"})
	count(deny) > 0 with input as sample_plan([resource])
}

test_unexpected_resource_address_is_blocked if {
	resource := object.union(sample_route, {"address": "azapi_resource.not_the_pattern"})
	count(deny) > 0 with input as sample_plan([resource])
}

test_unknown_route_body_is_blocked if {
	resource := change_route({"after_unknown": {"body": true}})
	count(deny) > 0 with input as sample_plan([resource])
}

test_nested_unknown_prefix_is_blocked if {
	resource := change_route({"after_unknown": {"body": {"properties": {"addressPrefix": true}}}})
	count(deny) > 0 with input as sample_plan([resource])
}

test_unknown_parent_is_blocked if {
	after := object.remove(sample_after, {"parent_id"})
	resource := change_route({"after": after, "after_unknown": {"parent_id": true}})
	count(deny) > 0 with input as sample_plan([resource])
}

test_parent_collection_body_is_blocked if {
	after := object.union(sample_after, {"body": {"properties": {"routes": []}}})
	resource := change_route({"after": after})
	count(deny) > 0 with input as sample_plan([resource])
}

test_data_write_is_blocked if {
	resource := object.union(sample_route, {"mode": "data"})
	count(deny) > 0 with input as sample_plan([resource])
}

test_empty_input_is_blocked if {
	count(deny) > 0 with input as {}
}

test_state_json_is_blocked if {
	count(deny) > 0 with input as {"format_version": "1.0", "values": {}}
}

test_incomplete_plan_is_blocked if {
	count(deny) > 0 with input as object.union(sample_plan([sample_route]), {"complete": false})
}

test_missing_completion_flag_is_blocked if {
	count(deny) > 0 with input as object.remove(sample_plan([sample_route]), {"complete"})
}

test_errored_plan_is_blocked if {
	count(deny) > 0 with input as object.union(sample_plan([sample_route]), {"errored": true})
}

test_deferred_plan_is_blocked if {
	count(deny) > 0 with input as object.union(sample_plan([]), {"deferred_changes": [{}]})
}

test_malformed_change_list_is_blocked if {
	count(deny) > 0 with input as object.union(sample_plan([]), {"resource_changes": "invalid"})
}

test_malformed_change_is_blocked if {
	count(deny) > 0 with input as sample_plan([{}])
}

test_unrecognized_action_is_blocked if {
	resource := change_route({"actions": ["unexpected"]})
	count(deny) > 0 with input as sample_plan([resource])
}

test_future_minor_format_passes if {
	count(deny) == 0 with input as object.union(sample_plan([sample_route]), {"format_version": "1.99"})
}

test_unknown_major_format_is_blocked if {
	count(deny) > 0 with input as object.union(sample_plan([sample_route]), {"format_version": "2.0"})
}

test_hcp_missing_run_metadata_is_blocked if {
	count(deny) > 0 with input as {"plan": sample_plan([sample_route])}
}

test_hcp_auto_apply_is_blocked if {
	run := object.union(sample_run, {"workspace": {"auto_apply": true}})
	count(deny) > 0 with input as {"plan": sample_plan([sample_route]), "run": run}
}

test_hcp_missing_apply_method_is_blocked if {
	run := object.remove(sample_run, {"workspace"})
	count(deny) > 0 with input as {"plan": sample_plan([sample_route]), "run": run}
}

test_hcp_no_refresh_is_blocked if {
	run := object.union(sample_run, {"refresh": false})
	count(deny) > 0 with input as {"plan": sample_plan([sample_route]), "run": run}
}

test_hcp_refresh_only_is_blocked if {
	run := object.union(sample_run, {"refresh_only": true})
	count(deny) > 0 with input as {"plan": sample_plan([sample_route]), "run": run}
}

test_hcp_destroy_is_blocked_even_on_empty_state if {
	run := object.union(sample_run, {"is_destroy": true})
	count(deny) > 0 with input as {"plan": sample_plan([]), "run": run}
}

test_hcp_targeted_run_is_blocked if {
	run := object.union(sample_run, {"target_addrs": [sample_route.address]})
	count(deny) > 0 with input as {"plan": sample_plan([sample_route]), "run": run}
}

test_hcp_forced_replace_run_is_blocked if {
	run := object.union(sample_run, {"replace_addrs": [sample_route.address]})
	count(deny) > 0 with input as {"plan": sample_plan([sample_route]), "run": run}
}
