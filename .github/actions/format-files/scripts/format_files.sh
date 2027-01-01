#!/usr/bin/env bash
set -euo pipefail

# A new Prettier version can change the format, so an update is made here and not by a release of Prettier.
PRETTIER_VERSION="3.10.3"
PLUGIN_SH_VERSION="0.21.0"

if [ -z "${FILES_PATTERN:-}" ]; then
  echo "::error::FILES_PATTERN environment variable is required"
  exit 1
fi

if ! command -v npm > /dev/null 2>&1; then
  echo "::error::npm is not installed"
  exit 1
fi

# Installed outside the workspace, so that npm's own files are not checked.
INSTALL_DIR="$(mktemp -d "${RUNNER_TEMP:-/tmp}/prettier.XXXXXX")"
trap 'rm -rf "${INSTALL_DIR}"' EXIT

npm install --prefix "${INSTALL_DIR}" --no-audit --no-fund --loglevel=error \
  "prettier@${PRETTIER_VERSION}" "prettier-plugin-sh@${PLUGIN_SH_VERSION}"

MODE="--write"
if [ "${WRITE:-true}" = "false" ]; then
  MODE="--check"
fi

PRETTIER_ARGS=(
  "${MODE}"
  "${FILES_PATTERN}"
  --plugin "${INSTALL_DIR}/node_modules/prettier-plugin-sh/lib/index.js"
)

if [ -n "${IGNORE_PATH:-}" ] && [ -f "${IGNORE_PATH}" ]; then
  echo "Using ignore file: ${IGNORE_PATH}"
  PRETTIER_ARGS+=(--ignore-path "${IGNORE_PATH}")
fi

echo "::notice::Running Prettier with ${MODE} on: ${FILES_PATTERN}"

STATUS=0
"${INSTALL_DIR}/node_modules/.bin/prettier" "${PRETTIER_ARGS[@]}" || STATUS=$?

if [ "${STATUS}" -eq 1 ]; then
  echo "::error::File formatting issues found. To fix them, run npx prettier@${PRETTIER_VERSION} --write '${FILES_PATTERN}', with prettier-plugin-sh installed for shell scripts"
  exit 1
elif [ "${STATUS}" -ne 0 ]; then
  echo "::error::Prettier could not read every file in '${FILES_PATTERN}'"
  exit 1
fi

echo "::notice::File formatting finished successfully"
