# Security Qualification Status

Local scan: Checkov 3.2.500, patterns directory, Terraform framework, no suppressed checks. After AKS hardening: 62 checks passed, 13 failed, zero skipped and zero parsing errors. These results are not a security approval. The wider CI scan can report additional findings across roots and modules.

Implemented follow-ups include Key Vault CSI rotation, explicit AKS pod density, and host encryption on system/user pools. There are no blanket lifecycle ignores or scanner skip annotations.

| Finding | Required disposition before production |
|---|---|
| AKS CKV_AZURE_117: disk encryption set | Security must decide CMK/DES requirements and provide key/DES ownership, rotation and grants. This profile currently uses platform-managed disk encryption plus host encryption. CMK wiring is not implemented. |
| AKS CKV_AZURE_226: ephemeral OS disks | Current pools use managed OS disks. Approve the storage profile per supported VM SKU/capacity and recovery needs, or extend the typed profile to ephemeral OS disks and test replacements. |
| AKS CKV_AZURE_171: automatic cluster upgrade | Kubernetes version is deliberately Terraform-pinned; EE/CE release workflow must perform supported-version upgrades on a schedule. If automatic cluster upgrade is required, redesign version ownership instead of adding an ignore. Node OS upgrades already have a managed channel/window. |
| APIM CKV_AZURE_174: public network property | Classic internal VNet mode intentionally retains the public-network property for the Azure service control plane. Gateway ingress is internal. Approve this exact mode/policy treatment, or implement a different supported APIM private-endpoint tier. Do not simply set false on this profile. |
| Cosmos CKV_AZURE_100: CMK | Define whether customer-managed account keys are mandatory; add approved key/identity/network dependencies if required. Microsoft-managed encryption is currently used. |
| Cosmos CKV_AZURE_140: local authentication | Code sets the supported local_authentication_enabled=false. This scanner version checks the older property. Verify the actual Azure plan/state and either update the scanner rule or obtain a narrowly evidenced finding disposition; do not re-enable keys. |
| Web Apps CKV_AZURE_63: HTTP logging | Review the composed diagnostic path and add explicit host HTTP log configuration where required; prove actual HTTP events arrive in central LAW. Central diagnostic settings alone are not ingestion evidence. |
| Windows/Linux Web Apps CKV_AZURE_17 (two checks): client certificates | Approve the application's authentication design. Inbound mTLS is not automatically appropriate for every application; if required, expose and test the explicit client certificate profile and edge certificate forwarding/validation. |
| SQL CKV_AZURE_229: database zone redundancy | Select a compatible SKU/region and explicitly enable/test zone redundancy for the required business tier; do not assume a generic database configuration is zonal. |
| Service Bus CKV_AZURE_201 and CKV_AZURE_199: CMK/double encryption | Resolve the client key-management and encryption requirements, then extend the namespace's typed identity/key contract and test create/reuse. Those controls are not enabled by this portfolio. |
| Function App CKV_AZURE_145: TLS | Pattern supplies TLS 1.2 through the composed site config. Review the resolved plan and scanner evaluation of the child module, and confirm client minimums; change to a higher supported TLS profile if the approved standard requires it. |

No item above is marked accepted merely because it has an explanation. Security/SRE and the owning team must record remediation or an approved, scoped exception. Publish/version and production deployment remain blocked on unresolved required controls, live private-network/authentication/telemetry tests and application recovery evidence.
