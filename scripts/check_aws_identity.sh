#!/usr/bin/env bash
set -euo pipefail

region=${AWS_REGION:-${AWS_DEFAULT_REGION:-}}
if [[ -z "$region" ]]; then
  region=$(aws configure get region) || region=
fi
region=${region:-ap-southeast-1}

aws sts get-caller-identity --region "$region" --output json
printf 'AWS region: %s\n' "$region"
