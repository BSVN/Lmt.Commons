@{
    RootModule = 'Bsn.Core.psm1'
    ModuleVersion = '0.2.1'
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
            ReleaseNotes = 'No cmdlet changed: the about topic now says how to update the help of the Bsn.* modules and what an older installed version does to it (follow-up to issue #56), and the Linux help window''s GTK backend is bumped. See https://github.com/BSVN/Lmt.Commons/blob/main/CHANGELOG.md.'
        }
    }
}
