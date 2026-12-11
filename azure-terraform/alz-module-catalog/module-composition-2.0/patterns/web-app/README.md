# web-app

Optional `monitoring.application_insights` creates or explicitly reuses an
app-owned component linked to the approved central LAW. It defaults off and
never adopts spoke resources. See [ownership, secure defaults, approved overrides
and live gates](../../application-observability.md).

Creates a private Windows/Linux .NET or Node.js Web App, or Linux Python Web App, on dedicated Premium v3 hosting. App delivery owns code; Terraform owns resource configuration.

Select runtime.stack=dotnet (default), node with node_version, or python with python_version. Python requires Linux. Supply Azure-supported versions compatible with the application; a version accepted by the provider is not proof that it is available in the target region. Example inputs: runtime={stack="node",node_version="24-lts"} on Linux, or runtime={stack="python",python_version="3.13"}. Windows Node uses the platform's version syntax (for example ~22 with the pinned provider).

Use the typed inputs in `variables.tf`. For a ready-to-plan root see [implementation](../../implementations/web-app/README.md). Provider defaults are not security policy overrides; public ingress and legacy publishing are not exposed as ordinary options.

Review [deployment prerequisites](../../deployment.md) and [ownership](../../ownership-and-composition.md). Tests here use mocked providers and do not establish live Azure readiness.
