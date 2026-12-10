# Local Bootstrap Module Copy

Source: Compeer-financial-cloud/InfrastructureAutomation,
`compeer-terraform-repo-workspace`, supplied by the user as a ZIP.

Original source snapshot: `1f4665527d9e1a5de37fb7989d127564bd39a5e1`.
Local reviewed adaptation used for the copy:
`d98bd850fb86056ce258849f87477a27b11541e8`.
That adaptation is not represented as a published upstream release.

Local fork revision: 1.0.0. Owner: the LZ/self-service team.

The local repo/projects/workspaces modules retain the supplied creation model,
create-only initialization and scoped project/workspace access. This fork removes
legacy environment defaults, legacy pipeline/branch creation, inherited project
credential sets, timestamp migration ignores and old state move blocks.
It accepts reviewed new-resource manifests only.

No backend, state file, existing project input, historical migration or runtime
reference to the other team's checkout was copied. The dedicated backend was
written for this implementation. Provider checksums are retained from the
reviewed adaptation and are not modified test-provider checksums.

The other team can evolve its repository independently. Upstream changes are
adopted only through a reviewed diff, local tests and a local fork revision update.
Never synchronize automatically and never overwrite either team's Terraform state.
