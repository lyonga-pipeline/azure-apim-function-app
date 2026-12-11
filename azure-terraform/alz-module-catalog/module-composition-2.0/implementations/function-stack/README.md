# Function Stack Composition

Optional `monitoring.application_insights` creates or explicitly reuses an
app-owned component linked to the approved central LAW. It defaults off and
never adopts spoke resources. See [ownership, secure defaults, approved overrides
and live gates](../../application-observability.md).

Use enabled/mode switches to select only required dependencies; see the [ownership guide](../../application-dependencies.md). hosting_plan optionally selects a reusable plan; runtime and application_settings expose supported customizations. Function host storage/identity remain required and their keys must select enabled entries.

This root composes resource-services and a Function App in one state with direct module-output dependencies. Identity, host storage and optional vaults use explicit create/reuse mode; no ID copying between modules is required. Missing resource map keys fail rather than choosing a default.

Replace dummy tfvars inputs and configure remote state and federated identity before planning. Existing dependencies stay owned externally. New dependencies, the Function App and their app-specific endpoints are owned by this root. Explicit access_bindings may grant approved application data roles; creating a vault alone does not grant access. Application secret values/references follow the approved delivery workflow.

See [deployment](../../deployment.md). This is a wiring example, not a separate provider or duplicate resource implementation.

`composition_contract` exposes dependency owners and endpoint edges, selected plan ownership, host-role writer and telemetry. `services` forwards protection metadata, containers and endpoint IDs. These are nonsecret mappings, not connectivity/approval evidence. See the [full lifecycle and screenshot mapping](../../composition-and-lifecycle.md).

`host_rbac_owner` defaults to `terraform`; `external` creates no host assignments here and requires a named authorization-owner handoff. The selected host identity/account's reserved host roles cannot also appear in generic `access_bindings`. Separate application data grants remain supported. New host storage must declare blob, queue and table endpoints for this private host profile; reused storage requires the existing owner's network evidence. These guards intentionally reject incomplete or conflicting compositions before deployment.
