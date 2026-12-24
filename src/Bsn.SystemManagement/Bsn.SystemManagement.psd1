@{
    RootModule = 'Bsn.SystemManagement.psm1'
    ModuleVersion = '0.3.1'
    GUID = 'b7d64e3a-2f4e-4f8a-9a1d-3c5e7a9b1f02'
    Author = 'BSVN'
    CompanyName = 'BSVN'
    Copyright = '(c) 2026 BSVN. All rights reserved.'
    Description = 'Cross-platform system management cmdlets that fill the gaps left by the built-in PowerShell modules, starting with Suspend-Computer (sleep/hibernate) as requested in https://github.com/PowerShell/PowerShell/issues/28164.'
    PowerShellVersion = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    HelpInfoUri = 'https://bsvn.github.io/Lmt.Commons/help/Bsn.SystemManagement/'
    RequiredModules = @(
        @{ ModuleName = 'Bsn.Common'; ModuleVersion = '0.1.1' }
    )
    FunctionsToExport = @('Suspend-Computer')
    CmdletsToExport = @()
    VariablesToExport = @()
    AliasesToExport = @()
    DscResourcesToExport = @()
    PrivateData = @{
        PSData = @{
            Tags = @('System', 'Management', 'Power', 'Sleep', 'Hibernate', 'Suspend', 'CrossPlatform', 'Windows', 'Linux', 'macOS', 'BSVN', 'Lmt')
            LicenseUri = 'https://github.com/BSVN/Lmt.Commons/blob/main/LICENSE'
            ProjectUri = 'https://github.com/BSVN/Lmt.Commons'
            ReleaseNotes = 'Help release, no cmdlet changed: Update-Help and Save-Help now work for the module in every culture it ships (issue #56), and its culture folders carry the XML command help, so Get-BsnHelp Suspend-Computer -UICulture fa-IR -Full shows the Persian help of the command (issue #55). See https://github.com/BSVN/Lmt.Commons/blob/main/CHANGELOG.md.'
        }
    }
}
