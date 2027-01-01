#!/usr/bin/env bash
set -euo pipefail

if [ -z "${FILE:-}" ]; then
  echo "::error::FILE environment variable is required"
  exit 1
fi

if [ -z "${CREDENTIALS:-}" ]; then
  echo "::error::CREDENTIALS environment variable is required"
  exit 1
fi

TRACK="${TRACK:-internal}"
STATUS="${STATUS:-completed}"
USER_FRACTION="${USER_FRACTION:-}"
RELEASE_NOTES="${RELEASE_NOTES:-}"
RELEASE_NOTES_LANGUAGE="en-US"
MAX_RETRIES=3
RETRY_DELAY=30
API_URL="https://androidpublisher.googleapis.com"

if [[ ! "${STATUS}" =~ ^(completed|draft|inProgress)$ ]]; then
  echo "::error::Invalid status: ${STATUS}. Expected completed, draft or inProgress"
  exit 1
fi

if [ "${STATUS}" = "inProgress" ]; then
  if [[ ! "${USER_FRACTION}" =~ ^0?\.[0-9]*[1-9][0-9]*$ ]]; then
    echo "::error::USER_FRACTION must be between 0 and 1 such as 0.1 when status is inProgress"
    exit 1
  fi
elif [ -n "${USER_FRACTION}" ]; then
  echo "::warning::USER_FRACTION is ignored unless status is inProgress"
fi

for tool in curl openssl jq unzip perl; do
  if ! command -v "${tool}" > /dev/null 2>&1; then
    echo "::error::${tool} is not installed or not in PATH"
    exit 1
  fi
done

if [ ! -f "${FILE}" ]; then
  echo "::error::Build file '${FILE}' does not exist"
  exit 1
fi

if [ "${FILE##*.}" != "aab" ]; then
  echo "::error::Unsupported build file '${FILE}'. Google Play needs an aab file"
  exit 1
fi

PACKAGE_NAME=$(unzip -p "${FILE}" base/manifest/AndroidManifest.xml 2> /dev/null \
  | perl -0777 -ne 'if (/\x12\x07package\x1a(.)/s) { print substr($_, $+[0], ord($1)) }' || true)

if [[ ! "${PACKAGE_NAME}" =~ ^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$ ]]; then
  echo "::error::Failed to read the package name from '${FILE}'"
  exit 1
fi

SECRETS_DIR="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/secrets"
CREDENTIALS_FILE="${SECRETS_DIR}/googleplay_credentials.json"
PRIVATE_KEY_FILE="${SECRETS_DIR}/googleplay_private_key.pem"
HEADERS_FILE="${SECRETS_DIR}/googleplay_headers.txt"
ASSERTION_FILE="${SECRETS_DIR}/googleplay_assertion.txt"
RESPONSE_FILE=$(mktemp)
EDIT_ID=""
EDIT_COMMITTED=false
HTTP_CODE=""

cleanup() {
  if [ -n "${EDIT_ID}" ] && [ "${EDIT_COMMITTED}" = false ]; then
    curl -sS -o /dev/null -X DELETE -H "@${HEADERS_FILE}" \
      "${API_URL}/androidpublisher/v3/applications/${PACKAGE_NAME}/edits/${EDIT_ID}" 2> /dev/null || true
  fi

  rm -f "${CREDENTIALS_FILE}" "${PRIVATE_KEY_FILE}" "${HEADERS_FILE}" "${ASSERTION_FILE}" "${RESPONSE_FILE}"
}
trap cleanup EXIT

base64url() {
  openssl base64 -A | tr '+/' '-_' | tr -d '='
}

print_api_error() {
  local message

  message=$(jq -r '.error.message // .error_description // .error // empty' "${RESPONSE_FILE}" 2> /dev/null || true)
  if [ -z "${message}" ]; then
    message=$(head -c 500 "${RESPONSE_FILE}" 2> /dev/null || true)
  fi

  echo "::error::Google Play API returned HTTP ${HTTP_CODE}: ${message:-no response body}"
}

api_request() {
  local description="$1"
  local method="$2"
  local url="$3"
  shift 3
  local attempt=0

  while true; do
    HTTP_CODE=$(curl -sS -o "${RESPONSE_FILE}" -w '%{http_code}' \
      --connect-timeout 30 \
      -X "${method}" \
      -H "@${HEADERS_FILE}" \
      "$@" \
      "${url}") || HTTP_CODE="000"

    if [[ "${HTTP_CODE}" =~ ^2 ]]; then
      return 0
    fi

    if [[ "${HTTP_CODE}" =~ ^(000|408|429|5[0-9][0-9])$ ]] && [ "${attempt}" -lt "${MAX_RETRIES}" ]; then
      attempt=$((attempt + 1))
      echo "::warning::${description} failed with HTTP ${HTTP_CODE}, retrying in ${RETRY_DELAY} seconds (attempt ${attempt}/${MAX_RETRIES})"
      sleep "${RETRY_DELAY}"
      continue
    fi

    return 1
  done
}

fail_request() {
  local description="$1"

  print_api_error
  echo "::error::${description} failed"

  case "${HTTP_CODE}" in
    401 | 403)
      echo "The service account '${SERVICE_ACCOUNT}' needs access to this app:"
      echo "  1. Open Play Console > Users and permissions"
      echo "  2. Invite ${SERVICE_ACCOUNT}"
      echo "  3. Grant the release permissions for ${PACKAGE_NAME}"
      echo "  4. Enable the Google Play Android Developer API in the Google Cloud project of the service account"
      ;;
    404)
      echo "Package '${PACKAGE_NAME}' or track '${TRACK}' was not found."
      echo "The first build of a new app must be uploaded manually in Play Console."
      ;;
  esac

  exit 1
}

echo "Setting up Google Play credentials"
if ! mkdir -p "${SECRETS_DIR}"; then
  echo "::error::Failed to create directory '${SECRETS_DIR}'"
  exit 1
fi

if ! (umask 077 && printf '%s' "${CREDENTIALS}" | openssl base64 -d -A > "${CREDENTIALS_FILE}"); then
  echo "::error::Failed to decode and save the Google Play credentials"
  exit 1
fi

SERVICE_ACCOUNT=$(jq -r '.client_email // empty' "${CREDENTIALS_FILE}" 2> /dev/null || true)
TOKEN_URI=$(jq -r '.token_uri // "https://oauth2.googleapis.com/token"' "${CREDENTIALS_FILE}" 2> /dev/null || true)

if [ -z "${SERVICE_ACCOUNT}" ]; then
  echo "::error::Google Play credentials are not a valid service account JSON key"
  exit 1
fi

if ! (umask 077 && jq -er '.private_key' "${CREDENTIALS_FILE}" > "${PRIVATE_KEY_FILE}" 2> /dev/null); then
  echo "::error::Google Play credentials do not contain a private key"
  exit 1
fi

echo "::notice::Using service account: ${SERVICE_ACCOUNT}"

ISSUED_AT=$(date +%s)
JWT_HEADER=$(printf '%s' '{"alg":"RS256","typ":"JWT"}' | base64url)
JWT_CLAIMS=$(jq -cn \
  --arg iss "${SERVICE_ACCOUNT}" \
  --arg aud "${TOKEN_URI}" \
  --argjson iat "${ISSUED_AT}" \
  '{iss: $iss, scope: "https://www.googleapis.com/auth/androidpublisher", aud: $aud, iat: $iat, exp: ($iat + 3600)}' | base64url)

if ! JWT_SIGNATURE=$(printf '%s' "${JWT_HEADER}.${JWT_CLAIMS}" | openssl dgst -sha256 -sign "${PRIVATE_KEY_FILE}" -binary | base64url); then
  echo "::error::Failed to sign the authentication request with the service account private key"
  exit 1
fi

(umask 077 && : > "${HEADERS_FILE}" && printf '%s' "${JWT_HEADER}.${JWT_CLAIMS}.${JWT_SIGNATURE}" > "${ASSERTION_FILE}")

if ! api_request "Authentication" POST "${TOKEN_URI}" \
  --data-urlencode "grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer" \
  --data-urlencode "assertion@${ASSERTION_FILE}"; then
  print_api_error
  echo "::error::Failed to authenticate with Google using '${SERVICE_ACCOUNT}'"
  exit 1
fi

ACCESS_TOKEN=$(jq -r '.access_token // empty' "${RESPONSE_FILE}")
if [ -z "${ACCESS_TOKEN}" ]; then
  echo "::error::Google did not return an access token"
  exit 1
fi

echo "::add-mask::${ACCESS_TOKEN}"
echo "Authorization: Bearer ${ACCESS_TOKEN}" > "${HEADERS_FILE}"

APP_URL="${API_URL}/androidpublisher/v3/applications/${PACKAGE_NAME}"
UPLOAD_URL="${API_URL}/upload/androidpublisher/v3/applications/${PACKAGE_NAME}"

FILE_SIZE=$(stat -f%z "${FILE}" 2> /dev/null || stat -c%s "${FILE}" 2> /dev/null || echo "0")
FILE_SIZE_MB=$((FILE_SIZE / 1048576))
echo "File size: ${FILE_SIZE_MB} MB"
echo "::notice::Publishing ${FILE} to ${PACKAGE_NAME} on the ${TRACK} track as ${STATUS}"

if ! api_request "Creating the edit" POST "${APP_URL}/edits" \
  -H "Content-Type: application/json" \
  --data "{}"; then
  fail_request "Creating the edit"
fi

EDIT_ID=$(jq -r '.id // empty' "${RESPONSE_FILE}")
if [ -z "${EDIT_ID}" ]; then
  echo "::error::Google Play did not return an edit ID"
  exit 1
fi

echo "Uploading the build"
if ! api_request "Uploading the build" POST "${UPLOAD_URL}/edits/${EDIT_ID}/bundles?uploadType=media" \
  -H "Content-Type: application/octet-stream" \
  --speed-limit 1024 \
  --speed-time 120 \
  -T "${FILE}"; then
  fail_request "Uploading the build"
fi

VERSION_CODE=$(jq -r '.versionCode // empty' "${RESPONSE_FILE}")
if [ -z "${VERSION_CODE}" ]; then
  echo "::error::Google Play did not return a version code for the uploaded build"
  exit 1
fi

echo "Uploaded version code: ${VERSION_CODE}"

# Google Play counts UTF-16 units, so most emoji count twice.
SHORT_NOTES=$(jq -rn --arg notes "${RELEASE_NOTES}" '
  reduce ($notes | explode[]) as $char ({length: 0, text: []};
    .length += (if $char > 65535 then 2 else 1 end)
    | if .length <= 500 then .text += [$char] else . end)
  | .text | implode')

if [ "${SHORT_NOTES}" != "$(printf '%s' "${RELEASE_NOTES}")" ]; then
  echo "::warning::Release notes are longer than 500 characters and will be truncated"
fi

TRACK_BODY=$(jq -cn \
  --arg track "${TRACK}" \
  --arg status "${STATUS}" \
  --arg version_code "${VERSION_CODE}" \
  --arg fraction "${USER_FRACTION}" \
  --arg notes "${SHORT_NOTES}" \
  --arg language "${RELEASE_NOTES_LANGUAGE}" \
  '{
    track: $track,
    releases: [
      {status: $status, versionCodes: [$version_code]}
      + (if $status == "inProgress" then {userFraction: ($fraction | tonumber)} else {} end)
      + (if $notes != "" then {releaseNotes: [{language: $language, text: $notes}]} else {} end)
    ]
  }')

if ! api_request "Updating the ${TRACK} track" PUT "${APP_URL}/edits/${EDIT_ID}/tracks/${TRACK}" \
  -H "Content-Type: application/json" \
  --data "${TRACK_BODY}"; then
  fail_request "Updating the ${TRACK} track"
fi

if ! api_request "Committing the edit" POST "${APP_URL}/edits/${EDIT_ID}:commit" \
  -H "Content-Length: 0"; then
  if grep -q "changesNotSentForReview" "${RESPONSE_FILE}" 2> /dev/null; then
    echo "::warning::Google Play cannot send these changes for review automatically. Committing without review, send them from Play Console."
    if ! api_request "Committing the edit" POST "${APP_URL}/edits/${EDIT_ID}:commit?changesNotSentForReview=true" \
      -H "Content-Length: 0"; then
      fail_request "Committing the edit"
    fi
  else
    fail_request "Committing the edit"
  fi
fi

EDIT_COMMITTED=true

if [ -n "${GITHUB_OUTPUT:-}" ]; then
  {
    echo "package-name=${PACKAGE_NAME}"
    echo "version-code=${VERSION_CODE}"
  } >> "${GITHUB_OUTPUT}"
fi

echo "::notice::✓ Google Play publish completed successfully"
echo "::notice::Version code ${VERSION_CODE} is on the ${TRACK} track as ${STATUS}"
