#!/usr/bin/env bash
set -euo pipefail

if [ "$(uname)" != "Darwin" ]; then
  echo "Skipped: signing needs macOS"
  exit 0
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="${ROOT}/.github/actions/sign-ios/scripts/sign_app.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
export RUNNER_TEMP="${WORK}/runner"
export GITHUB_OUTPUT="${WORK}/output"
export CERTIFICATE_PASSWORD=test
mkdir "${RUNNER_TEMP}"
KEYCHAINS="$(security list-keychains -d user)"
FAILURES=0

fail() {
  echo "$1"
  FAILURES=$((FAILURES + 1))
}

write_certificate() {
  openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj "/CN=Test Distribution $1" -keyout "${WORK}/$1.key" -out "${WORK}/$1.pem" \
    -addext keyUsage=critical,digitalSignature -addext extendedKeyUsage=critical,codeSigning 2> /dev/null
  # The keychain reads only the older encryption.
  openssl pkcs12 -export -inkey "${WORK}/$1.key" -in "${WORK}/$1.pem" -out "${WORK}/$1.p12" -passout pass:test \
    -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1
}

write_profile() {
  cat > "${WORK}/$1.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>DeveloperCertificates</key><array><data>$(openssl x509 -in "${WORK}/listed.pem" -outform der | base64)</data></array>
<key>Entitlements</key><dict><key>application-identifier</key><string>TEAM123456.$2</string><key>get-task-allow</key><false/></dict>
<key>ExpirationDate</key><date>$3</date>
</dict></plist>
EOF
  openssl smime -sign -nodetach -binary -outform der -signer "${WORK}/listed.pem" -inkey "${WORK}/listed.key" -in "${WORK}/$1.plist" -out "${WORK}/$1.mobileprovision"
}

sign() {
  : > "${GITHUB_OUTPUT}"
  APP="${WORK}/Test.app" FILENAME=Test CERTIFICATE="$(base64 < "${WORK}/$1.p12")" PROVISIONING_PROFILE="$(base64 < "${WORK}/$2.mobileprovision")" \
    bash "${SCRIPT}" > "${WORK}/log" 2>&1
}

expect_signed() {
  if ! sign listed "$1"; then
    fail "Did not sign with the profile: $1"
    cat "${WORK}/log"
    return
  fi

  rm -rf "${WORK}/ipa"
  unzip -q "$(sed -n 's/^file=//p' "${GITHUB_OUTPUT}")" -d "${WORK}/ipa"
  codesign --verify --deep --strict "${WORK}/ipa/Payload/Test.app" || fail "The signature is broken: $1"
  codesign -d --entitlements - --xml "${WORK}/ipa/Payload/Test.app" > "${WORK}/entitlements" 2> /dev/null
  grep -q '<string>TEAM123456.com.example.test</string>' "${WORK}/entitlements" || fail "The app has the wrong entitlements: $1"
  [ -f "${WORK}/ipa/Payload/Test.app/embedded.mobileprovision" ] || fail "The app has no profile: $1"
}

expect_rejected() {
  if sign "$1" "$2"; then
    fail "Signed with $1 and $2"
  elif ! grep -q "::error::.*$3" "${WORK}/log"; then
    fail "Rejected $1 and $2 for another reason"
    cat "${WORK}/log"
  fi
}

mkdir -p "${WORK}/Test.app/Frameworks"
cp /usr/bin/true "${WORK}/Test.app/Test"
cp /usr/bin/true "${WORK}/Test.app/Frameworks/libtest.dylib"
plutil -create xml1 "${WORK}/Test.app/Info.plist"
plutil -insert CFBundleIdentifier -string com.example.test "${WORK}/Test.app/Info.plist"
plutil -insert CFBundleExecutable -string Test "${WORK}/Test.app/Info.plist"

write_certificate listed
write_certificate other
write_profile exact com.example.test 2099-01-01T00:00:00Z
write_profile wildcard 'com.example.*' 2099-01-01T00:00:00Z
write_profile foreign com.example.game 2099-01-01T00:00:00Z
write_profile expired com.example.test 2020-01-01T00:00:00Z

expect_signed exact
expect_signed wildcard
expect_rejected listed foreign "is for com.example.game"
expect_rejected listed expired "profile has expired"
expect_rejected other exact "does not list the certificate"

[ ! -e "${WORK}/Test.app/embedded.mobileprovision" ] || fail "The given app was changed"
[ "$(security list-keychains -d user)" = "${KEYCHAINS}" ] || fail "The keychain list was not put back"
[ -z "$(find "${RUNNER_TEMP}" -name 'sign-ios.*')" ] || fail "Secrets were left behind"

if [ "${FAILURES}" -gt 0 ]; then
  echo "${FAILURES} tests failed"
  exit 1
fi

echo "All tests passed"
