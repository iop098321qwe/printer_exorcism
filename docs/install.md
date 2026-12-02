# Install PrinterExorcism

Open **Windows PowerShell 5.1**. A normal session can install the module for
your account. Use an administrator session for an all-users installation.

## Latest stable release

```powershell
irm https://raw.githubusercontent.com/iop098321qwe/printer_exorcism/main/Install.ps1 | iex
```

This loads the installer from `main`; the installer selects the latest
published stable release, installs it, and imports the module. Confirm the
version and list your printers:

```powershell
Get-Module PrinterExorcism | Select-Object Name, Version
Show-PrinterDiscovery
```

In a new session, run `Import-Module PrinterExorcism` if needed.

## Install from a branch

The flag-free install is the usual choice. To pass options, download the
installer as a script block:

```powershell
$InstallerUrl = 'https://raw.githubusercontent.com/iop098321qwe/printer_exorcism/main/Install.ps1'
$Installer = [scriptblock]::Create((Invoke-RestMethod $InstallerUrl))
```

| `-Channel` | Installs from |
| --- | --- |
| `Stable` (default) | Latest published stable release. Lookup errors stop the install. |
| `main` | Current code on `main`. |
| `develop` | Current code on `develop`. |

For example, `& $Installer -Channel develop` installs the development
branch. Channel names are case-insensitive. Branch and stable builds share
the same module directory for a given scope.

## Choose an installation scope

| `-Scope` | Installs for |
| --- | --- |
| `Auto` (default) | Your account in a regular session; all users in an elevated session, with a current-user fallback if access is denied. |
| `CurrentUser` | Your account only, even in an elevated session. |
| `AllUsers` | All users; requires an elevated session. |

To choose a scope explicitly, use the `$Installer` script block above:

```powershell
& $Installer -Scope CurrentUser
& $Installer -Channel main -Scope CurrentUser
```

Run one of these examples. The first installs stable; the second installs
from `main`. For installation errors, see
[Troubleshooting](troubleshooting.md).
