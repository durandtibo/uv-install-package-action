#!/usr/bin/env bash
#
# Install the project with its optional dependencies for the functional tests
# (ci-python.yaml). On a free-threaded Python, the optional dependencies without a published
# wheel are skipped instead of being built from source.
#
# Usage: dev/install_deps.sh
#
# The environment is first synced without the optional dependencies, so that the interpreter
# checked is the one of the project environment (`uv python find` can report another one). On a
# free-threaded one, each locked version of the packages below is checked with a dry run that only
# accepts wheels, then `uv sync` gets `--no-install-package` for the packages without a wheel and
# for the packages that depend on them. The tests of a skipped package are skipped by their
# markers. On a regular Python nothing is skipped: a missing wheel there must fail the install.
#
# The dry run uses --no-config, so that `torch-backend` (pyproject.toml) does not send it to
# another index than the one of the lock file.
#
# Exit codes:
#   0 - The dependencies are installed
#   1 - A check failed for another reason than a missing wheel (network, ...)
#   other - The exit status of a failed uv command

set -euo pipefail

# The packages that may have no wheel, and for each one the packages to skip with it
CANDIDATES="numpy pydantic-core scikit-learn scipy torch"

skipped_with() {
	case "$1" in
	numpy) echo "numpy scipy scikit-learn" ;;
	pydantic-core) echo "pydantic-core pydantic" ;;
	scipy) echo "scipy scikit-learn" ;;
	*) echo "$1" ;;
	esac
}

SYNC=(uv sync --locked --all-extras --group dev)

uv sync --locked --group dev
PYTHON=$(uv run --no-sync python -c 'import sys; print(sys.executable)')
FREE_THREADED=$("$PYTHON" -c 'import sysconfig; print(sysconfig.get_config_var("Py_GIL_DISABLED") or 0)')

if [ "$FREE_THREADED" != "1" ]; then
	"${SYNC[@]}"
	exit 0
fi

REQUIREMENTS=$(uv export --locked --all-extras --group dev --no-hashes \
	--no-emit-project --no-annotate --no-header)

# An empty target, so that an installed package does not count as an available wheel
TARGET=$(mktemp -d)
trap 'rm -rf "$TARGET"' EXIT

SKIP=()
for package in $CANDIDATES; do
	# One line per locked version, each with its environment marker
	while IFS= read -r requirement; do
		[ -n "$requirement" ] || continue
		status=0
		output=$(uv pip install --no-config --color=never --python "$PYTHON" --target "$TARGET" \
			--dry-run --no-deps --only-binary :all: "$requirement" 2>&1) || status=$?
		[ "$status" -ne 0 ] || continue
		if [ "$status" -ne 1 ] || [[ "$output" != *"No solution found"*wheel* ]]; then
			printf '%s\n' "$output" >&2
			echo "::error::Cannot check the wheels of '${requirement}'" >&2
			exit 1
		fi
		echo "No wheel for '${requirement}': skipping $(skipped_with "$package")"
		for name in $(skipped_with "$package"); do
			SKIP+=(--no-install-package "$name")
		done
	done <<<"$(grep "^${package}==" <<<"$REQUIREMENTS" || true)"
done

# The expansion of an empty array fails with `set -u` on bash 3.2
"${SYNC[@]}" ${SKIP[@]+"${SKIP[@]}"}
