# Cleanup workflows

Start in Windows PowerShell 5.1 with the [stable release installed](install.md).
Discovery does not remove printers. All cleanup modes can remove mappings and
are not dry runs.

## Choose a workflow

- [Full cleanup for the current user](#full-cleanup-for-the-current-user):
  start over before reconnecting printers or handing off a workstation.
- [After a print-server migration](#after-a-print-server-migration):
  remove stale mappings while applying Group Policy filtering.
- [Reset mappings for a specific profile](#reset-mappings-for-a-specific-windows-profile):
  select another user's registry profile from an administrator session.

## Full cleanup for the current user

Use this when you intend to rebuild the current user's printer setup, such
as after repeated duplicate mappings or before a workstation handoff.
Choose `-FullCleanup` for broader removal and `-Automated` when you want
the log and JSON status in a predictable folder for a script or support
ticket.

1. In the affected user's session, run `Show-PrinterDiscovery` and note the
   printer queues you need to reconnect and the current default printer.
2. Run full cleanup:

   ```powershell
   Invoke-PrinterExorcism -FullCleanup -Automated
   ```

   For an interactive reset with logs on the Desktop or in Documents,
   omit `-Automated`. With or without that flag, Windows may prompt for
   elevation. An elevated pass can affect machine-level connections and
   restart the Print Spooler.
3. Check `PrinterCleanup.status.json` and `PrinterCleanup.log` in
   `%LOCALAPPDATA%\PrinterExorcist` for an automated run. For a management
   script or scheduled task, this path is under the account running the
   task. Review failures before reconnecting the required printers, then
   run `Show-PrinterDiscovery` again to verify the result.

Use the migration workflow instead if Group Policy filtering is important.
`-Automated` chooses the output location; it does not make cleanup
unattended or bypass UAC.

## After a print-server migration

Use this workflow when an older server's mappings linger and the workstation
uses Group Policy to deploy replacements.

1. Inventory printers from the affected user's session. Note the default
   printer, the old server names, and the printers you expect to keep.

   ```powershell
   Import-Module PrinterExorcism
   Show-PrinterDiscovery
   ```

2. Check that the expected replacements are covered by your current printer
   policy. Run policy-aware cleanup without `-FullCleanup`:

   ```powershell
   Invoke-PrinterExorcism -CompareGPO -Verbosity Info
   ```

   If Windows prompts for elevation, the session is trying to retry failed
   work or handle ghost devices that require administrator rights.

3. Read the phase summaries, then run `Show-PrinterDiscovery` again in the
   affected user's session. Check whether the stale mappings disappeared and
   the required printers are present. If a printer is missing or a removal
   failed, inspect the [cleanup log](troubleshooting.md) before trying a
   broader cleanup.

For the same policy-aware approach against a named profile, with results
in the automation folder, run this from an elevated session:

```powershell
Invoke-PrinterExorcism -TargetUser 'jsmith' -CompareGPO -Automated
```

Use the profile name on that machine. This targets the profile's registry
but does not confine all removal to that profile.

## Reset mappings for a specific Windows profile

Use this workflow when you intend to remove that user's mappings and
reconnect only the printers they need. Full cleanup can also affect printers
outside the selected profile.

1. If the user can sign in, run `Show-PrinterDiscovery` in their session and
   record printer names, queues, and the default printer. For a signed-out
   user, gather those details separately; the discovery wrapper does not
   reliably forward `-TargetUser`.
2. Open an **elevated Windows PowerShell 5.1** session. Use the profile's
   folder name, such as `jsmith` for `C:\Users\jsmith`:

   ```powershell
   Import-Module PrinterExorcism
   Invoke-PrinterExorcism -TargetUser 'jsmith' -FullCleanup -Verbosity Info
   ```

3. Read the final phase summary and check the log location printed by the
   command. After the user signs in again, restore any required connections,
   set the default printer if needed, and run `Show-PrinterDiscovery` in
   their session to confirm.

See the [flag reference](commands.md) for other combinations and defaults.
