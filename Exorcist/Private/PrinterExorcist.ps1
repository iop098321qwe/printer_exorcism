param(
    [switch]$CompareGPO,
    [string]$TargetUser,
    [string]$StatusPath,
    [string]$LogPath,
    [ValidateSet("Info", "Warning", "Critical", "Debug")]
    [string]$Verbosity = "Critical"

)

enum LogVerbosity {
    Info = 0
    Warning = 1
    Critical = 2
    Debug = 3
}

try {
    . "$PSScriptRoot\..\Common.ps1"
} catch {
    Write-Host "Failed to import Common.ps1 logging module: $_" -ForegroundColor Red
    return 100
}

$BuiltinPrinters = @(
    "Microsoft Print to PDF", "Microsoft XPS Document Writer",
    "Fax", "OneNote for Windows 10", "OneNote (Desktop)", "Adobe PDF"
)

if (-not $LogPath -or -not $StatusPath) {
    $OutputDir = [Environment]::GetFolderPath("Desktop")
    if (-not (Test-Path $OutputDir)) {
        $OutputDir = Join-Path $env:USERPROFILE "Documents"
    }

    if (-not $LogPath) {
        $LogPath = Join-Path $OutputDir "PrinterCleanup.log"
    }
    if (-not $StatusPath) {
        $StatusPath = Join-Path $OutputDir "PrinterCleanup.status.json"
    }
}

$OutputDirs = @($LogPath, $StatusPath) |
    Where-Object { $_ } |
    ForEach-Object { Split-Path $_ -Parent } |
    Sort-Object -Unique

foreach ($dir in $OutputDirs) {
    if ($dir -and -not (Test-Path $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
}

$ConsoleLevel = [LogVerbosity]::$Verbosity

function Log {
    param (
        [string]$Message,
        [LogVerbosity]$Level = [LogVerbosity]::Info
    )
    Log-PrinterEvent -msg $Message -Level $Level.ToString() -LogPath $LogPath -Verbosity $ConsoleLevel
}

function Is-Admin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltinRole]::Administrator)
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
        Log "Failed to resolve loaded hive for ${UserName}: $_" "Debug"
    }

    return $null
}

function Normalize-PrinterServerName {
    param(
        [string]$ServerName
    )

    if ([string]::IsNullOrWhiteSpace($ServerName)) {
        return $null
    }

    $normalized = $ServerName.Trim().TrimStart('\')
    if ($normalized -match '^(?<host>[^\.]+)\..+$') {
        $normalized = $Matches.host
    }

    return $normalized.ToLowerInvariant()
}

function Normalize-PrinterShareName {
    param(
        [string]$ShareName
    )

    if ([string]::IsNullOrWhiteSpace($ShareName)) {
        return $null
    }

    return $ShareName.Trim().ToLowerInvariant()
}

function Get-PrinterConnectionInfo {
    param(
        [string]$Name
    )

    if ([string]::IsNullOrWhiteSpace($Name)) {
        return $null
    }

    $value = $Name.Trim()
    $server = $null
    $share = $null

    if ($value -match '^\\\\(?<server>[^\\]+)\\(?<share>.+)$') {
        $server = $Matches.server
        $share = $Matches.share
    } elseif ($value -match '^,,(?<server>[^,]+),(?<share>.+)$') {
        $server = $Matches.server
        $share = $Matches.share
    } elseif ($value -match '^(?<share>.+?)\s+on\s+(?<server>.+)$') {
        $server = $Matches.server
        $share = $Matches.share
    }

    if (-not $server -or -not $share) {
        return $null
    }

    $serverShort = Normalize-PrinterServerName -ServerName $server
    $shareNormalized = Normalize-PrinterShareName -ShareName $share
    $canonicalKey = $null
    if ($serverShort -and $shareNormalized) {
        $canonicalKey = "$serverShort|$shareNormalized"
    }

    return [pscustomobject]@{
        RawName              = $Name
        Server               = $server.Trim()
        ServerShort          = $serverShort
        Share                = $share.Trim()
        ShareNormalized      = $shareNormalized
        CanonicalKey         = $canonicalKey
        PreferredDisplayName = "$($share.Trim()) on $($server.Trim())"
        PreferredPathName    = "\\$($server.Trim())\$($share.Trim())"
    }
}

function Get-GpoPrinterConnections {
    param(
        [string]$UserRegistryRoot = "HKCU:"
    )

    $paths = @(
        "$UserRegistryRoot\\Software\\Policies\\Microsoft\\Windows NT\\Printers\\Connections",
        "$UserRegistryRoot\\Software\\Policies\\Microsoft\\Windows NT\\Printers\\PushedConnections",
        "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\CurrentVersion\Print\Connections",
        "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\Printers\Connections"
    ) | Select-Object -Unique

    $results = @()
    foreach ($path in $paths) {
        if (-not (Test-Path $path)) {
            continue
        }

        foreach ($item in Get-ChildItem -Path $path -ErrorAction SilentlyContinue) {
            $info = Get-PrinterConnectionInfo -Name $item.PSChildName
            if ($info) {
                $results += $info
            }
        }
    }

    return $results
}

function New-PrinterKeySet {
    return New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
}

function Add-StatusItem {
    param(
        [string[]]$Items,
        [string]$Item
    )

    if ([string]::IsNullOrWhiteSpace($Item)) {
        return @($Items)
    }

    if (@($Items) -contains $Item) {
        return @($Items)
    }

    return @($Items + $Item)
}

function Get-WmiMethodReturnValue {
    param(
        $Result
    )

    if ($null -eq $Result) {
        return 0
    }

    if ($Result -is [int]) {
        return [int]$Result
    }

    if ($Result.PSObject.Properties.Name -contains 'ReturnValue') {
        return [int]$Result.ReturnValue
    }

    return 0
}

function Remove-PolicyPushedPrinterConnections {
    param(
        [string]$UserRegistryRoot = "HKCU:",
        [bool]$CompareGPO,
        [System.Collections.Generic.HashSet[string]]$AllowedGpoPrinterKeys
    )

    $pushedConnectionsPath = "$UserRegistryRoot\\Software\\Policies\\Microsoft\\Windows NT\\Printers\\PushedConnections"
    if (Test-Path $pushedConnectionsPath) {
        foreach ($item in Get-ChildItem -Path $pushedConnectionsPath -ErrorAction SilentlyContinue) {
            $info = Get-PrinterConnectionInfo -Name $item.PSChildName
            $keep = $false
            if ($CompareGPO -and $info -and $info.CanonicalKey) {
                $keep = $AllowedGpoPrinterKeys.Contains($info.CanonicalKey)
            }

            if ($keep) {
                Log "Keeping GPO-managed pushed printer connection: $($item.PSChildName)" "Debug"
                continue
            }

            try {
                Remove-Item -Path $item.PSPath -Recurse -Force -ErrorAction Stop
                Log "Removed pushed printer connection: $($item.PSChildName)" "Info"
            } catch {
                Log "Failed to remove pushed printer connection: $($item.PSChildName) - $_" "Warning"
            }
        }
    } else {
        Log "No pushed printer connections found at: $pushedConnectionsPath" "Debug"
    }

    $pushedStorePath = "$UserRegistryRoot\\Software\\Policies\\Microsoft\\Windows NT\\Printers\\PushedPrinterConnectionStore"
    if (-not (Test-Path $pushedStorePath)) {
        Log "No pushed printer connection store found at: $pushedStorePath" "Debug"
        return
    }

    if ($CompareGPO) {
        Log "Leaving pushed printer connection store intact during CompareGPO mode: $pushedStorePath" "Debug"
        return
    }

    try {
        Remove-Item -Path $pushedStorePath -Recurse -Force -ErrorAction Stop
        Log "Removed pushed printer connection store: $pushedStorePath" "Info"
    } catch {
        Log "Failed to remove pushed printer connection store: $pushedStorePath - $_" "Warning"
    }
}

function Write-StatusJson {
    param (
        [string[]]$Printers,
        [string[]]$Ghosts,
        [string[]]$CleanedPrinters,
        [string[]]$CleanedGhosts,
        [int]$Phase
    )

    $status = @{
        user             = $TargetUser
        elevated         = $IsAdmin
        phase            = $Phase
        failed_printers  = $Printers
        failed_ghosts    = $Ghosts
        cleaned_printers = $CleanedPrinters
        cleaned_ghosts   = $CleanedGhosts
        timestamp        = (Get-Date).ToString("s")
    }

    $json = $status | ConvertTo-Json -Depth 3
    $json | Set-Content -Path $StatusPath -Encoding UTF8
}

if (-not $TargetUser) {
    $TargetUser = $env:USERNAME
    Log "No -TargetUser supplied. Defaulting to current user: $TargetUser" "Info"
}

Log "Starting printer cleanup for user: $TargetUser" "Info"

$IsAdmin = Is-Admin
$CleanedPrinters = @()
$CleanedGhosts   = @()
$FailedPrinters = @()
$FailedGhosts = @()

$CurrentUser = $env:USERNAME
$UserHivePath = "C:\Users\$TargetUser\NTUSER.DAT"
$MountKey = "HKU\TempUserHive"
$HKCU = "HKCU:"
$MountedHive = $false

if ($TargetUser -and $TargetUser -ne $CurrentUser) {
    $LoadedHiveRoot = Get-LoadedUserHiveRoot -UserName $TargetUser
    if ($LoadedHiveRoot) {
        $HKCU = $LoadedHiveRoot
        Log "Using already-loaded registry hive for: $TargetUser" "Info"
    } else {
        $HKCU = "Registry::$MountKey"

        if (-not (Test-Path $HKCU)) {
            try {
                reg load $MountKey $UserHivePath | Out-Null
                $MountedHive = $true
                Log "Mounted user hive for: $TargetUser" "Info"
            } catch {
                Log "Failed to load user hive at ${UserHivePath}: $_" "Critical"
                exit 1
            }
        }
    }
} else {
    Log "Using live HKCU for current user: $TargetUser" "Info"
}

$GpoPrinterConnections = @()
$AllowedGpoPrinterKeys = New-PrinterKeySet
$PreferredGpoPrinterNames = New-PrinterKeySet
if ($CompareGPO) {
    $GpoPrinterConnections = Get-GpoPrinterConnections -UserRegistryRoot $HKCU
    foreach ($connection in $GpoPrinterConnections) {
        if ($connection.CanonicalKey) {
            $null = $AllowedGpoPrinterKeys.Add($connection.CanonicalKey)
        }
        if ($connection.PreferredDisplayName) {
            $null = $PreferredGpoPrinterNames.Add($connection.PreferredDisplayName)
        }
        if ($connection.PreferredPathName) {
            $null = $PreferredGpoPrinterNames.Add($connection.PreferredPathName)
        }
    }

    Log "Discovered $($AllowedGpoPrinterKeys.Count) GPO-managed printer connection(s)." "Info"
}

Log "Removing user-space printer registry entries..." "Info"
$ConnectionsKey = "$HKCU\\Printers\\Connections"
$UserRegPaths = @(
    "$HKCU\\Printers\\ConvertUserDevModesCount",
    "$HKCU\\Printers\\DevModePerUser",
    "$HKCU\\Printers\\DevModes2",
    "$HKCU\\Printers\\Defaults",
    "$HKCU\\Printers\\Settings",
    "$HKCU\\Software\\Microsoft\\Windows NT\\CurrentVersion\\Devices",
    "$HKCU\\Software\\Microsoft\\Windows NT\\CurrentVersion\\PrinterPorts"
)
foreach ($path in $UserRegPaths) {
    if (Test-Path $path) {
        try {
            Remove-Item -Path $path -Recurse -Force -ErrorAction Stop
            Log "Removed: $path" "Info"
        } catch {
            Log "Failed to remove ${path}: $_" "Warning"
        }
    } else {
        Log "No entry at: $path" "Debug"
    }
}

if ($CompareGPO) {
    $Active = @(Get-ChildItem -Path $ConnectionsKey -ErrorAction SilentlyContinue)
    foreach ($conn in $Active) {
        $info = Get-PrinterConnectionInfo -Name $conn.PSChildName
        $keep = $false
        if ($info -and $info.CanonicalKey) {
            $keep = $AllowedGpoPrinterKeys.Contains($info.CanonicalKey)
        }
        if ($keep) {
            Log "Keeping GPO-managed printer connection: $($conn.PSChildName)" "Debug"
            continue
        }
        try {
            Remove-Item -Path $conn.PSPath -Recurse -Force
            Log "Removed non-GPO printer connection: $($conn.PSChildName)" "Info"
        } catch {
            Log "Failed to remove non-GPO connection: $($conn.PSChildName)" "Warning"
        }
    }
} else {
    if (Test-Path $ConnectionsKey) {
        try {
            Remove-Item -Path $ConnectionsKey -Recurse -Force
            Log "Removed all printer connections" "Info"
        } catch {
            Log "Failed to remove connections: $_" "Warning"
        }
    } else {
        Log "No printer connections found" "Debug"
    }
}

Remove-PolicyPushedPrinterConnections -UserRegistryRoot $HKCU -CompareGPO:$CompareGPO -AllowedGpoPrinterKeys $AllowedGpoPrinterKeys

$DefaultKey = "$HKCU\\Software\\Microsoft\\Windows NT\\CurrentVersion\\Windows"
if (Test-Path $DefaultKey) {
    try {
        $defaultDevice = (Get-ItemProperty -Path $DefaultKey -Name "Device").Device
        $deviceName = $defaultDevice.Split(",")[0]
        $Printers = Get-WmiObject -Query "Select * from Win32_Printer"
        if ($BuiltinPrinters -notcontains $deviceName -and ($Printers.Name -notcontains $deviceName)) {
            Remove-ItemProperty -Path $DefaultKey -Name "Device"
            Log "Removed invalid default printer: $deviceName" "Info"
        } else {
            Log "Default printer is valid: $deviceName" "Debug"
        }
    } catch {
        Log "Could not inspect default printer setting: $_" "Warning"
    }
}

$Printers = Get-WmiObject -Query "Select * from Win32_Printer"
foreach ($printer in $Printers) {
    if ($BuiltinPrinters -notcontains $printer.Name) {
        $printerInfo = Get-PrinterConnectionInfo -Name $printer.Name
        $isGpoManagedPrinter = $false
        if ($CompareGPO -and $printerInfo -and $printerInfo.CanonicalKey) {
            $isGpoManagedPrinter = $AllowedGpoPrinterKeys.Contains($printerInfo.CanonicalKey)
        }

        if ($CompareGPO -and $isGpoManagedPrinter) {
            Log "Keeping GPO-managed printer: $($printer.Name)" "Debug"
            continue
        }
        try {
            $deleteResult = $printer.Delete()
            $deleteReturnValue = Get-WmiMethodReturnValue -Result $deleteResult
            if ($deleteReturnValue -eq 0) {
                Log "Removed printer: $($printer.Name)" "Info"
                $CleanedPrinters = Add-StatusItem $CleanedPrinters $printer.Name
            } else {
                Log "Failed to remove: $($printer.Name) - WMI returned $deleteReturnValue" "Warning"
                $FailedPrinters = Add-StatusItem $FailedPrinters $printer.Name
            }
        } catch {
            Log "Failed to remove: $($printer.Name)" "Warning"
            $FailedPrinters = Add-StatusItem $FailedPrinters $printer.Name
        }
    } else {
        Log "Keeping built-in printer: $($printer.Name)" "Debug"
    }
}

$CleanedPrinters = @($CleanedPrinters | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)
$FailedPrinters = @($FailedPrinters | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)
$CleanedGhosts = @($CleanedGhosts | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)
$FailedGhosts = @($FailedGhosts | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)

Write-StatusJson -Printers $FailedPrinters -Ghosts $FailedGhosts -CleanedPrinters $CleanedPrinters -CleanedGhosts $CleanedGhosts -Phase 1
# Leave hives that were already mounted in place.
if ($MountedHive) {
    try {
        reg unload $MountKey | Out-Null
        Log "Unmounted hive for $TargetUser" "Debug"
    } catch {
        Log "Failed to unload hive for ${TargetUser}: $_" "Warning"
    }
}

Log "Printer cleanup complete for user: $TargetUser" "Info"
