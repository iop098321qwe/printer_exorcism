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
        Inventories printers and registry entries for the current user.
    .EXAMPLE
        Show-PrinterDiscovery
    #>
    [CmdletBinding()]
    param()

    $scriptPath = Join-Path $PSScriptRoot "Exorcist\Private\Discover-Printers.ps1"
    & $scriptPath
}
Export-ModuleMember -Function Show-PrinterDiscovery
