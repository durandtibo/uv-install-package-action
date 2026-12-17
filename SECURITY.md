# Security Policy

## Supported Versions

We release patches for security vulnerabilities. Releases are immutable exact version tags, so a
fix is published as a new release and is never added to an existing tag. The following versions
are currently supported:

| Version | Supported          |
| ------- | ------------------ |
| 0.3.x   | :white_check_mark: |
| < 0.3   | :x:                |

## Reporting a Vulnerability

The `uv-install-package-action` team takes security bugs seriously. We appreciate your efforts to
responsibly disclose your findings.

### Where to Report

**Please do not report security vulnerabilities through public GitHub issues.**

Instead, please report security vulnerabilities privately using
[GitHub Security Advisories](https://github.com/durandtibo/uv-install-package-action/security/advisories/new).

### What to Expect

- We will acknowledge receipt of your report within **5 business days**.
- We will provide an initial assessment (including whether the report is accepted, and an
  estimated timeline for a fix) within **10 business days** of acknowledgment.

### What to Include

Please include the following information in your report:

- Type of issue (e.g., credential exposure, injection vulnerability, etc.)
- Full paths of source file(s) related to the manifestation of the issue
- The location of the affected source code (tag/branch/commit or direct URL)
- Any special configuration required to reproduce the issue
- Step-by-step instructions to reproduce the issue
- Proof-of-concept or exploit code (if possible)
- Impact of the issue, including how an attacker might exploit the issue

This information will help us triage your report more quickly.

### Security Update Policy

- Security updates will be released as soon as possible
- Security updates will be clearly marked in release notes
- We will notify users through GitHub releases and other appropriate channels

## Security Best Practices

When using this action:

1. **Token Permissions**: The action takes no token. Give the job only the permissions that its
   other steps need, for example to check out the repository:

   ```yaml
   permissions:
     contents: read
   ```

2. **Pin Action Versions**: Use an exact version tag or a commit SHA instead of `@main`

   ```yaml
   # Good
   uses: durandtibo/uv-install-package-action@v0.3.0

   # Avoid
   uses: durandtibo/uv-install-package-action@main
   ```

3. **Untrusted Inputs**: Installing a package can run its code. Do not build `package-name`,
   `package-version` or `uv-args` from data that someone else controls, such as the title of an
   issue or the branch name of a pull request, especially in `pull_request_target` workflows.

4. **Secrets Management**: Do not put credentials in `uv-args` (for example in an
   `--index-url`), because the command can be printed in the logs. Store them as GitHub secrets
   and pass them to `uv` through its environment variables:

   ```yaml
   env:
     UV_DEFAULT_INDEX: ${{ secrets.PRIVATE_INDEX_URL }} # Good
   ```

5. **Source Builds**: Building a source distribution runs code of the package. Set `only-binary`
   to refuse to build some or all (`:all:`) of the requested package and its dependencies.

## Known Limitations

- The action installs `feu` from the package index at run time, within a version range and without
  hash pinning. `only-binary` and `uv-args` do not apply to this step.
- The version check tells whether a version is compatible with a Python version. It does not check
  whether a version has known vulnerabilities, or whether a package is trustworthy.

## Dependencies

This action uses:

- [uv](https://github.com/astral-sh/uv) - installed by your workflow before the action runs
- [feu](https://github.com/durandtibo/feu) - installed by the action, with its `cli` and
  `requests` extras
- Python and standard Unix utilities (`bash`, `sed`, `awk`, etc.) - provided by the runner

The action does not bundle external dependencies.
