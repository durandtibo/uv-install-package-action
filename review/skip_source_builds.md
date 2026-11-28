# Skip a package instead of building it from source

Status: proposal, nothing is implemented. Date: 2026-11-28. Tested with uv 0.13.10 and
`feu` 0.9.x on macOS arm64 with CPython 3.13.18 free-threaded (`3.13t`).

## 1. Request

Let the user list packages that must not be built from source. The action tries to install the
requested package. If a listed package has no usable wheel, the action skips the installation
instead of starting a build that is slow and may fail or reach the job timeout.

## 2. Summary

- The action **already skips** many of these cases: the `feu` check knows which versions of its
  curated packages work on each Python version, OS and architecture (section 3). A new feature is
  only needed for what that table does not cover.
- uv can forbid builds per package (`--only-binary`), but it then **fails**. Skipping needs the
  action to tell "no wheel" apart from every other failure.
- Recommended: a new `only-binary` input and a **dry-run probe** before the install step
  (option C), after checking that real users hit the gaps. Until then, document the `uv-args`
  workaround (option B) and report missing data to `feu`.

## 3. What happens today

Step 2.2 asks `feu` whether the version is valid for the target. On `3.13t`:

| Request                | `feu` on 3.13t | Today in `skip` mode |
| ---------------------- | -------------- | -------------------- |
| `numpy 2.5.5`          | invalid        | skipped              |
| `torch 2.15.0`         | invalid        | skipped              |
| `pydantic 2.14.4`      | invalid        | skipped              |
| `scikit-learn 1.9.1`   | invalid        | skipped              |
| `scipy 1.18.1`         | invalid        | skipped              |
| `pydantic-core 2.50.5` | valid          | build from source    |

The table also depends on the platform. For macOS x86_64 and `3.13t`, `feu` reports
`pydantic 2.12.3` and `torch 2.12.0` as invalid (checked with its Python API), although both are
valid on macOS arm64 and Linux x86_64.

A build from source can still happen when:

1. **The package is not in the table.** `feu` ships data for about 17 packages. Any other package
   is "valid" (`pydantic-core` above).
2. **A dependency has no wheel.** Only the requested package is checked, not what it pulls in.
3. **The table lags behind.** Some ranges are open-ended, so a release newer than the data is
   assumed valid.

The CI failures on `3.13t` that started this discussion come from `uv sync` in `ci-python.yaml`,
which does not use the action. None of the options below changes them.

## 4. How uv behaves

All commands are `uv pip install --dry-run` on `3.13t`, unless stated.

| Case                                                       | Result                                               |
| ---------------------------------------------------------- | ---------------------------------------------------- |
| `--only-binary pydantic-core pydantic==2.14.4`             | exit 1, "No solution found", no usable wheels        |
| `--only-binary numpy numpy==99.0` (no such version)        | exit 1, "No solution found"                          |
| Unknown package name                                       | exit 1, "No solution found"                          |
| Unreachable index                                          | exit 2, "Request failed after 3 retries"             |
| `--only-binary pydantic-core pydantic` (no version)        | exit 0, **picks the older `pydantic 2.12.3`**        |
| `--only-binary numpy numpy==2.*`                           | exit 0, **picks `numpy 2.4.6`**                      |
| `--only-binary numpy numpy==2.5.*`                         | exit 1                                               |
| `--no-build-package ...`                                   | rejected: it is not a `uv pip install` option        |
| `UV_NO_BUILD_PACKAGE=numpy` or `UV_ONLY_BINARY=numpy`      | **ignored without a message**, the sdist is accepted |
| `uv.toml` with `[pip] only-binary = ["numpy"]`             | applied                                              |
| `--only-binary :all:`                                      | applies to every package                             |
| `--only-binary Pydantic_Core`                              | name is normalised                                   |
| Wheel built earlier and cached, installed in another venv  | refused: the cached build does not count as a wheel  |
| Package already installed (built earlier) in the same venv | success, "Would make no changes"                     |

Consequences:

- The option to use is `--only-binary <names>`.
- The exit status alone cannot identify a missing wheel: a typo and a missing version also give 1.
- The error wording differs between cases ("no usable wheels", "no wheels with a free-threading
  compatible ABI tag"), so matching a precise message is fragile.
- With a range or a dependency, uv does not fail: it **backtracks** to an older release that has a
  wheel.
- `feu install` runs `uv pip install` and, on failure, exits 1 with a Python traceback whatever
  the exit status of uv was. The uv message stays on stderr.

## 5. Options

### Option A: rely on `feu` and improve its data

Add the missing packages and ranges to `feu`. No change to the action.

- Pros: no new input or logic. Skips before any resolution. Same behaviour as today. Benefits
  every `feu` user.
- Cons: does not give the user control. Only covers curated packages, not arbitrary dependencies.
  Needs a `feu` release, and the data can lag behind new releases.

### Option B: document `uv-args`

Works today, with no change to the code:

```yaml
with:
  package-name: pydantic-core
  package-version: "2.50.5"
  uv-args: "--only-binary pydantic-core"
```

- Pros: free. Standard uv behaviour. No build, so no timeout.
- Cons: the job **fails** instead of skipping, so a matrix needs `continue-on-error`, which also
  hides real errors. `installed` and `installed-version` are of little use after a failure.

### Option C: new input and a probe before the install (recommended)

Add an input, for example:

```yaml
only-binary: "pydantic-core,numpy" # empty by default, ":all:" is accepted
```

A new step between 2.3 and 3.1 runs only when the input is set and the version is valid. It calls
`feu install` with `--dry-run` added to the installer arguments:

1. Probe with `uv-args --dry-run --only-binary <list>`. Success: continue to the install.
2. On failure, if stderr does not contain "No solution found", fail the job.
3. Probe again with `uv-args --dry-run` only. Success: the restriction is the cause, so skip.
   Failure: real error, fail the job.

Step 3.1 then installs with `--only-binary <list>`, so a listed package can never be built.

Running the probe through `feu` was tested: it keeps the companion pins that `feu` adds, the same
interpreter and the same parsing of `uv-args`. A probe through plain `uv pip install` could
resolve a different set of requirements.

- Pros: skips only when the extra restriction changes the result. Covers dependencies. Costs
  nothing when the input is empty. One step with one reason to fail (P7), testable with mocks.
- Cons: one extra resolution when the input is set (about 0.4 s for `pydantic` with an empty
  cache), two when it fails. New script, step, input and output. Step 2 relies on a uv message;
  if uv rewords it, the job fails instead of skipping, which is the safe direction.

### Option D: install first, probe only after a failure

Run the install with `--only-binary`. If it fails, classify the failure with the probes of
option C.

- Pros: closest to "try to install, then skip". No extra call when the install succeeds.
- Cons: Step 3.1 must catch its own failure and report `installed` through a script output, since
  `outcome == 'success'` is no longer enough. A skip prints a full error and traceback first. A
  step gets two jobs (P7). The index can change between the install and the probe.

### Option E: parse the error message

Install, then skip when stderr says that a listed package has no usable wheels.

- Pros: no extra resolution. Small.
- Cons: depends on the exact wording of uv errors, which varies by case and by version. A real
  error could be reported as a skip (P3). Same wiring problems as option D.

### Option F: query PyPI for wheel files

Read the package metadata and compare wheel tags with the interpreter.

- Pros: explicit message about the missing tag.
- Cons: reimplements the uv resolver (tags, `abi3`, platform versions, dependencies, markers,
  yanked files, private indexes, `uv-args`). Large and likely wrong. Rejected.

### Option G: limit the build time

Stop the install after a time limit and treat that as a skip.

- Pros: independent of wheels.
- Cons: wastes the whole limit on each run, depends on runner speed, and cannot tell a slow build
  from a slow network. `timeout` is not available by default on macOS. Rejected.

### Comparison

| Option          | Skips | Covers dependencies | Risk of a wrong skip | Effort    |
| --------------- | ----- | ------------------- | -------------------- | --------- |
| A `feu` data    | yes   | no                  | low                  | in `feu`  |
| B `uv-args`     | no    | yes                 | none                 | docs only |
| C probe first   | yes   | yes                 | low                  | medium    |
| D probe after   | yes   | yes                 | low                  | medium    |
| E parse message | yes   | yes                 | medium to high       | small     |
| F query PyPI    | yes   | not realistically   | high                 | large     |
| G time limit    | yes   | yes                 | high                 | small     |

## 6. Decisions to take for option C

| Topic        | Choices                                                                                                   | Recommendation                                                                                                      |
| ------------ | --------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------- |
| Input name   | `only-binary` (uv's name) or `no-build-packages`                                                          | `only-binary`: matches the uv option actually passed.                                                               |
| Input format | Comma or space separated names, `:all:`                                                                   | Comma separated, each name validated like `package-name`, plus `:all:`.                                             |
| `fail` mode  | Reuse `invalid-version-mode`, add a second mode input, or always skip                                     | Reuse it, so `fail` still means "installed or failed". Document that it covers both cases, despite its name.        |
| Outputs      | Keep `is-valid-version` as the `feu` answer, or set it to `false`                                         | Keep it, `installed=false`, empty `installed-version`. Add `skip-reason` (empty, `invalid-version`, `no-wheel`).    |
| Backtracking | Accept older dependencies and wildcard matches, or require the same resolution as without the restriction | Accept for dependencies. Decide for wildcards: see below.                                                           |
| `:all:`      | Allow or reject                                                                                           | Allow, and warn in the README: it also rejects harmless pure source packages (`pyyaml` has no `3.13t` wheel today). |

**Wildcards.** P1 says that a wildcard installs the newest valid release that matches it. When
`feu` resolves the wildcard to an exact version, `--only-binary` can only accept or skip it. When
the version is in an open-ended range, `feu` passes the wildcard to uv, which may then pick an
older release that has a wheel. The simplest rule is to extend P1: "valid" includes "installable
under `only-binary`". Comparing the two probes would be stricter, but needs the plans to be parsed.

**Exact versions.** An exact `package-version` is never replaced: uv fails and the action skips.

## 7. Limits of options C and D

- The probe does not prove that the installation succeeds. A package **not** in the list can still
  be built, and fail or be slow.
- A package with no wheel at all may need a build only to read its metadata during the second
  probe. This was not tested with a package that has dynamic metadata.
- A package already installed in the environment satisfies the probe, even if it was built.
- A network failure in the first probe is kept apart by the "No solution found" condition. An
  index that changes between the two probes could still cause a wrong result.
- `--no-binary` in `uv-args` for a listed package makes it impossible to install, so it is
  skipped.
- `only-binary` set through `uv.toml` or `uv-args` applies to both probes, so such a failure stays
  an error.
- Linux, macOS x86_64 runners and private indexes were not tested.

## 8. Work needed for option C

- `action.yaml`: input, output, new step and renumbered comments. Pass the list through `env:`.
- `scripts/`: one new script for the probe with its bats file (mocked `python`): wheel present, no
  wheel in `skip` and `fail` mode, resolution failure without the restriction, network failure,
  empty input. Extend `validate_inputs.sh` for the list.
- Tests of the action: rows in `tests/action_cases.json` (`"released": false`), including one
  invalid value, and the new output in `dev/check_action_case.sh`.
- Docs: `README.md`, `tests/TESTING.md`, `review/target_state.md` (P1, P2, P3, behaviour matrix)
  and `CLAUDE.md`, which says that only an invalid version is skipped.
