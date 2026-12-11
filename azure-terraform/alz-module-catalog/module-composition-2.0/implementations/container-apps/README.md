# container-apps deployment root

Optional `monitoring.application_insights` creates or explicitly reuses an
app-owned component linked to the approved central LAW. It defaults off and
never adopts spoke resources. See [ownership, secure defaults, approved overrides
and live gates](../../application-observability.md).

See [pattern contract](../../patterns/container-apps/README.md) and [portfolio deployment gates](../../production-readiness.md). Configure an approved remote backend/HCP workspace and federated identity. Replace all dummy values in `terraform.tfvars.example`; run `terraform init`, `terraform validate`, then `terraform plan -var-file=terraform.tfvars.example`. Review real network, RBAC, cost and replacement effects before apply. Keep the repository hierarchy for child module sources. Existing resources require explicit import/adoption review; this root never silently adopts them.
