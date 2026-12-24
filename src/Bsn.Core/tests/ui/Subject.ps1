<#
.SYNOPSIS
    The console that a UI test opens the help window from, and that lives on while it is open.

.DESCRIPTION
    A pwsh of its own runs this script: it imports the module, opens the
    help window of each topic given exactly as a user does (Get-BsnHelp
    -ShowWindow), writes what happened to the result file, and then lives
    on while the windows are open - as the console of a user does - until
    the stop file is there or the patience ends. Then it writes how many
    windows were open at the end, closes them, and ends with exit code 7:
    a test can tell that end from one that the window caused.

    Run by the UI tests of the window (Get-BsnHelp.Window.Appium.ps1); it
    is ASCII-only like every script of the repository.

.PARAMETER ManifestPath
    The manifest of Bsn.Core to import.

.PARAMETER ResultPath
    The file that says whether the windows opened (Shown, an answer per
    topic; Error), and at the end how many were open then
    (WindowsOpenAtTheEnd).

.PARAMETER StopPath
    The file whose existence ends the wait of this console.

.PARAMETER Topic
    The topics to open, separated by commas; each opens one window.

.PARAMETER Culture
    The UI culture to ask the help in: the default is the one whose help
    reads right to left, which is the help the window of this module is
    for.

.PARAMETER PatienceSeconds
    How long this console lives on at most after the windows opened.

.EXAMPLE
    ./Subject.ps1 -ManifestPath src/Bsn.Core/Bsn.Core.psd1 -ResultPath r.json -StopPath stop -Topic about_Bsn.Core,about_Bsn.Common

.NOTES
    Part of the UI tests of the help window; not a test itself.
#>
param(
    [Parameter(Mandatory = $true)]
    [string]$ManifestPath,

    [Parameter(Mandatory = $true)]
    [string]$ResultPath,

    [Parameter(Mandatory = $true)]
    [string]$StopPath,

    [string]$Topic = 'about_Bsn.Core',

    [string]$Culture = 'fa-IR',

    [int]$PatienceSeconds = 300
)

$ErrorActionPreference = 'Continue'

# The repository's own modules come first, as under './build.ps1'.
$sourceDirectory = Split-Path -Parent -Path (Split-Path -Parent -Path $ManifestPath)
$env:PSModulePath = $sourceDirectory + [System.IO.Path]::PathSeparator + $env:PSModulePath

function Write-BsnSubjectResult {
    param($Result, [Parameter(Mandatory = $true)][string]$Path)
    [System.IO.File]::WriteAllText($Path, ($Result | ConvertTo-Json -Depth 4), (New-Object System.Text.UTF8Encoding($false)))
}

$result = [ordered]@{
    Pid                 = $PID
    Topics              = @($Topic.Split(','))
    Shown               = @()
    Error               = $null
    WindowsOpenAtTheEnd = $null
}

try {
    Import-Module -Name (Join-Path -Path $sourceDirectory -ChildPath 'Bsn.Common/Bsn.Common.psd1') -Force -ErrorAction Stop
    Import-Module -Name $ManifestPath -Force -ErrorAction Stop

    # What the user typed, for every topic.
    foreach ($name in $result.Topics) {
        $shown = $false
        try {
            $warnings = @()
            $null = Get-BsnHelp -Name $name -UICulture $Culture -ShowWindow -WarningVariable 'warnings' -WarningAction 'SilentlyContinue' -ErrorAction Stop
            $shown = (@($warnings).Count -eq 0)
        }
        catch {
            $result.Error = ($_ | Out-String)
        }
        $result.Shown += $shown
    }
}
catch {
    $result.Error = ($_ | Out-String)
}
Write-BsnSubjectResult -Result $result -Path $ResultPath

# The console lives on while the windows are open, as a user's does.
$clock = [System.Diagnostics.Stopwatch]::StartNew()
while ($clock.Elapsed.TotalSeconds -lt $PatienceSeconds -and -not (Test-Path -LiteralPath $StopPath)) {
    Start-Sleep -Milliseconds 100
}

$module = Get-Module -Name 'Bsn.Core'
$windowHost = if ($module) { & $module { $null = Get-BsnHelpWindowState; $script:HelpWindow } } else { $null }
$result.WindowsOpenAtTheEnd = if ($windowHost) { [int]$windowHost::OpenCount } else { -1 }
Write-BsnSubjectResult -Result $result -Path $ResultPath
if ($module) {
    & $module { Close-BsnHelpWindows }
    Start-Sleep -Milliseconds 500
}
exit 7
