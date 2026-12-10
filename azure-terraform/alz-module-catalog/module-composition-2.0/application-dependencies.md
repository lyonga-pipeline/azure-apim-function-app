# Application Resource Ownership and Switches

Application-specific resource lifecycles belong to the application infrastructure state, composed from the 2.0 patterns. Dedicated application UAMIs belong here too: permissions, retirement and replacement should follow the application, not the shared network. Engineering Enablement deploys app artifacts/runtime content; Cloud Enablement owns infrastructure. Neither team is a second writer of the other's configuration.

## Where to start

| Need | Deployment root |
|---|---|
| Private Function host plus selected dependencies | implementations/function-stack |
| Windows/Linux Web App plus selected dependencies | implementations/web-stack |
| Golden-image VMSS app plus selected dependencies | implementations/vmss-stack |
| Only app dependencies, or reuse with another workload profile | implementations/resource-services |

The lower workload patterns intentionally accept dependency contracts. They do not each create a hidden copy of storage, vault or identity. Compose resource-services once in an application root and pass its outputs to any workload that needs them. The three application stack roots demonstrate that wiring. Shared AKS/APIM platforms remain owned by their platform state, not recreated for each app.

## Switch contract

Each named entry in identities, storage_accounts, key_vaults or configuration_stores has:
- enabled=true: evaluate the entry. enabled=false: do not create, read, attach diagnostics or publish a contract for that entry.
- mode=create: this application state owns the resource. Supply only supported create-time customization and required private endpoints.
- mode=existing: look up the resource by name and existing_resource_group_name in the deployment subscription. existing_owner is mandatory. Missing lookups fail; there is no create-if-not-found behavior.
- Empty maps also disable a resource category. No optional category is enabled automatically.
- Stable map keys represent dependency roles such as app, host or documents, not physical resource names.

Turning enabled=false, removing a created entry, changing its name/key or switching create to existing after deployment can destroy/recreate managed resources. These are not runtime pause switches. Review the real plan and use approved state transfer/import/moved procedures and data retention review before changing ownership. Do not apply a switch transition as an informal handover.

## Recommended ownership

| Resource | Default owner |
|---|---|
| RG, VNet/subnets, delegation, NSG/routes, private DNS zones/links/forwarders | Spoke/network state |
| Dedicated app storage, vault, App Configuration, app UAMI | Application infrastructure state via resource-services |
| Existing spoke/platform-owned service or shared identity | Existing owner; application consumes its lookup/contract |
| Private endpoints for newly created app services | Application state; consume network-owned endpoint subnet and DNS zone |
| Existing service's endpoints and diagnostics | Existing service owner; this composition does not modify them |
| Application secrets, keys/feature flags, data/documents, schema | Approved runtime/data delivery workflow, not the infrastructure state |
| Recovery vaults and backup policy/associations | Approved central backup pattern/owner, normally platform-operated |

A shared vault or identity already created by the spoke does not need to move. Use existing mode. If a dedicated resource must move between states, coordinate a reviewed state handover; reuse is not adoption.

Do not automatically create a Recovery Services vault for every app. Backup requires the correct service/VMSS support, protected items, policy, immutable/isolation design, restore network and tests; a vault by itself does not protect an app. Use the existing backup contract or the service's documented native backup/recovery pattern.

## Supported customization and enforced baseline

Storage: Standard StorageV2, selected replication, retention, optional private blob containers, service-specific private endpoints and per-resource tags. HTTPS/TLS 1.2, no public network/blob access or shared keys, encryption and deletion/version controls are protected baseline choices.
Vault: standard/premium, 7-90 day retention and tags. RBAC authorization, purge protection and private access are protected; no secret values are created.
Configuration: private Standard store, 1-7 day soft-delete retention, purge protection, no local keys and tags. EE/app delivery owns keys/labels/feature flags separately. App Configuration is optional, not needed merely because the app exists.
Identity: create a dedicated UAMI or consume an existing explicitly owned one. This does not create Entra app registrations/service principals with client secrets.
Tags: global tags plus resource tags; TerraformOwner is always set by the composition and cannot be overridden by per-resource tags.

Existing mode does not remediate an insecure service or prove private connectivity. The existing owner must provide the approved security/network configuration. Diagnostics for existing services stay with that owner. For new resources select exactly one diagnostics writer, Terraform or policy.

## Access bindings

access_bindings explicitly ties an identity_key to a resource_type/resource_key and a whitelisted data role. Supported grants are storage data reader/contributor roles, Key Vault Secrets User and App Configuration Data Reader. Subscription/RG Owner, Contributor and role-administration grants are rejected. Scope is the declared resource, not an arbitrary caller-provided scope.

New dedicated resources may receive explicit bindings. Existing resources are read-only by default; set manage_access=true on that dependency only when its owner delegates those exact role assignments to this application state. Agree the sole role-assignment writer; do not duplicate assignments another state already manages. This flag records intent, not an approval workflow or RBAC bypass. For narrower shared storage/container or secret access, have the service owner provision the approved narrower grants; these account/vault-scope bindings are not mandatory.

The deployment identity needs separately approved role-assignment permissions at these scopes or access must be preprovisioned by its owner. Contributor alone cannot grant roles. Managed identity outputs have resource dependencies on declared role assignments; cloud RBAC still propagates asynchronously, so application bootstrap must retry with a bounded timeout. Infrastructure creation is not proof that application authentication works.

## Examples and verification

resource-services/terraform.tfvars.example creates dependencies and illustrates disabled optional services; reuse.tfvars.example consumes spoke-owned services; disabled.tfvars.example declares no optional services. They contain dummy IDs and are not deployable client values.

Function host storage and host runtime RBAC are owned by the Function pattern; do not repeat those host roles in generic access_bindings. Add only separate app-specific permissions. Web and VMSS stack examples select app identity by key; EE receives the service endpoints/IDs from outputs and configures runtime references through its approved workflow.

For other roots, call resource-services once, feed its identity/storage/vault/configuration contracts into the workload's existing inputs and expose nonsecret outputs to delivery. Keep infrastructure control-plane settings in Terraform; do not put secret values, application data or a competing Azure CLI writer into the composition.

Terraform's typed objects can discard unknown attribute names; the documented schema, tests and PR review remain necessary. There is no arbitrary override escape hatch. Reuse lookups can cause provider-computed keys to be stored in protected state even though no keys are output. Protect state and avoid granting consumers state-wide access just to share one dependency.

Run scripts/verify.sh. These are provider validation and mocked tests, not live Azure evidence or security approval.
