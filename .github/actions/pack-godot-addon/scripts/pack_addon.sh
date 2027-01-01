#!/usr/bin/env bash
set -euo pipefail

if [ -z "${ADDON_PATH:-}" ]; then
  echo "::error::ADDON_PATH environment variable is required"
  exit 1
fi

if [ -z "${ADDON_VERSION:-}" ]; then
  echo "::error::ADDON_VERSION environment variable is required"
  exit 1
fi

if [ -z "${ADDON_FILENAME:-}" ]; then
  echo "::error::ADDON_FILENAME environment variable is required"
  exit 1
fi

if ! command -v zip > /dev/null 2>&1; then
  echo "::error::zip is not installed or not in PATH"
  exit 1
fi

echo "::notice::Processing addon '${ADDON_PATH}' with version '${ADDON_VERSION}'"

if [ ! -d "${ADDON_PATH}" ]; then
  echo "::error::Addon directory '${ADDON_PATH}' does not exist"
  exit 1
fi

PLUGIN_CFG_PATH="${ADDON_PATH}/plugin.cfg"

if [ ! -f "${PLUGIN_CFG_PATH}" ]; then
  echo "::error::plugin.cfg file not found in '${ADDON_PATH}'"
  exit 1
fi

echo "::notice::Updating version in ${PLUGIN_CFG_PATH}"
sed -i.bak "s/version=\"[^\"]*\"/version=\"${ADDON_VERSION}\"/" "${PLUGIN_CFG_PATH}"
rm -f "${PLUGIN_CFG_PATH}.bak"
echo "  ✓ Updated version to ${ADDON_VERSION}"

MODIFIED_FILES="${PLUGIN_CFG_PATH}"

if [ -n "${ADDON_README:-}" ] && [ -f "${ADDON_README}" ]; then
  echo "::notice::Syncing README to ${ADDON_PATH}"
  TARGET_README="${ADDON_PATH}/README.md"
  cp "${ADDON_README}" "${TARGET_README}"
  MODIFIED_FILES="${MODIFIED_FILES} ${TARGET_README}"
fi

if [ -n "${ADDON_LICENSE:-}" ] && [ -f "${ADDON_LICENSE}" ]; then
  echo "::notice::Syncing LICENSE to ${ADDON_PATH}"
  TARGET_LICENSE="${ADDON_PATH}/LICENSE"
  cp "${ADDON_LICENSE}" "${TARGET_LICENSE}"
  MODIFIED_FILES="${MODIFIED_FILES} ${TARGET_LICENSE}"
fi

if [ -n "${ADDON_SKILLS:-}" ]; then
  if [ ! -d "${ADDON_SKILLS}" ]; then
    echo "::error::Skills directory '${ADDON_SKILLS}' does not exist"
    exit 1
  fi

  echo "::notice::Syncing agent skills to ${ADDON_PATH}"

  for skill_dir in "${ADDON_SKILLS}"/*; do
    if [ ! -f "${skill_dir}/SKILL.md" ]; then
      continue
    fi

    TARGET_SKILL="${ADDON_PATH}/skills/$(basename "${skill_dir}")/SKILL.md"
    # A reference that is gone from the source must not stay in the package.
    rm -rf "$(dirname "${TARGET_SKILL}")"
    mkdir -p "$(dirname "${TARGET_SKILL}")"
    cp "${skill_dir}/SKILL.md" "${TARGET_SKILL}"

    if [ -f "${skill_dir}/godot.md" ]; then
      {
        echo ""
        cat "${skill_dir}/godot.md"
      } >> "${TARGET_SKILL}"
    fi

    echo "  ✓ Wrote ${TARGET_SKILL}"
    MODIFIED_FILES="${MODIFIED_FILES} ${TARGET_SKILL}"

    # The other Markdown files are references that SKILL.md links to. godot.md and unity.md are not: one is part of SKILL.md, the other is for another engine.
    for reference in "${skill_dir}"/*.md; do
      case "$(basename "${reference}")" in
        SKILL.md | unity.md | godot.md) continue ;;
      esac

      TARGET_REFERENCE="$(dirname "${TARGET_SKILL}")/$(basename "${reference}")"
      cp "${reference}" "${TARGET_REFERENCE}"
      echo "  ✓ Wrote ${TARGET_REFERENCE}"
      MODIFIED_FILES="${MODIFIED_FILES} ${TARGET_REFERENCE}"
    done
  done

  if [ -d "${ADDON_PATH}/skills" ]; then
    TARGET_IGNORE="${ADDON_PATH}/skills/.gdignore"
    : > "${TARGET_IGNORE}"
    MODIFIED_FILES="${MODIFIED_FILES} ${TARGET_IGNORE}"
  fi
fi

ADDONS_DIR="${HOME}/.godot/addons"
TEMP_DIR="${ADDONS_DIR}/${ADDON_FILENAME}"

if ! mkdir -p "${TEMP_DIR}"; then
  echo "::error::Failed to create addons directory '${TEMP_DIR}'"
  exit 1
fi

echo "::notice::Copying addon files to temporary directory"
if ! cp -r "${ADDON_PATH}" "${TEMP_DIR}"; then
  echo "::error::Failed to copy addon '${ADDON_PATH}' to '${TEMP_DIR}'"
  exit 1
fi

cd "${ADDONS_DIR}" || {
  echo "::error::Failed to change directory to '${ADDONS_DIR}'"
  exit 1
}

ZIP_NAME="${ADDON_FILENAME}.zip"
PACKAGE_FILE="${ADDONS_DIR}/${ZIP_NAME}"

echo "::notice::Creating zip archive"
echo "  Output: ${PACKAGE_FILE}"

if ! zip --recurse-paths --quiet "${ZIP_NAME}" "${ADDON_FILENAME}"; then
  echo "::error::Failed to create zip archive '${ZIP_NAME}'"
  exit 1
fi

rm -rf "${TEMP_DIR}"

echo "::notice::✓ Successfully created addon package: ${PACKAGE_FILE}"

{
  echo "package=${PACKAGE_FILE}"
  echo "modified-files=${MODIFIED_FILES}"
} >> "${GITHUB_OUTPUT}"
