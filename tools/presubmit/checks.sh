#!/usr/bin/env bash
# The presubmit checks: Starlark, C and JavaScript formatting and linting.
#
# Runs from the repository root with `buildifier`, `clang-format` and `npm` on
# PATH. `run.sh` provides those through Docker.
#
# Args:
#   --fix: apply the formatters instead of only checking.

set -euo pipefail

FIX=false
if [[ "${1:-}" == "--fix" ]]; then
    FIX=true
fi

# `find` does not follow the `bazel-*` symlinks.
list() {
    find . \( -name node_modules -o -name .git \) -prune -o -type f \( "$@" \) -print0
}

echo "--- buildifier"
BUILDIFIER_MODE="check"
if "${FIX}"; then
    BUILDIFIER_MODE="fix"
fi
list -name '*.bzl' -o -name '*.bazel' -o -name BUILD -o -name WORKSPACE |
    xargs -0 buildifier -lint=warn -warnings=all -mode="${BUILDIFIER_MODE}"

echo "--- clang-format"
CLANG_FORMAT_ARGS=(--dry-run --Werror)
if "${FIX}"; then
    CLANG_FORMAT_ARGS=(-i)
fi
list -name '*.c' -o -name '*.h' | xargs -0 clang-format "${CLANG_FORMAT_ARGS[@]}"

echo "--- npm ci"
npm ci --no-audit --no-fund

echo "--- prettier"
if "${FIX}"; then
    npm run --silent format
else
    npm run --silent format:check
fi

echo "--- eslint"
npm run --silent lint

echo "All checks passed."
