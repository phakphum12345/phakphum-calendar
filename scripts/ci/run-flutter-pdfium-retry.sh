#!/usr/bin/env bash
set -euo pipefail

if [[ $# -eq 0 ]]; then
  echo "Usage: FLUTTER_PDFIUM_BUILD_DIR=build/linux|build/windows bash scripts/ci/run-flutter-pdfium-retry.sh <command> [args...]" >&2
  exit 2
fi

build_dir="${FLUTTER_PDFIUM_BUILD_DIR:-}"
case "$build_dir" in
  build/linux|build/windows) ;;
  *)
    echo "FLUTTER_PDFIUM_BUILD_DIR must be build/linux or build/windows; refusing to remove an unexpected path." >&2
    exit 2
    ;;
esac

for attempt in 1 2 3; do
  log_file="$(mktemp)"
  set +e
  "$@" 2>&1 | tee "$log_file"
  command_status=${PIPESTATUS[0]}
  set -e

  if [[ "$command_status" -eq 0 ]]; then
    rm -f "$log_file"
    exit 0
  fi

  if ! grep -Fq "Build step for pdfium failed" "$log_file"; then
    rm -f "$log_file"
    exit "$command_status"
  fi

  if [[ "$attempt" -eq 3 ]]; then
    echo "::error::PDFium bootstrap failed after three attempts; the original build failure remains blocking."
    cat "$log_file"
    rm -f "$log_file"
    exit "$command_status"
  fi

  echo "::warning::PDFium bootstrap failed (attempt $attempt/3). Clearing only generated $build_dir output before retry."
  rm -f "$log_file"
  rm -rf "$build_dir"
  sleep "$((attempt * 10))"
done

exit 1
