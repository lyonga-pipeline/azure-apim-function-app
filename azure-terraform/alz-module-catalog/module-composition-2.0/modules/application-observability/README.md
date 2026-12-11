# Application Observability Composition

Internal shared composition used by the 2.0 app patterns. It reuses the existing
Application Insights, naming, tagging and metric-alert base modules. It is not a
new deployment root and must stay in the owning application state.

See [configuration, ownership and live gates](../../application-observability.md).
The `configuration` input is optional/default off. Enabled create mode requires
an approved central LAW, naming, mandatory tags and reviewed runtime/private-path
readiness. Existing mode performs a read-only lookup with explicit owner evidence.
Publisher grants are component-scoped; existing components opt into grants
separately. Alerts reference existing enterprise action groups.

`application_insights` is nonsecret handoff metadata. `connection_string` is
sensitive and intended for internal runtime wiring; `authentication_string`
selects Entra authentication, not credentials. No instrumentation, AMPLS, shared
LAW, central query access, policy deployment or state migration is performed.

The helper's mock tests run through `../../scripts/verify.sh` with the rest of
the 2.0 portfolio.
