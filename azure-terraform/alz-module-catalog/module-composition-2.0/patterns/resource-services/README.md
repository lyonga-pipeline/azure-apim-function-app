# resource-services

Optional `monitoring.application_insights` creates or explicitly reuses an
app-owned component linked to the approved central LAW. It defaults off and
never adopts spoke resources. See [ownership, secure defaults, approved overrides
and live gates](../../application-observability.md).

Optional application dependencies use enabled and mode=create|existing per named entry. Empty maps disable a category. Supported dependencies are UAMIs, storage (including private blob containers), Key Vault and App Configuration, plus explicit scoped data-access bindings. See the [ownership/switch guide](../../application-dependencies.md) and create/reuse/disabled example tfvars in the deployment root.

Creates application-owned identities, private storage and vaults, or reads existing owner-managed services. Reused dependencies are never redeclared as resources.

Use the typed inputs in `variables.tf`. For a ready-to-plan root see [implementation](../../implementations/resource-services/README.md). Provider defaults are not security policy overrides; public ingress and legacy publishing are not exposed as ordinary options.

Review [deployment prerequisites](../../deployment.md) and [ownership](../../ownership-and-composition.md). Tests here use mocked providers and do not establish live Azure readiness.
