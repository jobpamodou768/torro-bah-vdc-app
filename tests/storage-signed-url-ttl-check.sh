#!/usr/bin/env bash
set -euo pipefail
mapfile -t TTL_VALUES < <(
  grep -Eo '\.createSignedUrl\([^,]+,[[:space:]]*[0-9]+' preview/app-v80.js |
  sed -E 's/.*,[[:space:]]*([0-9]+)$/\1/'
)
if [ "${#TTL_VALUES[@]}" -eq 0 ]; then
  echo "FAIL: no numeric createSignedUrl TTLs found"
  exit 1
fi
for ttl in "${TTL_VALUES[@]}"; do
  if (( ttl > 600 )); then
    echo "FAIL: signed URL TTL exceeds 600 seconds: ${ttl}"
    exit 1
  fi
done
echo "PASS: all member/document signed URL lifetimes are at most 600 seconds"
