#!/usr/bin/env bats
# Unit tests for dev/install_deps.sh using BATS. `uv` and the interpreter are mocked.

setup() {
	BATS_TEST_DIRNAME="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
	SCRIPT="${BATS_TEST_DIRNAME}/../../dev/install_deps.sh"
	MOCK_DIR="$(mktemp -d)"
	export MOCK_DIR
	# the locked requirements, the packages without a wheel and the calls of uv
	cat >"${MOCK_DIR}/requirements" <<'REQ'
numpy==2.4.6 ; python_full_version < '3.12'
numpy==2.5.5 ; python_full_version >= '3.12'
pydantic==2.14.4
pydantic-core==2.50.5
pytest==9.2.0
scikit-learn==1.9.1
scipy==1.18.1
torch==2.15.0 ; sys_platform == 'linux'
REQ
	: >"${MOCK_DIR}/no_wheel"
	: >"${MOCK_DIR}/calls"
	export PROBE_STATUS=1
	export PROBE_ERROR="error: No solution found when resolving dependencies: it has no usable wheels"
	export SYNC_STATUS=0 EXPORT_STATUS=0
	mock_python 1
	cat >"${MOCK_DIR}/uv" <<'MOCK'
#!/bin/bash
echo "$*" >>"${MOCK_DIR}/calls"
case "$1 $2" in
"run --no-sync") echo "${MOCK_DIR}/python" ;;
"export "*)
	cat "${MOCK_DIR}/requirements"
	exit "$EXPORT_STATUS"
	;;
"pip install")
	requirement="${@: -1}"
	if grep -qxF "${requirement%% ;*}" "${MOCK_DIR}/no_wheel"; then
		echo "$PROBE_ERROR" >&2
		exit "$PROBE_STATUS"
	fi
	;;
"sync "*) [[ "$*" != *--all-extras* ]] || exit "$SYNC_STATUS" ;;
esac
MOCK
	chmod +x "${MOCK_DIR}/uv"
	PATH="${MOCK_DIR}:${PATH}"
}

teardown() {
	rm -rf "$MOCK_DIR"
}

# mock_python <Py_GIL_DISABLED>
mock_python() {
	printf '#!/bin/bash\necho %s\n' "$1" >"${MOCK_DIR}/python"
	chmod +x "${MOCK_DIR}/python"
}

# no_wheel <name==version>...
no_wheel() {
	printf '%s\n' "$@" >"${MOCK_DIR}/no_wheel"
}

# the install with the optional dependencies
sync_call() {
	grep '^sync .*--all-extras' "${MOCK_DIR}/calls"
}

SYNC_ALL="sync --locked --all-extras --group dev"

@test "a regular Python installs everything without checking the wheels" {
	mock_python 0
	no_wheel numpy==2.5.5
	run "$SCRIPT"
	[ "$status" -eq 0 ]
	[ "$(sync_call)" = "$SYNC_ALL" ]
	! grep -qE '^(export|pip) ' "${MOCK_DIR}/calls" || false
}

@test "the checked interpreter is the one of the synced project environment" {
	run "$SCRIPT"
	[ "$(sed -n 1p "${MOCK_DIR}/calls")" = "sync --locked --group dev" ]
	[[ "$(sed -n 2p "${MOCK_DIR}/calls")" == "run --no-sync python "* ]] || false
	! grep -q '^python find' "${MOCK_DIR}/calls" || false
}

@test "a free-threaded Python with every wheel installs everything" {
	run "$SCRIPT"
	[ "$status" -eq 0 ]
	[ "$(sync_call)" = "$SYNC_ALL" ]
}

@test "every locked version of the candidates is checked, with its marker, and nothing else" {
	run "$SCRIPT"
	[ "$(grep -c '^pip install ' "${MOCK_DIR}/calls")" -eq 6 ]
	grep -q "numpy==2.4.6 ; python_full_version < '3.12'$" "${MOCK_DIR}/calls" || false
	! grep -q '^pip install .*pytest' "${MOCK_DIR}/calls" || false
}

@test "the check only accepts wheels, ignores the configuration and the installed packages" {
	run "$SCRIPT"
	local call
	call=$(grep -m1 '^pip install ' "${MOCK_DIR}/calls")
	[[ "$call" == *"--no-config"* ]] || false
	[[ "$call" == *"--target "* ]] || false
	[[ "$call" == *"--dry-run --no-deps --only-binary :all:"* ]] || false
	[[ "$call" == *"--python ${MOCK_DIR}/python"* ]] || false
}

@test "a package without a wheel is skipped" {
	no_wheel torch==2.15.0
	run "$SCRIPT"
	[ "$status" -eq 0 ]
	[ "$(sync_call)" = "$SYNC_ALL --no-install-package torch" ]
	[[ "$output" == *"No wheel for 'torch==2.15.0"* ]] || false
}

@test "without numpy, scipy and scikit-learn are skipped too" {
	no_wheel numpy==2.5.5
	run "$SCRIPT"
	[ "$(sync_call)" = "$SYNC_ALL --no-install-package numpy --no-install-package scipy --no-install-package scikit-learn" ]
}

@test "without scipy, scikit-learn is skipped too" {
	no_wheel scipy==1.18.1
	run "$SCRIPT"
	[ "$(sync_call)" = "$SYNC_ALL --no-install-package scipy --no-install-package scikit-learn" ]
}

@test "without pydantic-core, pydantic is skipped too" {
	no_wheel pydantic-core==2.50.5
	run "$SCRIPT"
	[ "$(sync_call)" = "$SYNC_ALL --no-install-package pydantic-core --no-install-package pydantic" ]
}

@test "a check that fails with a network error fails without installing" {
	no_wheel torch==2.15.0
	export PROBE_STATUS=2 PROBE_ERROR="error: Request failed after 3 retries"
	run "$SCRIPT"
	[ "$status" -eq 1 ]
	[[ "$output" == *"Request failed"* ]] || false
	[[ "$output" == *"::error::Cannot check the wheels of 'torch==2.15.0"* ]] || false
	! sync_call || false
}

@test "a resolution failure that is not about wheels fails without installing" {
	no_wheel torch==2.15.0
	export PROBE_ERROR="error: No solution found when resolving dependencies: there is no version of torch==2.15.0"
	run "$SCRIPT"
	[ "$status" -eq 1 ]
	! sync_call || false
}

@test "a failed export fails without installing" {
	export EXPORT_STATUS=2
	run "$SCRIPT"
	[ "$status" -eq 2 ]
	! sync_call || false
}

@test "a failed install fails" {
	export SYNC_STATUS=2
	run "$SCRIPT"
	[ "$status" -eq 2 ]
}
