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
  # Signed afterwards, because the SDK looks for the profile and certificate among those of the user.
  BUILD_ARGS+=(--runtime ios-arm64 --output "${APP_DIR}" -p:EnableCodeSigning=false)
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

if ! dotnet build "${BUILD_ARGS[@]}"; then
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
fi
