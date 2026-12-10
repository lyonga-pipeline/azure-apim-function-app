# Deployment and Consumption

## Explicit Create or Reuse

`resource-services` accepts maps keyed by stable business roles. For example:

```hcl
identities = {
  payments = { mode = "create", name = "payments-prod-identity" }
}
key_vaults = {
  payments = {
    mode                         = "existing"
    name                         = "payments-prod-kv"
    existing_resource_group_name = "payments-prod-rg"
    existing_owner               = "payments-spoke-workspace"
  }
}
```

Missing lookups fail. Create-only fields describe new resources, not desired settings on reused resources. Reuse does not change their security configuration. Validate their actual access/network configuration before accepting a dependency. Changing mode is an ownership migration, not a harmless toggle: review import/state handoff and destruction before apply.

Supply modules' outputs directly when composed in one root:

```hcl
# In a composition root that already calls resource-services:
# identity     = module.services.identities["payments"]
# host_storage = module.services.storage_accounts["function_host"]
```

For separate roots, adapt approved producer outputs into these typed inputs. The provided roots use explicit inputs; they do not invent producer workspace names, output keys, or organization identifiers. Add a root-specific tfe_outputs adapter once those client contracts are confirmed. Never pass full state or secret values just to obtain an ID.

## Before Planning

- Resource group/subnet/NSG/DNS owners and IDs agreed. Runners have Azure control-plane access and private connectivity for required data-plane operations.
- Web/Function integration subnet delegated to Microsoft.Web/serverFarms, correct capacity/region and distinct from endpoint subnet. AzureRM data-source checks cannot verify all of these attributes.
- Private DNS zones match service subresources and are linked/resolvable from callers, deployment runners and VNet-integrated hosts. Reused endpoints must be approved and target the correct resource; input IDs alone do not prove this.
- Function host storage is private Standard StorageV2. Provide blob, queue and table endpoints for this general profile; assess additional endpoints/roles for actual bindings. Dedicated Windows hosting avoids Azure Files content-share dependency; this profile does not apply to EP/Consumption.
- Entra administrator/group and SQL database users/permissions designed. Server administrator configuration is not the same as creating app database users. Schema migrations and SQL auditing/Defender configuration need their approved owners.
- Existing plans/namespaces/servers meet security/region/SKU requirements. Read-only lookup does not enforce every existing setting.
- Identity assigned to caller, required Key Vault/Storage/SQL/Service Bus permissions available, and propagation complete. Resource Contributor alone cannot create role assignments; use a constrained authorized RBAC writer or separate authorization workflow.
- Select diagnostics Terraform versus policy ownership. Reused server/namespace diagnostics stay with their owner; resource-services only manages diagnostics for services it creates. Validate policy deployment/remediation evidence before release.
- SKU, zone availability, quota, costs, backup requirements and encryption/key-management requirements approved for the workload.

New storage account/retention provisioning uses ARM only. Existing AzureRM resource/data sources can still retain sensitive computed attributes in state; restrict, encrypt and audit state even though outputs exclude keys. Do not grant broad access to producer state just for dependency lookup.

## Application Deployment Boundary

Terraform owns resource configuration and the complete app_settings map in the Web/Function profiles. App teams supply non-secret settings and Key Vault references as reviewed inputs. They own application code, health endpoints, authentication/authorization, external App Configuration values, schemas and release validation. A private endpoint does not replace application authentication.

Use deployment commands that do not overwrite Terraform-owned settings. If a release mechanism changes WEBSITE_* or host configuration, expose that setting as a typed infrastructure input and make the single writer apply it; do not suppress the resulting plan. Do not send passwords, connection-string secrets, SAS URLs or enrollment tokens into example tfvars.

For shared DNS zone groups this release uses Terraform ownership, not a DNS-group-injecting policy. Exempt the relevant resource from conflicting mutation through the approved governance process, or choose an explicitly approved different ownership design. No blanket lifecycle ignores are used.

## Staging and Production Gate

Terraform object conversion can discard unrecognized object attributes. Typed variables alone therefore do not guarantee typo detection for every nested input. Review tfvars against the published interface and add consumer pipeline schema linting before allowing generated/untrusted configuration. The ownership-contract example rejects unknown override-map keys; it is not a universal schema validator for every service.

Mocked tests verify composition and provider schemas, not Azure runtime success. Require a nonprod apply, no-change second plan, negative public-access tests, managed-identity authorization, private DNS and SCM access, log arrival, app readiness, failure/recovery and removal of conflicting writers before production publication. Test state imports/moves against migrated resources. Do not claim RTO/RPO or zero downtime from Terraform syntax alone.
