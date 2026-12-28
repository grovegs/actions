#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="${ROOT}/.github/actions/build-dotnet/scripts/build_project.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
export RUNNER_TEMP="${WORK}/runner"
export GITHUB_OUTPUT="${WORK}/output"
export PROJECT_DIR="${WORK}/Test"
export CONFIGURATION=Release
export PLATFORM=Android
export FILENAME=Test-1.0.0
export TEST_LOG="${WORK}/build"
mkdir "${RUNNER_TEMP}" "${PROJECT_DIR}" "${WORK}/bin"
touch "${PROJECT_DIR}/Test.csproj"

# Stands in for the SDK, whose Android workload takes minutes to install.
cat > "${WORK}/bin/dotnet" << 'EOF'
#!/usr/bin/env bash
echo "$*" > "${TEST_LOG}.arguments"
echo "${ANDROID_KEYSTORE_PASSWORD}" > "${TEST_LOG}.password"
while [ $# -gt 0 ]; do
  case "$1" in
    --output) OUTPUT="$2" ;;
    -p:AndroidPackageFormat=*) FORMAT="${1#*=}" ;;
    -p:AndroidSigningKeyStore=*) cp "${1#*=}" "${TEST_LOG}.keystore" ;;
  esac
  shift
done
[ -z "${TEST_FAILS:-}" ] || exit 1
mkdir -p "${OUTPUT}"
echo unsigned > "${OUTPUT}/com.test.app.${FORMAT}"
[ -n "${TEST_UNSIGNED:-}" ] || echo signed > "${OUTPUT}/com.test.app-Signed.${FORMAT}"
EOF
chmod +x "${WORK}/bin/dotnet"
export PATH="${WORK}/bin:${PATH}"
FAILURES=0

fail() {
  echo "$1"
  FAILURES=$((FAILURES + 1))
}

build() {
  : > "${GITHUB_OUTPUT}"
  env ANDROID_KEYSTORE="$(printf "a keystore" | base64)" ANDROID_KEYSTORE_USER=alias ANDROID_KEYSTORE_PASSWORD="se cret" "$@" \
    bash "${SCRIPT}" > "${WORK}/log" 2>&1
}

expect_built() {
  local format="$1"
  shift
  if ! build "$@"; then
    fail "Did not build: $*"
    cat "${WORK}/log"
    return
  fi

  local file
  file="$(sed -n 's/^file=//p' "${GITHUB_OUTPUT}")"
  [ "$(basename "${file}")" = "Test-1.0.0.${format}" ] || fail "Wrong file: ${file}"
  [ "$(cat "${file}")" = "signed" ] || fail "The file is not the signed app"
  [ "$(cat "${TEST_LOG}.keystore")" = "a keystore" ] || fail "The keystore was not decoded"
  [ "$(cat "${TEST_LOG}.password")" = "se cret" ] || fail "The password did not reach the build"
}

expect_refused() {
  if build "$@"; then
    fail "Built although it should not: $*"
  fi
  [ ! -s "${GITHUB_OUTPUT}" ] || fail "Reported a file: $*"
}

expect_built apk ANDROID_FORMAT=
expect_built aab ANDROID_FORMAT=aab
if grep -rq "se cret" "${TEST_LOG}.arguments" "${WORK}/log"; then
  fail "The password is in the arguments or the log"
fi

expect_refused ANDROID_FORMAT=zip
expect_refused ANDROID_KEYSTORE=
expect_refused ANDROID_KEYSTORE_USER=
expect_refused ANDROID_KEYSTORE_PASSWORD=
expect_refused FILENAME=
expect_refused TEST_FAILS=1
expect_refused TEST_UNSIGNED=1
[ ! -e "${RUNNER_TEMP}/android.keystore" ] || fail "The keystore was left behind"

if [ "${FAILURES}" -gt 0 ]; then
  echo "${FAILURES} checks failed"
  exit 1
fi

echo "✅ Android apps are built and signed"
