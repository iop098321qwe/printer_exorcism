# Cleanup workflows

Start in Windows PowerShell 5.1 with the [stable release installed](install.md).
Discovery does not remove printers. All cleanup modes can remove mappings and
are not dry runs.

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

For a scripted run, add `-Automated` to send results to
`%LOCALAPPDATA%\PrinterExorcist` for the account running cleanup. Windows may
still prompt for elevation. See the [flag reference](commands.md).
