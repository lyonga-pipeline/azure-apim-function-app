# Private PostgreSQL Flexible Server

Creates a General Purpose PostgreSQL Flexible Server, Entra-only authentication, approved Entra administrator, databases, zone-redundant HA, scheduled maintenance, auto-growing storage, backup retention and central diagnostics. It uses delegated-subnet VNet integration, not a second private endpoint.

## Required inputs

Network owns the dedicated Microsoft.DBforPostgreSQL/flexibleServers delegated subnet, an appropriate private DNS zone ending postgres.database.azure.com, links/forwarding, routes and required dependencies. DNS links must exist before server deployment. Provide distinct supported HA zones, version, SKU, maintenance window, tenant/admin-group details and central LAW. Validate regional availability and geo-backup support; disabling geo backup requires an approved recovery exception. No plaintext database administrator password is needed.

Terraform owns the server, declared databases, maintenance/HA configuration and selected diagnostic settings. Engineering Enablement/database owners own database users/grants, schemas/migrations, connection pooling and application releases. Entra administrator assignment does not automatically create the application's database user or SQL privileges. Complete that bootstrap privately using the approved database delivery identity; never grant every application the Entra admin role.

## Failover and drift

HA primary/standby zone inputs explicitly describe the intended normal topology. A failover may change active zones: inspect real state and decide whether to adopt the promoted placement in tfvars or perform approved failback before the next apply. There is deliberately no ignore_changes covering zones. Do not let an unattended routine apply trigger an unreviewed topology reversal.

## Recovery

Retention is 7-35 days (default 35); HA is not backup. PITR/geo-restore creates a separate server with a new endpoint, followed by administrator/access/network validation, application connection update and functional checks. Use a separately reviewed recovery deployment rather than editing the live server to Default on restore. Geo-redundant backup is not an active cross-region replica and does not guarantee a particular RPO. Immutable/isolated backup requirements need their own supported backup design and evidence. Database extensions/server parameters beyond the exposed contract need an explicit typed change and tests.

Use [the deployment root](../../implementations/postgresql) and [release gates](../../production-readiness.md).
Reference: [PostgreSQL backup and restore](https://learn.microsoft.com/en-us/azure/postgresql/flexible-server/concepts-backup-restore).
