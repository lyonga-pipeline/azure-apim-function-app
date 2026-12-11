# Internal API Management

Optional `monitoring.application_insights` creates or explicitly reuses an
app-owned component linked to the approved central LAW. It defaults off and
never adopts spoke resources. See [ownership, secure defaults, approved overrides
and live gates](../../application-observability.md).

Composes a classic Premium API Management service in internal VNet mode, with multiple zones, user-assigned identity, TLS 1.0/1.1 and SSL disabled, no tenant access credentials, closed developer sign-up, and central diagnostics. This is a private gateway infrastructure profile, not a generic wrapper for all APIM tiers.

## Network prerequisites

Supply an existing dedicated APIM subnet, NSG/routes satisfying APIM management and dependency service requirements, linked private DNS for required APIM hostnames, and a UAMI. Validate supported regional zones, available units and quota/cost. A supplied public IP must meet the current Azure classic tier requirements. Managed public endpoint connectivity can be needed for the service control plane.

public_network_access_enabled=true is intentional for classic internal VNet injection. It is NOT permission for a public application gateway. Azure's property can only be disabled with supported private-endpoint configurations; do not mix that setting with this injected profile. Private gateway address output is for the approved private DNS/edge origin wiring. Review policy exceptions for the exact network mode rather than using ignores.

## Delivery ownership

Cloud Enablement owns service/SKU/identity/subnet/TLS/central diagnostics. Engineering Enablement owns APIs, operations, backends, JWT validation policies, products, subscriptions, named values, per-API diagnostics, certificates and application release revisions in a separate API delivery state. No APIs are published by this root. An empty gateway is not a secured published application: approve authentication/authorization, rate limits, backend TLS validation and private reachability before releasing any API.

A shared APIM service should be created once by its platform owner; app API delivery roots consume that service contract and must not instantiate this service pattern again. Runtime application secrets use approved Key Vault named-value references and explicit secret-reader RBAC, not plaintext policy files or Terraform variables. Custom domain/certificate bindings require a separately reviewed service-owner extension; do not patch them manually.

## Recovery

Zone distribution is not regional DR. Recreate/import service configuration from the delivery state and approved artifacts, restore certificates/identities and validate private DNS/backends. Multi-region Premium topology and gateway failover need a separately approved design and test; this root does not claim to provide them.

Use [the deployment root](../../implementations/api-management) and [release gates](../../production-readiness.md).
References: [internal VNet mode](https://learn.microsoft.com/en-us/azure/api-management/api-management-using-with-internal-vnet), [private endpoint restrictions](https://learn.microsoft.com/en-us/azure/api-management/private-endpoint).
