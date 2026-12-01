@{

    RootModule = 'PrinterExorcism.psm1'

    ModuleVersion = '0.0.1'
    CompatiblePSEditions = @('Desktop', 'Core')

    GUID = '07b30514-7143-4fbf-b54e-48f32b9bb96b'

    Author = 'Dallas Elliott'

    CompanyName = ''

    Copyright = 'This program is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License.'

    Description = 'Performs safe, two-phase printer cleanup for user or system-wide environments, including ghost and GPO-linked printers.'

    PowerShellVersion = '5.1'

    ScriptsToProcess = @('Exorcist\Common.ps1')

    FunctionsToExport = @(
        'Start-PrinterExorcismSession',
        'Make-PrintersSuffer',
        'Start-SystemWidePrinterCleanup',
        'Show-PrinterDiscovery',
        'Invoke-PrinterDiscovery',
        'Invoke-PrinterExorcism'
    )

    CmdletsToExport = @()

    VariablesToExport = @()

    AliasesToExport = @()

    PrivateData = @{
        PSData = @{
            Tags = @('printers', 'cleanup', 'powershell', 'gpo', 'registry', 'automation')

            LicenseUri = 'https://www.gnu.org/licenses/gpl-3.0.html'
            ProjectUri = 'https://github.com/iop098321qwe/printer-exorcism'
        }
    }
}
