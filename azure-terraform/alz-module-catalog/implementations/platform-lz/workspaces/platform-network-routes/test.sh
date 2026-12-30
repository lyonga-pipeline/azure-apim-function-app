#!/usr/bin/env bash
# Offline mocks and a built-in-only local policy fixture. No Azure/HCP calls.
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd)"
catalog="$(cd "$root/../../../.." && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/compeer-routes.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
pattern=patterns/terraform-azapi-compeer-network-routes
workspace=implementations/platform-lz/workspaces/platform-network-routes
mkdir -p "$scratch/catalog/patterns" "$scratch/catalog/implementations/platform-lz/workspaces"
cp -R "$catalog/$pattern" "$scratch/catalog/patterns/"
cp -R "$catalog/$workspace" "$scratch/catalog/implementations/platform-lz/workspaces/"
cache="${COMPEER_PROVIDER_MIRROR:-$HOME/.terraform.d/plugin-cache}"
if [[ ! -d "$cache/registry.terraform.io" ]]; then
  printf '%s\n' "Populate an approved provider mirror, then set COMPEER_PROVIDER_MIRROR. No network fallback is enabled." >&2
  exit 1
fi
opa fmt --fail "$root/policy/network_routes.rego" "$root/policy/tests/network_routes_test.rego" > /dev/null
opa check --strict "$root/policy"
opa test "$root/policy"
export TF_CLI_CONFIG_FILE="$scratch/terraform.rc"
printf 'provider_installation { filesystem_mirror { path = "%s" } }\n' "$cache" > "$TF_CLI_CONFIG_FILE"
unset TF_PLUGIN_CACHE_DIR
for directory in "$pattern" "$workspace"; do
  export TF_DATA_DIR="$scratch/data/$(basename "$directory")"
  terraform -chdir="$scratch/catalog/$directory" fmt -check -recursive
  if [[ -f "$scratch/catalog/$directory/.terraform.lock.hcl" ]]; then
    terraform -chdir="$scratch/catalog/$directory" init -backend=false -input=false -lockfile=readonly -no-color
  else
    terraform -chdir="$scratch/catalog/$directory" init -backend=false -input=false -no-color
  fi
  terraform -chdir="$scratch/catalog/$directory" validate -no-color
  terraform -chdir="$scratch/catalog/$directory" test -no-color
done

# Exercise the actual Terraform JSON export, not just hand-authored OPA inputs.
fixture="$scratch/catalog/$workspace/policy/tests/fixtures/root"
export TF_DATA_DIR="$scratch/data/policy-fixture"
terraform -chdir="$fixture" init -backend=false -input=false -no-color
terraform -chdir="$fixture" plan -input=false -no-color -out="$scratch/empty.tfplan"
terraform -chdir="$fixture" show -json "$scratch/empty.tfplan" > "$scratch/empty.json"
opa eval --fail --format=pretty -d "$root/policy/network_routes.rego" -i "$scratch/empty.json" 'count(data.compeer.network_routes.deny) == 0'
terraform -chdir="$fixture" plan -input=false -no-color -var=include_guard=true -out="$scratch/create.tfplan"
terraform -chdir="$fixture" show -json "$scratch/create.tfplan" > "$scratch/create.json"
opa eval --fail --format=pretty -d "$root/policy/network_routes.rego" -i "$scratch/create.json" 'count(data.compeer.network_routes.deny) == 0'
# This apply is ONLY terraform_data in the scratch fixture, never the Azure root.
terraform -chdir="$fixture" apply -input=false -no-color "$scratch/create.tfplan"
terraform -chdir="$fixture" plan -input=false -no-color -out="$scratch/remove.tfplan"
terraform -chdir="$fixture" show -json "$scratch/remove.tfplan" > "$scratch/remove.json"
opa eval --fail --format=pretty -d "$root/policy/network_routes.rego" -i "$scratch/remove.json" 'count(data.compeer.network_routes.deny) > 0'
printf '%s\n' "PASS: Terraform-exported empty/create plans accepted; emptied-inventory deletion blocked."
