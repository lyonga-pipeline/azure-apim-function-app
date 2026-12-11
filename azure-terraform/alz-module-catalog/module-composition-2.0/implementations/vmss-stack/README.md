# VMSS Application Stack

Optional `monitoring.application_insights` creates or explicitly reuses an
app-owned component linked to the approved central LAW. It defaults off and
never adopts spoke resources. See [ownership, secure defaults, approved overrides
and live gates](../../application-observability.md).

Composes the VMSS workload and optional app storage, vault, configuration and identity resources in one application infrastructure state. identity_key selects an enabled create/reuse UAMI directly. resource_group_name must match the existing resource_group_id; tenant_id is the approved vault tenant. dependency_monitoring configures app-service diagnostics separately from VMSS AMA/DCR ownership in monitoring.

terraform.tfvars.example creates the application identity and leaves other optional categories empty. Add entries only when the application requires them, using the common [switch contract](../../application-dependencies.md). Windows bootstrap password must be supplied as a protected workspace variable, never in tfvars.

EE supplies pinned gallery image/application versions; CE provisions the VMSS/resources. Keep persistent state external and perform staged current/candidate releases. See [VMSS delivery](../../vmss-delivery.md). A standalone Recovery Services vault is not VMSS backup.

Configure remote state/federation and replace dummy values before terraform init/validate/plan. Tests are mocked. No real Azure readiness or application deployment is implied.
