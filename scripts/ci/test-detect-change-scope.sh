#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
classifier="$script_dir/detect-change-scope.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

git -C "$tmp" init -q
git -C "$tmp" config user.name "CI Scope Test"
git -C "$tmp" config user.email "ci-scope-test@example.invalid"
mkdir -p "$tmp/docs" "$tmp/lib"
printf '# Initial\n' > "$tmp/README.md"
printf 'void main() {}\n' > "$tmp/lib/main.dart"
git -C "$tmp" add .
git -C "$tmp" commit -qm "initial"
base="$(git -C "$tmp" rev-parse HEAD)"

printf '\nDocumentation update\n' >> "$tmp/README.md"
git -C "$tmp" add README.md
git -C "$tmp" commit -qm "docs update"
docs_head="$(git -C "$tmp" rev-parse HEAD)"
result="$(cd "$tmp" && bash "$classifier" "$base" "$docs_head")"
[[ "$result" == "docs_only=true" ]]

printf 'New docs\n' > "$tmp/docs/guide.md"
git -C "$tmp" add docs/guide.md
git -C "$tmp" commit -qm "nested docs update"
nested_docs_head="$(git -C "$tmp" rev-parse HEAD)"
result="$(cd "$tmp" && bash "$classifier" "$docs_head" "$nested_docs_head")"
[[ "$result" == "docs_only=true" ]]

printf 'void changed() {}\n' >> "$tmp/lib/main.dart"
git -C "$tmp" add lib/main.dart
git -C "$tmp" commit -qm "source update"
code_head="$(git -C "$tmp" rev-parse HEAD)"
result="$(cd "$tmp" && bash "$classifier" "$nested_docs_head" "$code_head")"
[[ "$result" == "docs_only=false" ]]

printf 'More docs\n' >> "$tmp/README.md"
printf 'void changedAgain() {}\n' >> "$tmp/lib/main.dart"
git -C "$tmp" add .
git -C "$tmp" commit -qm "mixed update"
mixed_head="$(git -C "$tmp" rev-parse HEAD)"
result="$(cd "$tmp" && bash "$classifier" "$code_head" "$mixed_head")"
[[ "$result" == "docs_only=false" ]]

result="$(cd "$tmp" && bash "$classifier" "" "$mixed_head")"
[[ "$result" == "docs_only=false" ]]

git -C "$tmp" rm -q lib/main.dart
git -C "$tmp" commit -qm "delete source file"
deleted_head="$(git -C "$tmp" rev-parse HEAD)"
result="$(cd "$tmp" && bash "$classifier" "$mixed_head" "$deleted_head")"
[[ "$result" == "docs_only=false" ]]

echo "CHANGE SCOPE CLASSIFIER TESTS: PASS"
