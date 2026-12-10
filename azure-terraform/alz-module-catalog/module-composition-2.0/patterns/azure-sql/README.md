# azure-sql

Creates Entra-only Azure SQL server/database composition or workload databases on an existing owner-managed server. Schema deployment and app database users remain deployment responsibilities.

Use the typed inputs in `variables.tf`. For a ready-to-plan root see [implementation](../../implementations/azure-sql/README.md). Provider defaults are not security policy overrides; public ingress and legacy publishing are not exposed as ordinary options.

Review [deployment prerequisites](../../deployment.md) and [ownership](../../ownership-and-composition.md). Tests here use mocked providers and do not establish live Azure readiness.
