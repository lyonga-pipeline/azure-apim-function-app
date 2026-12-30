package compeer.network_routes

import rego.v1

plan := object.get(input, "plan", input)
changes := object.get(plan, "resource_changes", [])

valid_plan if {
	is_object(plan)
	regex.match(`^1\.[0-9]+$`, plan.format_version)
	is_object(plan.planned_values)
	is_array(changes)
	plan.complete == true
	plan.errored == false
	count(object.get(plan, "deferred_changes", [])) == 0
}

deny contains "Require a complete, non-errored Terraform plan JSON (format 1.x); state, partial, deferred and malformed inputs are blocked" if {
	not valid_plan
}

valid_hcp_run if {
	run := input.run
	run.is_destroy == false
	run.refresh == true
	run.refresh_only == false
	run.workspace.auto_apply == false
	count(object.get(run, "target_addrs", [])) == 0
	count(object.get(run, "replace_addrs", [])) == 0
}

deny contains "HCP runs require manual apply, refresh, no targeting, no forced replacement and no destroy/refresh-only mode" if {
	object.get(input, "plan", null) != null
	not valid_hcp_run
}

valid_change(resource) if {
	is_object(resource)
	resource.mode in {"data", "managed"}
	is_string(resource.address)
	is_string(resource.type)
	is_string(resource.provider_name)
	resource.change.actions in [["no-op"], ["read"], ["create"], ["update"], ["delete"], ["forget"], ["delete", "create"], ["create", "delete"]]
}

deny contains "Malformed resource change or unsupported action sequence" if {
	resource := changes[_]
	not valid_change(resource)
}

route_child(resource) if {
	resource.type == "azapi_resource"
	resource.provider_name == "registry.terraform.io/azure/azapi"
	regex.match(`^module\.network_routes\.azapi_resource\.route\["[A-Za-z0-9_-]+/[A-Za-z0-9_-]+/[A-Za-z0-9_-]+"\]$`, resource.address)
}

inventory_guard(resource) if {
	resource.type == "terraform_data"
	resource.provider_name == "terraform.io/builtin/terraform"
	resource.address == "module.network_routes.terraform_data.inventory[0]"
}

allowed_owner(resource) if {
	route_child(resource)
}

allowed_owner(resource) if {
	inventory_guard(resource)
}

deny contains sprintf("%s: central routing may own only route children and its inventory guard", [resource.address]) if {
	resource := changes[_]
	resource.mode == "managed"
	not allowed_owner(resource)
}

# Do not accept self-approved Terraform inputs for deletion or ownership release.
deny contains sprintf("%s: deletion, replacement or ownership release requires a separately governed policy exception", [resource.address]) if {
	resource := changes[_]
	resource.mode == "managed"
	action := resource.change.actions[_]
	action in {"delete", "forget"}
}

deny contains sprintf("%s: a data source must be read-only", [resource.address]) if {
	resource := changes[_]
	resource.mode == "data"
	not resource.change.actions in [["read"], ["no-op"]]
}

is_write(resource) if {
	resource.change.actions[_] in {"create", "update"}
}

has_unknown(value) if {
	walk(value, [_, true])
}

valid_route_write(resource) if {
	after := resource.change.after
	after.type == "Microsoft.Network/routeTables/routes@2024-05-01"
	regex.match(`(?i)^/subscriptions/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/resourceGroups/[^/]+/providers/Microsoft\.Network/routeTables/[^/]+$`, after.parent_id)
	regex.match(`^[A-Za-z0-9]([A-Za-z0-9_.-]{0,78}[A-Za-z0-9_])?$`, after.name)
	unknown := object.get(resource.change, "after_unknown", {})
	not has_unknown(object.get(unknown, "parent_id", false))
	not has_unknown(object.get(unknown, "name", false))
	not has_unknown(object.get(unknown, "type", false))
	not has_unknown(object.get(unknown, "body", false))
	is_object(after.body)
	object.keys(after.body) == {"properties"}
	properties := after.body.properties
	is_object(properties)
	count(object.keys(properties) - {"addressPrefix", "nextHopType", "nextHopIpAddress"}) == 0
	is_string(properties.addressPrefix)
	properties.addressPrefix != ""
	properties.nextHopType in {"VirtualAppliance", "VirtualNetworkGateway", "Internet", "VnetLocal", "None"}
}

deny contains sprintf("%s: require a known route-child type, parent, name and reviewable child-only body", [resource.address]) if {
	resource := changes[_]
	resource.mode == "managed"
	route_child(resource)
	is_write(resource)
	not valid_route_write(resource)
}

deny contains sprintf("%s: previous ownership is not a route child", [resource.address]) if {
	resource := changes[_]
	route_child(resource)
	before := resource.change.before
	before != null
	before.type != "Microsoft.Network/routeTables/routes@2024-05-01"
}
