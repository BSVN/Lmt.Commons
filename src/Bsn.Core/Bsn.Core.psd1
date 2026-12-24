@{
    RootModule = 'Bsn.Core.psm1'
    ModuleVersion = '0.1.0'
    GUID = '7fc9eb99-2cd2-46b5-b113-728589c9b1ab'
    Author = 'BSVN'
    CompanyName = 'BSVN'
    Copyright = '(c) 2026 BSVN. All rights reserved.'
    Description = 'Get-Help in a chosen UI culture: wraps the native Get-Help cmdlet and adds -UICulture to show the help a module or script ships for another language.'
    PowerShellVersion = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    # No RequiredModules, on purpose. Only the help window (-ShowWindow)
    # needs Bsn.Common, and Get-BsnHelp alone does not: a requirement here
    # is a condition of importing at all, and the module has to import
    # wherever it did, a restricted session without Bsn.Common included.
    # Get-BsnHelpCommonModule says why, and looks for the module when the
    # window is asked for.
    HelpInfoUri = 'https://bsvn.github.io/Lmt.Commons/help/Bsn.Core/'
    FunctionsToExport = @('Get-BsnHelp')
    CmdletsToExport = @()
    VariablesToExport = @()
    AliasesToExport = @()
    DscResourcesToExport = @()
    PrivateData = @{
        PSData = @{
            Tags = @('BSVN', 'Lmt', 'Help', 'GetHelp', 'Localization', 'Culture', 'Language')
            LicenseUri = 'https://github.com/BSVN/Lmt.Commons/blob/main/LICENSE'
            ProjectUri = 'https://github.com/BSVN/Lmt.Commons'
            ReleaseNotes = 'Initial release. Get-BsnHelp wraps Get-Help and adds -UICulture (alias -Language) to show installed help in a chosen language while the same parameter for Get-Help itself is pending in PowerShell/PowerShell#28384. See https://github.com/BSVN/Lmt.Commons/blob/main/CHANGELOG.md.'
        }
    }
}
