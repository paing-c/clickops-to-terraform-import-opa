#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."

plan_json=$(mktemp terraform/tfplan.json.XXXXXX)
trap 'rm -f -- "$plan_json"' EXIT
terraform -chdir=terraform show -json tfplan.binary > "$plan_json"
mv -- "$plan_json" terraform/tfplan.json

if command -v conftest >/dev/null 2>&1; then
  conftest test --policy policy/terraform.rego terraform/tfplan.json
elif command -v opa >/dev/null 2>&1; then
  opa eval --fail-defined --format pretty --data policy/terraform.rego \
    --input terraform/tfplan.json 'data.main.deny[_]'
elif command -v docker >/dev/null 2>&1; then
  project_dir=$PWD
  if [[ "$OSTYPE" == msys* ]]; then
    project_dir=$(pwd -W)
  fi
  MSYS2_ARG_CONV_EXCL='*' docker run --rm \
    --mount "type=bind,source=$project_dir,target=/project,readonly" \
    --workdir /project openpolicyagent/conftest:latest \
    test --policy policy/terraform.rego terraform/tfplan.json
else
  printf 'Install Conftest, OPA, or Docker to evaluate the Terraform plan.\n' >&2
  exit 1
fi
