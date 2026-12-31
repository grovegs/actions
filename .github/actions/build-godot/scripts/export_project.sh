#!/usr/bin/env bash
set -euo pipefail

if [ -z "${PLATFORM:-}" ]; then
  echo "::error::PLATFORM environment variable is required"
  exit 1
fi

if [ -z "${GITHUB_ACTION_PATH:-}" ]; then
  echo "::error::GITHUB_ACTION_PATH environment variable is required"
  exit 1
fi

case "${PLATFORM}" in
  "Android")
    chmod +x "${GITHUB_ACTION_PATH}/scripts/export_android_project.sh"
    exec "${GITHUB_ACTION_PATH}/scripts/export_android_project.sh"
    ;;
  "iOS")
    chmod +x "${GITHUB_ACTION_PATH}/scripts/export_ios_project.sh"
    exec "${GITHUB_ACTION_PATH}/scripts/export_ios_project.sh"
    ;;
  *)
    echo "::error::Unsupported platform: ${PLATFORM}. Supported values: Android, iOS"
    exit 1
    ;;
esac
