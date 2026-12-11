<#
.SYNOPSIS
    Inventories printers and printer-related registry entries.
.DESCRIPTION
    Reports printer mappings, policy connections, and potential ghost entries
    without removing printers. Writes a JSON report when requested.
#>

param (
    [string]$TargetUser,
    [switch]$JSON
)

. "$PSScriptRoot\..\Common.ps1"

$LogPath = Join-Path $env:TEMP "PrinterDiscovery.log"
$ConsoleLevel = [LogVerbosity]::Info

function Write-PrinterLog {
    param (
        [string]$Message,
        [LogVerbosity]$Level = [LogVerbosity]::Info
    )
    Write-PrinterEvent -msg $Message -Level $Level.ToString() -LogPath $LogPath -Verbosity $ConsoleLevel
}

function Get-LoadedUserHiveRoot {
    param(
        [Parameter(Mandatory)]
        [string]$UserName
    )

    $profileList = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList"

    try {
        $profile = Get-ChildItem -Path $profileList -ErrorAction Stop |
            ForEach-Object {
                $props = Get-ItemProperty -Path $_.PSPath -Name ProfileImagePath -ErrorAction SilentlyContinue
                [pscustomobject]@{
                    Sid = $_.PSChildName
                    ProfileImagePath = $props.ProfileImagePath
                }
            } |
            Where-Object {
                $_.ProfileImagePath -and (Split-Path $_.ProfileImagePath -Leaf) -ieq $UserName
            } |
            Select-Object -First 1

        if ($profile) {
            $root = "Registry::HKEY_USERS\$($profile.Sid)"
            if (Test-Path $root) {
                return $root
            }
        }
    } catch {
        Write-PrinterLog "Failed to resolve loaded hive for ${UserName}: $_" Debug
    }

    return $null
}

$Mounted = $false
$CurrentUser = $env:USERNAME
if ($TargetUser -and $TargetUser -ne $CurrentUser) {
    $HivePath = "C:\Users\$TargetUser\NTUSER.DAT"
    $MountPoint = "HKU\TempHive_Discovery"
    $LoadedHiveRoot = Get-LoadedUserHiveRoot -UserName $TargetUser
    # Reuse an existing mount so discovery unloads only its own hive.
    if ($LoadedHiveRoot) {
        $Root = $LoadedHiveRoot
        Write-PrinterLog "Using already-loaded hive for discovery: $TargetUser"
    } else {
        try {
            reg load $MountPoint $HivePath | Out-Null
            if ($LASTEXITCODE -ne 0) {
                throw "reg load exited with code $LASTEXITCODE."
            }
            $Root = "Registry::HKEY_USERS\TempHive_Discovery"
            $Mounted = $true
            Write-PrinterLog "Loaded hive for discovery: $TargetUser"
        } catch {
            Write-PrinterLog "Failed to load user hive: $_" Critical
            return
        }
    }
} else {
    $Root = "HKCU:"
    $TargetUser = $env:USERNAME
}

$Discovery = [ordered]@{
    user = $TargetUser
    default_printer = $null
    registry_entries = @{}
    printers = @()
    timestamp = (Get-Date).ToString("s")
}

Write-Host "`nPrinter Discovery for: $TargetUser" -ForegroundColor Cyan

$paths = @(
    "Printers\Connections",
    "Printers\ConvertUserDevModesCount",
    "Printers\DevModePerUser",
    "Printers\DevModes2",
    "Printers\Defaults",
    "Printers\Settings",
    "Software\Microsoft\Windows NT\CurrentVersion\Devices",
    "Software\Microsoft\Windows NT\CurrentVersion\PrinterPorts",
    "Software\Policies\Microsoft\Windows NT\Printers\Connections",
    "Software\Policies\Microsoft\Windows NT\Printers\PushedConnections",
    "Software\Policies\Microsoft\Windows NT\Printers\PushedPrinterConnectionStore"
)

foreach ($sub in $paths) {
    $full = Join-Path $Root $sub
    if (Test-Path $full) {
        Write-Host "`n$sub" -ForegroundColor Yellow
        $entries = Get-ChildItem -Path $full | ForEach-Object {
            $_.PSChildName
            # RegistryKey handles prevent a loaded hive from being unloaded.
            $_.Close()
        }
        $entries | ForEach-Object { Write-Host "   - $_" }
        $Discovery.registry_entries[$sub] = $entries
    }
}

$machinePaths = @(
    @{
        Label = "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Print\Providers\Client Side Rendering Print Provider\Servers"
        Path = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Print\Providers\Client Side Rendering Print Provider\Servers"
    },
    @{
        Label = "HKLM\SOFTWARE\Wow6432Node\Microsoft\Windows NT\CurrentVersion\Print\Providers\Client Side Rendering Print Provider\Servers"
        Path = "HKLM:\SOFTWARE\Wow6432Node\Microsoft\Windows NT\CurrentVersion\Print\Providers\Client Side Rendering Print Provider\Servers"
    }
)

foreach ($machinePath in $machinePaths) {
    if (-not (Test-Path $machinePath.Path)) {
        continue
    }

    Write-Host "`n$($machinePath.Label)" -ForegroundColor Yellow
    $entries = @()
    foreach ($server in Get-ChildItem -Path $machinePath.Path -ErrorAction SilentlyContinue) {
        $printersPath = Join-Path -Path $server.PSPath -ChildPath "Printers"
        if (Test-Path $printersPath) {
            $entries += Get-ChildItem -Path $printersPath -ErrorAction SilentlyContinue | ForEach-Object {
                "\\$($server.PSChildName)\$($_.PSChildName)"
            }
        } else {
            $entries += $server.PSChildName
        }
    }

    $entries | ForEach-Object { Write-Host "   - $_" }
    $Discovery.registry_entries[$machinePath.Label] = $entries
}

$defaultKey = Join-Path $Root "Software\Microsoft\Windows NT\CurrentVersion\Windows"
try {
    if (Test-Path $defaultKey) {
        $defaultPrinter = (Get-ItemProperty -Path $defaultKey -Name "Device").Device.Split(",")[0]
        $Discovery.default_printer = $defaultPrinter
        Write-Host "`nDefault Printer: $defaultPrinter" -ForegroundColor Magenta
    }
} catch {
    Write-PrinterLog "Could not read default printer: $_" Warning
}

try {
    $Printers = Get-WmiObject -Class Win32_Printer
    Write-Host "`nWMI Printers:" -ForegroundColor Green
    foreach ($p in $Printers) {
        $printer = [ordered]@{
            name = $p.Name
            source = "WMI"
            is_default = ($p.Name -eq $Discovery.default_printer)
            ghost_candidate = ($p.Name -like "Copy*") -or ($p.Name -like "PPO*") -or ($p.Name -like "Front Desk*")
            gpo_linked = $false
        }

        if ($Discovery.registry_entries["Software\Policies\Microsoft\Windows NT\Printers\Connections"] -contains $p.Name) {
            $printer.gpo_linked = $true
        }

        $label = @()
        if ($printer.is_default) { $label += "Default" }
        if ($printer.gpo_linked) { $label += "GPO" }
        if ($printer.ghost_candidate) { $label += "Ghost printer candidate" }

        Write-Host "   - $($p.Name) [$($label -join ', ')]"
        $Discovery.printers += $printer
    }
} catch {
    Write-PrinterLog "Failed to get printers from WMI: $_" Warning
}

# Add printers that WMI did not already report.
try {
    $allPrinters = Get-Printer
    Write-Host "`nGet-Printer Results:" -ForegroundColor Blue
    foreach ($gp in $allPrinters) {
        $exists = $Discovery.printers | Where-Object { $_.name -eq $gp.Name }
        if (-not $exists) {
            $printer = [ordered]@{
                name = $gp.Name
                source = "Get-Printer"
                is_default = ($gp.Name -eq $Discovery.default_printer)
                ghost_candidate = ($gp.Name -like "Copy*") -or ($gp.Name -like "PPO*") -or ($gp.Name -like "Front Desk*")
                gpo_linked = $false
            }

            if ($Discovery.registry_entries["Software\Policies\Microsoft\Windows NT\Printers\Connections"] -contains $gp.Name) {
                $printer.gpo_linked = $true
            }

            $label = @()
            if ($printer.is_default) { $label += "Default" }
            if ($printer.gpo_linked) { $label += "GPO" }
            if ($printer.ghost_candidate) {
                $label += "Ghost printer candidate"
            }

            Write-Host "   - $($gp.Name) [$($label -join ', ')]"
            $Discovery.printers += $printer
        }
    }
} catch {
    Write-PrinterLog "Get-Printer failed: $_" Warning
}

if ($JSON) {
    $jsonOut = Join-Path $env:TEMP "PrinterDiscovery.$($TargetUser).json"
    $Discovery | ConvertTo-Json -Depth 5 | Set-Content -Path $jsonOut -Encoding UTF8
    Write-Host "`nDiscovery saved to: $jsonOut" -ForegroundColor Gray
}

if ($Mounted) {
    # Windows PowerShell's Registry provider can retain open hive handles
    # until its temporary RegistryKey objects are finalized.
    [GC]::Collect()
    [GC]::WaitForPendingFinalizers()
    reg unload $MountPoint | Out-Null
    if ($LASTEXITCODE -eq 0) {
        Write-Host "`nUnmounted user hive: $TargetUser" -ForegroundColor DarkGray
    } else {
        Write-PrinterLog "Failed to unload user hive: $TargetUser" Warning
    }
}
