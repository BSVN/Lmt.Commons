@{
    RootModule = 'Bsn.Host.psm1'
    ModuleVersion = '0.3.0'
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
            ReleaseNotes = 'Feature release. Show-InteractiveTranscript gains an optional playback player (-Player: pause/resume, seeking, speed keys, replay and a status bar), a status line (-Progress), a time window (-Start/-End) and repeats (-Loop/-LoopCount), while the default stays the raw byte-for-byte replay (issue #19). New cmdlets: ConvertTo-BsnTranscript renders a recording as a Start-Transcript-style text transcript (issue #22); ConvertTo-BsnAuditRecord and Export-BsnAuditLog export structured audit records to NDJSON, syslog, Splunk HEC or a transcript (issue #21). Recordings carry capture-time audit metadata in the bsn block of the cast header. Unix recording fixes: commands containing quotes, pipes or ampersands record; util-linux recordings are timed correctly without the messages of script(1); a stopped macOS recording no longer loses up to 30 seconds or starts with a stray end-of-file character. Help ships in English and Persian (fa-IR) with an online help site at https://bsvn.github.io/Lmt.Commons/. Recording now needs PowerShell 7.6 or later on PowerShell 7 (Windows PowerShell 5.1 is not affected), and the package carries the .NET assemblies of System.Text.Json. See https://github.com/BSVN/Lmt.Commons/blob/main/CHANGELOG.md.'
        }
    }
}
