#!/usr/bin/env bash
set -euo pipefail

if [ -z "${PROJECT_DIR:-}" ]; then
  echo "::error::PROJECT_DIR environment variable is required"
  exit 1
fi

if [[ "${PROJECT_DIR}" == "["* ]]; then
  PROJECTS="$(jq -r '.[]' <<< "${PROJECT_DIR}")"
  while IFS= read -r project; do
    PROJECT_DIR="${project}" bash "$0" < /dev/null
  done <<< "${PROJECTS}"
  exit 0
fi

if [ ! -d "${PROJECT_DIR}" ]; then
  echo "::error::Project directory '${PROJECT_DIR}' does not exist"
  exit 1
fi

MODE_ARGS=(--verify-no-changes)
if [ "${WRITE:-false}" = "true" ]; then
  # bash 3.2 cannot expand an empty array under set -u, so this is an option that changes nothing.
  MODE_ARGS=(--verbosity minimal)
fi

if [ -n "${FORMAT_FOLDERS:-}" ]; then
  FOLDERS=()

  # The patterns are split and expanded inside the project on purpose.
  pushd "${PROJECT_DIR}" > /dev/null
  # shellcheck disable=SC2086
  for folder in ${FORMAT_FOLDERS}; do
    if [ -d "${folder}" ]; then
      FOLDERS+=("${folder%/}")
    fi
  done
  popd > /dev/null

  if [ "${#FOLDERS[@]}" -eq 0 ]; then
    echo "::error::No folder in '${PROJECT_DIR}' matches '${FORMAT_FOLDERS}'"
    exit 1
  fi

  echo "::notice::Formatting folders: ${FOLDERS[*]}"

  # Every folder is its own workspace, so the rest of the project, such as a Unity Library, is never read.
  FAILED=false
  for folder in "${FOLDERS[@]}"; do
    STATUS=0
    dotnet format whitespace "${PROJECT_DIR}/${folder}" --folder "${MODE_ARGS[@]}" || STATUS=$?

    if [ "${STATUS}" -eq 2 ]; then
      FAILED=true
    elif [ "${STATUS}" -ne 0 ]; then
      echo "::error::dotnet format could not run on '${PROJECT_DIR}/${folder}'"
      exit 1
    fi
  done

  if [ "${FAILED}" = true ]; then
    echo "::error::Code formatting issues found. To fix them, run dotnet format whitespace <folder> --folder for each folder above in '${PROJECT_DIR}'"
    exit 1
  fi

  echo "::notice::Folder formatting finished successfully"
  exit 0
fi

if [[ "${PROJECT_DIR}" == "." ]]; then
  FILE_NAME="$(basename "$(pwd)")"
else
  FILE_NAME="$(basename "${PROJECT_DIR}")"
fi

SOLUTION_FILE="${PROJECT_DIR}/${FILE_NAME}.sln"
SOLUTION_XML_FILE="${PROJECT_DIR}/${FILE_NAME}.slnx"
PROJECT_FILE="${PROJECT_DIR}/${FILE_NAME}.csproj"

if [ -f "${SOLUTION_FILE}" ]; then
  TARGET_FILE="${SOLUTION_FILE}"
  FILE_TYPE="solution"
elif [ -f "${SOLUTION_XML_FILE}" ]; then
  TARGET_FILE="${SOLUTION_XML_FILE}"
  FILE_TYPE="solution"
elif [ -f "${PROJECT_FILE}" ]; then
  TARGET_FILE="${PROJECT_FILE}"
  FILE_TYPE="project"
else
  echo "::error::No solution file (.sln, .slnx) or project file (.csproj) found for '${FILE_NAME}' in '${PROJECT_DIR}'"
  exit 1
fi

echo "::notice::Formatting ${FILE_TYPE}: ${TARGET_FILE}"

if ! dotnet format "${TARGET_FILE}" "${MODE_ARGS[@]}"; then
  echo "::warning::Code formatting issues found in ${TARGET_FILE}"
  exit 1
fi

echo "::notice::Formatting ${FILE_TYPE} finished successfully"
