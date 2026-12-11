# Private Container Apps

Optional `monitoring.application_insights` creates or explicitly reuses an
app-owned component linked to the approved central LAW. It defaults off and
never adopts spoke resources. See [ownership, secure defaults, approved overrides
and live gates](../../application-observability.md).

Creates or reuses an internal environment and deploys a map of applications. Created environments use a delegated VNet subnet, zone redundancy, a Consumption workload profile and central LAW native logs. Applications use user-assigned identity, private-registry image digests, HTTPS-only ingress, startup/readiness/liveness probes, HTTP scaling and at least two minimum replicas.

The app must implement health_path for readiness, liveness_path (default /health/live) and startup_path (default /health/startup). Override paths to match the actual app. Liveness must not fail just because an external database is unavailable; use readiness to remove an unready replica from service without a restart cascade. Review the startup budget against measured warm-up time.

## Dependencies and single writers

The network owner supplies the delegated Microsoft.App/environments infrastructure subnet, routing, DNS and firewall egress. For a new internal environment, publish its output default_domain as the private DNS zone with wildcard and apex A records pointing to environment_static_ip, and link/forward it to clients. DNS stays network-owned; this root deliberately does not mutate shared zones. Environment recreation can change these values and requires a coordinated DNS change.

For reuse, set environment.mode=existing, name, existing_resource_group_name and existing_owner. The environment remains read-only; verify its zone redundancy, workspace destination, workload profile, routing and DNS with that owner. Only applications are owned here.

Grant each UAMI AcrPull (or the approved ABAC repository reader role) and Key Vault Secrets User at the required resource scope before deployment. Registry/token bootstrap and secret values are not created by this root. Key Vault references contain IDs only. Plain environment_variables must contain no credentials; the complete map and secret reference map are Terraform-owned. Disallow duplicate secret environment-variable names during review.

Internal environment ingress is private even though an app's external_enabled is true: external means reachable from outside the environment through its internal load balancer, not a public Azure ingress endpoint. Route approved edge traffic through private connectivity; do not publish origin public IPs.

## Delivery, scaling and monitoring

Engineering Enablement builds/scans/signs images and supplies approved sha256 digests, environment settings and probe paths through the single authorized Terraform release. It must not use a second az containerapp update writer. This profile uses single-revision traffic and readiness-controlled transition, not weighted canary deployment. Native replica autoscaling is bounded by Terraform-owned min/max; no one externally patches those bounds.

Native environment log destination is necessarily environment-owned. monitoring.diagnostics_owner selects Terraform or policy for environment metrics diagnostic settings, not ownership of native log destination. Reuse never rewrites environment telemetry. Approved application log content must not contain secrets.

## Recovery

Minimum replicas and zones address instance/zone outages, not data or region recovery. Containers keep persistent state in external approved stores. To recover regionally, redeploy into an approved second environment, restore data first, validate identity/registry/secret/DNS reachability and switch the edge origin after health checks. No automatic cross-region failover or persistent store is created.

Use [the deployment root](../../implementations/container-apps) and [release gates](../../production-readiness.md).
Reference: [Container Apps VNet configuration](https://learn.microsoft.com/en-us/azure/container-apps/custom-virtual-networks).
