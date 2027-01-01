#!/usr/bin/env bash
set -euo pipefail

if [ -z "${PROJECT_DIR:-}" ]; then
  echo "::error::PROJECT_DIR environment variable is required"
  exit 1
fi

if [ -z "${CONFIGURATION:-}" ]; then
  echo "::error::CONFIGURATION environment variable is required"
  exit 1
fi

if [ ! -d "${PROJECT_DIR}" ]; then
  echo "::error::Project directory '${PROJECT_DIR}' does not exist"
  exit 1
fi

case "${PLATFORM:-}" in
  "") ;;
  "iOS")
    # Checked before the build, which takes minutes.
    for name in FILENAME IOS_CERTIFICATE IOS_CERTIFICATE_PASSWORD IOS_PROVISIONING_PROFILE; do
      if [ -z "${!name:-}" ]; then
        echo "::error::${name} is required for iOS builds"
        exit 1
      fi
    done

    if [ -n "${IOS_USES_NON_EXEMPT_ENCRYPTION:-}" ] && [ "${IOS_USES_NON_EXEMPT_ENCRYPTION}" != "true" ] && [ "${IOS_USES_NON_EXEMPT_ENCRYPTION}" != "false" ]; then
      echo "::error::Invalid ios-uses-non-exempt-encryption: ${IOS_USES_NON_EXEMPT_ENCRYPTION}. Supported values: true, false"
      exit 1
    fi
    ;;
  "Android")
    for name in FILENAME ANDROID_KEYSTORE ANDROID_KEYSTORE_USER ANDROID_KEYSTORE_PASSWORD; do
      if [ -z "${!name:-}" ]; then
        echo "::error::${name} is required for Android builds"
        exit 1
      fi
    done

    ANDROID_FORMAT="${ANDROID_FORMAT:-apk}"
    if [ "${ANDROID_FORMAT}" != "apk" ] && [ "${ANDROID_FORMAT}" != "aab" ]; then
      echo "::error::Unsupported Android format: ${ANDROID_FORMAT}"
      exit 1
    fi
    ;;
  *)
    echo "::error::Unsupported platform: ${PLATFORM}"
    exit 1
    ;;
esac

if [[ "${PROJECT_DIR}" == "." ]]; then
  FILE_NAME="$(basename "$(pwd)")"
else
  FILE_NAME="$(basename "${PROJECT_DIR}")"
fi

PROJECT_FILE="${PROJECT_DIR}/${FILE_NAME}.csproj"

if [ ! -f "${PROJECT_FILE}" ]; then
  echo "::error::Project file '${PROJECT_FILE}' does not exist"
  exit 1
fi

COMMAND=build
BUILD_ARGS=(
  --nologo
  --configuration "${CONFIGURATION}"
  "${PROJECT_FILE}"
)

if [ -n "${VERSION:-}" ]; then
  BUILD_ARGS+=("-p:Version=${VERSION}")
fi

if [ -n "${DEFINE_SYMBOLS:-}" ]; then
  BUILD_ARGS+=("-p:DefineSymbols=${DEFINE_SYMBOLS}")
fi

if [ "${PLATFORM:-}" = "iOS" ]; then
  APP_DIR="${RUNNER_TEMP}/builds/ios/app"
  rm -rf "${APP_DIR}"
  # Only publishing makes an app with Native AOT. Building ignores PublishAot without a word.
  COMMAND=publish
  # Signed afterwards, because the SDK looks for the profile and certificate among those of the user.
  BUILD_ARGS+=(--runtime ios-arm64 "-p:OutputPath=${APP_DIR}/" -p:EnableCodeSigning=false)
elif [ "${PLATFORM:-}" = "Android" ]; then
  BUILD_DIR="${RUNNER_TEMP}/builds/android"
  APP_DIR="${BUILD_DIR}/app"
  KEYSTORE_FILE="${RUNNER_TEMP}/android.keystore"
  rm -rf "${APP_DIR}"
  mkdir -p "${BUILD_DIR}"
  trap 'rm -f "${KEYSTORE_FILE}"' EXIT

  if ! (umask 077 && printf "%s" "${ANDROID_KEYSTORE}" | base64 --decode > "${KEYSTORE_FILE}"); then
    echo "::error::Failed to decode the Android keystore"
    exit 1
  fi

  export ANDROID_KEYSTORE_PASSWORD
  BUILD_ARGS+=(
    -t:SignAndroidPackage
    --output "${APP_DIR}"
    "-p:AndroidPackageFormat=${ANDROID_FORMAT}"
    -p:AndroidKeyStore=true
    "-p:AndroidSigningKeyStore=${KEYSTORE_FILE}"
    "-p:AndroidSigningKeyAlias=${ANDROID_KEYSTORE_USER}"
    -p:AndroidSigningKeyPass=env:ANDROID_KEYSTORE_PASSWORD
    -p:AndroidSigningStorePass=env:ANDROID_KEYSTORE_PASSWORD
  )
fi

{
  echo "::group::Building ${PROJECT_FILE}"
  echo "::notice::Configuration: ${CONFIGURATION}"
  if [ -n "${VERSION:-}" ]; then
    echo "::notice::Version: ${VERSION}"
  fi
  if [ -n "${DEFINE_SYMBOLS:-}" ]; then
    echo "::notice::Define Symbols: ${DEFINE_SYMBOLS}"
  fi
} >&2

if ! dotnet "${COMMAND}" "${BUILD_ARGS[@]}"; then
  echo "::endgroup::"
  echo "::error::Build failed"
  exit 1
fi

echo "::endgroup::"
echo "::notice::Build completed successfully"

if [ "${PLATFORM:-}" = "iOS" ]; then
  APP="$(find "${APP_DIR}" -maxdepth 1 -name '*.app' -type d | head -1)"

  if [ -z "${APP}" ]; then
    echo "::error::The build made no iOS app"
    exit 1
  fi

  chmod +x "${GITHUB_ACTION_PATH}/scripts/sign_ios.sh"
  APP="${APP}" "${GITHUB_ACTION_PATH}/scripts/sign_ios.sh"
  rm -rf "${APP_DIR}"
elif [ "${PLATFORM:-}" = "Android" ]; then
  APP="$(find "${APP_DIR}" -maxdepth 1 -name "*-Signed.${ANDROID_FORMAT}" -type f | head -1)"

  if [ -z "${APP}" ]; then
    echo "::error::The build made no signed Android app"
    exit 1
  fi

  FILE="${BUILD_DIR}/${FILENAME}.${ANDROID_FORMAT}"
  mv -f "${APP}" "${FILE}"
  rm -rf "${APP_DIR}"
  echo "file=${FILE}" >> "${GITHUB_OUTPUT}"
  echo "::notice::Signed Android app: ${FILE}"
fi
