# Deployment and Production Qualification

The catalogue now includes eleven workload/support compositions plus the same-root Function stack example. Code and mock validation are delivery artifacts, not evidence of a successful Compeer deployment or approved RTO/RPO.

See [security qualification status](security-review.md) for unresolved local scanner findings. They are not suppressed or implicitly approved.

## Resource and release flow

Application intake -> choose versioned pattern -> consume approved spoke/identity/monitoring contracts -> review plan -> provision private resources -> Engineering Enablement deploys application -> validate health/security -> exercise recovery -> publish evidence.

| Owner | Writes | Must not also write |
|---|---|---|
| Network/spoke | RG, subnets/delegations, NSGs, UDR, shared DNS links/forwarders | Application model or app-owned endpoints |
| Cloud Enablement infrastructure workflow | Workload host/service, supported settings, endpoint, explicit RBAC/diagnostics | Images, app artifacts, database documents/schema |
| Engineering Enablement | Image Builder/gallery and signed app/container artifacts; API/Kubernetes/database delivery resources | Terraform-owned resource settings via a competing API |
| Application owner | Probe contract, settings request, data schema, compatibility/recovery tests | Unreviewed portal configuration |
| Security/SRE | Approved policy/DCR/security agent standards and operational recovery | Duplicate policy and Terraform diagnostic objects |

For VMSS/Container Apps release inputs (image/application pin, digest, complete settings map, count/bounds), EE supplies reviewed parameters to the same authorized Terraform writer. This provides ownership without ignores. App Service code remains separately deployable; APIM API configuration and Kubernetes objects have separate, nonoverlapping delivery states.

## Inputs to approve for each application

- Application name/code/owner, environment, data classification, business tier, workload/runtime and supported versions.
- Existing dependency IDs with owner/workspace/contract version; explicitly decide dedicated create versus consume. No automatic create-if-lookup-fails.
- Private subnet/delegation, IPAM, DNS, SCM/API/registry/data-plane deployment access, firewall egress and route symmetry.
- UAMIs/federation, exact data-plane roles, Key Vault references, certificate/rotation ownership, no secrets in examples.
- SKU/capacity/zones, service quotas, availability and recurring cost; thresholds/action groups from the central monitoring implementation.
- Health paths and startup timing, replica/zone safety, release approval/rollback and state externalization.
- Measurable RPO/RTO, dataset size and restore duration, regional availability, immutable/isolation requirements and failback ownership.

## Repeatable validation

1. Run scripts/verify.sh with the pinned providers. It validates all pattern and root configurations and executes mocked plans/applies, positive and negative contracts. The five new root tests load their actual example tfvars and apply only through mock_provider, never Azure. Root examples are dummy values and must not be deployed. CI runs this suite and includes the folder in the existing Checkov scan; passing Terraform tests does not mean the security scan or live qualification has passed.
2. Configure approved HCP state/federation/permissions and real inputs. Plan from the actual deployment network. Reject unexpected deletes/replacements, access expansion or dependency recreation.
   New deployment roots require explicit subscription_id and deployment_tenant_id. Provider auto-registration is disabled; the platform owner registers the required resource providers before deployment (including service, network, identity and monitoring dependencies). Do not grant subscription-wide privilege simply to bypass registration errors.
3. Pilot a representative workload per profile. Validate DNS/private ingress and blocked public ingress, UAMI authentication, registry/secret retrieval, logs in central LAW and expected alerts. Confirm policy does not create a competing writer.
4. Have EE run artifact deployment and a fresh instance/replica recovery test. A healthy resource deployment alone is not an application success gate.
5. Exercise backup restore, failover and failback for each approved business tier; record observed recovery metrics, data consistency and application endpoint changes. Compare a post-test Terraform plan and intentionally reconcile topology changes.
6. Publish reviewed semantic versions with lock files, migration guide, nonproduction upgrade results and signed-off evidence. Consumer roots pin the approved release. Current local relative sources are not registry releases.

## Recovery capability matrix

| Profile | Code configures | Operations/delivery must validate |
|---|---|---|
| VMSS | Pinned disposable host generations, zones and health repair | Current/candidate handoff, external state, artifact rollback, regional rebuild |
| Functions/Web Apps | Private dedicated/reused hosting, health checks | Supported code release/rollback, zone-enabled hosting where approved, external data restore |
| Azure SQL | Database backup retention and private Entra server | Restore endpoint/security/schema, geo strategy, measured RPO/RTO |
| Service Bus | Durable entities, duplicate detection and delivery/dead-letter limits | Message replay/idempotency, regional data versus metadata replication, DLQ operations |
| AKS | Zoned pools, private API, node maintenance | PDB/topology/readiness, PV backup, GitOps recovery, regional deployment |
| Container Apps | Zones, min/max replicas, probes, digest pin | External data recovery, registry/secret DNS, regional origin switch |
| APIM | Zoned classic Premium internal gateway | API policy/auth tests, configuration/certificate recovery and regional ingress |
| Cosmos NoSQL | Continuous backup, ordered regions and account failover | PITR to new account, SDK routing, lag, data integrity and failback |
| PostgreSQL | Zonal HA, retained/geo backups and maintenance | PITR/geo-restore to new endpoint, DB grants, active-zone reconciliation |

Terraform provisions desired resources; approved restore/failover operations are service-specific and are not generic Terraform apply actions. No universal automated regional cutover, data migration, failback or zero-downtime guarantee is included. Immutability, CMK/HSM requirements, app-aware backup and private build-agent capacity need explicit client decisions before release.

## Scope

Implemented profiles are the documented eleven, not every Azure service. Event Hubs, Event Grid, ACR provisioning, Data Factory, Redis/Managed Redis, SQL MI and other data platforms remain intake-driven extensions rather than implied support. Existing platform resources/modules are not automatically covered or certified. AKS and other managed services use their supported platform runtime; only customer-managed VM workloads consume EE golden images through VMSS.
