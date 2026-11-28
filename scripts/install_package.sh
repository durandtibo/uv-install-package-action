#!/bin/bash
# Installs a package with the installer of feu, using uv.
#
# Usage: install_package.sh <package-name> <package-version> [<only-binary>] [<uv-args>]
#
# Arguments:
#   package-name:    Package name (e.g. "numpy")
#   package-version: Exact version ("2.3.0") or wildcard ("2.3.*"), already checked to be valid
#   only-binary:     Comma separated package names, or ":all:", that uv must not build from
#                    source. May be empty.
#   uv-args:         Extra arguments of `uv pip install`
#
# `feu install` has no --python-version option: it installs in the interpreter that runs feu.
#
# Exit codes:
#   0: the package is installed
#   1: bad usage
#   other: the exit status of `feu install` when the installation fails

set -euo pipefail

if [ $# -lt 2 ] || [ $# -gt 4 ]; then
	echo "Usage: $0 <package-name> <package-version> [<only-binary>] [<uv-args>]" >&2
	exit 1
fi

PACKAGE_NAME="$1"
PACKAGE_VERSION="$2"
ONLY_BINARY="${3-}"
INSTALLER_ARGS="${4-}"

# Last, so that it applies after the arguments of uv-args
if [ -n "$ONLY_BINARY" ]; then
	INSTALLER_ARGS="${INSTALLER_ARGS} --only-binary=${ONLY_BINARY}"
fi

python -m feu install --installer-name=uv --installer-args="$INSTALLER_ARGS" \
	--pkg-name="$PACKAGE_NAME" --pkg-version="$PACKAGE_VERSION"
echo "Step 3.1: installed ${PACKAGE_NAME} (requested ${PACKAGE_VERSION})"
