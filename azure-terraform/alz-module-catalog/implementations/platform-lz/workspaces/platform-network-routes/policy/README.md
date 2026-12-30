# Routing Plan Policy

Scope this policy set **only to the central routing workspace(s)**. It follows this repository's OPA/Rego approach without changing the general landing-zone policy set. [policies.hcl](policies.hcl) selects `data.compeer.network_routes.deny` with `mandatory` enforcement; HCP attachment and permissions still need to be configured externally.

## Blocking Controls

- Only the `module.network_routes` route-child addresses and its `terraform_data.inventory[0]` guard may be managed. Parent tables, subnet associations and other resource ownership are rejected, even if currently no-op.
- All deletions, replacement orders and `forget` ownership releases are blocked, including an emptied inventory whose Terraform guard is removed. Terraform approval booleans cannot waive this control.
- Route writes must target the pinned child API with known parent/name/body. Parent collection writes and unresolved network-changing values are rejected.
- Require complete, non-errored plan JSON with no deferred changes. State JSON, unsupported format majors and malformed inputs are rejected instead of silently passing.
- HCP-wrapped inputs also require run metadata showing manual apply, refresh enabled, no destroy/refresh-only mode, no targeting and no forced replacement. Raw local plan JSON cannot prove those HCP settings; production must use the full HCP input.

Destination semantics, approved next-hop reachability and ownership are checked by Terraform plus network review, not inferred from a policy pass. The policy is an additional control, not a firewall-path test or proof of exclusive ownership.

## Deploy And Prove

1. Create a workspace-scoped OPA policy set with this `policy/` directory as its VCS configuration path. Keep the general estate's existing advisory policies unchanged. Protect policy/inventory source and changes with network/security reviewers.
2. Pin an HCP-supported Rego-v1 runtime and, for agent execution, a compatible HCP agent version. Local verification used OPA 1.18.2 and Terraform 1.11.4; rerun the suite with the exact selected production runtime. Do not assume that the local OPA version is offered by HCP.
3. Verify that this mandatory query is evaluated on the actual workspace's full `input.plan` plus `input.run`, including the plan completion fields. Test a harmless allowed plan and deliberately prohibited plans before any network write. Missing required metadata fails closed and must be reconciled with the actual supported input, not bypassed by weakening policy.
4. Restrict Manage Policy Overrides and policy-set administration to the designated change authority; audit any override. `mandatory` does not remove privileged override/bypass paths. Coordinate the policy with the protected cross-workspace gate; neither replaces the other.
5. Route removal, parent/name replacement, teardown or ownership handoff needs a separately governed, precisely scoped exception and full plan review. Do not turn this policy advisory or grant general override rights for routine route updates. Keep an exception's approver, addresses, purpose and expiry in the change record.

The source assumes the supplied root module address `module.network_routes`. A registry-source change retaining that call name is compatible; a different call path requires a reviewed policy change and tests. Do not globally attach a root-specific policy.

## Offline Checks

The workspace's [test.sh](../test.sh) runs formatting, strict OPA compilation, policy unit tests, Terraform mocks and three real Terraform JSON-export checks. Its built-in-only fixture accepts an empty new state and guard creation, then verifies that removing that guard is denied. There are no Azure/HCP calls.

For a **locally exported** full plan in protected temporary storage:

```bash
opa eval --fail --format=pretty \
  -d policy/network_routes.rego -i /secure/temp/route-plan.json \
  'count(data.compeer.network_routes.deny) == 0'
```

Do not commit plans, states or HCP policy-input exports: they can contain sensitive values. The test runner removes its own scratch files; production artifacts follow the organization's protected retention policy.

References: [HCP OPA inputs and run fields](https://developer.hashicorp.com/terraform/cloud-docs/policy-enforcement/define-policies/opa), [HCP enforcement and override semantics](https://developer.hashicorp.com/terraform/cloud-docs/policy-enforcement/manage-policy-sets), [Terraform plan JSON](https://developer.hashicorp.com/terraform/internals/json-format).
