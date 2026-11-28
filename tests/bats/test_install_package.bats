#!/usr/bin/env bats
# Unit tests for install_package.sh using BATS. `python` is mocked on the PATH.

setup() {
	BATS_TEST_DIRNAME="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
	SCRIPT="${BATS_TEST_DIRNAME}/../../scripts/install_package.sh"
	MOCK_DIR="$(mktemp -d)"
	export ARGS_FILE="${MOCK_DIR}/args"
}

teardown() {
	rm -rf "$MOCK_DIR"
}

# mock_python <exit status>: python mock that records its arguments, one per line
mock_python() {
	cat >"${MOCK_DIR}/python" <<MOCK
#!/bin/bash
printf '%s\n' "\$@" >"\$ARGS_FILE"
exit $1
MOCK
	chmod +x "${MOCK_DIR}/python"
	PATH="${MOCK_DIR}:${PATH}"
}

installer_args() {
	grep '^--installer-args=' "$ARGS_FILE"
}

@test "the package is installed with feu and uv" {
	mock_python 0
	run "$SCRIPT" numpy "2.3.*"
	[ "$status" -eq 0 ]
	[ "$(cat "$ARGS_FILE")" = "$(printf '%s\n' -m feu install --installer-name=uv --installer-args= '--pkg-name=numpy' '--pkg-version=2.3.*')" ]
	[[ "$output" == *"installed numpy (requested 2.3.*)"* ]] || false
}

@test "uv-args are passed as one value when only-binary is empty" {
	mock_python 0
	run "$SCRIPT" numpy 2.3.0 "" "--index-url 'https://example.com/my index'"
	[ "$(installer_args)" = "--installer-args=--index-url 'https://example.com/my index'" ]
}

@test "only-binary is added after uv-args" {
	mock_python 0
	run "$SCRIPT" numpy 2.3.0 "numpy,torch" "--pre"
	[ "$(installer_args)" = "--installer-args=--pre --only-binary=numpy,torch" ]
}

@test "a failed installation fails with the same status and no success message" {
	mock_python 2
	run "$SCRIPT" numpy 2.3.0 numpy
	[ "$status" -eq 2 ]
	[[ "$output" != *"installed numpy"* ]] || false
}

@test "too few arguments fails with usage message" {
	run "$SCRIPT" numpy
	[ "$status" -eq 1 ]
	[[ "$output" == *"Usage:"* ]] || false
}

@test "too many arguments fails with usage message" {
	run "$SCRIPT" numpy 2.3.0 "" "" extra
	[ "$status" -eq 1 ]
	[[ "$output" == *"Usage:"* ]] || false
}
