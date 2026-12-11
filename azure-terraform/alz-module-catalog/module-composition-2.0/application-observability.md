# Application-Owned Observability

Application Insights follows the application lifecycle, not the network spoke.
See the [best-practice alignment and qualification checklist](application-observability-review.md)
for the reviewed controls and remaining production gates.
New components and optional application alerts belong in the application
environment's existing infrastructure HCP workspace, state, subscription and
resource group. No additional telemetry workspace or shared deployment identity
is required. Keep networking and application deployment identities separate,
with separate production and nonproduction scopes.

## Ownership

| Owner | Resources and responsibilities |
|---|---|
| Platform management | Approved central Log Analytics workspace (LAW), retention, shared action groups, workbooks, access model |
| Connectivity | AMPLS membership, Azure Monitor private endpoints, central private DNS and routing |
| Platform engineering | Versioned base modules, workload patterns and approved security profiles |
| Platform policy | Independently reviewed Audit/Deny rollout after compatibility testing |
| Application infrastructure | Application Insights component, component-scoped publisher grants, optional app alert |
| Application delivery | Compatible SDK/OpenTelemetry instrumentation, role names, runtime identity selection and telemetry verification |

The existing spoke blueprint and all resources already owned by it are unchanged.
Do not disable its creation switch on an existing deployment to "move" a component:
that can schedule destruction. Use explicit read-only reuse, or a separately
reviewed state migration with backup and a no-change plan. This feature performs
no import, state move or automatic adoption.

## Opt In

Supported in `resource-services`, `windows-function-app`, `web-app`,
`vmss-application`, `aks`, `container-apps` and `api-management`, plus their
deployment roots. Function/Web/VMSS stack roots create at most one component in
the application layer, never a second one in dependency composition.
Database and broker patterns do not independently create app components; compose
telemetry once in the owning application/dependency root instead.

The default is off. Keep the approved central LAW input supplied by
platform-management outputs, not an app-selected replacement. For example,
merge this configuration into the pattern's existing `monitoring` input:

```hcl
monitoring = {
  log_analytics_workspace_id = local.approved_central_law_id
  diagnostics_owner         = "policy"
  application_insights = {
    enabled                     = true
    naming                      = { appcode = "orders", domain = "internal-apps", environment = "dev" }
    private_link_ready          = true
    entra_instrumentation_ready = true
    sampling_percentage         = 100
    daily_data_cap_gb           = 5
  }
}
```

These readiness booleans are reviewed attestations, not a connectivity test.
The VMSS pattern retains its existing diagnostics/AMA contract; add the LAW and
`application_insights` fields alongside it. Existing pattern-specific monitoring
requirements still apply.

New components/alerts use the existing naming and platform-tags helpers.
Provide `tags` containing `application`, `owner`, `source_repo`, `created_on`,
`criticality_tier`, `data_classification`, `lifecycle_state`, `cost_center`,
`gl_category` and `dr_tier`. Naming supplies appcode/environment; optional
`modified_on` and `expiration_date` retain their platform meanings. Sandbox
lifecycles require expiry. Names and tag values must pass the existing catalogue
rules. `TerraformOwner` and `TelemetryOwner` are the app workspace owner.

## Defaults and Overrides

| Setting | Default / change control |
|---|---|
| LAW | Required approved central workspace; never created or reconfigured here |
| Local auth | Disabled; explicit approved compatibility exception required |
| Internet ingestion/query | Both disabled; separate explicit exceptions required |
| IP masking / cap notifications | Enabled |
| Daily cap / sampling | 5 GB / 100%; app may tune positive cap and sampling above 0 through 100 |
| Retention | Existing central LAW/table governance; this feature does not mutate it |
| App alert | Off; optional failed-request metric threshold, severity and timing |
| Routing | Existing action-group ARM IDs only; no shared action groups created |

Public access or local authentication requires `approved_security_exception`
with a nonempty `reference` and the corresponding
`allow_local_authentication`, `allow_public_ingestion` or `allow_public_query`.
Direct module callers must obtain approval through protected configuration and
review; Terraform input values alone cannot establish organizational approval.
Vending scopes protected exceptions to the selected application/environment and
rejects self-approved exceptions and mismatched LAW/naming inputs.
Intake also checks each requested security relaxation against its specific
approved permission and requires boolean readiness attestations before bootstrap.
Azure Policy and RBAC remain independent controls; this change deploys no Deny
policy and is not evidence to close an operational acceptance item.

Caps are not precise budget enforcement, and reaching one can blind monitoring.
Coordinate SDK sampling and cost limits; do not assume every instrumentation path
honors the component sampling percentage.

## Runtime Identity and Reuse

Web/Function patterns wire the connection string and Entra authentication setting
to their supplied runtime UAMI and grant Monitoring Metrics Publisher only on the
component. They do not install an SDK or prove supported auto-instrumentation.
Legacy externally supplied connection strings remain supported, but cannot be
combined with the new enabled capability in the same runtime pattern.

For `resource-services`, select enabled declared runtime identities with
`telemetry_identity_keys`. Other hosts use explicit
`publisher_principal_ids = { runtime = "<principal UUID>" }`. Configure AKS
workload federation, Container Apps/VMSS instrumentation and APIM telemetry
integration separately through their delivery owners; a component alone does
not enable telemetry. Never put deployment identities in publisher lists.
Use each managed principal once across resolved and explicit publishers. Aliases
for the same principal are rejected case-insensitively to avoid duplicate Azure
role assignments. An explicit key cannot override a resolved runtime identity,
and unresolved identity selections fail rather than silently doing nothing.

Use `mode = "existing"` plus
`existing = { id = "<component ARM ID>", owner = "<current workspace>", security_verified = true, evidence_reference = "<approved evidence>" }`
to consume a component without adopting it. The data lookup verifies its actual
ID and central LAW binding. AzureRM's lookup does not expose its auth/network
configuration: `security_verified` is the existing owner's attestation, not an
API-observed security check. Specify the matching approved flags/readiness.
Reuse makes no component changes and creates no publisher grants by default.
`manage_existing_telemetry_access = true` explicitly permits component-scoped
grants after owner review; `manage_telemetry_access = false` disables grants in
either mode. Optional app alerts still belong to the app state.
Sampling/cap/security flags do not reconfigure a reused component; changes to it
must go through its current owner. The optional failed-request count alert is a
configurable baseline, not a workload SLO/error-budget or availability guarantee.

## Release and Live Gates

Publish and verify an immutable pattern release before vending adoption. Protected
vending pattern configuration maps that release to contract revision
`application-insights-v1`; old releases retain their frozen base snapshots.
Do not relabel an old release as telemetry-capable or use the illustrative registry
source/version from architectural notes. See the [vending guide](../implementations/spoke-vending/README.md#application-telemetry-releases).

Before a live rollout:

1. Confirm the correct central LAW, environment isolation, resource-context access
   and minimum cross-subscription workspace-link permissions with platform/IAM.
   This module grants no central LAW query access or shared-key permissions.
2. Review SDK/host Entra support before disabling local auth; browser SDKs and
   some automatic instrumentation paths need a separately approved strategy.
3. Have Connectivity register the new component with the approved AMPLS and
   verify DNS/routing. Linking a LAW does not establish private connectivity.
   The nonsecret `application_insights` output exposes component ID/owner and
   `private_link_registration_required` for this handoff. This module creates
   no AMPLS/private DNS resources. Coordinate registration before enabling
   runtime telemetry; use an explicitly reviewed staged plan where necessary.
4. Verify authenticated telemetry ingestion, denied unauthorized/public access,
   application-specific query isolation, alert delivery, pilot apply and a
   no-change second plan.

Local mocks validate contracts and failure paths, not these live gates. Sensitive
connection details stay inside runtime wiring and Terraform state, not public
root outputs. Restrict backend access accordingly.

References: [Entra instrumentation compatibility](https://learn.microsoft.com/en-us/azure/azure-monitor/app/azure-ad-authentication),
[workspace-based components and linking permissions](https://learn.microsoft.com/en-us/azure/azure-monitor/app/create-workspace-resource),
[daily-cap limitations](https://learn.microsoft.com/en-us/azure/azure-monitor/logs/daily-cap).
