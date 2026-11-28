#!/usr/bin/env bats
# Unit tests for check_wheels.sh using BATS. `python` is mocked on the PATH.

setup() {
	BATS_TEST_DIRNAME="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
	SCRIPT="${BATS_TEST_DIRNAME}/../../scripts/check_wheels.sh"
	MOCK_DIR="$(mktemp -d)"
	export GITHUB_OUTPUT="${MOCK_DIR}/output"
	export CALLS_FILE="${MOCK_DIR}/calls"
	: >"$GITHUB_OUTPUT"
	: >"$CALLS_FILE"
}

teardown() {
	rm -rf "$MOCK_DIR"
}

NO_SOLUTION="error: No solution found when resolving dependencies"
NETWORK_ERROR="error: Request failed after 3 retries"

# mock_python <restricted status> <restricted stderr> [<unrestricted status> <unrestricted stderr>]
# A python mock that records one line of arguments per call. A call with --only-binary is the
# restricted dry run, any other call is the unrestricted one.
mock_python() {
	cat >"${MOCK_DIR}/python" <<MOCK
#!/bin/bash
echo "\$*" >>"\$CALLS_FILE"
case "\$*" in
*--only-binary*)
	printf '%s\n' '$2' >&2
	exit $1
	;;
*)
	printf '%s\n' '${4-}' >&2
	exit ${3-0}
	;;
esac
MOCK
	chmod +x "${MOCK_DIR}/python"
	PATH="${MOCK_DIR}:${PATH}"
}

calls() {
	wc -l <"$CALLS_FILE" | tr -d ' '
}

@test "an empty only-binary reports wheels without running anything" {
	mock_python 1 "unexpected"
	run "$SCRIPT" numpy 2.3.0 ""
	[ "$status" -eq 0 ]
	[ "$(cat "$GITHUB_OUTPUT")" = "has-wheels=true" ]
	[ "$(calls)" = "0" ]
}

@test "a successful restricted dry run reports wheels after one call" {
	mock_python 0 ""
	run "$SCRIPT" pydantic 2.12.3 pydantic-core
	[ "$status" -eq 0 ]
	[ "$(cat "$GITHUB_OUTPUT")" = "has-wheels=true" ]
	[ "$(calls)" = "1" ]
}

@test "the restricted dry run goes through feu install with the package and the restriction" {
	mock_python 0 ""
	run "$SCRIPT" pydantic "2.12.*" "pydantic-core,torch"
	[ "$(cat "$CALLS_FILE")" = "-m feu install --installer-name=uv --installer-args= --dry-run --color=never --only-binary=pydantic-core,torch --pkg-name=pydantic --pkg-version=2.12.*" ]
}

@test "uv-args come before the arguments of the check" {
	mock_python 0 ""
	run "$SCRIPT" numpy 2.3.0 numpy "--index-url https://example.com/simple"
	[[ "$(cat "$CALLS_FILE")" == *"--installer-args=--index-url https://example.com/simple --dry-run --color=never --only-binary=numpy "* ]] || false
}

@test "a failure caused by the restriction reports a missing wheel and succeeds" {
	mock_python 1 "$NO_SOLUTION" 0
	run "$SCRIPT" pydantic 2.14.4 pydantic-core
	[ "$status" -eq 0 ]
	[ "$(cat "$GITHUB_OUTPUT")" = "has-wheels=false" ]
	[[ "$output" != *"::error::"* ]] || false
}

@test "the second dry run differs only by the restriction" {
	mock_python 1 "$NO_SOLUTION" 0
	run "$SCRIPT" pydantic 2.14.4 pydantic-core "--pre"
	[ "$(calls)" = "2" ]
	[ "$(sed -n '1s/ --only-binary=pydantic-core//p' "$CALLS_FILE")" = "$(sed -n '2p' "$CALLS_FILE")" ]
}

@test "a missing wheel shows the message of uv without the traceback of feu" {
	mock_python 1 "$(printf '%s\nhint: Wheels are required\nTraceback (most recent call last):\n  File x' "$NO_SOLUTION")" 0
	run "$SCRIPT" pydantic 2.14.4 pydantic-core
	[[ "$output" == *"hint: Wheels are required"* ]] || false
	[[ "$output" != *"Traceback"* ]] || false
	[[ "$output" != *"File x"* ]] || false
}

@test "a failure without 'No solution found' is an error, without a second dry run" {
	mock_python 1 "$NETWORK_ERROR" 0
	run "$SCRIPT" numpy 2.3.0 numpy
	[ "$status" -eq 1 ]
	[[ "$output" == *"$NETWORK_ERROR"* ]] || false
	[[ "$output" == *"::error::Cannot check the wheels of numpy 2.3.0"* ]] || false
	[ "$(calls)" = "1" ]
	[ ! -s "$GITHUB_OUTPUT" ]
}

@test "a resolution that fails without the restriction too is an error" {
	mock_python 1 "$NO_SOLUTION" 1 "$NO_SOLUTION"
	run "$SCRIPT" numpy 99.0 numpy
	[ "$status" -eq 1 ]
	[[ "$output" == *"::error::"*"fails without only-binary too"* ]] || false
	[ ! -s "$GITHUB_OUTPUT" ]
}

@test "a network failure of the second dry run is an error" {
	mock_python 1 "$NO_SOLUTION" 1 "$NETWORK_ERROR"
	run "$SCRIPT" numpy 2.3.0 numpy
	[ "$status" -eq 1 ]
	[[ "$output" == *"$NETWORK_ERROR"* ]] || false
	[ ! -s "$GITHUB_OUTPUT" ]
}

@test "too few arguments fails with usage message" {
	run "$SCRIPT" numpy 2.3.0
	[ "$status" -eq 1 ]
	[[ "$output" == *"Usage:"* ]] || false
}

@test "too many arguments fails with usage message" {
	run "$SCRIPT" numpy 2.3.0 numpy "" extra
	[ "$status" -eq 1 ]
	[[ "$output" == *"Usage:"* ]] || false
}
