function Write-PrinterEvent {
    param (
        [string]$msg,
        [string]$Level = "Info",  # Info, Warning, Critical, Debug
        [string]$LogPath,
        [int]$Verbosity = 2       # default = Critical
    )

    $levelMap = @{
        "Info"     = 0
        "Warning"  = 1
        "Critical" = 2
        "Debug"    = 3
    }

    $msgLevel = $levelMap[$Level]
    $timestamp = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    $entry = "$timestamp [$Level] $msg"

    if ($msgLevel -le 2 -or $Verbosity -ge 3) {
        $entry | Add-Content -Path $LogPath
    }

    # Debug bypasses the usual console-level filter.
    $writeToConsole = $false
    if ($Verbosity -ge 3) {
        $writeToConsole = $true
    } elseif ($Level -ne "Debug" -and $msgLevel -ge $Verbosity) {
        $writeToConsole = $true
    }

    if ($writeToConsole) {
        switch ($Level) {
            "Info"     { Write-Host $msg -ForegroundColor Gray }
            "Warning"  { Write-Warning $msg }
            "Critical" { Write-Host $msg -ForegroundColor Red }
            "Debug"    { Write-Host "[DEBUG] $msg" -ForegroundColor DarkGray }
        }
    }
}
