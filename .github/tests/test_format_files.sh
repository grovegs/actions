#!/usr/bin/env bash
set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/actions/format-files/scripts/format_files.sh"
TEST_DIR="$(mktemp -d)"
trap 'rm -rf "${TEST_DIR}"' EXIT
cd "${TEST_DIR}"

check() {
  local expected="$1"
  local name="$2"
  local pattern="$3"
  local ignore_path="${4:-}"
  local status=0

  FILES_PATTERN="${pattern}" IGNORE_PATH="${ignore_path}" bash "${SCRIPT}" > output.log 2>&1 || status=$?

  if [ "${status}" -ne "${expected}" ]; then
    echo "::error::${name}: expected exit code ${expected}, got ${status}"
    cat output.log
    exit 1
  fi

  echo "✓ ${name}"
}

export WRITE=false
printf '{ "a": 1 }\n' > good.json
printf 'if true; then\n  echo "a"\nfi\n' > good.sh
check 0 "Formatted files pass" "**/*.{json,sh}"

printf '{"a":1}\n' > bad.json
check 1 "An unformatted file fails" "**/*.json"

if [ "$(cat bad.json)" != '{"a":1}' ]; then
  echo "::error::The check changed a file"
  exit 1
fi
echo "✓ The check changes no file"

echo "bad.json" > .customignore
check 0 "An ignored file is skipped" "**/*.json" ".customignore"

printf '{"a":\n' > broken.json
check 1 "A file that cannot be read fails" "broken.json"

check 1 "An empty pattern fails" ""

unset WRITE
check 0 "Writing fixes an unformatted file" "bad.json"
check 1 "Writing fails on a file that cannot be read" "broken.json"
export WRITE=false
check 0 "The fixed file passes" "bad.json"
