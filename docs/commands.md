# Command reference

Run these commands in Windows PowerShell 5.1. If a command isn't available in
your session, run `Import-Module PrinterExorcism` first.

| Command | Use it to |
| --- | --- |
| `Show-PrinterDiscovery` | List printers without removing them. |
| `Invoke-PrinterDiscovery` | Run the same inventory through a second entry point. |
| `Invoke-PrinterExorcism` | Clean up printer mappings using the options you choose. |
| `Make-PrintersSuffer` | Run the same cleanup with narrated console output. |
| `Start-SystemWidePrinterCleanup` | Run full cleanup across Windows profiles and then at machine level. |
| `Start-PrinterExorcismSession` | Call the cleanup coordinator directly for advanced use. |

## Discovery

```powershell
Show-PrinterDiscovery
```

The inventory shows the current user's printer-related registry entries,
default printer, results from WMI and `Get-Printer`, and possible ghost
printers. A ghost candidate is a clue, not proof that a printer is safe to
remove. Both discovery commands accept these parameters:

| Parameter | Intended use |
| --- | --- |
| `-TargetUser <name>` | Inspect another Windows profile. Omission uses the current user. |
| `-JSON` | Save the inventory to `%TEMP%\PrinterDiscovery.<user>.json`. |

The current discovery wrappers do not reliably forward these parameters.
Use either command without flags for the current-user inventory. Cleanup
supports `-TargetUser` separately; it is not a way to preview another profile.

## Cleanup

```powershell
Invoke-PrinterExorcism -CompareGPO -Verbosity Info
```

`Invoke-PrinterExorcism` displays usage if called without cleanup options.
`-Verbosity` alone also displays usage. Each of the other parameters can start
cleanup on its own. Review what will be affected before you choose one.

| Parameter | Effect when supplied | Default |
| --- | --- | --- |
| `-FullCleanup` | Broadens removal to additional printers found during the ghost-device pass. | The cleanup still removes mappings; omitting this switch is not a preview. |
| `-CompareGPO` | Compares mappings with Group Policy and applies policy-aware filtering where supported. It can remove printers; it does not just report differences. | No policy comparison. |
| `-TargetUser <name>` | Selects the Windows profile whose printer registry is cleaned. Use the local profile folder name, for example `jsmith`. Run elevated if its hive must be loaded. | Current user. Printer and machine-level operations can still reach outside the selected profile. |
| `-Automated` | Writes logs and status under `%LOCALAPPDATA%\PrinterExorcist`. It does not bypass UAC and, by itself, starts cleanup. | Desktop, with Documents as a fallback. |
| `-Verbosity <level>` | Sets console detail: `Info` includes routine messages, `Warning` shows warnings and critical messages, `Critical` shows critical log messages, and `Debug` adds diagnostic detail to both the console and the log file. | `Critical`. Info, warning, and critical events still go to the log file. |

Use `-CompareGPO` **without** `-FullCleanup` if you want policy-aware
removal. In the ghost-device pass, full cleanup takes precedence when both
are set. `-CompareGPO` is not a guarantee that every removal step preserves
every managed printer.

For a broader reset and a predictable log location, use
`Invoke-PrinterExorcism -FullCleanup -Automated`. See the
[full cleanup workflow](workflows.md#full-cleanup-for-the-current-user)
for when to use it and how to verify the result.

The first pass clears user-level printer registry entries, removes matching
WMI printer objects, and can clear an invalid default printer setting. An
elevated pass can also remove machine-level connections and ghost devices,
then restart the Print Spooler. Plan for a brief printing interruption on
shared machines. The main removal passes skip known built-in printers such
as Microsoft Print to PDF and XPS Document Writer.

`Make-PrintersSuffer` accepts the same options. If you omit `-FullCleanup`,
`-CompareGPO`, `-TargetUser`, and `-Automated`, it runs full automated cleanup,
even if you pass only `-Verbosity`.

## System-wide cleanup

```powershell
Start-SystemWidePrinterCleanup -Verbosity Info
```

Run this from an elevated session only when you intend to clean every
eligible profile under `C:\Users`. It looks for profiles with an
`NTUSER.DAT` hive, then runs a machine-wide pass.

- `-Automated` is accepted, but cleanup already runs in automated mode.
- `-Verbosity` accepts the logging levels listed above. The default is
  `Critical`.

## Advanced: direct session control

Use `Invoke-PrinterExorcism` for routine cleanup. Unlike that wrapper,
`Start-PrinterExorcismSession` starts cleanup when called without options.
Its `-FullCleanup`, `-CompareGPO`, `-TargetUser`, and `-Automated` parameters
have the effects described above.

| Additional parameter | Effect |
| --- | --- |
| `-Verbosity <number>` | `0` = Info, `1` = Warning, `2` = Critical (default), `3` = Debug. |
| `-JSON` | Routes to discovery instead of cleanup. The same argument-forwarding limitation applies; use `Show-PrinterDiscovery` without flags for a reliable inventory. |
| `-RetryOnly` | Skips user-registry cleanup and selects the retry path. It can still perform additional ghost or machine-level cleanup. |
| `-RetryPrinters <names>` | In retry mode, selects WMI printer names separated by a vertical bar, for example `Printer A` and `Printer B` as one list. |
| `-RetryGhosts <names>` | Accepted and forwarded by the coordinator, but the current worker does not use it to limit ghost removals. |

The coordinator can start an elevated retry automatically. Check the
[phase summaries and logs](troubleshooting.md) for the outcome.

If you're constructing a retry list for a script, its format is
`'Printer A|Printer B'`. This list does not restrict the other cleanup
operations that can run in retry mode.
