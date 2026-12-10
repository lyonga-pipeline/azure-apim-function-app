# Platform Monitoring Implementation

Deploy the Azure monitoring controls for OBS-04 (210945), OBS-06 (210946), NET-17 (211815) and NET-30 (211816). This root composes existing catalogue alert/observability modules with collection profiles and explicit onboarding inventories. It does not recreate the management-owned Log Analytics workspace, Sentinel instance, VMs, networks or centralized diagnostic settings.

The [meeting decisions](docs/meeting-decisions.md) define the current baseline: one central LAW for Azure-native logs and Sentinel, the existing Windows event DCR, Cribl security collection, no new-LZ SolarWinds and Datadog pilot only. Optional Sentinel resources remain in `security-integrations/`; do not duplicate SOC ownership. Blob Logpush (`cloudflare-delivery/`) and evidence exports require separate exceptions and are not the baseline. [Deployment and acceptance](docs/deployment.md) explains commissioning.

Use separate Terraform states per environment, target subscription and region, but point them to the same central LAW through `azurerm.workspace`. Separate state does not require separate LAW resources. One central state owns workspace alerts, retention and Sentinel; satellite states set `manage_workspace_alerts=false` and `manage_table_retention=false`. Keep existing action-group ownership and approve cross-region collection explicitly.

## Deployment flow

```mermaid
flowchart LR
  Policy[Platform policy owner] --> Diagnostics[Resource and subscription diagnostics]
  Inventory[VM and VNet owner outputs] --> Root[Monitoring root]
  Root --> AMA[AMA and collection associations]
  Root --> Flow[VNet flow logs and Traffic Analytics]
  Root --> Paths[Connection Monitor probes]
  AMA --> LAW[Single central LAW and Sentinel]
  Diagnostics --> LAW
  Flow --> LAW
  Paths --> LAW
  LAW --> Alerts[Log alerts and seven workbooks]
  Metrics[Native metrics and health events] --> Alerts
  Alerts --> Routes[Page / ticket / digest action groups]
```

The platform policy initiative remains the only diagnostic-settings owner, as required by the standard. Do not deploy another diagnostic setting from this root. Use `governance/` only if no existing governance state owns the relevant assignments. It assigns approved existing definitions/initiatives, grants explicit policy-identity RBAC and starts explicitly requested remediation batches. Definition IDs, parameter schemas and role requirements must come from the actual approved initiatives, not guessed examples. Existing catalogue `platform-policy/flow_logging_policy.tf` provides the policy-owned VNet-flow-log path; do not also enroll those VNets in this root's `flow_logs`.

## Delivered controls

| Story | Implementation | Required acceptance evidence |
|---|---|---|
| 210945 / OBS-04 | Three action-group routes; ingestion silence/delay, >25% volume spike/drop, per-source silence, VM heartbeat/memory/disk alerts; native CPU, availability, connection-path and workspace SLI alerts; Service/Resource Health; optional Sentinel playbook health and additional KQL/native alerts | Real page and ITSM ticket, alert recovery, KQL execution and actual source coverage |
| 210946 / OBS-06 | Windows, domain-controller, Linux and CEF-forwarder DCRs; AMA install or reuse; system/UAMI authentication; DCE associations; Perf, Event, SecurityEvent, Syslog, CommonSecurityLog | Fresh VM-scoped data, identity/private-network tests and healthy Defender sensor evidence |
| 211815 / NET-17 | VNet-targeted flow logs v2, 90-day raw retention, 10-minute Traffic Analytics, existing storage and watcher reuse | Actual VNet traffic in raw storage and NTANetAnalytics, retention and ingestion-cost review |
| 211816 / NET-30 | Watcher creation/reuse, Windows/Linux watcher extensions, repeatable TCP path tests and ChecksFailedPercent alerts | ER/onprem, SDWAN and spoke/hub probes return recent successful samples; latency and fail/recovery evidence |

NSG flow logging is deliberately not implemented: new NSG flow logs are unavailable and the supplied standard explicitly selects VNet flow logs. This does not remove existing NSG diagnostics or silently migrate/delete their state.

`collection.tf` creates one platform collection DCR per selected profile. Set `existing_windows_event_dcr` to reuse the central event rule: local Windows/DC DCRs then collect performance without duplicating ordinary Event/SecurityEvent sources. Policy normally owns external event associations. Review overlapping performance, probe and DNS collection first. Linux operational Syslog and approved CEF remain available but must not duplicate Cribl security collection. Legacy local Windows event generation remains available when no external rule is supplied; it is not the meeting-aligned example configuration. AMA is not a Cribl or Defender installer. See [collection ownership and Cribl inputs](docs/meeting-decisions.md).

`alerts.tf` creates native alerts disabled during commissioning. Once real tables exist, `telemetry_validated=true` permits log-alert creation with Azure query validation enabled. `enable_alerts=true` activates them only after `alert_routes_tested=true`. Keep `telemetry_validated=true` when pausing alerts: set only `enable_alerts=false`. Setting telemetry validation back to false removes the log-alert definitions. Native alerts remain in state when paused.

Sev0/1 goes to page, Sev2 to ticket and Sev3 to digest. Sev4 is dashboard-only. Azure activity-log alerts do not expose the same numeric severity setting; the Service/Resource Health route is ticket, consistent with the standard. Teams or paging integrations require an approved receiver/ITSM workflow behind the secure webhook or email route; a group name alone is not a working integration.

The four pipeline KQL baselines use explicit telemetry tables. The 25% volume tests compare the last 30 minutes with a normalized 47.5-hour baseline and must be tuned after 30 days. They are not a statistically learned anomaly detector. Source silence must be scoped per actual connector/forwarder; aggregate CommonSecurityLog can hide failure of one redundant host. Low-volume sources need approved schedules/thresholds or synthetic test events to avoid false incidents.

Native workspace metrics cover ingestion volume/time and query availability without querying logs. Missing metric samples are not guaranteed to become zero; run an external ingestion/query canary as an independent operational check. Log-based monitoring alone cannot prove a monitoring platform outage. The seven workbooks provide initial query panels, not every specialized chart in the high-level standard; use `workbook_query_overrides` for installed solution schemas and additional domain-specific panels.

## Inputs and prerequisites

1. Obtain workspace name/RG/subscription, DCE resource ID, VM IDs, assigned identity details, VNet IDs, Network Watcher and dedicated flow-storage details from the owning roots. Do not hardcode guessed Compeer resource names. The examples use dummy IDs and `REPLACE_*` values intentionally.
2. Enable Microsoft.Insights, OperationalInsights, Compute, Network and Storage providers through the subscription owner. Automatic registration is disabled. Confirm Windows/Linux VM support, VM Agent health and assigned managed identity. Windows agents also require actual `memory_capacity_mb` from their VM SKU so available physical memory can be measured as a percentage; update it after resizing. This root does not mutate the VM identity or domain configuration.
3. For private ingestion, the existing DCE and workspace must be scoped into AMPLS with working private DNS, private endpoints, routing and outbound control. Choose one configurationAccessEndpoint association owner. This implementation references the established private-monitoring foundation; it does not open public ingestion as a fallback.
4. Use existing, region-matched Standard StorageV2 flow storage in the target subscription. Confirm Network Watcher trusted-service access and approved storage network/key settings. Never disable its supported authentication merely to satisfy a generic hardening default. Use a dedicated account with no competing lifecycle-policy manager; the Azure flow-log API/provider manages retention. No Internet-wide storage rule is added here.
5. Decide extension and DCR ownership. `install_ama=false` with `existing_ama_confirmed=true` reuses AMA; watcher extension has the equivalent ownership controls. Check actual associations for duplicate security/syslog/performance collection. Existing extension names must be imported if ownership moves. Never install general-purpose guest agents into Palo Alto's vendor appliance OS.
6. Defender for Servers P2/MDE and Defender for Identity are separate security-owner dependencies. AMA does **not** install their sensors or produce Device*/Identity* tables. `defender_onboarding_confirmed` is an acceptance check, not an installer. Confirm licensing, policy onboarding and portal health before enrolling the VM. SecurityEvent ingestion also requires the approved Sentinel/Windows Security solution path.

The deployer needs resource deployment rights in the target subscription/RG, VM extension write and DCR association permissions on target VMs, read on Network Watcher/storage and workspace, and metric/alert rights at their scopes. Use separate narrowly scoped permissions for table retention in the destination subscription. Governance additionally needs policy-assignment/remediation rights and delegated role-assignment permission at its explicit scopes; ordinary Contributor does not grant that. No Owner role is requested by this implementation. Use HCP federated/OIDC credentials and a private agent with access to private management endpoints.

## Plan and deploy

Keep the complete catalogue checkout so relative module paths resolve. Configure a remote state backend (`backend.tf.example` shows HCP); never use local production state. In HCP set the working directory to this folder and use environment-specific workspaces/variable sets. The examples are input references, not additional automatically loaded tfvars layers.

```bash
terraform init
terraform fmt -check -recursive
terraform validate
terraform plan -var-file=/approved/path/production.tfvars -out=monitoring.tfplan
terraform apply monitoring.tfplan
terraform output -json validation_inventory > validation-inventory.json
python3 scripts/validate_monitoring.py validation-inventory.json > validation-evidence.json
```

In HCP use its reviewed remote plan/apply workflow rather than passing a saved local plan between systems. Plans and state can contain deployment details; restrict access and evidence retention. No resource secret values are printed by the validation script.

Commission in stages:

1. Review ownership, real IDs, facilities, XPath and expected volumes. Set only verified confirmations. Initially deploy collection and disabled native alerts with `telemetry_validated=false` and `enable_alerts=false`.
2. Wait for AMA/Traffic Analytics and the actual connector tables to receive data. Exercise approved test events. Run the read-only validation script; it checks recent per-VM tables, expected sources, alert-query execution, flow configuration and recent path metrics. It fails on missing data or failed queries. For a busy shared workspace it tests the configured VM/resource IDs, not just a global count.
3. Test action groups through Azure Monitor's Test action group operation and prove delivery to on-call and the ITSM queue. Perform failure/recovery tests under an approved change window. Capture UTC test time, resource/source, incident/ticket and recovery evidence without collecting secret-bearing log payloads.
4. Set `telemetry_validated=true`, then activate alerts after route evidence is accepted. Tune silence/volume thresholds for low-volume sources. Enable Sentinel health alerts only after that owner enables and verifies SentinelHealth. Native Logic App RunsFailed alerts can complement the Sentinel signal.
5. Enable table retention only after Records approval and table existence checks. Explicitly inventory/import any existing table-resource ownership first. The root does not silently set the proposed seven-year retention or change the existing workspace's default retention, daily cap, access mode or Sentinel configuration.

For automated checks use `bash scripts/check.sh`. It runs formatting, initialization with the committed provider lock, provider validation, mock-provider plans and Python tests. It does not authenticate to Azure or prove live delivery. Review subscription/region source and destination placement before a real plan. Run scheduled drift plans, not unreviewed automatic remediation.

## Onboard another workload

Add stable `agents` entries with VM IDs from that workload's output contract, assign the appropriate profile and choose install versus reuse. DCR IDs and action-group IDs are exported in `monitoring_contract` for roots that retain association ownership themselves; in that case do not also add those VMs here. For new VNets, prefer the existing platform-policy flow-log assignment. Direct `flow_logs` entries are an explicit exception and must be excluded from policy ownership. Add a probe with a real listening destination for each critical route and verify firewall/NSG access in both directions. A TCP probe validates connectivity, not the appliance's full BGP/route configuration.

Add per-source `connector_expectations` and reviewed native `metric_alerts`/`additional_log_alerts`. The production example includes ExpressRoute BGP/ARP and Palo Alto ILB probe metrics; repeat availability alerts for each firewall VM. Discover supported metrics before adding gateway/DNS/backup/Logic App alerts. Do not fabricate unsupported metrics or assume a connector table's columns. Re-run plan, telemetry validation, alert routing and recovery checks before acceptance.

## Standard coverage and external dependencies

See [coverage and decisions](docs/coverage.md) for document-to-code traceability, the unapproved decisions and integration boundaries. Terraform success is necessary but does not close the stories until their live acceptance evidence is captured. No Sentinel licence, Cloudflare subscription, Panorama forwarding or operational ticket destination can be inferred from the high-level standard.

## References

- [VNet flow logs with Terraform](https://learn.microsoft.com/en-us/azure/network-watcher/vnet-flow-logs-terraform)
- [NSG flow-log retirement](https://learn.microsoft.com/en-us/azure/network-watcher/nsg-flow-logs-overview)
- [AMA private networking](https://learn.microsoft.com/en-us/azure/azure-monitor/agents/azure-monitor-agent-private-link)
- [Windows DNS via AMA](https://learn.microsoft.com/en-us/azure/sentinel/connect-dns-ama)
- [Workspace native metrics](https://learn.microsoft.com/en-us/azure/azure-monitor/reference/supported-metrics/microsoft-operationalinsights-workspaces-metrics)
- [Connection Monitor](https://learn.microsoft.com/en-us/azure/network-watcher/connection-monitor-overview)
