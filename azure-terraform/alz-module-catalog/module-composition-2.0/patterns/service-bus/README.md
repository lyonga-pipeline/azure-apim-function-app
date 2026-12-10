# service-bus

Creates private Premium messaging infrastructure and workload entities or reuses a shared namespace. Sender/Receiver access is explicitly scoped.

Use the typed inputs in `variables.tf`. For a ready-to-plan root see [implementation](../../implementations/service-bus/README.md). Provider defaults are not security policy overrides; public ingress and legacy publishing are not exposed as ordinary options.

Review [deployment prerequisites](../../deployment.md) and [ownership](../../ownership-and-composition.md). Tests here use mocked providers and do not establish live Azure readiness.
