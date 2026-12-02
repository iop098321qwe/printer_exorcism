# Commands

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
