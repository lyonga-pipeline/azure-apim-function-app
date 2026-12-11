# Telemetry Alignment and Qualification

Reviewed December 11, 2026 against Microsoft Azure Monitor guidance and
HashiCorp Terraform guidance. This is a code/design review, not a certification
of the client tenant, a completed Azure deployment, or an accepted security scan.

## Implemented Controls

| Control | Implementation and verification |
|---|---|
| Application lifecycle ownership | Optional component/alerts live in the app environment state/RG; the central LAW and shared routing are inputs, not redeclared resources. Combined stacks create only one app component. |
| Least-privilege runtime publishing | Monitoring Metrics Publisher is assigned at component scope only; runtime client/principal UUIDs are validated. Duplicate principals, conflicting automatic identity keys and unresolved selectors fail. Existing components need explicit owner delegation before grants are added. |
| Secure defaults and controlled exceptions | Local authentication and public ingestion/query default off. Terraform requires each specific approved exception. Vending additionally matches the protected app/environment allowlist and rejects nonboolean flags, missing permission/reference and unverified readiness before bootstrap. |
| Non-disruptive adoption | Telemetry defaults off; existing spoke resources are unchanged. Reuse checks actual ID/LAW, requires owner security evidence, and never imports, moves state or reconfigures the component. |
| Central data governance | Approved LAW binding and centrally governed naming/tags. No broad LAW query grants, workspace keys, retention changes or shared action-group creation. Resource-context isolation remains a platform configuration and live access-test obligation. |
| Cost and alert controls | App cap/sampling and failed-request threshold are configurable. Caps are safeguards, not the primary cost-control or SLO mechanism. Enterprise workspace usage/pre-cap alerts and app-specific SLIs/SLOs stay with their respective owners. |
| Reproducibility and safe verification | Exact consumer provider/module pins, frozen old intake snapshots and versioned new snapshots. Registry preflight preserves real deployment pins and includes provider checksum locks in reviewed bundles. CI verification includes positive/negative mocks, default-off stacks, enabled stacks and the legacy base-module compatibility tests. |
| Sensitive state and review boundaries | No secret-valued intake fields or public root connection outputs. Backend permissions still protect sensitive state. Separate app/network and production/nonproduction deployment identities and protected reviews remain mandatory. |

Microsoft recommends managed identities and the component-scoped publisher role
for authenticated telemetry. SDK/auto-instrumentation support is not universal;
an app setting or a syntactically valid UUID is not proof that the runtime
identity and SDK are correctly configured.
[Microsoft Entra authentication](https://learn.microsoft.com/en-us/azure/azure-monitor/app/azure-ad-authentication).

Receiving approved dependency IDs rather than recreating shared infrastructure
aligns with Terraform module composition. Explicit create/reuse modes do not
attempt automatic create-on-lookup-failure.
[Terraform composition](https://developer.hashicorp.com/terraform/language/modules/develop/composition).
Provider locks belong to deployment roots, must be reviewed and committed, and
must contain approved target-platform checksums. A local mock mirror's temporary
macOS-only child-module lock is not a production release artifact.
[Dependency lock files](https://developer.hashicorp.com/terraform/language/files/dependency-lock).

## Local Verification

The December 11 follow-up passed 133 mocked Terraform checks through
`scripts/verify.sh`, including 26 telemetry-helper checks and the three legacy
base-module compatibility cases. The vending suite passed 128 unit tests.
Generated app roots passed 18 interface validations and 48 guarded mock plans;
all three bootstrap scenarios passed their plan and rejection checks. Four
existing generated networking roots also passed their interface/mock plans.

The repeated full-portfolio Checkov 3.2.500 scan reported the same 73 passes,
17 failures, zero skipped checks and zero parsing errors recorded in
`security-review.md`. No new failed check/resource pair was introduced.
Changed-file secret scanning reported no findings. These results do not imply
successful Azure deployment, live policy enforcement or production qualification.

## Required Client Evidence

These items remain open until the responsible owner supplies real evidence:

- Platform management/IAM: approved LAW per environment, data residency/retention,
  resource-context access mode, cross-app and production/nonproduction isolation,
  and minimum cross-subscription link permissions. No Owner default or unrestricted
  central-log reader grant.
- Connectivity: approved AMPLS membership for the component, private endpoints,
  DNS and routing from the actual runtime and query clients. LAW linkage alone
  does not make ingestion/query private.
- Application delivery: verify the actual runtime principal/client mapping and
  supported SDK/OpenTelemetry configuration, authenticated traces/dependencies/
  exceptions, blocked unauthorized ingestion, and applicable role names.
- SRE/application owners: tested alert routing, workload-specific SLO/error-budget
  alerts, sampling under representative load, pre-cap usage alarms, privacy/PII
  filtering and the impact of the app and central LAW caps.
- Security: disposition of every applicable unresolved finding in
  [security-review.md](security-review.md), tested policy effects and aliases,
  approved exceptions and ownership. No automatic transition from Audit to Deny.
- Release owner: verified immutable registry release and input revision, protected
  reviews, approved deployment identities, actual nonproduction plan/apply,
  private/authentication/isolation tests, then a no-change second plan before
  production approval.

Relevant Azure guidance:
[Private Link and AMPLS](https://learn.microsoft.com/en-us/azure/azure-monitor/fundamentals/private-link-security),
[resource-context access](https://learn.microsoft.com/en-us/azure/azure-monitor/logs/manage-access),
[daily-cap safeguards](https://learn.microsoft.com/en-us/azure/azure-monitor/logs/daily-cap).

The 17 findings recorded in the previous full-portfolio scan are not waived by
this review. Required controls must be remediated or receive an explicit, scoped
security disposition. Local mock success cannot replace any live evidence above.
