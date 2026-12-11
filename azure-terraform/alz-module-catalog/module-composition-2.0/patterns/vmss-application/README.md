# vmss-application

Optional `monitoring.application_insights` creates or explicitly reuses an
app-owned component linked to the approved central LAW. It defaults off and
never adopts spoke resources. See [ownership, secure defaults, approved overrides
and live gates](../../application-observability.md).

Creates disposable Windows/Linux application VMSS generations from Engineering Enablement-owned pinned Gallery image and application versions. No standalone workload VM, Image Builder or gallery publishing is included.

Use the typed inputs in `variables.tf`. For a ready-to-plan root see [implementation](../../implementations/vmss-application/README.md). Provider defaults are not security policy overrides; public ingress and legacy publishing are not exposed as ordinary options.

Review [deployment prerequisites](../../deployment.md) and [ownership](../../ownership-and-composition.md). Tests here use mocked providers and do not establish live Azure readiness.
