# Function Stack Composition

Optional `monitoring.application_insights` creates or explicitly reuses an
app-owned component linked to the approved central LAW. It defaults off and
never adopts spoke resources. See [ownership, secure defaults, approved overrides
and live gates](../../application-observability.md).

Use enabled/mode switches to select only required dependencies; see the [ownership guide](../../application-dependencies.md). hosting_plan optionally selects a reusable plan; runtime and application_settings expose supported customizations. Function host storage/identity remain required and their keys must select enabled entries.

This root composes resource-services and a Function App in one state with direct module-output dependencies. Identity, host storage and optional vaults use explicit create/reuse mode; no ID copying between modules is required. Missing resource map keys fail rather than choosing a default.

Replace dummy tfvars inputs and configure remote state and federated identity before planning. Existing dependencies stay owned externally. New dependencies, the Function App and their app-specific endpoints are owned by this root. Explicit access_bindings may grant approved application data roles; creating a vault alone does not grant access. Application secret values/references follow the approved delivery workflow.

See [deployment](../../deployment.md). This is a wiring example, not a separate provider or duplicate resource implementation.
