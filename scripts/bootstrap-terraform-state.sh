#!/usr/bin/env bash
set -euo pipefail
cat <<'OUT'
This deployment now uses local Terraform state.
You do not need to create an S3 state bucket.

Run:
  cd infra/terraform
  terraform init
OUT
