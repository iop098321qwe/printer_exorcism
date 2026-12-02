# Install PrinterExorcism

Use Windows PowerShell 5.1. Machine-wide cleanup, elevated retries, and
loading a profile hive that is not already mounted require administrator
rights.

## Latest stable release

```powershell
irm https://raw.githubusercontent.com/iop098321qwe/printer_exorcism/main/Install.ps1 | iex
```

This loads the installer from `main`. The installer downloads the latest
published stable release and imports the installed module.

## Install from a branch

Use `-Channel main` or `-Channel develop` to install directly from a branch:

```powershell
$InstallerUrl = 'https://raw.githubusercontent.com/iop098321qwe/printer_exorcism/main/Install.ps1'
$Installer = [scriptblock]::Create((Invoke-RestMethod $InstallerUrl))
& $Installer -Channel main
& $Installer -Channel develop
```

Run only the command for the branch you want. Branch builds install into the
same module directory as stable builds.

## Choose an installation scope

`Auto` is the default for all channels. It installs for the current user
from a regular session. From an elevated session, it tries `AllUsers` first
and falls back to `CurrentUser` if access is denied.

To choose a scope explicitly, use the `$Installer` script block above:

```powershell
& $Installer -Scope CurrentUser
& $Installer -Scope AllUsers
```

Use an elevated session for `AllUsers`. After installing, see the [command
guide](commands.md) for discovery and cleanup examples.
