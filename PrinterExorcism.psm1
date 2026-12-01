enum LogVerbosity {
    Info = 0
    Warning = 1
    Critical = 2
    Debug = 3
}

$privatePath = Join-Path $PSScriptRoot 'Exorcist\Private'
$commonPath = Join-Path $PSScriptRoot 'Exorcist'

. (Join-Path $privatePath 'Watch-PrinterExorcism.ps1')
. (Join-Path $commonPath 'Common.ps1')

Export-ModuleMember -Function Start-PrinterExorcismSession

function Invoke-PrinterExorcism {
    <#
    .SYNOPSIS
        Launches the structured printer cleanup process.

    .DESCRIPTION
        Starts the cleanup session and retries failed operations with
        elevation when required.

    .PARAMETER FullCleanup
        Requests full cleanup, including additional printer removal.

    .PARAMETER CompareGPO
        Compares connections against Group Policy so managed mappings can
        be preserved. Use this without FullCleanup for policy-aware removal.

    .PARAMETER Automated
        Stores cleanup logs and status under LOCALAPPDATA.

    .PARAMETER TargetUser
        Selects the Windows profile whose registry is cleaned.

    .PARAMETER Verbosity
        Sets the logging level for console and file output. Options are: Info, Warning, Critical, Debug.

    .EXAMPLE
        Invoke-PrinterExorcism -FullCleanup -Automated -Verbosity Debug

        Performs a full cleanup for the current user without prompts, logging at maximum verbosity.
    #>
    [CmdletBinding()]
    param(
        [switch]$FullCleanup,
        [switch]$CompareGPO,
        [switch]$Automated,
        [string]$TargetUser,
        [ValidateSet("Info", "Warning", "Critical", "Debug")]
        [string]$Verbosity = "Critical"
    )

    if (-not $FullCleanup -and -not $CompareGPO -and -not $Automated -and -not $TargetUser) {
        Write-Host "`nPrinterExorcism Module - CLI Usage" -ForegroundColor Cyan
        Write-Host "----------------------------------------"
        Write-Host "Available Flags:"
        Write-Host "  -FullCleanup    : Perform full cleanup on current or target user"
        Write-Host "  -CompareGPO     : Show printers not defined by GPO policy"
        Write-Host "  -Automated      : Perform actions without prompting"
        Write-Host "  -TargetUser     : Offline user hive to operate against"
        Write-Host "  -Verbosity      : Set log verbosity (Info, Warning, Critical, Debug)"
        Write-Host ""
        Write-Host "Examples:"
        Write-Host "  Invoke-PrinterExorcism -FullCleanup"
        Write-Host "  Invoke-PrinterExorcism -TargetUser 'jsmith' -Automated"
        Write-Host ""
        return
    }

    $verbosityLevel = [LogVerbosity]::$Verbosity
    $params = @{
        Verbosity = $verbosityLevel
    }
    if ($FullCleanup) { $params.FullCleanup = $true }
    if ($CompareGPO)  { $params.CompareGPO  = $true }
    if ($Automated)   { $params.Automated   = $true }
    if (-not [string]::IsNullOrWhiteSpace($TargetUser)) {
        $params.TargetUser = $TargetUser
    }

    return Start-PrinterExorcismSession @params
}

Export-ModuleMember -Function Invoke-PrinterExorcism

function Make-PrintersSuffer {
    <#
    .SYNOPSIS
        Runs printer cleanup with step-by-step console messages.

    .DESCRIPTION
        Wraps Invoke-PrinterExorcism. With no cleanup options, it runs full
        cleanup in automated mode.

    .PARAMETER FullCleanup
        Requests full printer cleanup.

    .PARAMETER CompareGPO
        Compares printer connections against Group Policy.

    .PARAMETER Automated
        Stores cleanup logs and status under LOCALAPPDATA.

    .PARAMETER TargetUser
        The username whose hive should be loaded and cleaned. If omitted, defaults to current user.

    .PARAMETER Verbosity
        Sets the logging level for console and file output. Options are: Info, Warning, Critical, Debug.

    .EXAMPLE
        Make-PrintersSuffer -FullCleanup -Automated -Verbosity Debug

        Runs full cleanup for the current user with debug logging.
    #>
    [CmdletBinding()]
    param(
        [switch]$FullCleanup,
        [switch]$CompareGPO,
        [switch]$Automated,
        [string]$TargetUser,
        [ValidateSet("Info", "Warning", "Critical", "Debug")]
        [string]$Verbosity = "Critical"
    )

    if (-not $PSBoundParameters.ContainsKey('FullCleanup') -and
        -not $PSBoundParameters.ContainsKey('CompareGPO') -and
        -not $PSBoundParameters.ContainsKey('Automated') -and
        -not $PSBoundParameters.ContainsKey('TargetUser')) {

        $FullCleanup = $true
        $Automated   = $true
        Write-Host "No flags? Defaulting to FULL AUTO-EXORCISM MODE." -ForegroundColor Red
        Start-Sleep -Milliseconds 600
    }

    Write-Host "`nBrewing holy water..."
    Start-Sleep -Milliseconds 500
    Write-Host "Reading the sacred Driver Uninstallation Scrolls..."
    Start-Sleep -Milliseconds 500
    Write-Host "Sharpening registry-cleaving axe..."
    Start-Sleep -Milliseconds 700
    Write-Host "Mounting the blessed USB of banishment..."
    Start-Sleep -Milliseconds 700
    Write-Host "`nInitiating exorcism protocol...`n" -ForegroundColor Yellow

    $invokeParams = @{
        Verbosity = $Verbosity
    }
    if ($FullCleanup) { $invokeParams.FullCleanup = $true }
    if ($CompareGPO)  { $invokeParams.CompareGPO  = $true }
    if ($Automated)   { $invokeParams.Automated   = $true }
    if (-not [string]::IsNullOrWhiteSpace($TargetUser)) {
        $invokeParams.TargetUser = $TargetUser
    }

    Invoke-PrinterExorcism @invokeParams
}
Export-ModuleMember -Function Make-PrintersSuffer

function Show-PrinterDiscovery {
    <#
    .SYNOPSIS
        Inventories printers and printer-related registry entries.

    .DESCRIPTION
        Displays printer mappings, policy connections, and potential ghost
        entries without removing printers.

    .PARAMETER TargetUser
        Selects a Windows profile. Omit to use the current user's profile.

    .PARAMETER JSON
        Also writes PrinterDiscovery.<username>.json to the temp directory.

    .EXAMPLE
        Show-PrinterDiscovery -TargetUser "jsmith" -JSON
    #>
    [CmdletBinding()]
    param (
        [string]$TargetUser,
        [switch]$JSON
    )

    $scriptPath = Join-Path $PSScriptRoot "Exorcist\Private\Discover-Printers.ps1"
    $args = @()
    if ($TargetUser) { $args += @("-TargetUser", $TargetUser) }
    if ($JSON)       { $args += "-JSON" }

    & $scriptPath @args
}
Export-ModuleMember -Function Show-PrinterDiscovery

function Invoke-PrinterDiscovery {
    <#
    .SYNOPSIS
        Runs Show-PrinterDiscovery with the supplied options.
    .PARAMETER TargetUser
        Selects the Windows profile to inspect.
    .PARAMETER JSON
        Also writes the discovery report to the temp directory.
    .EXAMPLE
        Invoke-PrinterDiscovery
    #>
    [CmdletBinding()]
    param(
        [string]$TargetUser,
        [switch]$JSON
    )

    Show-PrinterDiscovery @PSBoundParameters
}
Export-ModuleMember -Function Invoke-PrinterDiscovery

function Start-SystemWidePrinterCleanup {
    <#
    .SYNOPSIS
        Runs printer cleanup for each profile under C:\Users.

    .DESCRIPTION
        Runs full cleanup for profiles with an NTUSER.DAT registry hive,
        then performs a separate machine-wide pass. Run as Administrator.

    .PARAMETER Automated
        The command always runs its child cleanup passes in automated mode.

    .PARAMETER Verbosity
        Sets the logging level forwarded to each cleanup pass.

    .EXAMPLE
        Start-SystemWidePrinterCleanup -Verbosity Info
    #>
    [CmdletBinding()]
    param (
        [switch]$Automated,
        [string]$Verbosity = "Critical"
    )

    $Users = Get-ChildItem "C:\Users" -Directory |
        Where-Object { Test-Path "$($_.FullName)\NTUSER.DAT" }

    foreach ($user in $Users) {
        $Target = $user.Name
        Write-Host "`nRunning cleanup for user: $Target" -ForegroundColor Cyan
        $script = Join-Path $PSScriptRoot "Exorcist\Private\PrinterExorcist.ps1"
        $args = @(
            '-NoProfile',
            '-ExecutionPolicy', 'Bypass',
            '-File', "`"$script`"",
            '-TargetUser', "`"$Target`"",
            '-Automated',
            '-FullCleanup',
            '-Verbosity', $Verbosity
        )

        $process = Start-Process -FilePath powershell.exe `
                                 -ArgumentList $args `
                                 -NoNewWindow -Wait -PassThru
        if ($process.ExitCode -ne 0) {
            Write-Host "Cleanup failed for $Target (exit $($process.ExitCode))" -ForegroundColor Red
        }
    }

    Write-Host "`nPerforming HKLM and WMI printer cleanup..." -ForegroundColor Cyan
    $null = & "$PSScriptRoot\Exorcist\Private\PrinterExorcist.ps1" -Automated -FullCleanup -RetryOnly -Verbosity $Verbosity
}

Export-ModuleMember -Function Start-SystemWidePrinterCleanup
