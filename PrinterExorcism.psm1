enum LogVerbosity {
    Info = 0
    Warning = 1
    Critical = 2
    Debug = 3
}

$privatePath = Join-Path $PSScriptRoot 'Exorcist\Private'
$commonPath = Join-Path $PSScriptRoot 'Exorcist'

. (Join-Path $commonPath 'Common.ps1')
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
