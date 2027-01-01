#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="${ROOT}/.github/actions/format-dotnet/scripts/format_project.sh"
WORK="$(mktemp -d)"
FAILURES=0

trap 'rm -rf "${WORK}"' EXIT

GOOD='namespace X\n{\n    public sealed class A\n    {\n    }\n}\n'
BAD='namespace X\n{\n  public sealed class A {\n  }\n}\n'

write_file() {
  mkdir -p "$(dirname "${WORK}/$1")"
  printf '%b' "$2" > "${WORK}/$1"
}

expect() {
  local expected="$1" project="$2" folders="$3" result=accepted
  PROJECT_DIR="${WORK}/${project}" FORMAT_FOLDERS="${folders}" bash "${SCRIPT}" > /dev/null 2>&1 || result=rejected
  if [ "${result}" != "${expected}" ]; then
    echo "Expected '${folders}' in ${project} to be ${expected}"
    FAILURES=$((FAILURES + 1))
  fi
}

CONFIG='root = true\n[*.cs]\ncharset = utf-8\nindent_style = space\nindent_size = 4\nend_of_line = lf\ninsert_final_newline = true\n'
write_file game/.editorconfig "${CONFIG}"
write_file game/Assets/Project/A.cs "${GOOD}"
write_file game/Assets/Project.Tests/A.cs "${GOOD}"
write_file game/Assets/ThirdParty/A.cs "${BAD}"
write_file game/Library/A.cs "${BAD}"

expect accepted game 'Assets/Project'
expect accepted game 'Assets/Project*'
expect accepted game 'Assets/Project Assets/Project.Tests/'
expect rejected game 'Assets/ThirdParty'
expect rejected game 'Assets/Missing*'
expect rejected game ''

write_file game/Assets/Project.Tests/Nested/B.cs "${BAD}"
expect rejected game 'Assets/Project*'
expect accepted game 'Assets/Project'

write_file game/Assets/Project/Encoding.cs "\357\273\277${GOOD}"
expect rejected game 'Assets/Project'

expect_list() {
  local expected="$1" list="$2" result=accepted
  (cd "${WORK}" && PROJECT_DIR="${list}" FORMAT_FOLDERS="Assets/Project" bash "${SCRIPT}" > /dev/null 2>&1) || result=rejected
  if [ "${result}" != "${expected}" ]; then
    echo "Expected ${list} to be ${expected}"
    FAILURES=$((FAILURES + 1))
  fi
}

write_file good/.editorconfig "${CONFIG}"
write_file good/Assets/Project/A.cs "${GOOD}"
expect_list accepted '["good", "good"]'
expect_list rejected '["game", "good"]'
expect_list rejected '["good", "game"]'

export WRITE=true
expect accepted game 'Assets/Project*'
export WRITE=false
expect accepted game 'Assets/Project*'
expect rejected game 'Assets/ThirdParty'

if [ "${FAILURES}" -gt 0 ]; then
  echo "${FAILURES} checks failed"
  exit 1
fi

echo "All format checks passed"
