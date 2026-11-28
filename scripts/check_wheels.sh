#!/bin/bash
# Checks that a package can be installed without building the packages of the only-binary list
# from source.
#
# Usage: check_wheels.sh <package-name> <package-version> <only-binary> [<uv-args>]
#
# Arguments:
#   package-name:    Package name (e.g. "pydantic")
#   package-version: Exact version ("2.12.3") or wildcard ("2.12.*")
#   only-binary:     Comma separated package names, or ":all:". When empty, nothing is checked.
#                    Names that are not part of the installation have no effect.
#   uv-args:         Extra arguments of `uv pip install`
#
# Environment:
#   GITHUB_OUTPUT: file the "has-wheels" output (true or false) is appended to
#
# The check is a dry run of the installation with `--only-binary`. When it fails to find a
# solution, a second dry run without `--only-binary` tells whether the restriction is the cause:
# the two runs differ in nothing else. Both go through `feu install`, so that they resolve the
# same requirements as the installation. `feu` exits with status 1 for every failure of uv, so
# the output is read too.
#
# Exit codes:
#   0: the check ran (the result is in the output, even when a wheel is missing)
#   1: bad usage, or an error that the restriction does not explain (network, unknown version, ...)

set -euo pipefail

if [ $# -lt 3 ] || [ $# -gt 4 ]; then
	echo "Usage: $0 <package-name> <package-version> <only-binary> [<uv-args>]" >&2
	exit 1
fi

PACKAGE_NAME="$1"
PACKAGE_VERSION="$2"
ONLY_BINARY="$3"
UV_ARGS="${4-}"

if [ -z "$ONLY_BINARY" ]; then
	echo "Step 2.4: only-binary is empty, no wheel check"
	echo "has-wheels=true" >>"$GITHUB_OUTPUT"
	exit 0
fi

# dry_run <installer arguments>
dry_run() {
	python -m feu install --installer-name=uv --installer-args="$1" \
		--pkg-name="$PACKAGE_NAME" --pkg-version="$PACKAGE_VERSION" 2>&1
}

# fail <message> <output of the dry run>
fail() {
	printf '%s\n' "$2" >&2
	echo "::error::Cannot check the wheels of ${PACKAGE_NAME} ${PACKAGE_VERSION}: $1" >&2
	exit 1
}

# Our arguments come last, so that they apply after the ones of uv-args
PROBE_ARGS="${UV_ARGS} --dry-run --color=never"

if RESTRICTED=$(dry_run "${PROBE_ARGS} --only-binary=${ONLY_BINARY}"); then
	echo "Step 2.4: ${PACKAGE_NAME} ${PACKAGE_VERSION} can be installed with only-binary '${ONLY_BINARY}'"
	echo "has-wheels=true" >>"$GITHUB_OUTPUT"
	exit 0
fi

case "$RESTRICTED" in
*"No solution found"*) ;;
*) fail "the dry run failed" "$RESTRICTED" ;;
esac

if ! UNRESTRICTED=$(dry_run "$PROBE_ARGS"); then
	fail "the dry run fails without only-binary too" "$UNRESTRICTED"
fi

# Show the explanation of uv, without the Python traceback of feu that follows it
printf '%s\n' "$RESTRICTED" | awk '/^Traceback/ {exit} {print}'
echo "Step 2.4: ${PACKAGE_NAME} ${PACKAGE_VERSION} cannot be installed with only-binary '${ONLY_BINARY}'"
echo "has-wheels=false" >>"$GITHUB_OUTPUT"
