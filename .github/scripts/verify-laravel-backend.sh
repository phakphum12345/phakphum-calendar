#!/usr/bin/env bash
set -euo pipefail

FRONTEND_ORIGIN="https://${GITHUB_REPOSITORY_OWNER}.github.io"
SHIFT_PAY_ORIGIN="${SHIFT_PAY_API_BASE_URL:-${ORGANIZATION_API_BASE_URL:-}}"
SHIFT_PAY_ORIGIN="${SHIFT_PAY_ORIGIN%/}"
ORGANIZATION_ORIGIN="${ORGANIZATION_API_BASE_URL:-}"
ORGANIZATION_ORIGIN="${ORGANIZATION_ORIGIN%/}"
declare -A checked_origins=()
declare -A checked_routes=()
checked_count=0

for configured_origin in "$SHIFT_PAY_ORIGIN" "$ORGANIZATION_ORIGIN"; do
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

  readiness_file="/tmp/laravel-ready.json"
  capability_values="$(python3 - "$readiness_file" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as readiness_file:
    payload = json.load(readiness_file)

capabilities = payload.get("capabilities")
if not isinstance(capabilities, dict):
    print("unknown\tunknown\tunknown\tunknown")
else:
    keys = ("google_identity", "roster_analysis", "web_push", "background_queue")
    print("\t".join(str(capabilities.get(key, "unknown")) for key in keys))
PY
)"
  IFS=  readiness_file="/tmp/laravel-ready.json"
  capability_values="$(python3 - "$readiness_file" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as readiness_file:
    payload = json.load(readiness_file)

capabilities = payload.get("capabilities")
if not isinstance(capabilities, dict):
    print("unknown\tunknown\tunknown\tunknown")
else:
    keys = ("google_identity", "roster_analysis", "web_push", "background_queue")
    print("\t".join(str(capabilities.get(key, "unknown")) for key in keys))
PY
)"
  IFS=    should_check=false
    if [[ "$protected_route" == "/api/v1/shift-pay/profile" && "$API_BASE_URL" == "$SHIFT_PAY_ORIGIN" ]]; then
      should_check=true
    fi
    if [[ "$protected_route" == "/api/v1/organizations" && -n "$ORGANIZATION_ORIGIN" && "$API_BASE_URL" == "$ORGANIZATION_ORIGIN" ]]; then
      should_check=true
    fi
    [[ "$should_check" == "false" ]] && continue

    route_key="$API_BASE_URL|$protected_route"
    [[ -n "${checked_routes[$route_key]:-}" ]] && continue
    checked_routes["$route_key"]=1

    echo "Checking that $protected_route requires authentication."
    auth_status="$(curl --silent --show-error --output /tmp/laravel-auth-check.json \
      --write-out '%{http_code}' "$API_BASE_URL$protected_route")"
    if [[ "$auth_status" != "401" && "$auth_status" != "403" ]]; then
      echo "::error::Expected $protected_route to reject an unauthenticated request (401/403); received HTTP $auth_status."
      exit 1
    fi

    if [[ "$protected_route" == "/api/v1/shift-pay/profile" ]]; then
      requested_methods=(GET POST PUT)
    else
      requested_methods=(GET)
    fi

    for requested_method in "${requested_methods[@]}"; do
      echo "Checking CORS preflight for $FRONTEND_ORIGIN on $protected_route ($requested_method)."
      preflight_status="$(curl --silent --show-error --dump-header /tmp/laravel-cors-headers.txt \
        --output /dev/null --write-out '%{http_code}' --request OPTIONS \
        --header "Origin: $FRONTEND_ORIGIN" \
        --header "Access-Control-Request-Method: $requested_method" \
        --header "Access-Control-Request-Headers: authorization,content-type,idempotency-key" \
        "$API_BASE_URL$protected_route")"
      if [[ "$preflight_status" != "200" && "$preflight_status" != "204" ]]; then
        echo "::error::CORS preflight for $requested_method $protected_route returned HTTP $preflight_status."
        exit 1
      fi
      if ! grep --ignore-case --fixed-strings \
        "access-control-allow-origin: $FRONTEND_ORIGIN" \
        /tmp/laravel-cors-headers.txt >/dev/null; then
        echo "::error::Laravel CORS does not allow the deployed GitHub Pages origin on $protected_route."
        exit 1
      fi
      for requested_header in authorization content-type idempotency-key; do
        if ! grep --ignore-case --extended-regexp \
          "^access-control-allow-headers:.*$requested_header" \
          /tmp/laravel-cors-headers.txt >/dev/null; then
          echo "::error::Laravel CORS does not allow $requested_header on $protected_route."
          exit 1
        fi
      done
      if ! grep --ignore-case --extended-regexp \
        "^access-control-allow-methods:.*$requested_method" \
        /tmp/laravel-cors-headers.txt >/dev/null; then
        echo "::error::Laravel CORS does not allow $requested_method on $protected_route."
        exit 1
      fi
    done
  done
done

if [[ "$checked_count" -eq 0 ]]; then
  echo "::warning::No backend origin configured through Actions variables or secrets; live readiness, authentication and CORS remain unverified."
  echo "BACKEND VERIFICATION: SKIPPED — no API origin configured through Actions variables or secrets." >> "$GITHUB_STEP_SUMMARY"
  exit 0
fi

echo "ALL CONFIGURED LARAVEL BACKENDS: READINESS, AUTH AND CORS PASS" >> "$GITHUB_STEP_SUMMARY"
\t' read -r google_identity roster_analysis web_push background_queue <<< "$capability_values"

  if [[ "$google_identity" == "unknown" ]]; then
    echo "::warning::Backend readiness does not expose integration capabilities yet; full authentication configuration is not verified."
  elif [[ "$google_identity" != "configured" ]]; then
    echo "::error::Configured Laravel backend does not report Google identity verification as configured."
    exit 1
  fi

  {
    echo "### Laravel integration configuration: $API_BASE_URL"
    echo "| Capability | Configuration |"
    echo "|---|---|"
    echo "| Google identity | $google_identity |"
    echo "| Roster analysis | $roster_analysis |"
    echo "| Web Push | $web_push |"
    echo "| Background queue | $background_queue |"
  } >> "$GITHUB_STEP_SUMMARY"

  if [[ "$roster_analysis" != "configured" ]]; then
    echo "::warning::Roster analysis is not fully configured; server-side workbook analysis is unavailable."
  fi
  if [[ "$web_push" != "configured" ]]; then
    echo "::warning::Web Push is not fully configured; browser push delivery is unavailable."
  fi
  if [[ "$background_queue" == "inline" || "$background_queue" == "disabled" || "$background_queue" == "unknown" ]]; then
    echo "::warning::Background queue processing is not verified as configured ($background_queue)."
  fi

  for protected_route in /api/v1/shift-pay/profile /api/v1/organizations; do
    should_check=false
    if [[ "$protected_route" == "/api/v1/shift-pay/profile" && "$API_BASE_URL" == "$SHIFT_PAY_ORIGIN" ]]; then
      should_check=true
    fi
    if [[ "$protected_route" == "/api/v1/organizations" && -n "$ORGANIZATION_ORIGIN" && "$API_BASE_URL" == "$ORGANIZATION_ORIGIN" ]]; then
      should_check=true
    fi
    [[ "$should_check" == "false" ]] && continue

    route_key="$API_BASE_URL|$protected_route"
    [[ -n "${checked_routes[$route_key]:-}" ]] && continue
    checked_routes["$route_key"]=1

    echo "Checking that $protected_route requires authentication."
    auth_status="$(curl --silent --show-error --output /tmp/laravel-auth-check.json \
      --write-out '%{http_code}' "$API_BASE_URL$protected_route")"
    if [[ "$auth_status" != "401" && "$auth_status" != "403" ]]; then
      echo "::error::Expected $protected_route to reject an unauthenticated request (401/403); received HTTP $auth_status."
      exit 1
    fi

    if [[ "$protected_route" == "/api/v1/shift-pay/profile" ]]; then
      requested_methods=(GET POST PUT)
    else
      requested_methods=(GET)
    fi

    for requested_method in "${requested_methods[@]}"; do
      echo "Checking CORS preflight for $FRONTEND_ORIGIN on $protected_route ($requested_method)."
      preflight_status="$(curl --silent --show-error --dump-header /tmp/laravel-cors-headers.txt \
        --output /dev/null --write-out '%{http_code}' --request OPTIONS \
        --header "Origin: $FRONTEND_ORIGIN" \
        --header "Access-Control-Request-Method: $requested_method" \
        --header "Access-Control-Request-Headers: authorization,content-type,idempotency-key" \
        "$API_BASE_URL$protected_route")"
      if [[ "$preflight_status" != "200" && "$preflight_status" != "204" ]]; then
        echo "::error::CORS preflight for $requested_method $protected_route returned HTTP $preflight_status."
        exit 1
      fi
      if ! grep --ignore-case --fixed-strings \
        "access-control-allow-origin: $FRONTEND_ORIGIN" \
        /tmp/laravel-cors-headers.txt >/dev/null; then
        echo "::error::Laravel CORS does not allow the deployed GitHub Pages origin on $protected_route."
        exit 1
      fi
      for requested_header in authorization content-type idempotency-key; do
        if ! grep --ignore-case --extended-regexp \
          "^access-control-allow-headers:.*$requested_header" \
          /tmp/laravel-cors-headers.txt >/dev/null; then
          echo "::error::Laravel CORS does not allow $requested_header on $protected_route."
          exit 1
        fi
      done
      if ! grep --ignore-case --extended-regexp \
        "^access-control-allow-methods:.*$requested_method" \
        /tmp/laravel-cors-headers.txt >/dev/null; then
        echo "::error::Laravel CORS does not allow $requested_method on $protected_route."
        exit 1
      fi
    done
  done
done

if [[ "$checked_count" -eq 0 ]]; then
  echo "::warning::No backend origin configured through Actions variables or secrets; live readiness, authentication and CORS remain unverified."
  echo "BACKEND VERIFICATION: SKIPPED — no API origin configured through Actions variables or secrets." >> "$GITHUB_STEP_SUMMARY"
  exit 0
fi

echo "ALL CONFIGURED LARAVEL BACKENDS: READINESS, AUTH AND CORS PASS" >> "$GITHUB_STEP_SUMMARY"
\t' read -r google_identity roster_analysis web_push background_queue <<< "$capability_values"

  if [[ "$google_identity" == "unknown" ]]; then
    echo "::warning::Backend readiness does not expose integration capabilities yet; full authentication configuration is not verified."
  elif [[ "$google_identity" != "configured" ]]; then
    echo "::error::Configured Laravel backend does not report Google identity verification as configured."
    exit 1
  fi

  {
    echo "### Laravel integration configuration: $API_BASE_URL"
    echo "| Capability | Configuration |"
    echo "|---|---|"
    echo "| Google identity | $google_identity |"
    echo "| Roster analysis | $roster_analysis |"
    echo "| Web Push | $web_push |"
    echo "| Background queue | $background_queue |"
  } >> "$GITHUB_STEP_SUMMARY"

  if [[ "$roster_analysis" != "configured" ]]; then
    echo "::warning::Roster analysis is not fully configured; server-side workbook analysis is unavailable."
  fi
  if [[ "$web_push" != "configured" ]]; then
    echo "::warning::Web Push is not fully configured; browser push delivery is unavailable."
  fi
  if [[ "$background_queue" == "inline" || "$background_queue" == "disabled" || "$background_queue" == "unknown" ]]; then
    echo "::warning::Background queue processing is not verified as configured ($background_queue)."
  fi

  for protected_route in /api/v1/shift-pay/profile /api/v1/organizations; do
    should_check=false
    if [[ "$protected_route" == "/api/v1/shift-pay/profile" && "$API_BASE_URL" == "$SHIFT_PAY_ORIGIN" ]]; then
      should_check=true
    fi
    if [[ "$protected_route" == "/api/v1/organizations" && -n "$ORGANIZATION_ORIGIN" && "$API_BASE_URL" == "$ORGANIZATION_ORIGIN" ]]; then
      should_check=true
    fi
    [[ "$should_check" == "false" ]] && continue

    route_key="$API_BASE_URL|$protected_route"
    [[ -n "${checked_routes[$route_key]:-}" ]] && continue
    checked_routes["$route_key"]=1

    echo "Checking that $protected_route requires authentication."
    auth_status="$(curl --silent --show-error --output /tmp/laravel-auth-check.json \
      --write-out '%{http_code}' "$API_BASE_URL$protected_route")"
    if [[ "$auth_status" != "401" && "$auth_status" != "403" ]]; then
      echo "::error::Expected $protected_route to reject an unauthenticated request (401/403); received HTTP $auth_status."
      exit 1
    fi

    if [[ "$protected_route" == "/api/v1/shift-pay/profile" ]]; then
      requested_methods=(GET POST PUT)
    else
      requested_methods=(GET)
    fi

    for requested_method in "${requested_methods[@]}"; do
      echo "Checking CORS preflight for $FRONTEND_ORIGIN on $protected_route ($requested_method)."
      preflight_status="$(curl --silent --show-error --dump-header /tmp/laravel-cors-headers.txt \
        --output /dev/null --write-out '%{http_code}' --request OPTIONS \
        --header "Origin: $FRONTEND_ORIGIN" \
        --header "Access-Control-Request-Method: $requested_method" \
        --header "Access-Control-Request-Headers: authorization,content-type,idempotency-key" \
        "$API_BASE_URL$protected_route")"
      if [[ "$preflight_status" != "200" && "$preflight_status" != "204" ]]; then
        echo "::error::CORS preflight for $requested_method $protected_route returned HTTP $preflight_status."
        exit 1
      fi
      if ! grep --ignore-case --fixed-strings \
        "access-control-allow-origin: $FRONTEND_ORIGIN" \
        /tmp/laravel-cors-headers.txt >/dev/null; then
        echo "::error::Laravel CORS does not allow the deployed GitHub Pages origin on $protected_route."
        exit 1
      fi
      for requested_header in authorization content-type idempotency-key; do
        if ! grep --ignore-case --extended-regexp \
          "^access-control-allow-headers:.*$requested_header" \
          /tmp/laravel-cors-headers.txt >/dev/null; then
          echo "::error::Laravel CORS does not allow $requested_header on $protected_route."
          exit 1
        fi
      done
      if ! grep --ignore-case --extended-regexp \
        "^access-control-allow-methods:.*$requested_method" \
        /tmp/laravel-cors-headers.txt >/dev/null; then
        echo "::error::Laravel CORS does not allow $requested_method on $protected_route."
        exit 1
      fi
    done
  done
done

if [[ "$checked_count" -eq 0 ]]; then
  echo "::warning::No backend origin configured through Actions variables or secrets; live readiness, authentication and CORS remain unverified."
  echo "BACKEND VERIFICATION: SKIPPED — no API origin configured through Actions variables or secrets." >> "$GITHUB_STEP_SUMMARY"
  exit 0
fi

echo "ALL CONFIGURED LARAVEL BACKENDS: READINESS, AUTH AND CORS PASS" >> "$GITHUB_STEP_SUMMARY"
\t' read -r google_identity roster_analysis web_push background_queue <<< "$capability_values"

  if [[ "$google_identity" == "unknown" ]]; then
    echo "::warning::Backend readiness does not expose integration capabilities yet; full authentication configuration is not verified."
  elif [[ "$google_identity" != "configured" ]]; then
    echo "::error::Configured Laravel backend does not report Google identity verification as configured."
    exit 1
  fi

  {
    echo "### Laravel integration configuration: $API_BASE_URL"
    echo "| Capability | Configuration |"
    echo "|---|---|"
    echo "| Google identity | $google_identity |"
    echo "| Roster analysis | $roster_analysis |"
    echo "| Web Push | $web_push |"
    echo "| Background queue | $background_queue |"
  } >> "$GITHUB_STEP_SUMMARY"

  if [[ "$roster_analysis" != "configured" ]]; then
    echo "::warning::Roster analysis is not fully configured; server-side workbook analysis is unavailable."
  fi
  if [[ "$web_push" != "configured" ]]; then
    echo "::warning::Web Push is not fully configured; browser push delivery is unavailable."
  fi
  if [[ "$background_queue" == "inline" || "$background_queue" == "disabled" || "$background_queue" == "unknown" ]]; then
    echo "::warning::Background queue processing is not verified as configured ($background_queue)."
  fi

  for protected_route in /api/v1/shift-pay/profile /api/v1/organizations; do
    should_check=false
    if [[ "$protected_route" == "/api/v1/shift-pay/profile" && "$API_BASE_URL" == "$SHIFT_PAY_ORIGIN" ]]; then
      should_check=true
    fi
    if [[ "$protected_route" == "/api/v1/organizations" && -n "$ORGANIZATION_ORIGIN" && "$API_BASE_URL" == "$ORGANIZATION_ORIGIN" ]]; then
      should_check=true
    fi
    [[ "$should_check" == "false" ]] && continue

    route_key="$API_BASE_URL|$protected_route"
    [[ -n "${checked_routes[$route_key]:-}" ]] && continue
    checked_routes["$route_key"]=1

    echo "Checking that $protected_route requires authentication."
    auth_status="$(curl --silent --show-error --output /tmp/laravel-auth-check.json \
      --write-out '%{http_code}' "$API_BASE_URL$protected_route")"
    if [[ "$auth_status" != "401" && "$auth_status" != "403" ]]; then
      echo "::error::Expected $protected_route to reject an unauthenticated request (401/403); received HTTP $auth_status."
      exit 1
    fi

    if [[ "$protected_route" == "/api/v1/shift-pay/profile" ]]; then
      requested_methods=(GET POST PUT)
    else
      requested_methods=(GET)
    fi

    for requested_method in "${requested_methods[@]}"; do
      echo "Checking CORS preflight for $FRONTEND_ORIGIN on $protected_route ($requested_method)."
      preflight_status="$(curl --silent --show-error --dump-header /tmp/laravel-cors-headers.txt \
        --output /dev/null --write-out '%{http_code}' --request OPTIONS \
        --header "Origin: $FRONTEND_ORIGIN" \
        --header "Access-Control-Request-Method: $requested_method" \
        --header "Access-Control-Request-Headers: authorization,content-type,idempotency-key" \
        "$API_BASE_URL$protected_route")"
      if [[ "$preflight_status" != "200" && "$preflight_status" != "204" ]]; then
        echo "::error::CORS preflight for $requested_method $protected_route returned HTTP $preflight_status."
        exit 1
      fi
      if ! grep --ignore-case --fixed-strings \
        "access-control-allow-origin: $FRONTEND_ORIGIN" \
        /tmp/laravel-cors-headers.txt >/dev/null; then
        echo "::error::Laravel CORS does not allow the deployed GitHub Pages origin on $protected_route."
        exit 1
      fi
      for requested_header in authorization content-type idempotency-key; do
        if ! grep --ignore-case --extended-regexp \
          "^access-control-allow-headers:.*$requested_header" \
          /tmp/laravel-cors-headers.txt >/dev/null; then
          echo "::error::Laravel CORS does not allow $requested_header on $protected_route."
          exit 1
        fi
      done
      if ! grep --ignore-case --extended-regexp \
        "^access-control-allow-methods:.*$requested_method" \
        /tmp/laravel-cors-headers.txt >/dev/null; then
        echo "::error::Laravel CORS does not allow $requested_method on $protected_route."
        exit 1
      fi
    done
  done
done

if [[ "$checked_count" -eq 0 ]]; then
  echo "::warning::No backend origin configured through Actions variables or secrets; live readiness, authentication and CORS remain unverified."
  echo "BACKEND VERIFICATION: SKIPPED — no API origin configured through Actions variables or secrets." >> "$GITHUB_STEP_SUMMARY"
  exit 0
fi

echo "ALL CONFIGURED LARAVEL BACKENDS: READINESS, AUTH AND CORS PASS" >> "$GITHUB_STEP_SUMMARY"
