# Testing Guide

This document explains the different types of tests in this repository and how to run them.

## Test Types

### 1. Shell Script Tests (BATS)

Unit tests for bash scripts using [BATS](https://github.com/bats-core/bats-core) (Bash Automated
Testing System).

**Location:** `tests/bats/`

**Test Files:**

- `test_check_uv.bats` - Tests for the uv availability check
- `test_validate_python_version.bats` - Tests for the Python version validation script
- `test_check_version.bats` - Tests for the `feu` version check (mocked `python`)
- `test_handle_invalid_version.bats` - Tests for the `skip` and `fail` modes
- `test_validate_inputs.bats` - Tests for the input validation script (package-name,
  package-version, invalid-version-mode, only-binary)
- `test_check_wheels.bats` - Tests for the wheel check of `only-binary`: the two dry runs of
  `feu install` (mocked `python`) and how their results are told apart
- `test_handle_missing_wheel.bats` - Tests for the `skip` and `fail` modes on a missing wheel
- `test_install_package.bats` - Tests for the install script: the arguments given to `feu install`
  (mocked `python`)
- `test_get_installed_version.bats` - Tests for the script that reads the installed version with
  `uv pip show` (mocked `uv`)
- `test_check_action_case.bats` - Tests for `dev/check_action_case.sh`, the verify step shared by
  the local and the released action tests (outcome, format and invariants of the outputs)
- `test_action_cases.bats` - Checks the table of edge cases `tests/action_cases.json`: unique ids,
  required fields, every input of `action.yaml` is set by a case, every validated input has a
  failing case
- `test_install_deps.bats` - Tests for `dev/install_deps.sh`, which installs the optional
  dependencies for the functional tests and skips those without a wheel on a free-threaded Python
  (mocked `uv` and interpreter)
- `test_check_bats_assertions.bats` - Tests for `dev/check_bats_assertions.sh`, which rejects the
  `[[ ]]` and `! cmd` assertions without `|| false` (they pass vacuously on bash 3.2 when they are
  not the last command of a test). Run on the repository by `make check-bats-assertions`
- `test_action_readme_sync.bats` - Checks that `action.yaml` and `README.md` list the same inputs
  and outputs with the same required flags and defaults, and that every input reaches the scripts
  through `env:` (never interpolated in a `run:` block). Its last tests run the helpers on modified
  copies to prove that a drift is detected

**Coverage:**

- uv present or missing
- Valid Python versions (major.minor format), including free-threaded builds (`X.Yt`)
- Rejection of patch versions (X.Y.Z, X.Y.Zt)
- Edge cases (whitespace, tab characters, high version numbers)
- Invalid formats (comprehensive error cases)
- Error message quality
- Version check: `True`, `False` (exit status 1), garbage stdout, crash with stderr, wildcards,
  `--python-version` passed only when set, free-threaded `3.13t`
- `skip` (warning, exit 0) and `fail` (error, exit 1) modes
- Wheel check: empty list, wheel present, missing wheel, failure that the restriction does not
  explain, network failure
- Input validation for package-name (PEP 508 name, no leading `-`), package-version,
  invalid-version-mode and only-binary
- Reading the installed version (package found, not found, extra output lines)

All bash logic embedded in `action.yaml` that has meaningful branching (input validation, Python
version validation, installed-version lookup) is extracted into standalone scripts under
`scripts/` specifically so it can be unit-tested here rather than only exercised indirectly via
the slower GitHub Actions integration tests below.

**Prerequisites:**

Install BATS on your system:

```bash
# On macOS with Homebrew
brew install bats-core

# On Ubuntu/Debian
sudo apt-get install bats
```

**Running the Tests:**

```bash
# Run all BATS tests
make test-bats

# Run with timing information
bats --recursive --timing tests/bats/

# Run with verbose output
bats --recursive -t tests/bats/
```

### 2. Functional Tests (pytest)

Tests that verify installed packages can be imported and used correctly.

**Location:** `tests/functional/`

**Coverage:**

- Package import verification for common packages (numpy, torch, etc.)
- Uses conditional decorators to skip if package not available

**Running the Tests:**

```bash
# Run functional tests
make test-functional
```

### 3. Integration Tests (GitHub Actions)

Full end-to-end tests run in GitHub Actions workflows.

**Location:** `.github/workflows/`

**Key Workflows:**

- `ci.yaml` - Entry point of the checks; calls the `ci-*.yaml` workflows below
- `ci-python.yaml` - Functional tests (`make test-functional`) across Python versions and OS
  platforms. The job with all dependencies installs them with `make install-deps`: on a
  free-threaded Python, a package without a published wheel is not installed, nor are the packages
  that depend on it, so its tests are skipped
- `ci-action.yaml` - Tests the action in a real workflow. The input `use-released` (default
  `false`) selects the action from this checkout (`uses: ./`) or the latest release. It tests each
  optional dependency of the package (`ci-action-deps.yaml`) and with edge cases
  (`ci-action-edge-cases.yaml`). Both assert the outcome and the `is-valid-version`, `installed`,
  `installed-version` and `skip-reason` outputs with `dev/check_action_case.sh`, for the local and
  the released action. The edge cases are data, a table in `tests/action_cases.json` (one matrix
  cell per row, with the expected outcome and outputs, and a `released` flag): free-threaded and
  auto-detected Python versions, an invalid version in `skip` and `fail` mode, wildcards, an
  incorrect or patch `python-version`, an invalid `invalid-version-mode`, an invalid `package-name`
  or `package-version`, `uv-args` (a default index as positive control, an unreachable index that
  must fail the install), and `only-binary` (a list that does not block the install, a missing wheel
  in `skip` and `fail` mode, using the source-only `docopt`, and an invalid list). A case that
  expects a failure follows a positive run on the same runner, so it cannot fail for the wrong
  reason. Cases that need unreleased behaviour have `"released": false` and are skipped for the
  released action (none at the moment)
- `ci-format.yaml` / `ci-pre-commit.yaml` - Format and lint checks, through the make targets
  `make format`, `make lint`, `make check-bats-assertions`, `make check-python` and `make pre-commit`
- `ci-type-checking.yaml` - Checks the type annotations of `dev/` and `tests/` with ty and pyright,
  with `inv types.check --complete`
- `ci-export.yaml` - Checks with `make check-export` that the release archive has the files the
  action needs, not the directories unused at runtime, and stays small
- `nightly.yaml` - Calls `ci-action.yaml` with `use-released: true`: same edge cases and package
  matrix, but against the latest published release (run nightly, not on every PR) to catch
  regressions between what's merged and what's tagged
- `ci-shell.yaml` / `ci-shell-bash32.yaml` - Runs BATS shell tests in CI (the second one with the
  system bash 3.2 of macOS)

**Coverage:**

- Multiple Python versions and OS platforms: both lists come from `durandtibo/workflow-config-action`
  through `lib-get-test-matrix.yaml` (`python_versions`: the standard versions plus the free-threaded
  ones; `os_matrix`: the Ubuntu and macOS runners, including ARM variants). Windows is not supported
  and not tested
- Real package installations with various versions (`dev/config/package_versions.json`)

**Cost of a run (cells per run).** The same matrix runs on pull requests, pushes and the schedule
(there is no reduced matrix). With the lists loaded on 2026-11-18 (13 runners, 8 Python versions,
so 104 OS x Python cells):

| Job                                 | Cells                                           |
| ----------------------------------- | ----------------------------------------------- |
| `ci-shell.yaml`                     | 13 (`os_matrix`)                                |
| `ci-shell-bash32.yaml`              | 5 (`os_macos`)                                  |
| `ci-python.yaml`                    | 208 (2 jobs x 104)                              |
| `ci-action-deps.yaml` (general)     | 15288 (147 package versions in 14 extras x 104) |
| `ci-action-edge-cases.yaml` (edges) | 21 rows on `ubuntu-latest`                      |
| `ci-export.yaml`                    | 1                                               |

The general behaviour is the only job that crosses the whole matrix; the edge cases never do. The
count changes with the lists of `workflow-config-action` and with `dev/config/package_versions.json`
(`bot-generate-package-versions.yaml`).

**Running:**

- Automatically triggered on pull requests, pushes to `main` and every night
- Can be manually triggered via GitHub Actions UI

## Running All Tests Locally

```bash
# Bats and pytest tests
make test

# Other checks that CI runs
make lint
make check-bats-assertions
make check-export
```

The action tests (`ci-action.yaml`) need GitHub Actions runners and cannot be run locally.

## Continuous Integration

- **Pull requests and pushes to `main`:** `ci.yaml` runs the format, lint, type, export, shell,
  Python and action tests. `ci-verify-workflows.yaml` lints the workflow files.
- **Nightly:** `ci.yaml` tests the code of `main`, and `nightly.yaml` tests the latest released
  action.
- **Manual:** `ci.yaml`, `nightly.yaml` and the `ci-*.yaml` checks have `workflow_dispatch`.
