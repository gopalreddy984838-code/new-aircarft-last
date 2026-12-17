#!/usr/bin/env bash
set -euo pipefail

: "${BACKEND_IMAGE:?Set BACKEND_IMAGE to the full ECR image URI including tag}"
: "${FRONTEND_IMAGE:?Set FRONTEND_IMAGE to the full ECR image URI including tag}"
AI_CREDITS_MODEL="${AI_CREDITS_MODEL:-gpt-4o-mini}"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="${1:-${ROOT_DIR}/.rendered-k8s}"
mkdir -p "$OUT_DIR"
for file in "$ROOT_DIR"/k8s/*.yaml; do
  name="$(basename "$file")"
  sed \
    -e "s|__BACKEND_IMAGE__|${BACKEND_IMAGE}|g" \
    -e "s|__FRONTEND_IMAGE__|${FRONTEND_IMAGE}|g" \
    -e "s|__AI_CREDITS_MODEL__|${AI_CREDITS_MODEL}|g" \
    "$file" > "$OUT_DIR/$name"
done
printf 'Rendered Kubernetes manifests into %s\n' "$OUT_DIR"
