# Cosmos DB for NoSQL

Creates a dedicated NoSQL account, database autoscale throughput, containers, SQL data-plane reader/contributor assignments, private endpoint and central diagnostics. Public ingress and local authentication are disabled. Existing accounts must stay in their owning state; consume their contract in application delivery instead of redeclaring them.

Ordered regions set failover priority, zone redundancy and automatic failover for multi-region accounts. Session is the default consistency; single-write is intentional. The API profile does not support Mongo/Cassandra/Gremlin/Table. Confirm region capability, consistency needs, partition keys, RU budget and data residency with the app owner before creation.

## Dependencies and ownership

Network state owns endpoint subnet, privatelink.documents.azure.com zone/links/forwarders and allowed paths from applications/agents. This root owns its endpoint/DNS zone group, account, declared databases/containers and approved role assignments; choose Terraform or policy for diagnostics. RBAC deploy permission must be separately scoped; Cosmos data roles are not Azure subscription Contributor. Application identities must be provisioned before role binding.

Engineering Enablement owns documents, application queries/migrations, retry logic, SDK region preference and compatibility. Never apply a new partition key as a routine release: review replacement/data migration. Database throughput is shared across its containers and Terraform-owned. App writes must not alter account/database/container control-plane configuration.

Continuous backup defaults to 30 days; it does not make the live database immune to deletion or corruption. The AzureRM provider may store sensitive computed account keys in protected state even with local authentication disabled. No key/connection string outputs are exported; protect state and restrict access.

## Recovery

Continuous restore creates a separate recovery account; do not overwrite the live account with an unreviewed apply. Operations selects a verified point, performs provider-native restore with approved RBAC, verifies documents/roles/private endpoint/DNS, then changes the application endpoint through the release workflow. Preserve the old account until validation and retention approvals. For region failover validate observed replication lag, account health and SDK behavior, record RPO/RTO, and reconcile region priority in code after failback. Backups and regional replicas solve different failure modes; ransomware can replicate.

Use [the deployment root](../../implementations/cosmos-db) and [release gates](../../production-readiness.md).
Reference: [Cosmos continuous backup](https://learn.microsoft.com/en-us/azure/cosmos-db/continuous-backup-restore-introduction).
