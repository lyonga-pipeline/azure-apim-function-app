#!/usr/bin/env bash
set -euo pipefail
base="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d "${TMPDIR:-/tmp}/compeer-patterns.XXXXXX")"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/cache"
export TF_PLUGIN_CACHE_DIR="${TF_PLUGIN_CACHE_DIR:-$work/cache}"
terraform fmt -check -recursive "$base"
python3 -B -m unittest discover -s "$base/scripts" -p 'test_assess_resiliency.py'
export TF_DATA_DIR="$work/application-observability"
terraform -chdir="$base/modules/application-observability" init -backend=false -input=false -no-color
terraform -chdir="$base/modules/application-observability" validate -no-color
terraform -chdir="$base/modules/application-observability" test -no-color
export TF_DATA_DIR="$work/private-storage-account"
terraform -chdir="$base/modules/private-storage-account" init -backend=false -input=false -no-color
terraform -chdir="$base/modules/private-storage-account" validate -no-color
terraform -chdir="$base/modules/private-storage-account" test -no-color
for name in aks container-apps api-management cosmos-db postgresql; do
  cmp "$base/patterns/$name/variables.tf" "$base/implementations/$name/variables.tf"
done
for kind in patterns implementations; do
  for name in resource-services windows-function-app web-app azure-sql service-bus vmss-application aks container-apps api-management cosmos-db postgresql; do
    export TF_DATA_DIR="$work/$kind-$name"
    printf '\nVerifying %s/%s\n' "$kind" "$name"
    terraform -chdir="$base/$kind/$name" init -backend=false -input=false -no-color
    terraform -chdir="$base/$kind/$name" validate -no-color
    if [[ "$kind" == "implementations" ]] && [[ "$name" =~ ^(resource-services|aks|container-apps|api-management|cosmos-db|postgresql)$ ]]; then
      terraform -chdir="$base/$kind/$name" test -no-color -var-file=terraform.tfvars.example
    else
      terraform -chdir="$base/$kind/$name" test -no-color
    fi
  done
done
export TF_DATA_DIR="$work/implementations-resource-services"
for example in reuse disabled; do
  terraform -chdir="$base/implementations/resource-services" test -no-color -filter=tests/dependency-examples.tftest.hcl -var-file="$example.tfvars.example"
done
export TF_DATA_DIR="$work/function-stack"
for stack in web-stack vmss-stack; do
  export TF_DATA_DIR="$work/$stack"
  terraform -chdir="$base/implementations/$stack" init -backend=false -input=false -no-color
  terraform -chdir="$base/implementations/$stack" validate -no-color
  terraform -chdir="$base/implementations/$stack" test -no-color -var-file=terraform.tfvars.example
done
export TF_DATA_DIR="$work/function-stack"
terraform -chdir="$base/implementations/function-stack" init -backend=false -input=false -no-color
terraform -chdir="$base/implementations/function-stack" validate -no-color
terraform -chdir="$base/implementations/function-stack" test -no-color
export TF_DATA_DIR="$work/ownership-contract"
terraform -chdir="$base/examples/ownership-contract" init -backend=false -input=false -no-color
terraform -chdir="$base/examples/ownership-contract" test -no-color
export TF_DATA_DIR="$work/linux-web-app-module"
terraform -chdir="$base/../modules/terraform-azurerm-compeer-linux-web-app" init -backend=false -input=false -no-color
terraform -chdir="$base/../modules/terraform-azurerm-compeer-linux-web-app" validate -no-color
terraform -chdir="$base/../modules/terraform-azurerm-compeer-linux-web-app" test -no-color
export TF_DATA_DIR="$work/application-insights-module"
terraform -chdir="$base/../modules/terraform-azurerm-compeer-application-insights" init -backend=false -input=false -no-color
terraform -chdir="$base/../modules/terraform-azurerm-compeer-application-insights" validate -no-color
terraform -chdir="$base/../modules/terraform-azurerm-compeer-application-insights" test -no-color
