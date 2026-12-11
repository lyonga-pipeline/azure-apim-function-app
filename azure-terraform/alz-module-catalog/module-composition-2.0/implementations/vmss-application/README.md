# Deploy vmss-application

Optional `monitoring.application_insights` creates or explicitly reuses an
app-owned component linked to the approved central LAW. It defaults off and
never adopts spoke resources. See [ownership, secure defaults, approved overrides
and live gates](../../application-observability.md).

Creates disposable Windows/Linux application VMSS generations from Engineering Enablement-owned pinned Gallery image and application versions. No standalone workload VM, Image Builder or gallery publishing is included.

1. Create/select the approved HCP workspace or configure the approved remote backend before applying. Use an environment-specific federated identity; do not embed credentials in files.
2. Replace dummy values in `terraform.tfvars.example` with approved client inputs. The resource group and shared networking must already exist.
3. Run `terraform init`, `terraform validate`, then `terraform plan -var-file=terraform.tfvars.example` and review the complete plan.
4. Apply only through the approved change workflow, then complete private connectivity, authorization, telemetry and application health validation. Run a second no-change plan.

The root forwards typed inputs to [the composition](../../patterns/vmss-application/README.md). See [deployment prerequisites](../../deployment.md) and [VMSS release handoff](../../vmss-delivery.md). No live deployment has been performed for these examples.
