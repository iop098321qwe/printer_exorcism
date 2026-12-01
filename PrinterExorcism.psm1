enum LogVerbosity {
    Info = 0
    Warning = 1
    Critical = 2
    Debug = 3
}

$privatePath = Join-Path $PSScriptRoot 'Exorcist\Private'
$commonPath = Join-Path $PSScriptRoot 'Exorcist'

. (Join-Path $commonPath 'Common.ps1')

function Invoke-PrinterExorcism {
    <#
    .SYNOPSIS
        Removes printer mappings and stale settings.
    .EXAMPLE
        Invoke-PrinterExorcism -FullCleanup
    #>
    [CmdletBinding()]
    param(
        [switch]$FullCleanup,
        [switch]$CompareGPO,
        [string]$TargetUser,
        [ValidateSet("Info", "Warning", "Critical", "Debug")]
        [string]$Verbosity = "Critical"
    )

    if (-not ($FullCleanup -or $CompareGPO -or $TargetUser)) {
        Get-Help Invoke-PrinterExorcism -Examples
        return
    }

    $scriptPath = Join-Path $PSScriptRoot "Exorcist\Private\PrinterExorcist.ps1"
    $cleanupArgs = @('-Verbosity', $Verbosity)
    if ($FullCleanup) { $cleanupArgs += '-FullCleanup' }
    if ($CompareGPO) { $cleanupArgs += '-CompareGPO' }
    if ($TargetUser) { $cleanupArgs += @('-TargetUser', $TargetUser) }
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $scriptPath @cleanupArgs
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
