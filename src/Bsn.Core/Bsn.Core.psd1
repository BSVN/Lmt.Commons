@{
    RootModule = 'Bsn.Core.psm1'
    ModuleVersion = '0.2.0'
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
            ReleaseNotes = 'Feature release. Get-BsnHelp has -ShowWindow (issue #54): help that reads right to left opens in a window of its own that stays left to right while every line of Persian text starts at the right, with a search that marks exactly its matches and text that can be selected and copied. The window needs PowerShell 7.6 or later; on Linux it shows every help (GTK 4.12 or newer, a display), on Windows it is for right-to-left help and needs Bsn.Common 0.1.3 or newer. Get-BsnHelp <command> -UICulture fa-IR shows the Persian help of a command, synopsis to examples (issue #55). Get-BsnHelp completes its name with Tab like Get-Help (issue #53). See https://github.com/BSVN/Lmt.Commons/blob/main/CHANGELOG.md.'
        }
    }
}
