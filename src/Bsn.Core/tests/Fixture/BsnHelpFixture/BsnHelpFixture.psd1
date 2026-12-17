@{
    RootModule = 'BsnHelpFixture.psm1'
    ModuleVersion = '0.0.1'
    GUID = 'd2a7c4e9-3b51-4f8a-9c6e-7d1b2e4f5a63'
    Author = 'BSVN'
    CompanyName = 'BSVN'
    Copyright = '(c) 2026 BSVN. All rights reserved.'
    Description = 'Test fixture for Get-BsnHelp: a module with help in three UI cultures, en-US, nl-NL and de-DE. Used by the Bsn.Core tests only; never published.'
    PowerShellVersion = '5.1'
    FunctionsToExport = @('Get-BsnHelpFixtureItem', 'Get-BsnHelpFixturePlain')
    CmdletsToExport = @()
    VariablesToExport = @()
    AliasesToExport = @()
}
