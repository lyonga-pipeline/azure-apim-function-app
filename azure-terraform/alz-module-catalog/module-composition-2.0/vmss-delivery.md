# VMSS Resource and Application Delivery Handoff

## Accepted Context

The supplied design replaces long-lived manually maintained hosts with VMSS-managed disposable application hosts. It separates OS/dependency/agent images from versioned application bundles, both in Compute Gallery. Engineering Enablement owns Image Builder, certification, gallery publication, install scripts and application delivery. Cloud Enablement consumes those releases to provision resources.

This is the new workload pattern only. It does not replace existing platform VMs or migrate on-prem/legacy hosts in place. Stateful or AD-dependent applications require remediation/exception review before entering this profile.

## Code Behavior

- Uniform Windows or Linux VMSS per release key, private NICs and existing App Gateway/internal load-balancer pools.
- Explicit OS image and exactly one application bundle version ID; no latest or automatic Gallery Application upgrade. Dependencies/agents belong in the image.
- Trusted Launch, managed boot diagnostics, rich-state application health extension 2.0, health-based Replace repair and two-zone/two-instance default. Images and sizes must support these requirements. The health endpoint must return a 2xx response with a valid ApplicationHealthState JSON field (for example {"ApplicationHealthState":"Healthy"}); a generic 200 alone is not sufficient.
- AMA/DCR is Terraform-owned or policy-owned, not both. Existing image-baked Automox/Cribl/security agent onboarding must be sanitized and uniquely enrolled per clone by the image/delivery workflow. Windows automatic updates are disabled in the initial OS profile to avoid a competing patch executor; Automox owns approved patch execution, while image refresh remains Engineering Enablement-owned. Linux images must likewise disable competing unattended package updates.
- Image or application pin changes alter the physical VMSS name, requiring a fresh host generation rather than preserving guest drift through an in-place application update.
- AzAPI owns the complete model, including treatFailureAsDeploymentFailure. This avoids a second patch resource fighting AzureRM over the same application profile.
- Capacity is Terraform-owned. External autoscale/schedule/wake-up tools must submit capacity through this same approved writer. No ignore_changes on capacity. This trades immediate autoscale for explicit ownership in this initial profile.
- No standalone VM resource or Image Builder/gallery publisher is created here.

## Deployment Sequence

1. Engineering Enablement builds/scans/tests the generalized OS image, verifies clone identity/agent hygiene, publishes a certified pinned image and compatible Gallery Application bundle. Gallery install scripts must fail with nonzero status and perform all required first-boot configuration without embedded secrets.
2. App release submits image/application IDs, target environment, capacity and readiness contract to the authorized infrastructure workflow. Credentials/RBAC are scoped to approved resources; avoid broad VMSS write access for separate deployment tools.
3. Preserve the current release key and add a candidate key in releases. Candidate host generation installs from a clean OS and runs health probes. Shared ingress pools receive both generations; only healthy instances should serve traffic.
4. Engineering Enablement validates package installation, telemetry, synthetic authenticated requests, dependency access and state correctness. Gallery application provisioning success is necessary but not a complete readiness test.
5. After approval, remove the previous release key in a second reviewed apply. Drain existing connections through the approved ingress workflow before removal. Retain gallery versions and the release manifest for rollback.
6. Rollback adds the previously certified pins as a candidate, verifies health and then retires the failing generation. Database/schema compatibility must be reviewed; an old binary is not a data rollback.

Do not edit pins on the sole running release key and assume create_before_destroy provides a health-gated cutover. It only orders resource operations. The current/candidate two-apply process is the supported guarded rollout; extra capacity/quota and temporary cost are required. Zero downtime is a workload/test outcome, not a guarantee.

## Scale to Zero and Screenshot Corrections

The pasted document limits scheduled downtime to nonprod. This code allows zero only with allow_scale_to_zero=true and a nonprod environment. A wake-up service, user authorization, concurrency protection, schedule pipeline, status UI and cost policy are not supplied by this resource pattern. Keep nonzero capacity unless that separately owned capability is approved and tested.

The screenshot's claim that App Gateway request-rule priority automatically fails over to a wake-up backend is not established by normal request-rule priority. Validate an explicitly supported routing capability before implementing that design; do not conflate routing-rule priority with backend-health failover. Health checks must never wake an intentionally stopped workload.

Manual guest troubleshooting/emergency patching is temporary: record it, rebuild it into approved image/application source, certify and replace affected hosts. Do not delete gallery versions referenced by live/candidate/rollback manifests merely because they are old.

## Outstanding Client Inputs

Approved gallery/image/application IDs, regional replication/certification evidence, OS licensing, quota, pool/listener/probe/drain ownership, deployment identity and remote state, app health behavior, secrets enrollment, DCR and operations owner, rollout approvals and state externalization evidence. Regional DR, automatic rollbacks, domain-join remediation and autonomous wake-up remain separate designs.

References: [VM Applications and failure handling](https://learn.microsoft.com/en-us/azure/virtual-machines/vm-applications), [rich-state health extension](https://learn.microsoft.com/en-us/azure/virtual-machine-scale-sets/virtual-machine-scale-sets-health-extension), [Application Gateway routing rules](https://learn.microsoft.com/en-us/azure/application-gateway/configuration-request-routing-rules).
