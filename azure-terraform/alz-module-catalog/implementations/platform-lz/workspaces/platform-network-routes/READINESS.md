# Enterprise Readiness

**Verdict: ready for design review and a controlled pilot; production release remains blocked until the external evidence below is approved.** Local mocks and policy tests are not Azure deployment, permission, enforcement or recovery evidence.

## Code Review Outcome

The pattern separates child-route ownership from parent networking, reads approved public workspace outputs, fans shared definitions across subscriptions, and preserves stable addresses for prefix/next-hop updates. It validates allowlisted scopes, actual subscription tenant/ID/state, route conflicts and ownership attestations. The supplied root-specific mandatory OPA policy rejects destructive/unknown/out-of-scope plans and unsafe HCP run modes.

The local suite covers Terraform formatting/validation, mock plans/applies across subscriptions, policy allow/deny cases and actual Terraform JSON exports using a built-in-only fixture. Provider locks and scratch cleanup are checked. No live Azure/HCP validation or production configuration is claimed.

## Required Release Evidence

| Gate | Accountable Owner | Evidence Needed Before Production | Current State |
| --- | --- | --- | --- |
| Inventory and ownership | Network/platform owner, with each producer owner | Actual approved table/route inventory; all selected inline writers stopped; explicit child imports; old and new full plans show no dual ownership or parent replacement | Pending external reconciliation |
| Identity and output access | Authorization/security owner | Exact plan/apply OIDC subjects; table-scoped child permissions plus subscription-metadata read; denied parent/unapproved-table writes; least-privilege HCP output access | Not configured/proven here |
| Policy and deployment gate | HCP/pipeline owner, network change authority | Mandatory workspace-scoped policy running on real HCP input with pinned runtime; allowed/denied run evidence; protected serialization of all overlapping writers; restricted direct run/override paths | Policy supplied; binding/enforcement unverified |
| Azure and forwarding pilot | Network/firewall operations owner | New route and update verified in hub and spokes; unchanged unrelated routes/table IDs/BGP/associations; no-op refresh in both owners; effective routes, ILB/firewall health, symmetric allowed/denied flows | Not executed |
| Failure and rollback | Network incident owner and delivery owner | Controlled partial-failure/retry and value rollback; state/ownership handoff recovery; runner/state access survives the routing change | Not rehearsed |
| Release and operations | Platform service owner | Reviewed immutable source/commit, runner-platform provider checksums, state access/recovery controls, Azure Activity Log/HCP audit retention and change alerts, named support/change owners | Requires organizational sign-off |

All tables in one state share a change and failure boundary. Approve that blast radius; separate production/non-production central roots if their security or approval lifecycles differ. Adding a route remains centralized within each approved boundary.

## Sign-Off Rule

Do not mark production-ready by setting Terraform booleans or passing the local suite alone. Link the release's commit, HCP run/policy results, ownership/import evidence, traffic checks and rollback record to the approved change. Network and security/delivery owners accept that evidence before activation. No cache, plan, state, credentials or temporary evidence should be committed to this folder.
