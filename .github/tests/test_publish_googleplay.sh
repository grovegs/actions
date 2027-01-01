#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="${ROOT}/.github/actions/publish-googleplay/scripts/upload_googleplay.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
FAILURES=0

# Stands in for curl, answers like Google Play and writes down the release.
mkdir "${WORK}/bin"
cat > "${WORK}/bin/curl" << EOF
#!/usr/bin/env bash
while [ \$# -gt 0 ]; do
  case "\$1" in
    -o) OUTPUT="\$2"; shift ;;
    --data) DATA="\$2"; shift ;;
  esac
  URL="\$1"
  shift
done
case "\${URL}" in
  */tracks/*) printf '%s' "\${DATA}" > "${WORK}/track.json" ;;
esac
echo '{"access_token":"test","id":"1","versionCode":1}' > "\${OUTPUT}"
printf 200
EOF
chmod +x "${WORK}/bin/curl"
export PATH="${WORK}/bin:${PATH}"

mkdir -p "${WORK}/base/manifest"
printf '\x12\x07package\x1a\x10com.example.game' > "${WORK}/base/manifest/AndroidManifest.xml"
(cd "${WORK}" && zip -q game.aab base/manifest/AndroidManifest.xml)
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out "${WORK}/key.pem" 2> /dev/null
CREDENTIALS="$(jq -n --rawfile key "${WORK}/key.pem" '{client_email: "test@example.com", private_key: $key}' | openssl base64 -A)"
export CREDENTIALS FILE="${WORK}/game.aab" RUNNER_TEMP="${WORK}"

fail() {
  echo "$1"
  FAILURES=$((FAILURES + 1))
}

# Google Play counts UTF-16 units, so most emoji count twice.
check() {
  local name="$1"
  local notes="$2"
  local expected="$3"

  rm -f "${WORK}/track.json"
  RELEASE_NOTES="${notes}" bash "${SCRIPT}" > "${WORK}/output" || {
    fail "${name}: did not publish"; return
  }
  jq -e --arg expected "${expected}" '.releases[0].releaseNotes[0].text == $expected' "${WORK}/track.json" > /dev/null \
    || fail "${name}: sent other notes"
}

repeat() {
  printf "%$1s" "" | tr ' ' a
}

check "Short notes" "🚀 Features" "🚀 Features"
check "500 letters" "$(repeat 500)" "$(repeat 500)"
check "501 letters" "$(repeat 501)" "$(repeat 500)"
check "Emoji that just fits" "🚀$(repeat 498)" "🚀$(repeat 498)"
grep -q "will be truncated" "${WORK}/output" && fail "Warned about notes that fit"
check "Emoji and 500 letters" "🚀$(repeat 500)" "🚀$(repeat 498)"
grep -q "will be truncated" "${WORK}/output" || fail "Did not warn about long notes"
check "Emoji at the limit" "$(repeat 499)🚀b" "$(repeat 499)"

if [ "${FAILURES}" -gt 0 ]; then
  echo "${FAILURES} tests failed"
  exit 1
fi

echo "All tests passed"
