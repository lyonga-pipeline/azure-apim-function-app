# Standard Coverage and Deployment Decisions

The [meeting decisions](meeting-decisions.md) supersede older design alternatives below: one central LAW/Sentinel, existing Windows DCR reuse, Cribl security collection, no new-LZ SolarWinds, Datadog pilot only, and Network Watcher **VNet** flow logs rather than NSG flows. Blob Logpush and evidence exports require separate exceptions. Cribl package, fleet configuration and actual destination schemas remain external deployment inputs.

Source: Platform Logging and Monitoring Standards.docx, supplied December 2026. The four supplied stories define this implementation's delivery boundary; the broader standard also describes independently owned security, networking and operations integrations.

| Standard section | Delivery / owner |
|---|---|
| Destinations and US residency | Reference existing environment LAW, validate regional placement; DR deploys a distinct regional root. No second workspace is created. Workspace default retention and resource-or-workspace permissions stay with platform-management. |
| Guest security, System, AD, DNS operational events | Profile DCRs and AMA/association ownership controls. Optional MicrosoftDnsAgent/ASIM collection and protected DC replication/DNS scheduled probes are implemented. Confirm the approved DNS solution and OS analytical channel before enabling. Ordinary Event collection is not equivalent to ASimDnsActivityLogs. |
| Defender Endpoint / Identity | Policy/security-owned sensor onboarding, licensing and Defender XDR connectors. Explicit prerequisite, never simulated by a DCR. Device*/Identity* coverage must be demonstrated at acceptance. |
| Panorama forwarding | CEF DCR, forwarder enrollment, per-host silence expectations. Firewall team supplies the redundant forwarders/LB, supported TLS receiver/certificates, Panorama forwarding and device configuration. Verify failover and CommonSecurityLog ingestion; an installed AMA alone is insufficient. |
| VNet flow logging | Native VNet flow-log resource, Traffic Analytics, dedicated existing storage and 90-day retention. Reuse policy ownership where already assigned. No new NSG flow logs. |
| Network Watcher and paths | Regional watcher, extension ownership and TCP Connection Monitor. Inventory explicitly covers ER, SDWAN and spoke/hub endpoints. Check actual paths/route selection with the network team; endpoint reachability alone does not prove BGP convergence. |
| Diagnostic settings, allLogs, supported AllMetrics, resource-specific tables | Existing MG policy initiative owns them. Optional governance root deploys approved assignment/RBAC/remediation, not duplicate settings. Review each resource's supported categories: AllMetrics and resource-specific tables are not universal, and NSG/DNS query logging claims must be validated against actual resource capabilities. |
| Cloudflare Logpush | Optional cloudflare-delivery root creates approved Logpush jobs with protected Azure Blob destination credentials and runtime delivery checks. Reuse the existing edge owner where applicable. Approved collector packages and actual licensed dataset/table schemas are still required for Blob-to-Sentinel ingestion. |
| Entra / Azure Activity / Defender continuous export | Tenant and platform-policy/management owners deploy settings and exports. Confirm tenant permissions and exact subscriptions. This root's Service/Resource Health alerts do not replace Activity Log export or Entra tenant diagnostics. |
| Sentinel connectors, Content Hub pinning, UEBA, TI and analytics rules | Optional security-integrations root deploys native connectors, UEBA/entity settings, approved scheduled rules and complete Content Hub ARM packages pinned by version/SHA256. Actual approved artifacts/parameters and source consent are required, including advanced-hunting table activation and approved playbooks. The document's repeated source paths must not be turned into duplicate connector resources. |
| Workspace/connector/playbook/spike/drop alerts | Baseline KQL, native SLI alerts, optional SentinelHealth and a separately scheduled external canary/Logpush checker. Explicit source inventory and real on-call notification configuration are required. Missing data/query failures fail validation; a successful plan alone is not operational proof. |
| Platform metrics, AD/DNS, Panorama, Cloudflare and backup | Native resource profiles cover ER circuit bandwidth/BGP/ARP, firewall VM availability/CPU, LB health, Key Vault, Logic Apps and DDoS public IPs. DC probes cover replication/DNS service. Generic metric/KQL maps handle actual gateway/backup/peering/Panorama/Cloudflare schemas and require service-owner validation. Workbooks include native metrics, AD/DNS, forwarding lag, audits, incident resolution and query/ingestion SLO panels; installed solution schemas can be overridden. |
| Seven workbooks | Stable UUIDs, environment workspace reference, seven initial views and query overrides. Cloudflare/ASIM and Sentinel panels require the actual solutions/tables. Missing optional table panels are deployment dependencies, not silently fabricated data. |
| Routing to ITSM/on-call | Three severity-band action groups with email and AAD-secured webhooks/common schema. Actual ticketing/paging/Teams workflow is an approved operational endpoint and must be tested. No secret-bearing webhook URLs in ordinary tfvars. |
| Retention | Optional explicit table resources with approval gate. Proposed prod security 90-day analytics/7-year total, operations 30-day analytics/1-year total and nonprod 30/90 remain decisions until approved. Different table plans and Sentinel dependencies require a separate cost/detection review. |
| Immutable export / Cloudflare raw retention | Optional supported-table new-data export rules are implemented, but cannot make a destination immutable or backfill history. Records/WORM decisions and destination immutability/lifecycle remain with approved storage owners. Flow storage is dedicated to avoid lifecycle-policy conflicts. |

## Required decisions before production acceptance

1. Confirm environment LAW/DCE/AMPLS ownership, existing diagnostic assignments, extension/DCR ownership and private agent access.
2. Approve event sets, log facilities, connector/table inventory, critical paths, expected ingestion volumes and monitoring cost.
3. Confirm ITSM/paging receivers and delivery/recovery evidence, including independent platform-failure detection.
4. Confirm Sentinel on nonprod, Content Hub versions, Defender licensing/sensor coverage and DNS ASIM ingestion.
5. Confirm retention/records periods, WORM requirement, Cloudflare dataset availability and destination lifecycle ownership.

These are integration/approval inputs, not fictitious Terraform defaults. The code is independently testable without inventing Compeer production resource IDs or declaring the unresolved design decisions approved.

See [deployment and acceptance](deployment.md) for the four deployment roots, sequencing, failure checks and remaining live evidence. Tests do not execute the Windows probe on a domain controller, install vendor packages or authenticate to the production services.
