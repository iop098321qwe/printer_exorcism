# AGENTS.md

## Purpose

Guide contributors and coding agents working on PrinterExorcism.
Follow best practices and industry standards where applicable.

## Scope

These instructions apply to the module, installer, documentation, and
release tooling in this repository.

## Formatting Rules

- Limit lines to 80 characters. Allow longer lines for URLs, code blocks,
  tables, hashes, or commands that cannot be wrapped. Note exceptions inline.
- Keep PowerShell help in standard comment-based help blocks. Add inline
  comments where they explain a non-obvious reason or constraint.

## Quick Start

- Read `docs/install.md` for Windows requirements and install scopes.
- Import the checkout with `Import-Module ./PrinterExorcism.psd1`.
- On Windows, use `Show-PrinterDiscovery` to inspect the current user.

## Environment

- The manifest requires PowerShell 5.1 or newer. Windows PowerShell 5.1 is
  needed for full operation: cleanup uses `powershell.exe` and legacy WMI.
- Node.js 22 or newer and npm are used for Git hooks and release tooling.
- The Pages workflow uses Python 3.14 and the pinned Zensical dependency.

## Repository Overview

- Root PowerShell files define the module and installer.
- `Exorcist/` contains shared logging and private Windows printer scripts.
- `docs/` contains the Zensical user guide.
- `.github/workflows/` contains GitHub Actions workflows.
- `.husky/` contains the commit-message hook.

## Tracked Files Overview

- `.github/workflows/discovery.yml`: verify discovery on Windows PowerShell.
- `.github/workflows/docs.yml`: build and deploy to GitHub Pages.
- `.gitignore`: exclude dependencies and generated site output.
- `.husky/commit-msg`: lint proposed commit messages.
- `.versionrc.cjs`: synchronize release versions.
- `AGENTS.md`: repository-level agent guidance.
- `CHANGELOG.md`: generated release history.
- `Exorcist/Common.ps1`: shared event logging.
- `Exorcist/Private/Discover-Printers.ps1`: collect printer inventory.
- `Exorcist/Private/PrinterExorcist.ps1`: perform cleanup and write status.
- `Exorcist/Private/Watch-PrinterExorcism.ps1`: run and monitor cleanup phases.
- `Install.ps1`: download and install the module in a selected scope.
- `LICENSE`: GNU General Public License, version 3.
- `PrinterExorcism.psd1`: PowerShell module metadata and public exports.
- `PrinterExorcism.psm1`: public discovery and cleanup entry points.
- `README.md`: project overview, license, and upstream credit.
- `commitlint.config.cjs`: Conventional Commit rules.
- `docs/commands.md`: exported commands, flags, defaults, and limitations.
- `docs/index.md`: documentation home page.
- `docs/install.md`: installation channels and scopes.
- `docs/troubleshooting.md`: cleanup results and common failures.
- `docs/workflows.md`: guided cleanup scenarios.
- `package-lock.json`: locked development packages.
- `package.json`: Node.js development tools and release command.
- `requirements-docs.txt`: pinned Zensical package.
- `tests/Discovery.ps1`: verify profile selection and JSON reporting.
- `zensical.toml`: documentation navigation and theme.

## Architecture

- The installer defaults to the latest stable release archive. The `main`
  and `develop` channels use branch archives.
- Public discovery commands delegate to `Discover-Printers.ps1`.
- Cleanup starts a worker and reads its JSON status to decide whether to
  retry under elevation. Logs and status are stored separately.

## Commands

- `npm ci`: install development tools and initialize Husky.
- `python -m venv .venv`: create a Python environment for docs.
- `python -m pip install -r requirements-docs.txt`: install Zensical in the
  activated environment.
- `zensical build --clean`: build documentation into `site/`.

## Testing

- For a module smoke test, import `PrinterExorcism.psd1` and inspect
  `Get-Command -Module PrinterExorcism` against the manifest.
- Exercise registry, WMI, and installation changes in an isolated Windows
  environment. Start with discovery before testing cleanup.
- Run `.\tests\Discovery.ps1` in elevated Windows PowerShell 5.1 on a
  disposable host. The test creates a local account and printer registry data.

## Linting and Formatting

- `npx commitlint --from <base> --to HEAD` checks a commit range.
- Keep indentation and function naming consistent with surrounding
  PowerShell code. Keep the installer source ASCII for `irm | iex` and
  Windows PowerShell 5.1.

## CI and Release

- `.github/workflows/docs.yml` deploys on pushes to `main` or manual runs.
- Preview releases with `npm run release -- --dry-run`. Run
  `npm run release` on `main` to generate the changelog, release commit, and
  tag. Use stable, three-part numeric versions in the module manifest.
- Push the release commit and tag. Use the generated changelog through the
  latest release section as the GitHub notes, as `verg` does. Do not edit
  `CHANGELOG.md` manually.
- Use Conventional Commits for every authored commit, including `docs:`
  commits. Choose the type based on the actual change.
- Write each subject as a standalone changelog and release-note entry.
  Name the concrete outcome readers can use or verify. For docs, state
  what readers can now do or understand; avoid subjects like "update docs".
- Review each subject without its body or PR description before committing.
  Keep the essential outcome in the subject; use the body for context.
- Keep the default changelog header. Show Features, Bug Fixes, Performance
  Improvements, and Documentation in release notes. Other types may be filtered
  out; do not mislabel commits to make them appear. Documentation entries
  do not determine the version bump.

## Conventions

- Keep each public command and its manifest export in sync.
- Explain the reason for registry or elevation constraints in code comments.
- Amend small related corrections into the relevant current-branch commit
  when it is safe to rewrite, rather than adding fixup or cleanup commits.
- Agents must never read, create, edit, delete, move, stage, commit, or
  otherwise touch `todo.txt`. Only the user may modify it manually.

## Security and Compliance

- Preserve `LICENSE` and upstream credit in `README.md`.
- Do not commit credentials, private keys, or logs from real machines.
- Verify which user hive and privilege level a cleanup operation targets.

## Dependencies and Services

- The module uses the Windows registry, WMI, and PrintManagement.
- GitHub hosts the installer archive, release tags, and Pages deployment.

## Troubleshooting

- For installation path errors, check the requested scope and whether the
  PowerShell session is elevated.
- If cleanup reports errors, inspect `PrinterCleanup.log`, the JSON status,
  and the phase-one stdout and stderr logs.
- Run discovery elevated if `-TargetUser` requires loading a profile hive.

## Refining Existing AGENTS.md

1. Verify each instruction against current files and workflows.
2. Remove stale or duplicate guidance and retain the section order.
3. Replace vague directions with exact commands and paths. Mark unresolved
   claims as verification needed and identify what must be checked.
4. Keep guidance short, specific, and easy to scan.

## Maintenance

- Always commit `AGENTS.md` changes in a separate `chore` Conventional
  Commit containing only `AGENTS.md` changes. Never use `docs` for them.

- After any code, configuration, or documentation change, audit tracked
  files, commands, versions, and workflows against this guide.
- Update mismatches and keep the `todo.txt` rule explicit.
- Remove stale instructions. Do not keep update notes or logs in this file.
