<#
.SYNOPSIS
    Installs PrinterExorcism from the latest published stable release.
.PARAMETER Channel
    Selects Stable, main, or develop. Stable is the default.
.PARAMETER Scope
    Selects CurrentUser, AllUsers, or Auto. Auto prefers AllUsers in an
    elevated session and falls back to CurrentUser if access is denied.
#>

[CmdletBinding()]
param(
    [ValidateSet('Auto', 'AllUsers', 'CurrentUser')]
    [string]$Scope = 'Auto',

    [ValidateSet('Stable', 'main', 'develop')]
    [string]$Channel = 'Stable'
)

$ErrorActionPreference = 'Stop'

if ($Host.Name -eq 'ConsoleHost' -and [Console]::OutputEncoding.CodePage -ne 65001) {
    try {
        chcp 65001 > $null
        [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
    } catch {
        Write-Warning "$([char]0x26A0)$([char]0xFE0F)  Could not switch console to UTF-8: $_"
    }
}

$repository  = 'iop098321qwe/printer_exorcism'
$tempRoot    = if ([string]::IsNullOrWhiteSpace($env:TEMP)) { [System.IO.Path]::GetTempPath() } else { $env:TEMP }
$workingRoot = Join-Path $tempRoot ("PrinterExorcism-{0}" -f ([guid]::NewGuid().ToString('N')))
$zipFile     = Join-Path $workingRoot 'PrinterExorcism.zip'
$extractRoot = Join-Path $workingRoot 'source'

# Keep the source ASCII for both Windows PowerShell files and irm | iex.
$successMark = [char]0x2705

function Invoke-NoProgress {
    param ( [scriptblock]$Script )

    $oldPref = $ProgressPreference
    try   { $Global:ProgressPreference = 'SilentlyContinue'; & $Script }
    finally { $Global:ProgressPreference = $oldPref }
}

function Test-IsAdministrator {
    try {
        $identity = [System.Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = [System.Security.Principal.WindowsPrincipal]::new($identity)
        return $principal.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        return $false
    }
}

function Get-ModuleRootFromPath {
    param(
        [ValidateSet('AllUsers', 'CurrentUser')]
        [string]$InstallScope,
        [string]$SourcePath
    )

    $modulePaths = @($env:PSModulePath -split [regex]::Escape([string][System.IO.Path]::PathSeparator)) |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) }

    if ($InstallScope -eq 'AllUsers') {
        $programFiles = [Environment]::GetFolderPath([Environment+SpecialFolder]::ProgramFiles)
        if ([string]::IsNullOrWhiteSpace($programFiles)) {
            $programFiles = $env:ProgramFiles
        }

        $psHomePath = try { (Resolve-Path -LiteralPath $PSHOME).Path } catch { $PSHOME }
        $allUsersPath = $modulePaths |
            Where-Object {
                $_.StartsWith($programFiles, [System.StringComparison]::OrdinalIgnoreCase) -and
                -not $_.StartsWith($psHomePath, [System.StringComparison]::OrdinalIgnoreCase) -and
                ($_.TrimEnd('\', '/') -match '[\\/]Modules$')
            } |
            Select-Object -First 1

        if (-not [string]::IsNullOrWhiteSpace($allUsersPath)) {
            return $allUsersPath
        }

        return (Join-Path $programFiles 'WindowsPowerShell\Modules')
    }

    $userProfile = [Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile)
    if ([string]::IsNullOrWhiteSpace($userProfile)) {
        $userProfile = $env:USERPROFILE
    }

    $currentUserPath = $modulePaths |
        Where-Object {
            -not [string]::IsNullOrWhiteSpace($userProfile) -and
            $_.StartsWith($userProfile, [System.StringComparison]::OrdinalIgnoreCase) -and
            ($_.TrimEnd('\', '/') -match '[\\/]Modules$')
        } |
        Select-Object -First 1

    if (-not [string]::IsNullOrWhiteSpace($currentUserPath)) {
        return $currentUserPath
    }

    $documents = [Environment]::GetFolderPath([Environment+SpecialFolder]::MyDocuments)
    if ([string]::IsNullOrWhiteSpace($documents)) {
        $documents = Join-Path $userProfile 'Documents'
    }

    $profileModuleRoot = if ($PSVersionTable.PSEdition -eq 'Core') { 'PowerShell\Modules' } else { 'WindowsPowerShell\Modules' }
    return (Join-Path $documents $profileModuleRoot)
}

function Install-PrinterExorcismModule {
    param(
        [ValidateSet('AllUsers', 'CurrentUser')]
        [string]$InstallScope
    )

    if ($InstallScope -eq 'AllUsers' -and -not (Test-IsAdministrator)) {
        throw "The AllUsers install scope requires an elevated PowerShell process. Rerun as administrator or use -Scope CurrentUser."
    }

    $moduleRoot = Get-ModuleRootFromPath -InstallScope $InstallScope
    $moduleHome = Join-Path $moduleRoot 'PrinterExorcism'
    $installedManifest = Join-Path $moduleHome 'PrinterExorcism.psd1'

    Write-Host "Installing to $moduleHome ($InstallScope scope)..." -ForegroundColor DarkCyan
    New-Item -ItemType Directory -Path $moduleHome -Force | Out-Null
    Copy-Item -Path (Join-Path $SourcePath '*') -Destination $moduleHome -Recurse -Force

    if (-not (Test-Path -LiteralPath $installedManifest -PathType Leaf)) {
        throw "The module manifest was not copied to '$installedManifest'."
    }

    [pscustomobject]@{
        Scope    = $InstallScope
        Home     = $moduleHome
        Manifest = $installedManifest
    }
}

$channelName = $Channel.ToLowerInvariant()
if ($channelName -eq 'stable') {
    try {
        $release = Invoke-RestMethod -Uri "https://api.github.com/repos/$repository/releases/latest" -UseBasicParsing
    } catch {
        throw "Could not look up the latest stable PrinterExorcism release. Retry the installation or explicitly select -Channel main or -Channel develop. GitHub reported: $($_.Exception.Message)"
    }
    if (-not $release.tag_name -or $release.draft -or $release.prerelease) {
        throw 'No published stable PrinterExorcism release was found.'
    }
    $tag = [uri]::EscapeDataString($release.tag_name)
    $zipUrl = "https://github.com/$repository/archive/refs/tags/$tag.zip"
} else {
    $zipUrl = "https://github.com/$repository/archive/refs/heads/$channelName.zip"
}

New-Item -ItemType Directory -Path $workingRoot | Out-Null
try {
    Write-Host "Downloading PrinterExorcism..." -ForegroundColor Cyan
    Invoke-NoProgress {
        Invoke-WebRequest -Uri $zipUrl -OutFile $zipFile -UseBasicParsing
    }

    Write-Host "Download complete." -ForegroundColor Green
    Start-Sleep -Seconds 3

    Write-Host "Extracting module files..." -ForegroundColor DarkCyan
    New-Item -ItemType Directory -Path $extractRoot -Force | Out-Null
    Invoke-NoProgress {
        Expand-Archive -Path $zipFile -DestinationPath $extractRoot -Force
    }

    $moduleDirectories = @(Get-ChildItem -LiteralPath $extractRoot -Directory |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'PrinterExorcism.psd1') -PathType Leaf })
    if ($moduleDirectories.Count -ne 1) {
        throw 'The download must contain exactly one PrinterExorcism module directory.'
    }
    $sourcePath = $moduleDirectories[0].FullName

    $installScope = if ($Scope -eq 'Auto') {
        if (Test-IsAdministrator) { 'AllUsers' } else { 'CurrentUser' }
    } else {
        $Scope
    }

    try {
        Write-Host "Installing module ($installScope)..." -ForegroundColor Cyan
        $installResult = Install-PrinterExorcismModule -InstallScope $installScope -SourcePath $sourcePath
    } catch {
        $installError = $_
        $installErrorText = $installError | Out-String
        $isAccessDenied = $installError.Exception.GetType().FullName -match 'UnauthorizedAccess' -or
            $installErrorText -match 'access.*denied|unauthorized'

        # Only Auto mode may fall back to another installation scope.
        if ($Scope -eq 'Auto' -and $installScope -eq 'AllUsers' -and $isAccessDenied) {
            Write-Warning "Could not write to the all-users module path. Falling back to the current-user module path."
            $installResult = Install-PrinterExorcismModule -InstallScope 'CurrentUser' -SourcePath $sourcePath
        } else {
            throw "Failed to install PrinterExorcism using $installScope scope. $($installError.Exception.Message)"
        }
    }
} finally {
    Remove-Item -LiteralPath $workingRoot -Recurse -Force -ErrorAction SilentlyContinue
}

Start-Sleep -Seconds 2
Write-Host

Write-Host "Importing PrinterExorcism..." -ForegroundColor Cyan
Import-Module $installResult.Manifest -DisableNameChecking -Force

Write-Host
$installedMessage = "$successMark Installed PrinterExorcism at:"
Write-Host "$installedMessage $($installResult.Home)" -ForegroundColor Green
Write-Host "For cleanup options, run 'Invoke-PrinterExorcism'." `
    -ForegroundColor Cyan
