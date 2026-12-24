<#
.SYNOPSIS
    Runs the UI tests of the help window of Get-BsnHelp, through Appium.

.DESCRIPTION
    The tests of Get-BsnHelp.Window.Appium.ps1 drive the help window from
    outside the process that shows it, through an Appium server: with the
    WinCore driver on Windows (UI Automation) and the Linux driver on Linux
    (AT-SPI). This starts Pester on that file with the server's address in
    BSN_APPIUM_URL, and ends with exit code 1 when a test failed.

    The server is not started here: it belongs to the session that owns the
    desktop, and it is Appium's own command. With Node.js 22.22 or newer:

        npm install -g appium
        appium driver install wincore            # on Windows
        appium driver install --source=npm @appium/linux-driver   # on Linux
        appium

    On Linux the server must run inside the graphical session, with its
    D-Bus session and its display. Without a desktop, a headless compositor
    does: see "Headless Sessions" in the Linux driver's documentation.

.PARAMETER Server
    The address of the Appium server. BSN_APPIUM_URL is taken when this is
    not given, and http://127.0.0.1:4723 when neither is.

.EXAMPLE
    ./Run-UiTests.ps1

.NOTES
    Part of the UI tests of the help window; not a test itself. The file it
    runs is named without ".Tests" on purpose: './build.ps1' runs every
    *.Tests.ps1 under tests/, and these tests need the server.
#>
param(
    [string]$Server = $(if ($env:BSN_APPIUM_URL) { $env:BSN_APPIUM_URL } else { 'http://127.0.0.1:4723' })
)

$ErrorActionPreference = 'Stop'
$env:BSN_APPIUM_URL = $Server

$configuration = New-PesterConfiguration
$configuration.Run.Path = Join-Path -Path $PSScriptRoot -ChildPath 'Get-BsnHelp.Window.Appium.ps1'
$configuration.Run.PassThru = $true
$configuration.Output.Verbosity = 'Detailed'
$result = Invoke-Pester -Configuration $configuration

# One line of its own, for the log of a runner: read it next to the
# "Container failed" line of Pester, if there is one.
'Tests passed: {0}, failed: {1}, skipped: {2}, not run: {3}, containers failed: {4}' -f $result.PassedCount, $result.FailedCount, $result.SkippedCount, $result.NotRunCount, $result.FailedContainersCount

exit $(if ($result.FailedCount -gt 0 -or $result.FailedContainersCount -gt 0) { 1 } else { 0 })
