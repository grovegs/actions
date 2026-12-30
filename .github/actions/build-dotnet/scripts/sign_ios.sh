#!/usr/bin/env bash
set -euo pipefail

for name in APP FILENAME IOS_CERTIFICATE IOS_CERTIFICATE_PASSWORD IOS_PROVISIONING_PROFILE; do
  if [ -z "${!name:-}" ]; then
    echo "::error::${name} environment variable is required"
    exit 1
  fi
done

if ! command -v codesign > /dev/null 2>&1; then
  echo "::error::codesign is not installed, a macOS runner is required"
  exit 1
fi

if [ ! -f "${APP}/Info.plist" ]; then
  echo "::error::'${APP}' is not an iOS app"
  exit 1
fi

if [ -d "${APP}/PlugIns" ]; then
  echo "::error::App extensions need a provisioning profile of their own and are not supported"
  exit 1
fi

umask 077
WORK_DIR="$(mktemp -d "${RUNNER_TEMP}/sign-ios.XXXXXX")"
KEYCHAIN_FILE="${WORK_DIR}/ios.keychain-db"
PROFILE_FILE="${WORK_DIR}/profile.mobileprovision"
PROFILE_PLIST="${WORK_DIR}/profile.plist"
ENTITLEMENTS_FILE="${WORK_DIR}/entitlements.plist"
declare -a ORIGINAL_KEYCHAINS
ORIGINAL_KEYCHAINS=()

while IFS= read -r keychain; do
  if [ -n "${keychain}" ]; then
    ORIGINAL_KEYCHAINS+=("${keychain}")
  fi
done < <(security list-keychains -d user | sed -e 's/^[[:space:]]*"//' -e 's/"[[:space:]]*$//')

# A self-hosted runner keeps its keychains after the job, so the search list is put back.
cleanup() {
  security list-keychains -d user -s ${ORIGINAL_KEYCHAINS[@]+"${ORIGINAL_KEYCHAINS[@]}"} 2> /dev/null || true
  security delete-keychain "${KEYCHAIN_FILE}" 2> /dev/null || true
  rm -rf "${WORK_DIR}"
}
trap cleanup EXIT

if ! printf '%s' "${IOS_PROVISIONING_PROFILE}" | base64 -d > "${PROFILE_FILE}" \
  || ! security cms -D -i "${PROFILE_FILE}" -o "${PROFILE_PLIST}" 2> /dev/null; then
  echo "::error::Failed to decode the provisioning profile"
  exit 1
fi

if ! printf '%s' "${IOS_CERTIFICATE}" | base64 -d > "${WORK_DIR}/certificate.p12"; then
  echo "::error::Failed to decode the certificate"
  exit 1
fi

if [ "$(plutil -extract ExpirationDate raw "${PROFILE_PLIST}")" \< "$(date -u +%Y-%m-%dT%H:%M:%SZ)" ]; then
  echo "::error::The provisioning profile has expired"
  exit 1
fi

BUNDLE_ID="$(plutil -extract CFBundleIdentifier raw "${APP}/Info.plist")"
plutil -extract Entitlements xml1 -o "${ENTITLEMENTS_FILE}" "${PROFILE_PLIST}"
APPLICATION_ID="$(plutil -extract application-identifier raw "${ENTITLEMENTS_FILE}")"
PREFIX="${APPLICATION_ID%%.*}"
ALLOWED_ID="${APPLICATION_ID#*.}"

# Unquoted, because the profile may hold a wildcard such as com.example.*
# shellcheck disable=SC2053
if [[ "${BUNDLE_ID}" != ${ALLOWED_ID} ]]; then
  echo "::error::The provisioning profile is for ${ALLOWED_ID}, and the app is ${BUNDLE_ID}"
  exit 1
fi

plutil -replace application-identifier -string "${PREFIX}.${BUNDLE_ID}" "${ENTITLEMENTS_FILE}"

echo "::notice::Setting up temporary keychain"
KEYCHAIN_PASSWORD="$(openssl rand -hex 32)"
security create-keychain -p "${KEYCHAIN_PASSWORD}" "${KEYCHAIN_FILE}"
security set-keychain-settings -lut 3600 "${KEYCHAIN_FILE}"
security unlock-keychain -p "${KEYCHAIN_PASSWORD}" "${KEYCHAIN_FILE}"
security list-keychains -d user -s "${KEYCHAIN_FILE}" ${ORIGINAL_KEYCHAINS[@]+"${ORIGINAL_KEYCHAINS[@]}"}

if ! security import "${WORK_DIR}/certificate.p12" -k "${KEYCHAIN_FILE}" -P "${IOS_CERTIFICATE_PASSWORD}" -T /usr/bin/codesign > /dev/null; then
  echo "::error::Failed to import the certificate, check its password"
  exit 1
fi

security set-key-partition-list -S apple-tool:,apple: -s -k "${KEYCHAIN_PASSWORD}" "${KEYCHAIN_FILE}" > /dev/null

# An exported certificate comes without the one of Apple that vouches for it.
curl -fsSL --retry 3 https://www.apple.com/certificateauthority/AppleWWDRCAG3.cer -o "${WORK_DIR}/authority.cer"
security import "${WORK_DIR}/authority.cer" -k "${KEYCHAIN_FILE}" > /dev/null

# A device refuses an app signed with a certificate that its profile does not list, so the profile decides.
IDENTITIES="$(security find-identity -p codesigning "${KEYCHAIN_FILE}")"
IDENTITY=""
INDEX=0

while plutil -extract "DeveloperCertificates.${INDEX}" raw -o "${WORK_DIR}/listed.txt" "${PROFILE_PLIST}" > /dev/null 2>&1; do
  base64 -d < "${WORK_DIR}/listed.txt" > "${WORK_DIR}/listed.cer"
  FINGERPRINT="$(openssl x509 -inform der -in "${WORK_DIR}/listed.cer" -noout -fingerprint -sha1 | sed -e 's/.*=//' -e 's/://g')"

  if [[ "${IDENTITIES}" == *"${FINGERPRINT}"* ]]; then
    IDENTITY="${FINGERPRINT}"
    break
  fi

  INDEX=$((INDEX + 1))
done

if [ -z "${IDENTITY}" ]; then
  echo "::error::The provisioning profile does not list the certificate, or the certificate has no private key"
  exit 1
fi

if ! openssl x509 -inform der -in "${WORK_DIR}/listed.cer" -noout -checkend 0 > /dev/null; then
  echo "::error::The certificate has expired"
  exit 1
fi

echo "::notice::Signing ${BUNDLE_ID}"
umask 022
mkdir "${WORK_DIR}/Payload"
SIGNED_APP="${WORK_DIR}/Payload/$(basename "${APP}")"
ditto "${APP}" "${SIGNED_APP}"
cp "${PROFILE_FILE}" "${SIGNED_APP}/embedded.mobileprovision"
chmod 644 "${SIGNED_APP}/embedded.mobileprovision"

if [ -n "${IOS_USES_NON_EXEMPT_ENCRYPTION:-}" ]; then
  plutil -replace ITSAppUsesNonExemptEncryption -bool "${IOS_USES_NON_EXEMPT_ENCRYPTION}" "${SIGNED_APP}/Info.plist"
fi

# The outside seals the inside, so libraries are signed first.
while IFS= read -r -d '' library; do
  codesign --force --sign "${IDENTITY}" "${library}"
done < <(find "${SIGNED_APP}" \( -name '*.dylib' -o -name '*.framework' \) -prune -print0)

codesign --force --sign "${IDENTITY}" --entitlements "${ENTITLEMENTS_FILE}" --generate-entitlement-der "${SIGNED_APP}"
codesign --verify --deep --strict "${SIGNED_APP}"

OUTPUT_DIR="${RUNNER_TEMP}/builds/ios"
OUTPUT_FILE="${OUTPUT_DIR}/${FILENAME}.ipa"
mkdir -p "${OUTPUT_DIR}"
rm -f "${OUTPUT_FILE}"
(cd "${WORK_DIR}" && zip -qry "${OUTPUT_FILE}" Payload)

echo "::notice::✓ Signed ${OUTPUT_FILE}"
echo "file=${OUTPUT_FILE}" >> "${GITHUB_OUTPUT}"
