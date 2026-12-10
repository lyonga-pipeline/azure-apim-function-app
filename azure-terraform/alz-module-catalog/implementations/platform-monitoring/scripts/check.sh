#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
terraform -chdir="$root" fmt -check -recursive
terraform -chdir="$root" init -backend=false -input=false -lockfile=readonly
terraform -chdir="$root" validate
terraform -chdir="$root" test
terraform -chdir="$root/governance" init -backend=false -input=false -lockfile=readonly
terraform -chdir="$root/governance" validate
terraform -chdir="$root/governance" test
for component in security-integrations cloudflare-delivery; do
  terraform -chdir="$root/$component" init -backend=false -input=false -lockfile=readonly
  terraform -chdir="$root/$component" validate
  terraform -chdir="$root/$component" test
done
python3 -m unittest discover -s "$root/scripts" -p 'test*.py'
python3 -m unittest discover -s "$root/cloudflare-delivery" -p 'test*.py'
