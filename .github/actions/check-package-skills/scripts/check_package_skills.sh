#!/usr/bin/env bash
set -euo pipefail

if [ -z "${UNITY_PROJECT:-}" ]; then
  echo "::error::UNITY_PROJECT environment variable is required"
  exit 1
fi

if [ -z "${SKILLS_PATH:-}" ]; then
  echo "::error::SKILLS_PATH environment variable is required"
  exit 1
fi

if [ ! -f "${UNITY_PROJECT}/Packages/manifest.json" ]; then
  echo "::error::'${UNITY_PROJECT}' is not a Unity project: Packages/manifest.json does not exist"
  exit 1
fi

if ! command -v node > /dev/null 2>&1; then
  echo "::error::node is not installed or not in PATH"
  exit 1
fi

if ! git rev-parse --is-inside-work-tree > /dev/null 2>&1; then
  echo "::error::The check compares the synced skills with the checked out ones, so it must run in a git checkout"
  exit 1
fi

SCRIPT_DIRECTORY="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! node "${SCRIPT_DIRECTORY}/sync_package_skills.mjs" "${UNITY_PROJECT}" "${SKILLS_PATH}"; then
  echo "::error::A skill in '${SKILLS_PATH}' is stale or could not be synced. Run the sync script of the project and commit the result."
  exit 1
fi

CHANGES="$(git status --porcelain -- "${SKILLS_PATH}")"

if [ -n "${CHANGES}" ]; then
  echo "${CHANGES}"
  echo "::error::The copies in '${SKILLS_PATH}' differ from the skills in the packages of '${UNITY_PROJECT}'. Run the sync script of the project and commit the result."
  exit 1
fi

echo "::notice::✓ The skills in '${SKILLS_PATH}' match the packages of '${UNITY_PROJECT}'"
