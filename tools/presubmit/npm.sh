#!/usr/bin/env bash
# Runs `npm` in the presubmit Docker image, so the lockfile can be updated
# without Node.js installed.
#
# Usage:
#   tools/presubmit/npm.sh install --package-lock-only

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
IMAGE="rules_wavedrom-presubmit"

docker build --quiet --tag "${IMAGE}" "${SCRIPT_DIR}" >/dev/null

docker run --rm \
    --user "$(id -u):$(id -g)" \
    --volume "${REPO_ROOT}:/work" \
    --workdir /work \
    "${IMAGE}" \
    npm "$@"
