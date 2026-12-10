# Deploy azure-sql

Creates Entra-only Azure SQL server/database composition or workload databases on an existing owner-managed server. Schema deployment and app database users remain deployment responsibilities.

1. Create/select the approved HCP workspace or configure the approved remote backend before applying. Use an environment-specific federated identity; do not embed credentials in files.
2. Replace dummy values in `terraform.tfvars.example` with approved client inputs. The resource group and shared networking must already exist.
3. Run `terraform init`, `terraform validate`, then `terraform plan -var-file=terraform.tfvars.example` and review the complete plan.
4. Apply only through the approved change workflow, then complete private connectivity, authorization, telemetry and application health validation. Run a second no-change plan.

The root forwards typed inputs to [the composition](../../patterns/azure-sql/README.md). See [deployment prerequisites](../../deployment.md). No live deployment has been performed for these examples.
