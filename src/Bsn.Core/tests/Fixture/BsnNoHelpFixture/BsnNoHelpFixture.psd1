@{
    RootModule = 'BsnNoHelpFixture.psm1'
    ModuleVersion = '0.0.1'
    GUID = '5b2c8e4f-9a1d-4c7e-8b3a-2d6f1e9c4a71'
    Author = 'BSVN'
    CompanyName = 'BSVN'
    Copyright = '(c) 2026 BSVN. All rights reserved.'
    Description = 'Test fixture for Get-BsnHelp: a module whose command has no help at all, so Get-Help generates one. Used by the Bsn.Core tests only; never published.'
    PowerShellVersion = '5.1'
    FunctionsToExport = @('Get-BsnNoHelpFixtureThing')
    CmdletsToExport = @()
    VariablesToExport = @()
    AliasesToExport = @()
}
