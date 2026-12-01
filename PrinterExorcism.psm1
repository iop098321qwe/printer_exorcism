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

    .PARAMETER TargetUser
        Selects the Windows profile whose registry is cleaned.

    .PARAMETER Verbosity
        Sets the logging level for console and file output. Options are: Info, Warning, Critical, Debug.

    .EXAMPLE
        Invoke-PrinterExorcism -FullCleanup -Verbosity Debug

        Performs a full cleanup for the current user without prompts, logging at maximum verbosity.
    #>
    [CmdletBinding()]
    param(
        [switch]$FullCleanup,
        [switch]$CompareGPO,
        [string]$TargetUser,
        [ValidateSet("Info", "Warning", "Critical", "Debug")]
        [string]$Verbosity = "Critical"
    )

    if (-not $FullCleanup -and -not $CompareGPO -and -not $TargetUser) {
        Write-Host "`nPrinterExorcism Module - CLI Usage" -ForegroundColor Cyan
        Write-Host "----------------------------------------"
        Write-Host "Available Flags:"
        Write-Host "  -FullCleanup    : Perform full cleanup on current or target user"
        Write-Host "  -CompareGPO     : Show printers not defined by GPO policy"
        Write-Host "  -TargetUser     : Offline user hive to operate against"
        Write-Host "  -Verbosity      : Set log verbosity (Info, Warning, Critical, Debug)"
        Write-Host ""
        Write-Host "Examples:"
        Write-Host "  Invoke-PrinterExorcism -FullCleanup"
        Write-Host "  Invoke-PrinterExorcism -TargetUser 'jsmith' -Automated"
        Write-Host "  Invoke-PrinterExorcism -TargetUser 'jsmith'"
        return
    }

    $verbosityLevel = [LogVerbosity]::$Verbosity
    $params = @{
        Verbosity = $verbosityLevel
    }
    if ($FullCleanup) { $params.FullCleanup = $true }
    if ($CompareGPO)  { $params.CompareGPO  = $true }
    if (-not [string]::IsNullOrWhiteSpace($TargetUser)) {
        $params.TargetUser = $TargetUser
    }

    return Start-PrinterExorcismSession @params
}

Export-ModuleMember -Function Invoke-PrinterExorcism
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
