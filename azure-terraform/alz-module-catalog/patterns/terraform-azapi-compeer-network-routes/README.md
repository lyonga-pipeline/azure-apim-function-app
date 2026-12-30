# Central Hub And Spoke Routes

Ticket 224929: manage selected UDRs in existing hub/spoke tables from **one routing workspace and one approved apply**, across subscriptions in one tenant. This follows the existing [central AzAPI peering pattern](../terraform-azapi-compeer-network-attachments/README.md), but owns route children instead of peerings.

```text
Hub workspace -------- route_table_ids ----+
Spoke A workspace ---- route_table_ids ----+--> platform-network-routes
Spoke B workspace ---- route_table_ids ----+      reviewed table inventory
                                                 + shared route_sets
                                                 + named next_hops
                                                         |
                                                 one plan / one apply
                                                   /     |      \
                                             hub UDRs  A UDRs  B UDRs
                                             sub 1     sub 2   sub 3
```

The [deployment root](../../implementations/platform-lz/workspaces/platform-network-routes/README.md) supplies the single inventory. After initial handoff, add/change a route in one selected set and apply **only that root**. No producer or peering apply is needed for an ordinary route change. Onboarding a new table/spoke is a separate one-time inventory, permission and ownership decision.

## Ownership

| Owner | Keeps Ownership Of |
| --- | --- |
| Existing hub/spoke workspace | VNet, subnets, parent tables, tags, BGP propagation and subnet-table associations; publishes table IDs |
| Central routing workspace | Only explicitly selected `Microsoft.Network/routeTables/routes` children, including their deletion when removed from its inventory |
| Network/firewall owner | Approved destinations/next hops, Palo Alto/ILB health, forwarding and symmetric return path, service-specific routing constraints |
| Authorization/delivery owners | Scoped RBAC, exact OIDC subjects, HCP output access, protected network gate and reviewed plans |

Unselected routes remain outside this state. The pattern never PUTs a table or its entire routes collection, creates tables, changes associations/BGP, reserves addresses, discovers all spokes, or starts producer runs. **No selected table may retain an inline route-collection writer**, even for other routes. Individual unrelated child routes may have other explicitly coordinated owners.

## Inputs And Fan-Out

| Input | Purpose |
| --- | --- |
| `producers` | Approved `{organization, workspace}` readers, once per existing owner. Only `tfe_outputs.nonsensitive_values.route_table_ids` is consumed, not remote state. Unused producers are not read. |
| `route_tables` | Stable table key -> role (`hub`/`spoke`), expected `subscription_id`, `producer_key` + `output_key`, selected `route_sets`, and `ownership_handoff_confirmed`. An explicit `resource_id` is an alternative for an external owner, or a checked pin alongside a producer. |
| `route_sets` | Set key -> route key -> `address_prefix`, `next_hop_type`, optional `next_hop_key` or literal `next_hop_in_ip_address`. Optional `name` preserves existing Azure names during import. |
| `next_hops` | Central map of named verified IPv4 appliance/ILB frontend addresses; sets can reference the same address without copying it. Use separate named hops/sets for different regional paths. |
| `allowed_subscription_ids`, `tenant_id` | Explicit scope allowlist and expected tenant. Execution identity and live subscription metadata must agree; each subscription must be Enabled. |
| `deployment_controls` | External ownership, approval and protected-gate attestations. These do not grant permissions or enforce the external gate. |

Example: all selected tables use `inspected_common`, spokes additionally use `spoke_egress`, and approved hub tables use `hub_return_paths`. The [complete example](../../implementations/platform-lz/workspaces/platform-network-routes/terraform.tfvars.example) contains all three. Add an ordinary corporate route to `inspected_common` once; its existing hub/spoke selections receive it together. Add each new spoke prefix to the central hub-return set once, not separately in every hub table. Select sets explicitly: do not apply a default route indiscriminately to Gateway, App Gateway or firewall tables.

The supported next-hop enum is `VirtualAppliance`, `VirtualNetworkGateway`, `Internet`, `VnetLocal`, `None`. Appliance routes require exactly one IPv4 IP or named hop; other types omit the IP. Destinations accept canonical IPv4/IPv6 CIDRs or service-tag identifiers. Azure tag availability, IPv6/platform support and gateway-specific restrictions require live validation. `role` is review metadata, not proof that a route is safe for that subnet/service.

Checks reject subscription/pin mismatches, missing set/hop references, incomplete handoff, tenant/subscription-metadata mismatches or non-Enabled subscriptions, duplicate table IDs, duplicate names/destinations within a table, and destination collisions with unrelated live routes. Subscription metadata is read once per target subscription, not copied from expected inputs. Overlapping but different prefixes are allowed for intentional longest-prefix routing and require network review. An existing selected name must be explicitly imported before adoption; AzAPI 2.4.0 rejects creation over an existing child.

## One-Time Ownership Handoff

Do this under a protected change with **all writers frozen**. Do not apply this new state against tables still owned inline. Existing [firewall-routing overlays](../../implementations/platform-lz/firewall-routing/README.md) remain valid for tables not migrated; they are an alternative owner, not an additional central-route layer.

1. Inventory the deployed table IDs, every route name/prefix/next hop and every subnet association. Identify the actual parent and child states, including manual routes, policies and pipelines. Preserve approved BGP behavior. Securely back up states and capture plans; never commit state, credentials or plan files.
2. In each selected parent owner, remove **all configured inline route blocks** while preserving its table resource address/name. With this repo's route-table module, `routes = {}` emits no inline blocks; ensure no root overlay regenerates them. AzureRM treats omission differently from `route = []`, which explicitly removes routes. Do **not** use `route = []`, delete/recreate the table, or run `state rm` on its parent. Verify the actual pinned-provider plan shows no route deletion or table replacement before proceeding; stop on any destructive difference. Never add a blanket `ignore_changes` to every existing table module.
3. If routes are standalone resources in another state, relinquish **only the approved child addresses** without destruction, using reviewed `removed` blocks with `destroy = false` (or an approved backed-up state-transfer procedure). Inline route blocks have no separate child state addresses. Confirm the old owner no longer proposes changes to the transferred routes.
4. Publish the existing `route_table_ids` output map if absent (hub/spoke patterns already expose it). Grant narrow output reads and table-scoped Azure rights. Populate the central inventory and preserve existing route names exactly. Mark handoff/approval controls true only after evidence exists.
5. Import **only existing children being transferred** into the routing root, using their full child IDs and actual stable keys. For example, a reviewed import block in this root is:

   ```hcl
   import {
     to = module.network_routes.azapi_resource.route["orders_app/inspected_common/corporate"]
     id = "/subscriptions/bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb/resourceGroups/orders/providers/Microsoft.Network/routeTables/app/routes/corporate?api-version=2024-05-01"
   }
   ```

   Replace all example identifiers. Newly requested routes are created normally; unrelated existing routes are neither imported nor pruned.
6. Review the **full** central plan: expected imports/child additions or updates only, no unexpected deletes/replacements and no parent changes. If transferring unchanged routes, expect no route-body changes. Validate the old producer plans as well, then unfreeze only after the pilot below succeeds. Do not apply the previous inline configuration again as rollback; that would reintroduce dual ownership.

This is initial integration work, not repeated work for each new UDR. A producer rebuild yielding a different table ID is a new adoption event: inspect the complete delete/create plan and renew approval. A checked `resource_id` pin can force explicit reconciliation of that change.

## Lifecycle And Failure Behavior

- Resource keys are `table_key/set_key/route_key`. Changing a destination or next hop changes the child body, not its parent. Azure name or parent-ID changes replace the **child**. Renaming inventory keys can plan delete/create even with the same Azure name; preserve keys or use reviewed `moved` blocks.
- Removing a route/set selection/table from this state plans deletion of its previously owned children. Empty inventory is inert **only before adoption**; it is not a pause switch afterward. The supplied [mandatory plan policy](../../implementations/platform-lz/workspaces/platform-network-routes/policy/README.md) blocks deletion, replacement and ownership release, including when removing inventory also removes the Terraform guard. The policy must be attached and enforced in HCP; repository files alone do not protect a live apply. Do not use targeted apply as normal deployment.
- One apply spans subscriptions but is **not an atomic network transaction**. During a changed route, traffic may be interrupted. On partial failure, retain the same inventory/state, inspect Azure and completed operations, repair permissions/service failures, refresh and review the retry. Do not delete state or automatically reassign ownership.
- Per-table AzAPI `locks` serialize writes in one provider process only. Enroll central routing and every parent/child writer in the protected network gate used by [network attachments](../../implementations/platform-lz/network-attachments/README.md#shared-hub-gate). State locking alone does not serialize different workspaces. Protect all targeted tables, not just the hub.
- Roll back route *values* with a reviewed configuration revert and complete plan; importing existing routes must not be undone by destroying them. Ownership rollback is a separate coordinated handoff. Keep the run path reachable while changing routing used by agents/private runners.

## Verification

Run the [offline test script](../../implementations/platform-lz/workspaces/platform-network-routes/test.sh). It copies only these sources to temporary space, uses an existing approved local provider mirror, runs `fmt -check`, `validate` and mock plan/apply tests, and removes scratch data. No Azure/HCP calls, full state or persistent repo caches are needed. Root provider versions match central peering: AzAPI 2.4.0, TFE 0.82.0. Its lock file reuses those existing provider checksums; test initialization checks it read-only. Publish/pin the reviewed module release and verify provider locks for actual runner platforms before deployment.

The suite also checks Rego formatting/strict compilation, positive/negative OPA policies and actual Terraform JSON exports using a built-in-only `terraform_data` fixture. That fixture creates local state only in scratch space; it cannot call Azure or HCP. OPA policy presence and mock tests do not certify that production enforcement is enabled. See the [readiness gates and owners](../../implementations/platform-lz/workspaces/platform-network-routes/READINESS.md).

Live acceptance remains required in a small approved hub/spoke pilot:

1. Capture tables/routes, BGP and associations before/after; create a new selected UDR, update its prefix/next hop, and confirm an unrelated route remains identical. Verify table resource IDs/associations did not change and refresh produces no drift in either owner.
2. Review effective routes/next hop from representative NICs and test allowed/denied flows and symmetric firewall return traffic. A successful ARM apply does not prove reachability; UDRs do not create peering, firewall policy or next-hop health.
3. Verify allowed/denied operations with actual plan/apply identities, existing-child import, partial-failure recovery and approved rollback. The shared-gate/bypass controls must be proven externally, not inferred from an input boolean.

References: [Microsoft route-child API](https://learn.microsoft.com/en-us/azure/templates/microsoft.network/2024-05-01/routetables/routes), [AzAPI 2.4.0 resource scopes, locks and import](https://github.com/Azure/terraform-provider-azapi/blob/v2.4.0/docs/resources/resource.md), [AzureRM inline-versus-standalone ownership](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/route_table), [HCP public output reads](https://registry.terraform.io/providers/hashicorp/tfe/0.82.0/docs/data-sources/outputs).
