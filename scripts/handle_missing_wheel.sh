#!/bin/bash
# Reports that the package cannot be installed without building a package of the only-binary
# list from source.
#
# Usage: handle_missing_wheel.sh <package-name> <package-version> <only-binary> <mode>
#
# Arguments:
#   package-name:    Package name (e.g. "pydantic")
#   package-version: Requested version or wildcard (e.g. "2.12.3", "2.12.*")
#   only-binary:     Comma separated package names, or ":all:"
#   mode:            The invalid-version-mode input: "skip" (warn and succeed) or "fail" (error
#                    and fail)
#
# Environment:
#   GITHUB_OUTPUT: file the "skip-reason" output (no-wheel) is appended to, in "skip" mode only
#
# Exit codes:
#   0: mode is "skip" (a ::warning:: is printed)
#   1: mode is "fail" (an ::error:: is printed) or the arguments are invalid

set -euo pipefail

if [ $# -ne 4 ]; then
	echo "Usage: $0 <package-name> <package-version> <only-binary> <mode>" >&2
	exit 1
fi

PACKAGE_NAME="$1"
PACKAGE_VERSION="$2"
ONLY_BINARY="$3"
MODE="$4"

REASON="${PACKAGE_NAME} ${PACKAGE_VERSION} cannot be installed without building from source a package of only-binary '${ONLY_BINARY}'"

case "$MODE" in
skip)
	echo "::warning::${REASON}. Skipping installation."
	echo "skip-reason=no-wheel" >>"$GITHUB_OUTPUT"
	;;
fail)
	echo "::error::${REASON}." >&2
	exit 1
	;;
*)
	echo "::error::invalid-version-mode must be 'skip' or 'fail', got '${MODE}'" >&2
	exit 1
	;;
esac
