# Agreed Logging Direction

These meeting decisions supersede conflicting examples in the earlier high-level standard. They describe deployment direction, not evidence of a commissioned service.

| Source | Collection and destination | Owner boundary |
|---|---|---|
| Azure resource diagnostics | Policy deploys supported allLogs settings directly to the single central Log Analytics workspace (LAW). | Existing platform policy state owns assignments and remediation. |
| Windows events | AMA uses the existing centrally authored Windows DCR, targeting that same LAW. | DCR owner maintains selection; policy normally owns associations. |
| Security logs | Cribl agents on approved VMs send approved sources into the Cribl pipeline. | Security supplies agent/fleet config, routing, schemas and final destinations. Do not assume the final sink. |
| Microsoft Sentinel | Uses the central LAW; no separate production/nonproduction LAW or duplicate onboarding. | Existing Sentinel owner. |
| Network Watcher | **VNet flow logs**, not NSG flow logs. Raw flows require storage; Traffic Analytics uses central LAW. | Network owner approves targets, storage, retention and costs. |
| Datadog | Pilot in progress. | No broad deployment or duplication of Azure collection assumed. |
| On-premises LogRhythm / SolarWinds | Existing on-premises arrangement only. | No SolarWinds integration for the new LZ. Confirm the note's “SCIM” wording; do not infer a SCIM provisioning requirement. |

## Existing Windows DCR

Set `existing_windows_event_dcr` in the main root. It reads the rule from the workspace subscription, verifies LAW destinations and checks declared Event/SecurityEvent streams. It does not edit or adopt it. Confirm whether “CDR” means DCR and obtain its actual name, RG and stream list.

When configured, local Windows/DC profiles retain performance collection but do not generate ordinary Event/SecurityEvent sources. The optional DC probe remains a separately approved, filtered source. Review the external DCR for overlapping Perf, probe and DNS collection first. If it already collects those signals, resolve ownership before enabling local collection. Declared tables must reflect the actual approved rule, not guesses about Cribl delivery.

`manage_associations=false` leaves event-rule association ownership with policy. Set true only for explicitly Terraform-owned associations excluded from policy. AMA and managed identity remain prerequisites: DCR policy does not install AMA. Reuse the approved AMA/UAMI policy or the VM owner's extension.

Governance's `central_logging` input assigns two verified built-ins: resource diagnostics to LAW and Windows VM association to the existing DCR. No new DCR or XPath is created. Existing-resource remediation is an explicit batch. Diagnostic initiative coverage is not universal: inventory unsupported types, subscription Activity Logs and Entra logs under their existing owners. Exclude appliances and other collection owners. Use regional DCRs/assignments for regional rollouts.

## Cribl Onboarding

Use the approved configuration-management owner (Ansible) for VM agent installation, not Terraform provisioners carrying credentials. Security must provide the confirmed product (for example Cribl Edge), supported OS matrix, signed/pinned installer and digest, fleet/leader endpoints, certificates, ports and protected enrollment credentials. Also obtain event/source selection, filtering/redaction, buffering, upgrade ownership, licence approval and destination/table schemas.

Then enroll through workload inventory and validate fleet registration, real test-event arrival, source identity, schema and outage recovery. An installed service alone is not delivery evidence. This Terraform package does not claim to install/configure Cribl without these inputs. Do not ingest the same Security events through AMA and Cribl without explicit approval of duplication and cost.

## Storage and Logpush

The optional `cloudflare-delivery` Blob path requires `storage_delivery_exception_approved=true` even for disabled jobs. Do not deploy it for the baseline. Existing jobs need a reviewed replacement/state migration; do not blindly delete working collection. Optional evidence exports in `security-integrations` similarly require a separate exception.

This does not remove Network Watcher's mandatory raw-flow storage dependency. Set `flow_storage_exception_approved=true` only after this network-specific path is approved. Do not replace VNet flows with NSG flows or claim raw flow delivery directly to LAW without storage.

## Inputs Still Needed

Central LAW details, existing Windows DCR and actual streams, policy scope/RBAC and AMA owner, Cribl inputs above, duplicate-ingestion review, action-group/ITSM contacts, approved VNet targets/storage/retention, Datadog pilot coexistence and live acceptance evidence. Keep readiness flags false until checked.

References: [Diagnostic policies](https://learn.microsoft.com/en-us/azure/azure-monitor/platform/diagnostic-settings-policy-built-in), [AMA policy](https://learn.microsoft.com/en-us/azure/azure-monitor/agents/azure-monitor-agent-policy), [VNet flow logs](https://learn.microsoft.com/en-us/azure/network-watcher/vnet-flow-logs-overview), [Cribl Windows deployment](https://docs.cribl.io/edge/deploy-windows/).
