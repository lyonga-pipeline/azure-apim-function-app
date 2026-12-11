# Web Application Stack

Optional `monitoring.application_insights` creates or explicitly reuses an
app-owned component linked to the approved central LAW. It defaults off and
never adopts spoke resources. See [ownership, secure defaults, approved overrides
and live gates](../../application-observability.md).

Deploy the Web App and only the app dependencies selected in the same tfvars file. The shared spoke continues owning networking and shared DNS. The app's identity_key resolves directly from resource-services create/reuse outputs; no copied IDs.

Start with terraform.tfvars.example. Optional app data storage and App Configuration are disabled; app identity and vault are enabled. Enable only what is needed, supply the network contracts, and choose create or existing for each dependency. Configure the plan, runtime and nonsecret settings under application.

Configure protected remote state/federated Azure access; replace dummy values, run terraform init/validate and terraform plan -var-file=terraform.tfvars.example. Review before apply. See [ownership/switches](../../application-dependencies.md). Keep repository hierarchy for child sources. EE owns code delivery and runtime secret/config values; Terraform owns host/settings/reference maps.
