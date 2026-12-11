# Run on a disposable, elevated Windows host.
$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSEdition -ne 'Desktop' -or
    $PSVersionTable.PSVersion.Major -ne 5 -or
    $PSVersionTable.PSVersion.Minor -ne 1) {
    throw 'Run this test with Windows PowerShell 5.1.'
}

Import-Module (Join-Path $PSScriptRoot '..\PrinterExorcism.psd1')

Add-Type -Namespace DiscoveryTest -Name UserProfile -MemberDefinition @'
[DllImport("userenv.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
public static extern int CreateProfile(string sid, string userName,
    System.Text.StringBuilder path, uint pathLength);
'@

$password = ConvertTo-SecureString (
    [guid]::NewGuid().ToString() + 'aA1!'
) -AsPlainText -Force
$accountName = 'PrintTest' + [guid]::NewGuid().ToString('N').Substring(0, 8)
$account = New-LocalUser -Name $accountName -Password $password
$sid = $account.SID.Value
$profilePath = New-Object System.Text.StringBuilder 260
$result = [DiscoveryTest.UserProfile]::CreateProfile(
    $sid, $accountName, $profilePath, $profilePath.Capacity
)
if ($result -ne 0) {
    throw "CreateProfile failed: $result"
}

$target = Split-Path -Leaf $profilePath.ToString()
$hiveFile = Join-Path $profilePath.ToString() 'NTUSER.DAT'
$reportPath = Join-Path $env:TEMP "PrinterDiscovery.$target.json"
$currentReportPath = Join-Path $env:TEMP "PrinterDiscovery.$env:USERNAME.json"
$registryPath = 'Printers\Connections'
$marker = 'DiscoveryTest-' + [guid]::NewGuid().ToString('N')

function Assert-DiscoveryReport {
    $report = Get-Content -LiteralPath $reportPath -Raw | ConvertFrom-Json
    if ($report.user -ne $target -or
        $report.registry_entries.$registryPath -notcontains $marker) {
        throw "Report did not inventory the expected profile: $target"
    }
    Remove-Item -LiteralPath $reportPath
}

reg.exe load "HKU\$sid" $hiveFile
if ($LASTEXITCODE -ne 0) {
    throw "Could not load the test hive: $LASTEXITCODE"
}
try {
    # Use reg.exe so no Registry provider handles keep the hive mounted.
    reg.exe add "HKU\$sid\$registryPath\$marker" /f
    if ($LASTEXITCODE -ne 0) {
        throw "Could not seed the test hive: $LASTEXITCODE"
    }
    foreach ($command in @(
        'Show-PrinterDiscovery',
        'Invoke-PrinterDiscovery',
        'Start-PrinterExorcismSession'
    )) {
        & $command -TargetUser $target -JSON
        Assert-DiscoveryReport
        Write-Host "$command inventoried the loaded profile and wrote JSON."
    }
} finally {
    [GC]::Collect()
    [GC]::WaitForPendingFinalizers()
    reg.exe unload "HKU\$sid"
    if ($LASTEXITCODE -ne 0) {
        throw "Could not unload the test hive: $LASTEXITCODE"
    }
}

Show-PrinterDiscovery -TargetUser $target -JSON
Assert-DiscoveryReport
if (Test-Path 'Registry::HKEY_USERS\TempHive_Discovery') {
    throw 'Discovery left the target hive mounted.'
}
Write-Host 'Discovery inventoried the offline profile and wrote JSON.'

foreach ($command in @('Show-PrinterDiscovery', 'Invoke-PrinterDiscovery')) {
    & $command -JSON
    $report = Get-Content -LiteralPath $currentReportPath -Raw |
        ConvertFrom-Json
    if ($report.user -ne $env:USERNAME) {
        throw "$command did not default to the current user."
    }
    Remove-Item -LiteralPath $currentReportPath

    & $command -JSON:$false
    if (Test-Path -LiteralPath $currentReportPath) {
        throw "$command wrote a report despite -JSON being disabled."
    }
}
