# Application Infrastructure Roots

These directories are deployable **application infrastructure** roots, not spoke foundation roots. Each selected root maps to one application/environment workspace and state. Do not deploy every directory for each application.

| Root family | Purpose |
|---|---|
| `function-stack`, `web-stack`, `vmss-stack` | Compose application services and their host in one application state; create or reuse dedicated dependencies explicitly |
| Workload-specific roots | Provision the selected workload using supplied foundation and dependency contracts |
| `resource-services` | Independently managed application dependencies only when ownership/lifecycle warrants a separate state |

The spoke blueprint remains in the platform-owned foundation roots elsewhere in the catalogue or platform repository. Do not call it here merely to obtain a subnet, vault or identity. Reuse its approved outputs/IDs, leaving existing foundation resources under their existing state owner.

For client repositories, consume approved pinned registry releases. The local source paths in these templates support catalogue development and verification and require the existing directory hierarchy. Add the client backend/HCP configuration and actual approved inputs before planning.

See [recommended repository layout, alternatives and deployment sequence](../repository-layouts/README.md), [deployment prerequisites](../deployment.md) and [dependency switches](../application-dependencies.md). The current DNS-zone-group ownership limitation documented in the layout guide remains a deployment gate for policy-owned DNS environments.
