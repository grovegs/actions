#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="${ROOT}/.github/actions/publish-github/scripts/create_release.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
FAILURES=0

# Stands in for the GitHub CLI and writes down what it was asked.
mkdir "${WORK}/bin"
cat > "${WORK}/bin/gh" << EOF
#!/usr/bin/env bash
echo "\$*" > "${WORK}/arguments"
EOF
chmod +x "${WORK}/bin/gh"
export PATH="${WORK}/bin:${PATH}"
export GH_TOKEN=test RELEASE_VERSION=v1.0.0 RELEASE_TITLE=Test RELEASE_NOTES=Notes

fail() {
  echo "$1"
  FAILURES=$((FAILURES + 1))
}

bash "${SCRIPT}" > /dev/null || fail "Did not release without the input"
if grep -q -- --prerelease "${WORK}/arguments"; then
  fail "Made a pre-release without being asked"
fi

PRERELEASE=false bash "${SCRIPT}" > /dev/null || fail "Did not release"
if grep -q -- --prerelease "${WORK}/arguments"; then
  fail "Made a pre-release for false"
fi

PRERELEASE=true bash "${SCRIPT}" > /dev/null || fail "Did not make a pre-release"
grep -q -- '^release create v1.0.0 .*--prerelease' "${WORK}/arguments" || fail "The pre-release is not marked"

rm "${WORK}/arguments"
if PRERELEASE=yes bash "${SCRIPT}" > /dev/null; then
  fail "Accepted an invalid value"
fi
[ ! -e "${WORK}/arguments" ] || fail "Released with an invalid value"

if [ "${FAILURES}" -gt 0 ]; then
  echo "${FAILURES} tests failed"
  exit 1
fi

echo "All tests passed"
