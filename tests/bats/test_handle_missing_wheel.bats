#!/usr/bin/env bats
# Unit tests for handle_missing_wheel.sh using BATS

setup() {
	BATS_TEST_DIRNAME="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
	SCRIPT="${BATS_TEST_DIRNAME}/../../scripts/handle_missing_wheel.sh"
}

@test "skip mode succeeds with a warning" {
	run "$SCRIPT" pydantic 2.14.4 pydantic-core skip
	[ "$status" -eq 0 ]
	[[ "$output" == *"::warning::"* ]] || false
	[[ "$output" != *"::error::"* ]] || false
}

@test "the warning names the package, the version and the list" {
	run "$SCRIPT" pydantic 2.14.4 "pydantic-core,torch" skip
	[[ "$output" == *"pydantic 2.14.4 cannot be installed"* ]] || false
	[[ "$output" == *"only-binary 'pydantic-core,torch'"* ]] || false
	[[ "$output" == *"Skipping installation"* ]] || false
}

@test "fail mode fails with an error" {
	run "$SCRIPT" pydantic 2.14.4 pydantic-core fail
	[ "$status" -eq 1 ]
	[[ "$output" == *"::error::pydantic 2.14.4 cannot be installed"* ]] || false
	[[ "$output" != *"::warning::"* ]] || false
}

@test "an unknown mode fails" {
	run "$SCRIPT" pydantic 2.14.4 pydantic-core ignore
	[ "$status" -eq 1 ]
	[[ "$output" == *"invalid-version-mode must be 'skip' or 'fail'"* ]] || false
}

@test "wrong argument count fails with usage message" {
	run "$SCRIPT" pydantic 2.14.4 skip
	[ "$status" -eq 1 ]
	[[ "$output" == *"Usage:"* ]] || false
}
