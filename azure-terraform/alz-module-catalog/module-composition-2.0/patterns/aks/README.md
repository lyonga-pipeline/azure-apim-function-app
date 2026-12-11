# Private AKS

Optional `monitoring.application_insights` creates or explicitly reuses an
app-owned component linked to the approved central LAW. It defaults off and
never adopts spoke resources. See [ownership, secure defaults, approved overrides
and live gates](../../application-observability.md).

Composes a Standard private AKS cluster, dedicated system pool and separately managed Linux application pools. Azure RBAC, Entra groups, workload identity, Cilium overlay networking, UDR egress, managed-identity Container Insights and central control-plane diagnostics are configured. Node counts are Terraform-owned, not autoscaler-owned. Kubernetes version is an explicit patch pin; approved PRs advance it.

## Required platform contract

Supply an existing RG, routable node subnets, nonoverlapping service/pod/network ranges, linked regional AKS private DNS zone, control-plane UAMI, kubelet UAMI, approved Entra groups and central LAW. Before this root runs, the RBAC owner grants the cluster identity Network Contributor on node subnets, Private DNS Zone Contributor on its DNS zone, and Managed Identity Operator on the kubelet identity. Grant kubelet AcrPull on the existing registry (or the appropriate repository reader role for an ABAC-enabled registry). Do not give the app pipeline Owner. Approve cluster Azure RBAC roles for operations and namespaces; disable broad access after bootstrap.

Spoke firewall must allow the documented AKS dependencies through UDR; the private deployment agent and delivery agents need API/DNS reachability. Verify pod CIDR defaults against enterprise IPAM before applying; do not assume the dummy service CIDR fits.

## Delivery and ownership

Cloud Enablement provisions the cluster and pools. Engineering Enablement owns GitOps/Helm, workload manifests, immutable container digests, namespace RBAC, network policy, pod disruption budgets, probes, topology spread, workload-identity federated credentials and storage classes. Do not deploy Kubernetes manifests from this infrastructure state or let another pipeline patch node counts/version. The supplied admin groups and RBAC design must be reviewed against the organization's access model.

AKS nodes use AKS-supported managed Azure Linux images; the standalone VMSS golden-image contract does not apply. Managed node image updates follow the configured weekly window. Maintenance windows and surge do not guarantee application availability: test PDBs, replicas and surge IP/quota capacity. Container Insights creates service-managed collection resources; do not redeclare them in another monitoring state. Existing central DCR/security standards must approve collection/cost before enabling.

Both pools enable host encryption and use max_pods=110; approve supported SKUs and IP capacity. The Key Vault CSI provider rotates mounted secrets every two minutes, but applications must reread refreshed files and workloads need narrowly scoped federated identities/secret-reader grants. This does not rotate the source secret itself. CMK/DES and ephemeral OS choices still require the [security review](../../security-review.md).

## Recovery

This profile is zonal, not a second-region deployment. Recreate infrastructure in a separately scoped region/root, restore GitOps and persistent application data using an approved AKS Backup/CSI/provider-native design, restore identity/DNS/ingress, then test full application recovery. Cluster reconstruction is not a persistent-volume backup. No RTO/RPO is guaranteed by these settings.

Use [the deployment root](../../implementations/aks) and [release gates](../../production-readiness.md).
Reference: [AKS node images](https://learn.microsoft.com/en-us/azure/aks/node-images).
