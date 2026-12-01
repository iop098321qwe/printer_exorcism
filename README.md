# PrinterExorcism

PrinterExorcism is a PowerShell module for discovering Windows printers and
cleaning up stale mappings, duplicate connections, and ghost printer devices.

## Requirements

- Windows with Windows PowerShell 5.1. The cleanup watcher uses `powershell.exe`,
  and the worker uses legacy WMI cmdlets.
- Administrator rights for machine-wide cleanup, elevated retries, and loading
  a profile hive that is not already mounted.

## Install

Download the installer from this repository, review it, then run it:

```powershell
Invoke-WebRequest -UseBasicParsing `
    -Uri 'https://raw.githubusercontent.com/iop098321qwe/printer_exorcism/main/Install.ps1' `
    -OutFile .\Install.ps1

.\Install.ps1
```

The default `Auto` scope installs for the current user from a regular shell.
From an elevated shell it tries `AllUsers` first and falls back to `CurrentUser`
if access is denied. To choose a scope explicitly, run one of these commands:

```powershell
.\Install.ps1 -Scope CurrentUser
.\Install.ps1 -Scope AllUsers
```

The installer downloads the latest `main` archive and imports the module after
copying it. Use an elevated session for `AllUsers`.

## Discover before removing printers

```powershell
Show-PrinterDiscovery
```

Discovery lists printer-related registry entries, the default printer, WMI and
`Get-Printer` results, and possible ghost entries without removing printers.
`Invoke-PrinterDiscovery` is an alternate entry point.

The inherited discovery wrapper does not reliably pass `-TargetUser` or `-JSON`
to the underlying script. Use discovery without either flag for the
current-user inventory in this release.

## Clean up printer mappings

```powershell
Invoke-PrinterExorcism -FullCleanup
Invoke-PrinterExorcism -TargetUser 'jsmith'
Invoke-PrinterExorcism -CompareGPO
Invoke-PrinterExorcism -FullCleanup -Automated
```

- `-FullCleanup` requests broader removal, including additional printer
  connections.
- `-TargetUser` selects the profile whose registry hive is cleaned. Cleanup
  can also perform operations outside that hive.
- `-CompareGPO` compares printer mappings with Group Policy. Use it without
  `-FullCleanup` when policy-aware removal is the goal.
- `-Automated` writes logs and status to `%LOCALAPPDATA%\PrinterExorcist`.
  Elevation may still prompt for consent.

The first pass handles user-level printer cleanup. The watcher reads the
resulting status and can launch a second pass with elevation for failed
operations and deferred ghost-device cleanup. The Desktop is the default
output location, with Documents as a fallback.

For elevated cleanup across configured profiles, run
`Start-SystemWidePrinterCleanup`. `Make-PrintersSuffer` also runs cleanup; with
no cleanup options, it defaults to full automated removal.

## Output

- `PrinterCleanup.log`: timestamped cleanup events.
- `PrinterCleanup.status.json`: the phase, user, elevation status, and lists
  of cleaned and failed printer and ghost entries.
- `PrinterCleanup.phase1.stdout.log` and `PrinterCleanup.phase1.stderr.log`:
  output captured by the session watcher.

## License and credits

Licensed under the [GNU General Public License, version 3][license].
Originally based on [PrinterExorcism][upstream] by Michael Levesque and
upstream contributors. Dallas Elliott maintains this independent edition.

[license]: https://github.com/iop098321qwe/printer_exorcism/blob/main/LICENSE
[upstream]: https://github.com/r0tifer/PrinterExorcism/tree/4397ee0e407797d81241ec2c84557188096cd35b
