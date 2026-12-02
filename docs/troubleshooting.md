# Troubleshooting

## Install or import fails

- Open Windows PowerShell 5.1 and run `Import-Module PrinterExorcism`. Then
  check the loaded module with `Get-Module PrinterExorcism`.
- If GitHub's latest-release lookup fails, retry with network access. Use an
  explicit [branch channel](install.md) only if you want branch code.
- If `AllUsers` fails, check that the session is elevated. To install for
  your account, use `-Scope CurrentUser`.

## Find the cleanup results

The session prints the log path. With `-Automated`, look under
`%LOCALAPPDATA%\PrinterExorcist` for the account running PowerShell. Otherwise,
look on that account's Desktop or, if unavailable, in Documents.

| File | What to look for |
| --- | --- |
| `PrinterCleanup.log` | Cleanup steps, skipped items, and errors. |
| `PrinterCleanup.status.json` | The user, last recorded phase, elevation status, and lists of cleaned and failed items. |
| `PrinterCleanup.phase1.stdout.log` | Standard output from the first cleanup pass. |
| `PrinterCleanup.phase1.stderr.log` | Errors written by the first cleanup pass. |

For an automated run, open the event log and read the final status:

```powershell
$LogDirectory = Join-Path $env:LOCALAPPDATA 'PrinterExorcist'
Get-Content (Join-Path $LogDirectory 'PrinterCleanup.log') -Tail 30
Get-Content (Join-Path $LogDirectory 'PrinterCleanup.status.json') -Raw |
    ConvertFrom-Json |
    Select-Object user, phase, elevated, failed_printers, failed_ghosts
```

If phase 2 runs, the JSON reflects that phase, not a combined history.
Review both console summaries or the event log for the full run. A command
returning `0` means the coordinator finished; check the failed lists to see
whether individual items were removed. Copy the status and phase output
elsewhere before another run if you need to retain them.

## Cleanup stopped or requested elevation

`Ghost cleanup pending admin phase: yes` in a phase 1 summary means ghost
inspection was deferred. It does not name a specific printer that failed
removal. Look for the phase 2 summary before assessing the final result.

- A second pass may need elevation to retry failed removals or inspect
  ghost devices. If it did not finish, check whether Windows showed a
  consent prompt and inspect `PrinterCleanup.log`.
- If the first pass finishes before writing a status file, inspect its
  stdout and stderr logs. If you need more detail for a run you intend to
  repeat, add `-Verbosity Debug`.
- If cleanup could not open another user's profile, verify the profile
  folder name and run from an elevated session. `-TargetUser` selects a
  profile; it does not restrict all cleanup steps to that user.
