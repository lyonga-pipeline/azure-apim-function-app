# Ticket 203439 local validation

Reviewed December 11, 2026. Baseline commit: `1f982fa4e8ee56b6d28f29baf8f4bfccd74e91f9`.

## Configuration and contract checks

| Check | Result | Meaning |
| --- | --- | --- |
| `terraform fmt -check -recursive module-composition-2.0` | Passed | Native Terraform formatting |
| `bash scripts/verify.sh` from 2.0 directory | 149 mock tests passed | Child modules, 11 patterns, 11 roots, stacks and ownership examples |
| `python3 -B -m unittest discover -s scripts -p test_assess_resiliency.py` | 13 passed | Offline record completeness, invalid inputs, dates, target breaches, external dependencies and failback |
| Spoke-vending `python3 -B -m unittest discover -s tests -p 'test_*.py'` | 130 passed | Self-service contracts and mocked automation; no actual PR or cloud resource created |
| Spoke-vending `python3 -B tests/verify_application.py` | 22 consumer validations, 72 guarded mock plans passed | All 11 patterns plus frozen telemetry and new resiliency contract, dev/test/uat/prod resource-services cases |
| Spoke-vending `python3 -B tests/verify_generated.py` | 4 networking roots passed | Generated foundation interfaces and mocked plans |
| Ruff on new assessment scripts | Passed | Scoped static Python checks |
| `git diff --check` | Passed | No whitespace errors |

Mock-only Terraform tests used a read-only local provider mirror (AzureRM 4.81.0, AzAPI 2.14.0). Temporary consumer copies substitute native modules for registry pins only in the test harness. Production pins, existing provider lockfiles and frozen input snapshots were not changed. Cached providers required execution outside the filesystem sandbox; this did not authorize or perform live cloud calls.

## Security check

Checkov 3.3.8, Terraform framework, the **entire** `module-composition-2.0` directory, local modules resolved and downloads skipped: **75 passed, 24 failed, 0 skipped, 0 parsing errors**. The identical command against an isolated archive of the baseline commit produced the same 24 failed check/resource/path identities. No new failure or suppression was introduced. Counts include repeated module/root contexts and must not be compared to a narrower pattern-only scan.

Distinct failed check IDs:

`CKV2_AZURE_2`, `CKV2_AZURE_32`, `CKV2_AZURE_45`, `CKV2_AZURE_57`, `CKV_AZURE_17`, `CKV_AZURE_23`, `CKV_AZURE_24`, `CKV_AZURE_63`, `CKV_AZURE_80`, `CKV_AZURE_100`, `CKV_AZURE_117`, `CKV_AZURE_140`, `CKV_AZURE_171`, `CKV_AZURE_174`, `CKV_AZURE_199`, `CKV_AZURE_201`, `CKV_AZURE_226`, `CKV_AZURE_229`.

These include CMK/encryption, audit, client-certificate/logging, upgrade-channel, zone configuration and graph-recognition findings. This record does not classify all failures as false positives. Platform/security must remediate or document an approved disposition with evidence. The security baseline is not green.

The scoped Checkov secrets scan completed without findings. The existing spoke-vending Python files also retain pre-existing broad Ruff-style warnings; the new assessment scripts pass their scoped check. No blanket suppression or unrelated security refactor is included.

## Operational boundaries

- No Azure/HCP authentication, plan against live state, apply, registry publication, regional recovery or clean-data restore drill was performed.
- No universal RPO/RTO guarantee, cost multiplier or production readiness approval is asserted.
- No resource/state adoption, state move or ownership migration was performed.
- The other team's `compeer-terraform-repo-workspace` checkout remains unchanged.
- The Word briefing and saved slide presentation are design-review outputs. They distinguish configured capability from native service options and measured workload evidence.
- Confluence publication and ADO ticket closure were not performed.

For release and qualification requirements, see [the assessment](README.md) and [the source/capability inventory](catalog.json).

## Composition follow-up

Follow-up baseline: `1bcb5a38255214c59384b78270493ebbba29ce2d`. The suite increased from 143 to 149 mock tests with six Function-stack cases for duplicate queue/table host grants, distinct app grants, external host-role ownership, reused hosting-plan ownership and incomplete new host-storage endpoint paths. Existing tests also assert resource-services create/reuse/disabled ownership, endpoint edges, delegated grant ownership and telemetry component/alert/grant separation.

New outputs are additive and nonsecret. Pattern input schemas and frozen self-service snapshots are unchanged. Function-stack adds a defaulted host-role-writer input and intentionally rejects conflicting/incomplete private host compositions. No Azure resource is moved or adopted; the new local contract guard uses Terraform's built-in data resource only.

The follow-up Checkov scan again reports 75 passed, 24 failed, no parsing errors and no new failed check/resource/path identities. No new suppression was added. External ownership approvals, DNS/IAM connectivity and runtime propagation still require live evidence. The [composition guide](../composition-and-lifecycle.md) records screenshot alignment, all 11 lifecycle boundaries and producer/consumer handoff requirements.

## Enterprise review follow-up - December 12, 2026

Baseline: `99515d8c59528b4752a3ca1f6770a6806f10f284`. The review's claim that the
publication directory was untracked was outdated; that commit contains the
refined Word, PNGs and editable sources.

| Check | Current result | Scope |
| --- | --- | --- |
| Full `scripts/verify.sh` | **153 Terraform mock tests passed**, 0 failed | All modules/patterns/roots/stacks from the existing suite; one added VMSS override run and three SQL retention runs |
| Assessment unit tests | **27 passed** | Tier/mandatory-N/A rules, schema migration, transaction inventory/evidence, HCP/pipeline fallback fields and reprotection exceptions |
| `terraform fmt -check -recursive` | Passed | Entire 2.0 directory |
| Editable visual validation | Passed | Six PNG/SVG pairs, six native drawio pages, source hashes, editable text parity, dimensions/nonblank pixels and required Word sections |
| Refined Word render | Passed | Supplied format retained, proposed tier table, one-page all-pattern matrix, corrections and added recovery sections |
| `git diff --check` | Passed | Scoped whitespace check |

The Terraform suite ran in an isolated temporary copy with a read-only local
provider mirror (AzureRM 4.81.0, AzAPI 2.14.0). No backend authentication, live
plan/apply or resource operation was performed. Existing provider locks and
frozen self-service schemas are not changed. The VMSS output reports the
existing timers; the SQL validation rejects invalid Basic/fractional retention
without changing the General Purpose/35-day default.

### Paired security scan

The currently installed scanner is **Checkov 3.2.500**, not the historical
3.3.8. The full temporary 2.0 directory, Terraform framework, local modules and
external downloads disabled reports **73 passed, 17 failed, 0 skipped, 0 parsing
errors**. An isolated `git archive` of baseline `99515d8` scanned with the exact
same command/version reports the same counts and failed check/resource/file/
calling-file identities. No new failures or suppressions were introduced.

```sh
checkov -d <isolated-module-composition-2.0> --framework terraform \
  --download-external-modules false --output json --compact --quiet
```

Do **not** interpret 17 versus the historical 24 as remediation: scanner
versions have different coverage. Both baselines retain unresolved findings and
are not green. Security must remediate or approve evidence-backed dispositions.
All live deployment/recovery, HCP outage exercise, business tier approval and
release gates above remain open. The assessment's `complete_for_human_review`
status is not live certification or approval of a degraded protection posture.
