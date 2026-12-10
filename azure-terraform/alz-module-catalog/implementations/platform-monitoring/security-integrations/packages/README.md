# Approved Content Packages

Place complete, reviewed Content Hub ARM deployment templates here. Retrieve a versioned artifact from the Microsoft Sentinel solution source or an approved internal artifact store. Record the upstream release/commit, solution version, SHA256, required parameters, resource inventory, ingestion tables and consent/licensing requirements in the change review.

Do not use mutable `main` URLs at deployment time. Compute `shasum -a 256 packages/<file>.json` and set the matching `content_packages` entry. No vendor package is preselected because the supplied standard does not specify approved versions or Compeer's existing SOC ownership. The test fixture under tests/ is not deployable solution content.

Use packages for the approved Windows Security/Syslog/CEF, Windows DNS, Azure Activity, Key Vault, Defender XDR/Identity Protection and Cloudflare solutions and analytics templates. Not every source has a separate connector resource: DCR-based sources use their DCRs; Activity/Key Vault rely on diagnostic settings. Enabling the native XDR incident connector does not enable all advanced-hunting Device*/Identity* tables. Include the approved hunting-table configuration and validate actual table delivery.

Never have both a full ARM package and a native Terraform resource manage the same connector/rule. Inspect each package before enabling the corresponding native `connectors` toggle. ARM Incremental deployments do not necessarily delete resources removed from an updated template; review removals/migrations explicitly. Keep the reviewed detection files and lifecycle ownership in source control. Secrets belong in protected `package_parameters`; templates must not output function keys, credentials or tokens.
