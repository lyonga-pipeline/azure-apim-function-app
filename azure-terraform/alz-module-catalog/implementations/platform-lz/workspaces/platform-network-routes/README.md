# Platform Network Routes Workspace

One new platform-owned HCP workspace owns selected hub **and** spoke UDRs across approved subscriptions. Existing hub/spoke workspaces keep their tables, subnets and associations. Follow the [pattern design and ownership handoff](../../../../patterns/terraform-azapi-compeer-network-routes/README.md) before adopting any existing table.

Status: code and local controls are ready for design review and a controlled pilot, **not yet production-certified**. [READINESS.md](READINESS.md) records the remaining release gates and evidence owners. This is a reusable root, not a created/configured HCP workspace or a reconciled production route inventory.

## Configure Once

1. Bind a **new** HCP workspace to this directory on the reviewed branch. As with the other VCS-driven platform roots, backend/org/project binding is configured in HCP; no backend block or deployed-workspace reassignment is supplied here. Use a reviewed immutable pattern release for the real Compeer deployment. The local source follows the catalog's existing layout.
2. Complete the one-time route ownership handoff. Existing hub/spoke public `route_table_ids` maps supply IDs. If a deployed root does not publish that output, add a pass-through once; the central inventory's `output_key` selects the existing map key. Never infer deployed IDs from naming examples.
3. Review and populate [terraform.tfvars.example](terraform.tfvars.example) through normal Git/HCP inputs. It is not auto-loaded, uses illustrative IDs/workspaces/CIDRs and deliberately has **false** handoff/gate controls. Protect inventory and HCP variable overrides. The default empty inventory makes no Azure changes; do not empty an adopted inventory to pause it.
4. Configure identity/output permissions below and enroll this workspace alongside all overlapping table owners in the existing protected network gate. Attach the [scoped mandatory OPA policy set](policy/README.md), require complete plan approval and restrict non-speculative run/override paths. Disable independent auto-apply/destroy paths. No HCP policy attachment, pipeline/environment or Azure role is created by this root.
5. Import approved existing children, review the full plan, then perform the gated pilot apply in HCP. Do not run a local live apply. Tests use mocks and need no credentials.

## Identity And Permissions

Use the existing central-peering federation convention: HCP environment variables `TFC_AZURE_PROVIDER_AUTH=true`, `TFC_AZURE_PLAN_CLIENT_ID`, `TFC_AZURE_APPLY_CLIENT_ID`; exact tenant/org/project/workspace/plan-or-apply subjects. HCP injects `tfc_azure_dynamic_credentials` file paths. Keep `allow_local_cli_auth=false` in HCP; never commit tokens, client secrets or credential files. Set `tenant_id` and `execution_subscription_id` as Terraform-category variables; HCL objects/maps also use that category when entered in HCP.

AzAPI addresses each parent by full ARM ID, just like central peering. The execution subscription is starting context, **not** the destination for every route. This root uses one same-tenant principal per run phase with scoped access to every approved target. It does not require a provider alias for each new spoke or attempt unsupported dynamic AzureRM provider selection. Different tenants or separately required credentials need explicit separate provider/root composition and are outside this root's contract. Azure subscriptions must already have Microsoft.Network registered.

Have the authorization owner create/reuse a narrow custom role and assign it at **each approved route-table scope**, not whole-subscription Network Contributor:

| Identity | Required ARM Actions At Table Scope |
| --- | --- |
| Plan/read | `Microsoft.Network/routeTables/read`, `Microsoft.Network/routeTables/routes/read` |
| Apply | The read actions plus `Microsoft.Network/routeTables/routes/write` and `Microsoft.Network/routeTables/routes/delete` |

No table write/delete, subnet join/write, role assignment or provider-registration rights are required by this pattern. The allowlist is an additional Terraform guard, not an RBAC boundary. Apply credentials require deletion rights for approved lifecycle operations; external policy must block unapproved deletes. Validate the actual role with allowed and denied operations before rollout.

Both plan and apply identities also need `Microsoft.Resources/subscriptions/read` at each approved **subscription scope** for the tenant/ID/state metadata check. Grant that single read action through the authorization owner; do not expand it to subscription-wide Reader or Network Contributor. A table-scoped role alone does not cover this parent-scope request. See [Microsoft subscription metadata](https://learn.microsoft.com/en-us/rest/api/resources/subscriptions/get?view=rest-resources-2022-12-01) and [resource-management actions](https://learn.microsoft.com/en-us/azure/role-based-access-control/permissions/management-and-governance#microsoftresources).

The `tfe` provider separately needs narrowly approved read access to the listed producer workspaces' non-sensitive outputs. Azure federation does not grant HCP access. Do not use organization-owner credentials or download full producer state for this purpose. Restrict producer readers and protect their published output changes.

## Ordinary Route Change

Edit a route **once** in `route_sets`, or update its named IP once in `next_hops`. All tables already selecting that set receive the new value in this workspace's next reviewed plan/apply. Hub/spoke workspaces do not run. Adding a new table requires one central registration and initial handoff/RBAC; adding a new route to an existing set does not.

The example uses a common inspection set on all three tables, a spoke-only default set and a hub-only return-path set. It is not the full Compeer firewall matrix. Do not copy it onto gateway, management, App Gateway or firewall trust/untrust/partner tables without their service-specific design. Preserve BGP/association settings with the current parent owner.

One state shares credentials, change approval and failure scope across its selected tables. Keep that inventory within an approved operational/security boundary. Where production and non-production require separate identities/approvers, use separate central roots/states per boundary; each still updates its hub/spoke routes in one apply. This is not a reason to restore a separate route writer in every spoke.

## Local Verification

```bash
bash implementations/platform-lz/workspaces/platform-network-routes/test.sh
```

Run from the catalog root with Terraform and a Rego-v1-capable OPA CLI. An approved local provider mirror defaults to `~/.terraform.d/plugin-cache`; set `COMPEER_PROVIDER_MIRROR` to another mirror if needed. The script has no network fallback. Azure/HCP tests use mocked providers; a separate built-in-only local fixture checks exported plan JSON and is auto-cleaned with all scratch data. Live Azure plan, import and traffic validation are deliberately separate approvals; see the pattern's acceptance checklist.
