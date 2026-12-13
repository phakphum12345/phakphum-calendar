#!/usr/bin/env bash
set -euo pipefail

FRONTEND_ORIGIN="https://${GITHUB_REPOSITORY_OWNER}.github.io"
declare -A checked_origins=()
checked_count=0

for configured_origin in "${SHIFT_PAY_API_BASE_URL:-}" "${ORGANIZATION_API_BASE_URL:-}"; do
  API_BASE_URL="${configured_origin%/}"
  [[ -z "$API_BASE_URL" ]] && continue
  [[ -n "${checked_origins[$API_BASE_URL]:-}" ]] && continue
  checked_origins["$API_BASE_URL"]=1
  checked_count=$((checked_count + 1))

  if [[ ! "$API_BASE_URL" =~ ^https://[A-Za-z0-9.-]+(:[0-9]+)?$ ]]; then
    echo "::error::Backend origins must be HTTPS origins without paths, query strings or credentials."
    exit 1
  fi

  echo "Checking Laravel liveness and database readiness at $API_BASE_URL."
  for endpoint in health ready; do
    curl --fail --silent --show-error --location \
      --retry 5 --retry-delay 3 --retry-all-errors \
      "$API_BASE_URL/api/v1/$endpoint" -o "/tmp/laravel-$endpoint.json"
  done

  echo "Checking that the protected Shift Pay API requires authentication."
  auth_status="$(curl --silent --show-error --output /tmp/laravel-auth-check.json \
    --write-out '%{http_code}' "$API_BASE_URL/api/v1/shift-pay/profile")"
  if [[ "$auth_status" != "401" && "$auth_status" != "403" ]]; then
    echo "::error::Expected the protected Shift Pay API to reject an unauthenticated request (401/403); received HTTP $auth_status."
    exit 1
  fi

  echo "Checking CORS preflight for $FRONTEND_ORIGIN."
  curl --silent --show-error --dump-header /tmp/laravel-cors-headers.txt \
    --output /dev/null --request OPTIONS \
    --header "Origin: $FRONTEND_ORIGIN" \
    --header "Access-Control-Request-Method: GET" \
    --header "Access-Control-Request-Headers: authorization,content-type" \
    "$API_BASE_URL/api/v1/shift-pay/profile"
  if ! grep --ignore-case --fixed-strings \
    "access-control-allow-origin: $FRONTEND_ORIGIN" \
    /tmp/laravel-cors-headers.txt >/dev/null; then
    echo "::error::Laravel CORS does not allow the deployed GitHub Pages origin."
    exit 1
  fi
done

if [[ "$checked_count" -eq 0 ]]; then
  echo "No backend origin configured through Actions variables or secrets; runtime verification skipped." >> "$GITHUB_STEP_SUMMARY"
  exit 0
fi

echo "ALL CONFIGURED LARAVEL BACKENDS: READINESS, AUTH AND CORS PASS" >> "$GITHUB_STEP_SUMMARY"
