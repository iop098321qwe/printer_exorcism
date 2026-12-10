param(
    [switch]$FullCleanup,
    [switch]$CompareGPO,
    [switch]$Automated,
    [string]$RetryPrinters,
    [string]$RetryGhosts,
    [string]$TargetUser,
    [switch]$RetryOnly,
    [switch]$NoSelfElevation,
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
    if ($Automated) {
        # Use a local directory for unattended and redirected-profile sessions.
        $OutputDir = Join-Path $env:LOCALAPPDATA "PrinterExorcist"
        if (-not (Test-Path $OutputDir)) {
            New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
        }
    } else {
        $OutputDir = [Environment]::GetFolderPath("Desktop")
        if (-not (Test-Path $OutputDir)) {
            $OutputDir = Join-Path $env:USERPROFILE "Documents"
        }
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

function Write-PrinterLog {
    param (
        [string]$Message,
        [LogVerbosity]$Level = [LogVerbosity]::Info
    )
    Write-PrinterEvent -msg $Message -Level $Level.ToString() -LogPath $LogPath -Verbosity $ConsoleLevel
}

function Test-Administrator {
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
        Write-PrinterLog "Failed to resolve loaded hive for ${UserName}: $_" "Debug"
    }

    return $null
}

function Get-UserSid {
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
            return $profile.Sid
        }
    } catch {
        Write-PrinterLog "Failed to resolve SID for ${UserName}: $_" "Debug"
    }

    return $null
}

function ConvertTo-CanonicalPrinterServerName {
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

function ConvertTo-CanonicalPrinterShareName {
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

    $serverShort = ConvertTo-CanonicalPrinterServerName -ServerName $server
    $shareNormalized = ConvertTo-CanonicalPrinterShareName -ShareName $share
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

function New-PrinterCountMap {
    return New-Object 'System.Collections.Generic.Dictionary[string,int]' ([System.StringComparer]::OrdinalIgnoreCase)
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

function Remove-StatusItem {
    param(
        [string[]]$Items,
        [string]$Item
    )

    if ([string]::IsNullOrWhiteSpace($Item)) {
        return @($Items)
    }

    return @($Items | Where-Object { $_ -ne $Item })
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

function Test-PrinterStillPresent {
    param(
        [string]$Name
    )

    if ([string]::IsNullOrWhiteSpace($Name) -or $Name -eq "_DEFER_GHOST_CLEANUP_") {
        return $false
    }

    try {
        $printer = @(Get-Printer -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq $Name })
        if ($printer) {
            return $true
        }
    } catch {
        Write-PrinterLog "Get-Printer verification failed for ${Name}: $_" "Debug"
    }

    try {
        $escapedName = $Name.Replace('\', '\\').Replace("'", "''")
        $wmiPrinter = Get-WmiObject -Query "Select * from Win32_Printer Where Name = '$escapedName'" -ErrorAction SilentlyContinue
        return [bool]$wmiPrinter
    } catch {
        Write-PrinterLog "WMI verification failed for ${Name}: $_" "Debug"
    }

    return $false
}

function Update-PrinterRemovalStatus {
    foreach ($printerName in @($script:FailedPrinters)) {
        if (-not (Test-PrinterStillPresent -Name $printerName)) {
            $script:FailedPrinters = Remove-StatusItem $script:FailedPrinters $printerName
            $script:CleanedPrinters = Add-StatusItem $script:CleanedPrinters $printerName
            Write-PrinterLog "Verified removed after fallback cleanup: $printerName" "Info"
        }
    }
}

function Add-PrinterConnectionCandidate {
    param(
        [string]$Name
    )

    if (-not $script:ConnectionCleanupTargets -or [string]::IsNullOrWhiteSpace($Name)) {
        return
    }

    $info = Get-PrinterConnectionInfo -Name $Name
    if ($info -and $info.PreferredPathName) {
        $null = $script:ConnectionCleanupTargets.Add($info.PreferredPathName)
    }
}

function Add-PrinterConnectionCandidatesFromKeyPath {
    param(
        [string]$Path
    )

    if ([string]::IsNullOrWhiteSpace($Path) -or -not (Test-Path $Path)) {
        return
    }

    foreach ($item in Get-ChildItem -Path $Path -ErrorAction SilentlyContinue) {
        Add-PrinterConnectionCandidate -Name $item.PSChildName
    }
}

function Add-PrinterConnectionCandidatesFromNames {
    param(
        [string[]]$Names
    )

    foreach ($name in $Names) {
        Add-PrinterConnectionCandidate -Name $name
    }
}

function Add-PrinterConnectionCandidatesFromCsrServerRoot {
    param(
        [string]$Path
    )

    if ([string]::IsNullOrWhiteSpace($Path) -or -not (Test-Path $Path)) {
        return
    }

    foreach ($server in Get-ChildItem -Path $Path -ErrorAction SilentlyContinue) {
        $printersPath = Join-Path -Path $server.PSPath -ChildPath "Printers"
        if (-not (Test-Path $printersPath)) {
            continue
        }

        foreach ($printer in Get-ChildItem -Path $printersPath -ErrorAction SilentlyContinue) {
            Add-PrinterConnectionCandidate -Name "\\$($server.PSChildName)\$($printer.PSChildName)"
        }
    }
}

function Invoke-PrintUiPrinterConnectionRemoval {
    param(
        [string[]]$ConnectionNames,
        [switch]$PerMachine
    )

    $targets = @($ConnectionNames | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)
    if ($targets.Count -eq 0) {
        return
    }

    $modeSwitch = if ($PerMachine) { "/gd" } else { "/dn" }
    foreach ($connectionName in $targets) {
        $arguments = @(
            "printui.dll,PrintUIEntry",
            "/q",
            $modeSwitch,
            "/n$connectionName"
        )

        $output = & rundll32.exe @arguments 2>&1
        $exitCode = $LASTEXITCODE
        if ($null -eq $exitCode) {
            Write-PrinterLog "PrintUI cleanup ($modeSwitch) completed without reporting an exit code for $connectionName" "Debug"
        } elseif ($exitCode -eq 0) {
            Write-PrinterLog "Issued PrintUI cleanup ($modeSwitch) for $connectionName" "Info"
        } else {
            $message = if ($output) { ($output | Out-String).Trim() } else { "exit $exitCode" }
            Write-PrinterLog "PrintUI cleanup ($modeSwitch) reported for ${connectionName}: $message" "Warning"
        }
    }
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
            Add-PrinterConnectionCandidate -Name $item.PSChildName

            $info = Get-PrinterConnectionInfo -Name $item.PSChildName
            $keep = $false
            if ($CompareGPO -and $info -and $info.CanonicalKey) {
                $keep = $AllowedGpoPrinterKeys.Contains($info.CanonicalKey)
            }

            if ($keep) {
                Write-PrinterLog "Keeping GPO-managed pushed printer connection: $($item.PSChildName)" "Debug"
                continue
            }

            try {
                Remove-Item -Path $item.PSPath -Recurse -Force -ErrorAction Stop
                Write-PrinterLog "Removed pushed printer connection: $($item.PSChildName)" "Info"
            } catch {
                Write-PrinterLog "Failed to remove pushed printer connection: $($item.PSChildName) - $_" "Warning"
            }
        }
    } else {
        Write-PrinterLog "No pushed printer connections found at: $pushedConnectionsPath" "Debug"
    }

    $pushedStorePath = "$UserRegistryRoot\\Software\\Policies\\Microsoft\\Windows NT\\Printers\\PushedPrinterConnectionStore"
    if (-not (Test-Path $pushedStorePath)) {
        Write-PrinterLog "No pushed printer connection store found at: $pushedStorePath" "Debug"
        return
    }

    if ($CompareGPO) {
        Write-PrinterLog "Leaving pushed printer connection store intact during CompareGPO mode: $pushedStorePath" "Debug"
        return
    }

    try {
        Remove-Item -Path $pushedStorePath -Recurse -Force -ErrorAction Stop
        Write-PrinterLog "Removed pushed printer connection store: $pushedStorePath" "Info"
    } catch {
        Write-PrinterLog "Failed to remove pushed printer connection store: $pushedStorePath - $_" "Warning"
    }
}

function Remove-ClientSideRenderingConnections {
    param(
        [string]$UserSid,
        [bool]$CompareGPO,
        [System.Collections.Generic.HashSet[string]]$AllowedGpoPrinterKeys
    )

    if ([string]::IsNullOrWhiteSpace($UserSid)) {
        return
    }

    $csrConnectionsPath = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Print\Providers\Client Side Rendering Print Provider\$UserSid\Printers\Connections"
    if (-not (Test-Path $csrConnectionsPath)) {
        Write-PrinterLog "No Client Side Rendering connection cache found for SID $UserSid" "Debug"
        return
    }

    foreach ($connection in Get-ChildItem -Path $csrConnectionsPath -ErrorAction SilentlyContinue) {
        Add-PrinterConnectionCandidate -Name $connection.PSChildName

        $info = Get-PrinterConnectionInfo -Name $connection.PSChildName
        $keep = $false
        if ($CompareGPO -and $info -and $info.CanonicalKey) {
            $keep = $AllowedGpoPrinterKeys.Contains($info.CanonicalKey)
        }

        if ($keep) {
            Write-PrinterLog "Keeping GPO-managed CSR connection: $($connection.PSChildName)" "Debug"
            continue
        }

        try {
            Remove-Item -Path $connection.PSPath -Recurse -Force -ErrorAction Stop
            Write-PrinterLog "Removed CSR printer connection cache: $($connection.PSChildName)" "Info"
        } catch {
            Write-PrinterLog "Failed to remove CSR printer connection cache: $($connection.PSChildName) - $_" "Warning"
        }
    }
}

function Remove-ClientSideRenderingServerCaches {
    param(
        [bool]$CompareGPO,
        [System.Collections.Generic.HashSet[string]]$AllowedGpoPrinterKeys
    )

    $csrServerRoots = @(
        "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Print\Providers\Client Side Rendering Print Provider\Servers",
        "HKLM:\SOFTWARE\Wow6432Node\Microsoft\Windows NT\CurrentVersion\Print\Providers\Client Side Rendering Print Provider\Servers"
    ) | Select-Object -Unique

    foreach ($root in $csrServerRoots) {
        if (-not (Test-Path $root)) {
            Write-PrinterLog "No CSR server printer cache found at: $root" "Debug"
            continue
        }

        Add-PrinterConnectionCandidatesFromCsrServerRoot -Path $root

        foreach ($server in Get-ChildItem -Path $root -ErrorAction SilentlyContinue) {
            $serverPrintersPath = Join-Path -Path $server.PSPath -ChildPath "Printers"

            if (-not (Test-Path $serverPrintersPath)) {
                if (-not $CompareGPO) {
                    try {
                        Remove-Item -Path $server.PSPath -Recurse -Force -ErrorAction Stop
                        Write-PrinterLog "Removed CSR server cache: $($server.PSChildName)" "Info"
                    } catch {
                        Write-PrinterLog "Failed to remove CSR server cache: $($server.PSChildName) - $_" "Warning"
                    }
                }
                continue
            }

            foreach ($printer in Get-ChildItem -Path $serverPrintersPath -ErrorAction SilentlyContinue) {
                $connectionName = "\\$($server.PSChildName)\$($printer.PSChildName)"
                Add-PrinterConnectionCandidate -Name $connectionName

                $info = Get-PrinterConnectionInfo -Name $connectionName
                $keep = $false
                if ($CompareGPO -and $info -and $info.CanonicalKey) {
                    $keep = $AllowedGpoPrinterKeys.Contains($info.CanonicalKey)
                }

                if ($keep) {
                    Write-PrinterLog "Keeping GPO-managed CSR server printer cache: $connectionName" "Debug"
                    continue
                }

                try {
                    Remove-Item -Path $printer.PSPath -Recurse -Force -ErrorAction Stop
                    Write-PrinterLog "Removed CSR server printer cache: $connectionName" "Info"
                } catch {
                    Write-PrinterLog "Failed to remove CSR server printer cache: $connectionName - $_" "Warning"
                }
            }

            $remainingPrinters = @()
            if (Test-Path $serverPrintersPath) {
                $remainingPrinters = @(Get-ChildItem -Path $serverPrintersPath -ErrorAction SilentlyContinue)
            }

            if (-not $CompareGPO -or $remainingPrinters.Count -eq 0) {
                try {
                    Remove-Item -Path $server.PSPath -Recurse -Force -ErrorAction Stop
                    Write-PrinterLog "Removed empty CSR server cache: $($server.PSChildName)" "Info"
                } catch {
                    Write-PrinterLog "Failed to remove empty CSR server cache: $($server.PSChildName) - $_" "Warning"
                }
            }
        }
    }
}

function Remove-StalePrintEnumDevices {
    param(
        [string[]]$ActivePrinterNames,
        [string[]]$BuiltInPrinterNames
    )

    $printEnumPath = "HKLM:\SYSTEM\CurrentControlSet\Enum\SWD\PRINTENUM"
    if (-not (Test-Path $printEnumPath)) {
        Write-PrinterLog "No SWD\\PRINTENUM device cache found." "Debug"
        return
    }

    $activeNameSet = New-PrinterKeySet
    $activeCanonicalKeySet = New-PrinterKeySet
    $protectedPrintEnumNames = @(
        "Root Print Queue"
    )

    foreach ($printerName in $ActivePrinterNames) {
        if ([string]::IsNullOrWhiteSpace($printerName)) {
            continue
        }

        $null = $activeNameSet.Add($printerName)
        $info = Get-PrinterConnectionInfo -Name $printerName
        if ($info -and $info.CanonicalKey) {
            $null = $activeCanonicalKeySet.Add($info.CanonicalKey)
            if ($info.PreferredDisplayName) {
                $null = $activeNameSet.Add($info.PreferredDisplayName)
            }
            if ($info.PreferredPathName) {
                $null = $activeNameSet.Add($info.PreferredPathName)
            }
        }
    }

    $removedAny = $false

    foreach ($device in Get-ChildItem -Path $printEnumPath -ErrorAction SilentlyContinue) {
        $props = Get-ItemProperty -Path $device.PSPath -ErrorAction SilentlyContinue
        $friendlyName = $props.FriendlyName
        if ([string]::IsNullOrWhiteSpace($friendlyName)) {
            continue
        }

        if ($BuiltInPrinterNames -contains $friendlyName) {
            continue
        }

        if ($protectedPrintEnumNames -contains $friendlyName -or $device.PSChildName -ieq "PrintQueues") {
            Write-PrinterLog "Keeping protected PRINTENUM device: $friendlyName" "Debug"
            continue
        }

        Add-PrinterConnectionCandidate -Name $friendlyName

        $deviceInfo = Get-PrinterConnectionInfo -Name $friendlyName
        $isActive = $activeNameSet.Contains($friendlyName)
        if (-not $isActive -and $deviceInfo -and $deviceInfo.CanonicalKey) {
            $isActive = $activeCanonicalKeySet.Contains($deviceInfo.CanonicalKey)
        }

        if ($isActive) {
            Write-PrinterLog "Keeping active PRINTENUM device: $friendlyName" "Debug"
            continue
        }

        $instanceId = "SWD\PRINTENUM\$($device.PSChildName)"
        $output = & pnputil.exe /remove-device $instanceId /force 2>&1
        $exitCode = $LASTEXITCODE

        if ($exitCode -eq 0 -or $exitCode -eq 3010) {
            Write-PrinterLog "Removed stale PRINTENUM device: $friendlyName ($instanceId)" "Info"
            $script:CleanedGhosts = Add-StatusItem $script:CleanedGhosts $friendlyName
            $script:FailedGhosts = Remove-StatusItem $script:FailedGhosts $friendlyName
            $removedAny = $true
            if ($exitCode -eq 3010) {
                Write-PrinterLog "PRINTENUM device removal requested reboot: $friendlyName" "Warning"
            }
        } else {
            $message = if ($output) { ($output | Out-String).Trim() } else { "exit $exitCode" }
            Write-PrinterLog "Failed to remove stale PRINTENUM device: $friendlyName ($instanceId) - $message" "Warning"
            $script:FailedGhosts = Add-StatusItem $script:FailedGhosts $friendlyName
        }
    }

    if ($removedAny) {
        $scanOutput = & pnputil.exe /scan-devices 2>&1
        $scanExitCode = $LASTEXITCODE
        if ($scanExitCode -eq 0) {
            Write-PrinterLog "Triggered device rescan after PRINTENUM cleanup." "Info"
        } else {
            $message = if ($scanOutput) { ($scanOutput | Out-String).Trim() } else { "exit $scanExitCode" }
            Write-PrinterLog "Device rescan after PRINTENUM cleanup reported: $message" "Warning"
        }
    }
}

function Remove-HKLMPrinterConnections {
    Write-PrinterLog "Clearing HKLM printer connection GUIDs..." "Info"

    $regBase = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Print\Connections"
    if (Test-Path $regBase) {
        Get-ChildItem -Path $regBase | ForEach-Object {
            Write-PrinterLog "Removing: $($_.Name)" "Info"
            Remove-Item -Path $_.PsPath -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    # Remove entries that also appear as named ghosts in the spooler registry.
    Get-ChildItem "HKLM:\SYSTEM\CurrentControlSet\Control\Print\Printers" |
        Where-Object { $_.PSChildName -match "Copy|PPO|Front" } |
        ForEach-Object {
            Write-PrinterLog "Removing ghost printer: $($_.PSChildName)" "Info"
            Remove-Item -Path $_.PsPath -Recurse -Force -ErrorAction SilentlyContinue
        }

    Write-PrinterLog "Restarting Print Spooler..." "Info"
    Restart-Service spooler -Force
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
    Write-PrinterLog "No -TargetUser supplied. Defaulting to current user: $TargetUser" "Info"
}

Write-PrinterLog "Starting printer cleanup for user: $TargetUser" "Info"

$IsAdmin = Test-Administrator
$CleanedPrinters = @()
$CleanedGhosts   = @()
$FailedPrinters = @()
$FailedGhosts = @()
$script:ConnectionCleanupTargets = New-PrinterKeySet

$CurrentUser = $env:USERNAME
$UserHivePath = "C:\Users\$TargetUser\NTUSER.DAT"
$MountKey = "HKU\TempUserHive"
$HKCU = "HKCU:"
$MountedHive = $false
$CanRunPerUserPrintUiCleanup = $TargetUser -eq $CurrentUser

if ($TargetUser -and $TargetUser -ne $CurrentUser) {
    $LoadedHiveRoot = Get-LoadedUserHiveRoot -UserName $TargetUser
    if ($LoadedHiveRoot) {
        $HKCU = $LoadedHiveRoot
        Write-PrinterLog "Using already-loaded registry hive for: $TargetUser" "Info"
    } else {
        $HKCU = "Registry::$MountKey"

        if (-not (Test-Path $HKCU)) {
            try {
                reg load $MountKey $UserHivePath | Out-Null
                $MountedHive = $true
                Write-PrinterLog "Mounted user hive for: $TargetUser" "Info"
            } catch {
                Write-PrinterLog "Failed to load user hive at ${UserHivePath}: $_" "Critical"
                exit 1
            }
        }
    }
} else {
    Write-PrinterLog "Using live HKCU for current user: $TargetUser" "Info"
}

$GpoPrinterConnections = @()
$AllowedGpoPrinterKeys = New-PrinterKeySet
$PreferredGpoPrinterNames = New-PrinterKeySet
$TargetUserSid = Get-UserSid -UserName $TargetUser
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

    Write-PrinterLog "Discovered $($AllowedGpoPrinterKeys.Count) GPO-managed printer connection(s)." "Info"
}

if (-not $RetryOnly) {
    Write-PrinterLog "Removing user-space printer registry entries..." "Info"
    $ConnectionsKey = "$HKCU\\Printers\\Connections"
    $UserPolicyPrinterPaths = @(
        "$HKCU\\Software\\Policies\\Microsoft\\Windows NT\\Printers\\PushedConnections",
        "$HKCU\\Software\\Policies\\Microsoft\\Windows NT\\Printers\\PushedPrinterConnectionStore"
    )

    Add-PrinterConnectionCandidatesFromKeyPath -Path $ConnectionsKey
    foreach ($policyPath in $UserPolicyPrinterPaths) {
        Add-PrinterConnectionCandidatesFromKeyPath -Path $policyPath
    }

    if ($CanRunPerUserPrintUiCleanup) {
        Invoke-PrintUiPrinterConnectionRemoval -ConnectionNames @($script:ConnectionCleanupTargets)
    }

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
                Write-PrinterLog "Removed: $path" "Info"
            } catch {
                Write-PrinterLog "Failed to remove ${path}: $_" "Warning"
            }
        } else {
            Write-PrinterLog "No entry at: $path" "Debug"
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
                Write-PrinterLog "Keeping GPO-managed printer connection: $($conn.PSChildName)" "Debug"
                continue
            }
            try {
                Remove-Item -Path $conn.PSPath -Recurse -Force
                Write-PrinterLog "Removed non-GPO printer connection: $($conn.PSChildName)" "Info"
            } catch {
                Write-PrinterLog "Failed to remove non-GPO connection: $($conn.PSChildName)" "Warning"
            }
        }
    } else {
        if (Test-Path $ConnectionsKey) {
            try {
                Remove-Item -Path $ConnectionsKey -Recurse -Force
                Write-PrinterLog "Removed all printer connections" "Info"
            } catch {
                Write-PrinterLog "Failed to remove connections: $_" "Warning"
            }
        } else {
            Write-PrinterLog "No printer connections found" "Debug"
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
                Write-PrinterLog "Removed invalid default printer: $deviceName" "Info"
            } else {
                Write-PrinterLog "Default printer is valid: $deviceName" "Debug"
            }
        } catch {
            Write-PrinterLog "Could not inspect default printer setting: $_" "Warning"
        }
    }
}

$Printers = Get-WmiObject -Query "Select * from Win32_Printer"
foreach ($printer in $Printers) {
    if ($BuiltinPrinters -notcontains $printer.Name) {
        Add-PrinterConnectionCandidate -Name $printer.Name

        $printerInfo = Get-PrinterConnectionInfo -Name $printer.Name
        $isGpoManagedPrinter = $false
        if ($CompareGPO -and $printerInfo -and $printerInfo.CanonicalKey) {
            $isGpoManagedPrinter = $AllowedGpoPrinterKeys.Contains($printerInfo.CanonicalKey)
        }

        if ($RetryOnly) {
            if ($RetryPrinters -and ($RetryPrinters -split "\|") -contains $printer.Name) {
                try {
                    $deleteResult = $printer.Delete()
                    $deleteReturnValue = Get-WmiMethodReturnValue -Result $deleteResult
                    if ($deleteReturnValue -eq 0) {
                        Write-PrinterLog "Retried and removed: $($printer.Name)" "Info"
                        $CleanedPrinters = Add-StatusItem $CleanedPrinters $printer.Name
                    } else {
                        Write-PrinterLog "Still failed to remove: $($printer.Name) - WMI returned $deleteReturnValue" "Critical"
                        $FailedPrinters = Add-StatusItem $FailedPrinters $printer.Name
                    }
                } catch {
                    Write-PrinterLog "Still failed to remove: $($printer.Name)" "Critical"
                    $FailedPrinters = Add-StatusItem $FailedPrinters $printer.Name
                }
            }
        } else {
            if ($CompareGPO -and $isGpoManagedPrinter) {
                Write-PrinterLog "Keeping GPO-managed printer: $($printer.Name)" "Debug"
                continue
            }
            try {
                $deleteResult = $printer.Delete()
                $deleteReturnValue = Get-WmiMethodReturnValue -Result $deleteResult
                if ($deleteReturnValue -eq 0) {
                    Write-PrinterLog "Removed printer: $($printer.Name)" "Info"
                    $CleanedPrinters = Add-StatusItem $CleanedPrinters $printer.Name
                } else {
                    Write-PrinterLog "Failed to remove: $($printer.Name) - WMI returned $deleteReturnValue" "Warning"
                    $FailedPrinters = Add-StatusItem $FailedPrinters $printer.Name
                }
            } catch {
                Write-PrinterLog "Failed to remove: $($printer.Name)" "Warning"
                $FailedPrinters = Add-StatusItem $FailedPrinters $printer.Name
            }
        }
    } elseif (-not $RetryOnly) {
        Write-PrinterLog "Keeping built-in printer: $($printer.Name)" "Debug"
    }
}

# Mark ghost detection for the elevated pass when running without admin rights.
if (-not $RetryOnly -and -not $IsAdmin) {
    $FailedGhosts = Add-StatusItem $FailedGhosts "_DEFER_GHOST_CLEANUP_"
    Write-PrinterLog "Skipped ghost detection: elevation required. Scheduling retry..." "Warning"
}

if ($IsAdmin -or $RetryOnly) {
    try {
        Write-Verbose "Enumerating printers via Get-Printer..."
        $AllPrinters = Get-Printer -ErrorAction Stop
    }
    catch {
        Write-PrinterLog "Could not run Get-Printer: $($_.Exception.Message)" "Warning"
        $AllPrinters = @()
    }

    Add-PrinterConnectionCandidatesFromNames -Names @($AllPrinters | Select-Object -ExpandProperty Name)
    Remove-ClientSideRenderingConnections -UserSid $TargetUserSid -CompareGPO:$CompareGPO -AllowedGpoPrinterKeys $AllowedGpoPrinterKeys
    Remove-ClientSideRenderingServerCaches -CompareGPO:$CompareGPO -AllowedGpoPrinterKeys $AllowedGpoPrinterKeys

    $GhostPatterns = @(
        'Copy*',
        'PPO*',
        'Front Desk Main*'
    )
    # Count alternate spellings of the same server/share as one connection.
    $CanonicalCounts = New-PrinterCountMap
    foreach ($printer in $AllPrinters) {
        $info = Get-PrinterConnectionInfo -Name $printer.Name
        if ($info -and $info.CanonicalKey) {
            if ($CanonicalCounts.ContainsKey($info.CanonicalKey)) {
                $CanonicalCounts[$info.CanonicalKey] += 1
            } else {
                $CanonicalCounts[$info.CanonicalKey] = 1
            }
        }
    }

    $FoundGhosts = @()
    foreach ($printer in $AllPrinters) {
        if ($BuiltinPrinters -contains $printer.Name) {
            continue
        }

        $printerInfo = Get-PrinterConnectionInfo -Name $printer.Name
        $isPatternGhost = $false
        foreach ($pattern in $GhostPatterns) {
            if ($printer.Name -like $pattern) {
                $isPatternGhost = $true
                break
            }
        }

        $isDuplicateConnection = $false
        if ($printerInfo -and $printerInfo.CanonicalKey -and $CanonicalCounts.ContainsKey($printerInfo.CanonicalKey)) {
            $isDuplicateConnection = $CanonicalCounts[$printerInfo.CanonicalKey] -gt 1
        }

        $isPreferredGpoName = $false
        if ($CompareGPO -and $PreferredGpoPrinterNames.Count -gt 0) {
            $isPreferredGpoName = $PreferredGpoPrinterNames.Contains($printer.Name)
        }

        $isGpoManagedPrinter = $false
        if ($CompareGPO -and $printerInfo -and $printerInfo.CanonicalKey) {
            $isGpoManagedPrinter = $AllowedGpoPrinterKeys.Contains($printerInfo.CanonicalKey)
        }

        $shouldRemove = $false
        if ($FullCleanup) {
            $shouldRemove = $true
        } elseif ($CompareGPO) {
            $shouldRemove = (-not $isGpoManagedPrinter) -or ($isDuplicateConnection -and -not $isPreferredGpoName)
        } else {
            $shouldRemove = $isPatternGhost -or $isDuplicateConnection
        }

        if ($shouldRemove) {
            $FoundGhosts += $printer
        }
    }

    $FoundGhosts = $FoundGhosts | Sort-Object Name -Unique

    if ($FoundGhosts.Count -gt 0) {
        foreach ($ghost in $FoundGhosts) {
            $trackAsPrinterCleanup = [bool]$FullCleanup
            try {
                Remove-Printer -Name $ghost.Name -ErrorAction Stop
                Write-PrinterLog "Removed printer via Remove-Printer: $($ghost.Name)" "Info"
                if ($trackAsPrinterCleanup) {
                    $CleanedPrinters = Add-StatusItem $CleanedPrinters $ghost.Name
                    $FailedPrinters = Remove-StatusItem $FailedPrinters $ghost.Name
                } else {
                    $CleanedGhosts = Add-StatusItem $CleanedGhosts $ghost.Name
                    $FailedGhosts = Remove-StatusItem $FailedGhosts $ghost.Name
                }
            }
            catch {
                Write-PrinterLog "Remove-Printer reported for $($ghost.Name): $_" "Warning"
                Invoke-PrintUiPrinterConnectionRemoval -ConnectionNames @($ghost.Name)
                if ($IsAdmin) {
                    Invoke-PrintUiPrinterConnectionRemoval -ConnectionNames @($ghost.Name) -PerMachine
                }

                if (Test-PrinterStillPresent -Name $ghost.Name) {
                    Write-PrinterLog "Failed to remove printer after fallbacks: $($ghost.Name)" "Critical"
                    if ($trackAsPrinterCleanup) {
                        $FailedPrinters = Add-StatusItem $FailedPrinters $ghost.Name
                    } else {
                        $FailedGhosts = Add-StatusItem $FailedGhosts $ghost.Name
                    }
                } else {
                    Write-PrinterLog "Removed printer via fallback cleanup: $($ghost.Name)" "Info"
                    if ($trackAsPrinterCleanup) {
                        $CleanedPrinters = Add-StatusItem $CleanedPrinters $ghost.Name
                        $FailedPrinters = Remove-StatusItem $FailedPrinters $ghost.Name
                    } else {
                        $CleanedGhosts = Add-StatusItem $CleanedGhosts $ghost.Name
                        $FailedGhosts = Remove-StatusItem $FailedGhosts $ghost.Name
                    }
                }
            }
        }
    }
    else {
        Write-PrinterLog "No removable printer connections detected by Get-Printer." "Info"
    }

    try {
        $ActivePrinterNames = @(Get-Printer -ErrorAction Stop | Select-Object -ExpandProperty Name)
    } catch {
        Write-PrinterLog "Could not refresh printer list before PRINTENUM cleanup: $($_.Exception.Message)" "Warning"
        $ActivePrinterNames = @($AllPrinters | Select-Object -ExpandProperty Name)
    }
    Remove-StalePrintEnumDevices -ActivePrinterNames $ActivePrinterNames -BuiltInPrinterNames $BuiltinPrinters

    $regPath = "HKLM:\SYSTEM\CurrentControlSet\Control\Print\Printers"
    try {
        $RegChildren = Get-ChildItem $regPath -ErrorAction Stop
    }
    catch {
        Write-PrinterLog "Could not enumerate HKLM prn registry hive: $($_.Exception.Message)" "Warning"
        $RegChildren = @()
    }

    $RegGhosts = $RegChildren | Where-Object {
        $_.PSChildName -like 'Copy*' -or
        $_.PSChildName -like 'PPO*'  -or
        $_.PSChildName -like 'Front Desk Main*'
    }

    if ($RegGhosts.Count -gt 0) {
        foreach ($r in $RegGhosts) {
            $keyPath = "$regPath\$($r.PSChildName)"
            try {
                Remove-Item -Path $keyPath -Recurse -Force -ErrorAction Stop
                Write-PrinterLog "Removed registry ghost key: $($r.PSChildName)" "Info"
                $CleanedGhosts = Add-StatusItem $CleanedGhosts $r.PSChildName
                $FailedGhosts = Remove-StatusItem $FailedGhosts $r.PSChildName
            }
            catch {
                Write-PrinterLog "Failed to remove registry ghost key: $($r.PSChildName) - $_" "Critical"
                $FailedGhosts = Add-StatusItem $FailedGhosts $r.PSChildName
            }
        }
    }
    elseif ($FoundGhosts.Count -eq 0) {
        Write-PrinterLog "No registry-based ghost keys found." "Debug"
    }

    if ($IsAdmin) {
        Invoke-PrintUiPrinterConnectionRemoval -ConnectionNames @($script:ConnectionCleanupTargets) -PerMachine
    }
}

if ($IsAdmin) {
    Remove-HKLMPrinterConnections
}

Update-PrinterRemovalStatus

$CleanedPrinters = @($CleanedPrinters | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)
$FailedPrinters = @($FailedPrinters | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)
$CleanedGhosts = @($CleanedGhosts | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)
$FailedGhosts = @($FailedGhosts | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)

$phaseNum = if ($RetryOnly) { 2 } else { 1 }
Write-StatusJson -Printers $FailedPrinters -Ghosts $FailedGhosts -CleanedPrinters $CleanedPrinters -CleanedGhosts $CleanedGhosts -Phase $phaseNum

# The session watcher passes NoSelfElevation to own the retry itself.
if (-not $NoSelfElevation -and -not $RetryOnly -and ($FailedPrinters -or $FailedGhosts)) {
    $scriptPath = $MyInvocation.MyCommand.Definition
    $printerArg = ($FailedPrinters -join '|')
    $ghostArg   = ($FailedGhosts   -join '|')

    $argsList   = @(
        '-NoProfile',
        '-ExecutionPolicy', 'Bypass',
        '-File',           "`"$scriptPath`"",
        '-RetryOnly',
        '-RetryPrinters',  "`"$printerArg`"",
        '-RetryGhosts',    "`"$ghostArg`""
    )

    Write-PrinterLog "Some cleanup failed. Relaunching with elevation to retry targeted steps..." "Warning"
    Write-PrinterLog "Elevation Command: powershell.exe $($argsList -join ' ')" "Debug"

    $p = Start-Process -FilePath powershell.exe `
                       -ArgumentList $argsList `
                       -Verb RunAs -WindowStyle Hidden `
                       -PassThru -Wait

    if ($p.ExitCode -ne 0) {
        Write-PrinterLog "Elevated run cancelled or failed (exit $($p.ExitCode))." "Critical"
    }
    exit
}


# Leave hives that were already mounted in place.
if ($MountedHive) {
    try {
        reg unload $MountKey | Out-Null
        Write-PrinterLog "Unmounted hive for $TargetUser" "Debug"
    } catch {
        Write-PrinterLog "Failed to unload hive for ${TargetUser}: $_" "Warning"
    }
}

Write-PrinterLog "Printer cleanup complete for user: $TargetUser" "Info"
