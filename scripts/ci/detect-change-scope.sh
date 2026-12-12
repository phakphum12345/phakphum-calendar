#!/usr/bin/env bash
set -euo pipefail

base_sha="${1:-}"
head_sha="${2:-HEAD}"

emit_full_validation() {
  echo "docs_only=false"
}

if [[ -z "$base_sha" || "$base_sha" =~ ^0+$ ]]; then
  emit_full_validation
  exit 0
fi

if ! git cat-file -e "${base_sha}^{commit}" 2>/dev/null; then
  emit_full_validation
  exit 0
fi

if ! git cat-file -e "${head_sha}^{commit}" 2>/dev/null; then
  emit_full_validation
  exit 0
fi

mapfile -t changed_paths < <(git diff --no-renames --name-only "$base_sha" "$head_sha")

if (("${#changed_paths[@]}" == 0)); then
  emit_full_validation
  exit 0
fi

for path in "${changed_paths[@]}"; do
  if [[ "$path" == docs/* ]]; then
    continue
  fi

  if [[ "$path" != */* && "$path" == *.md ]]; then
    continue
  fi

  case "$path" in
    LICENSE*|NOTICE*|CHANGELOG*|CONTRIBUTING*|CODE_OF_CONDUCT*)
      continue
      ;;
    *)
      emit_full_validation
      exit 0
      ;;
  esac
done

echo "docs_only=true"
