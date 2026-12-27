#!/usr/bin/env bash
set -euo pipefail

if [ -z "${WORKLOADS:-}" ]; then
  echo "::error::WORKLOADS environment variable is required"
  exit 1
fi

declare -a WORKLOAD_IDS
read -ra WORKLOAD_IDS <<< "${WORKLOADS}"

echo "::notice::Installing .NET workloads: ${WORKLOAD_IDS[*]}"

if ! dotnet workload install "${WORKLOAD_IDS[@]}"; then
  echo "::error::Failed to install the .NET workloads: ${WORKLOAD_IDS[*]}"
  exit 1
fi

dotnet workload list
