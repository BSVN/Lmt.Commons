@{
    RootModule = 'Bsn.Host.psm1'
    ModuleVersion = '0.3.1'
    GUID = '9d84a7b8-1f2b-4d60-a4bd-3d7ef1d9f337'
    Author = 'BSVN'
    CompanyName = 'BSVN'
    Copyright = '(c) 2026 BSVN. All rights reserved.'
    Description = 'Interactive terminal session recording for PowerShell hosts: records commands - including full-screen TUI applications - to replayable asciicast v2 files, with in-console playback, text transcript and structured audit log export (NDJSON, RFC 5424 syslog, Splunk HEC) and optional video rendering.'
    PowerShellVersion = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    HelpInfoUri = 'https://bsvn.github.io/Lmt.Commons/help/Bsn.Host/'
    RequiredModules = @(
        @{ ModuleName = 'Bsn.Common'; ModuleVersion = '0.1.1' }
    )
    FunctionsToExport = @('Start-InteractiveTranscript', 'Stop-InteractiveTranscript', 'Show-InteractiveTranscript', 'ConvertTo-BsnTranscript', 'ConvertTo-BsnAuditRecord', 'Export-BsnAuditLog')
    CmdletsToExport = @()
    VariablesToExport = @()
    AliasesToExport = @()
    DscResourcesToExport = @()
    PrivateData = @{
        PSData = @{
            Tags = @('BSVN', 'Lmt', 'Host', 'Transcript', 'Recording', 'Terminal', 'Session', 'Asciicast', 'Asciinema', 'TUI', 'Audit', 'Screencast')
            LicenseUri = 'https://github.com/BSVN/Lmt.Commons/blob/main/LICENSE'
            ProjectUri = 'https://github.com/BSVN/Lmt.Commons'
            ReleaseNotes = 'Help release, no cmdlet changed: Update-Help and Save-Help now work for the module in every culture it ships (issue #56), and its culture folders carry the XML command help of its cmdlet pages, so Get-BsnHelp shows a command of this module in Persian too (issue #55). See https://github.com/BSVN/Lmt.Commons/blob/main/CHANGELOG.md.'
        }
    }
}
