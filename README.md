# uv-install-package

[![CI](https://github.com/durandtibo/uv-install-package-action/actions/workflows/ci.yaml/badge.svg)](https://github.com/durandtibo/uv-install-package-action/actions/workflows/ci.yaml)
[![Nightly](https://github.com/durandtibo/uv-install-package-action/actions/workflows/nightly.yaml/badge.svg)](https://github.com/durandtibo/uv-install-package-action/actions/workflows/nightly.yaml)
[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/durandtibo/uv-install-package-action/badge)](https://scorecard.dev/viewer/?uri=github.com/durandtibo/uv-install-package-action)
[![License](https://img.shields.io/badge/license-BSD--3--Clause-blue)](LICENSE)
[![Latest release](https://img.shields.io/github/v/tag/durandtibo/uv-install-package-action?label=release)](https://github.com/durandtibo/uv-install-package-action/tags)

GitHub Action to install a Python package with [uv](https://github.com/astral-sh/uv), but only
when the requested version is valid for the target Python version.

## Overview

The action is designed for **matrix jobs** (Python version × OS × package version). In such a
matrix it is hard to list by hand which package versions work with which Python version (for
example 3.13 vs 3.14 vs 3.15). The action answers "is this version usable here?" so the workflow
can stay a plain cross product, and the invalid cells skip cleanly (or fail, on request).

It checks the requested version with [feu](https://github.com/durandtibo/feu), which holds curated
version ranges per package and Python version, then installs it with `uv`. `feu` is installed by the
action, which logs its version. The action does not substitute another version for an invalid one: it
installs nothing. A wildcard such as `2.12.*` installs the newest valid release matching it.

> **Important:** `python-version` only tells the version check which Python to check against. It
> does not select or install an interpreter: the package is always installed into the environment
> of the runner. Pass the version of that environment, or leave the input empty. With two
> different versions, a version that is valid for `python-version` but not for the environment can
> be replaced by another release (see `installed-version`).

## Prerequisites

- **uv** must be available, for example with
  [astral-sh/setup-uv](https://github.com/astral-sh/setup-uv).
- A Python environment to install into, whose `python` is the one on `PATH`: activate a virtual
  environment (for example `activate-environment: true` in `setup-uv`) or set
  `UV_SYSTEM_PYTHON=1` to use the system Python.
- Network access to the package index, to install `feu` and the package.
- Linux and macOS runners (GitHub-hosted or self-hosted) are supported. Windows is not.

## Usage

Pin the action to an exact release tag or to a commit SHA.

### Matrix of Python and package versions

```yaml
jobs:
  test:
    runs-on: ubuntu-latest
    strategy:
      fail-fast: false
      matrix:
        python-version: ["3.11", "3.12", "3.13", "3.14"]
        numpy-version: ["1.26.4", "2.2.*", "2.3.*"]
    steps:
      - uses: actions/checkout@v7

      - uses: astral-sh/setup-uv@v10.4.2
        with:
          python-version: ${{ matrix.python-version }}
          activate-environment: true

      - name: Install numpy
        id: numpy
        uses: durandtibo/uv-install-package-action@v0.3.0
        with:
          package-name: numpy
          package-version: ${{ matrix.numpy-version }}
          python-version: ${{ matrix.python-version }}

      - name: Run tests
        if: steps.numpy.outputs.installed == 'true'
        run: pytest
```

The cells where the numpy version does not support the Python version are skipped with a warning
instead of failing.

### Basic example

```yaml
steps:
  - uses: astral-sh/setup-uv@v10.4.2
    with:
      python-version: "3.12"
      activate-environment: true

  - uses: durandtibo/uv-install-package-action@v0.3.0
    with:
      package-name: numpy
      package-version: "2.0.2"
```

`python-version` is optional: when it is empty, the version is checked against the interpreter of
the environment.

### Fail on an invalid version

```yaml
- name: Install torch
  id: torch
  uses: durandtibo/uv-install-package-action@v0.3.0
  with:
    package-name: torch
    package-version: "2.0.0"
    invalid-version-mode: fail

- name: Show the result
  run: echo "Installed ${{ steps.torch.outputs.installed-version }}"
```

### Custom index

```yaml
- uses: durandtibo/uv-install-package-action@v0.3.0
  with:
    package-name: my-package
    package-version: "1.0.0"
    uv-args: "--default-index https://pypi.example.com/simple"
```

`uv-args` is split with `shlex`, so quoted arguments work. It applies to the package (the wheel
check and the install), not to the installation of `feu` nor to the version check (see
[Limitations](#limitations)).

The environment variables of `uv` apply to the installation of `feu` too, so an index set with
`UV_DEFAULT_INDEX` must also serve `feu` and its dependencies. Pass credentials this way, from a
secret, and not in `uv-args`:

```yaml
- uses: durandtibo/uv-install-package-action@v0.3.0
  env:
    UV_DEFAULT_INDEX: ${{ secrets.PRIVATE_INDEX_URL }}
  with:
    package-name: my-package
    package-version: "1.0.0"
```

### Skip instead of building from source

```yaml
- uses: durandtibo/uv-install-package-action@v0.3.0
  with:
    package-name: docopt
    package-version: "0.6.2"
    only-binary: "docopt,pydantic-core"
```

When a listed package has no usable wheel, the action does not build it: it warns and installs
nothing (`installed=false`, `is-valid-version=true`, `skip-reason=no-wheel`), or fails the job with
`invalid-version-mode: fail`. Here `docopt` only publishes a source distribution, so it is
skipped.

- The list applies to the requested package and to its dependencies. Other names have no effect, so
  one list can be shared by a whole matrix.
- With a wildcard or for a dependency, `uv` may pick an older release that has a wheel.
- `:all:` also refuses harmless packages that are only published as source.

## Inputs

| Name                   | Required | Default       | Description                                                                                                                                                                                                |
| ---------------------- | -------- | ------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `package-name`         | Yes      | -             | Distribution name (e.g. `numpy`). Must be a valid package name.                                                                                                                                            |
| `package-version`      | Yes      | -             | Exact version (`2.0.2`) or wildcard (`2.12.*`).                                                                                                                                                            |
| `python-version`       | No       | auto-detected | Target Python: `X.Y` or free-threaded `X.Yt` (e.g. `3.13t`). Patch versions such as `3.12.1` are rejected. Must match the environment (see [Overview](#overview)). When empty, `feu` uses its interpreter. |
| `invalid-version-mode` | No       | `skip`        | What to do on an invalid version or a missing wheel. `skip`: warn, install nothing and succeed. `fail`: fail the job. Any other value is an input error.                                                   |
| `uv-args`              | No       | `""`          | Extra arguments for `uv pip install` (e.g. `--index-url https://...`), parsed with `shlex`.                                                                                                                |
| `only-binary`          | No       | `""`          | Packages that `uv` must not build from source: names separated by commas (no spaces), or `:all:`. See [Skip instead of building from source](#skip-instead-of-building-from-source).                       |

## Outputs

| Name                | Description                                                                                                                 |
| ------------------- | --------------------------------------------------------------------------------------------------------------------------- |
| `is-valid-version`  | `true` or `false`: result of the check, for exact versions and wildcards.                                                   |
| `installed`         | `true` if the package was installed, `false` if the installation was skipped.                                               |
| `installed-version` | Version actually installed (e.g. `2.3.5` for `2.3.*`), empty if the installation was skipped.                               |
| `skip-reason`       | Why the installation was skipped: `invalid-version` or `no-wheel`. Empty if the package was installed or the action failed. |

## Behavior

| Situation                             | Result                                                              |
| ------------------------------------- | ------------------------------------------------------------------- |
| Valid version                         | Installs. `is-valid-version=true`, `installed=true`.                |
| Invalid version, `skip` mode          | Warning, nothing installed, `false` / `false`, the job succeeds.    |
| Invalid version, `fail` mode          | `::error::`, the job fails (`is-valid-version=false` is still set). |
| Missing wheel (`only-binary`), `skip` | Warning, nothing installed, `true` / `false`, the job succeeds.     |
| Missing wheel (`only-binary`), `fail` | `::error::`, the job fails.                                         |
| Bad input, uv missing, feu cannot run | `::error::`, the job fails (never reported as an invalid version).  |
| Install fails                         | The job fails, the output of `uv` is visible.                       |

A wildcard that matches no valid release counts as an invalid version.

## Limitations

- The check does not use `uv-args`: exact versions are checked against the table of `feu`, and
  wildcards against the release list of the default PyPI index (which needs network access), even
  if `uv-args` sets another index.
- A package that is not in the table of `feu` is always considered valid. A typo in `package-name`
  is caught by the install step, with the error of `uv`.
- `only-binary` is checked by a dry run, which does not prove that the installation succeeds: a
  package that is not listed can still be built, and be slow or fail. The dry run can itself run
  build code, to read the metadata of a source package.
- A package already installed in the environment counts as available, even if it was built.
- The action installs `feu>=0.9.0,<1` and its dependencies into the same environment as the
  package.
- Windows is not supported.

## What's new

Please refer to the [release page](https://github.com/durandtibo/uv-install-package-action/releases)
for the release notes. Releases are immutable exact version tags (e.g. `v0.3.0`).

## Suggestions and Communication

Everyone is welcome to contribute to the community.
If you have any questions or suggestions, you can
submit [Github Issues](https://github.com/durandtibo/uv-install-package-action/issues).
We will reply to you as soon as possible. Thank you very much.

## Security

See the [security policy](SECURITY.md) for the supported versions, the best practices and how to
report a vulnerability privately.

## Signed release archives

A workflow attaches a source archive and its Sigstore bundle (`.sigstore.json`) to each new
release. Check a downloaded release asset with the GitHub CLI:

```shell
gh release download v0.3.0 --repo durandtibo/uv-install-package-action --pattern '*.tar.gz'
gh attestation verify uv-install-package-action-v0.3.0.tar.gz --repo durandtibo/uv-install-package-action
```

## License

`uv-install-package-action` is licensed under BSD 3-Clause "New" or "Revised" license available
in [LICENSE](LICENSE) file.
