<#
.SYNOPSIS
    Runs the UI tests of the help window of Get-BsnHelp, through Appium.

.DESCRIPTION
    Two sets of tests drive the help window from outside, through an Appium
    server, each where it belongs:

    - Get-BsnHelp.Window.Appium.ps1 (Pester) drives the window as the cmdlet
      opens it, in a console of its own (Subject.ps1): what a user gets.
      With the WinCore driver on Windows (UI Automation) and the Linux
      driver on Linux (AT-SPI).
    - The NUnit project under csharp/ drives the window itself, opened in
      the test's own process by HelpWindowHost, on Appium's client for .NET.
      Because the window runs where the test runs, coverlet measures what
      the driving exercises: with -CoverageReport that report is written
      next to the build's.

    Neither is run by './build.ps1': both need an Appium server with the
    driver of the platform. This starts both with the server's address in
    BSN_APPIUM_URL, and ends with exit code 1 when a test failed.

    The server is not started here: it belongs to the session that owns the
    desktop, and it is Appium's own command. With Node.js 22.22 or newer:

        npm install -g appium
        appium driver install wincore            # on Windows
        appium driver install --source=npm @appium/linux-driver   # on Linux
        appium

    On Linux the server must run inside the graphical session, with its
    D-Bus session and its display. Without a desktop, a headless compositor
    does: see "Headless Sessions" in the Linux driver's documentation. The
    NUnit tests need GTK_A11Y=atspi in the environment they are started
    with: GTK publishes its tree to AT-SPI only when it is asked before it
    starts, and nothing a process sets for itself reaches GTK on Unix.

.PARAMETER Server
    The address of the Appium server. BSN_APPIUM_URL is taken when this is
    not given, and http://127.0.0.1:4723 when neither is.

.PARAMETER CoverageReport
    Where the Cobertura report of the NUnit UI tests is written, for
    instance out/csharp-coverage.Bsn.Core.Window.xml, next to the reports
    of the build (the uploads of CI take every out/csharp-coverage.*.xml).
    Not written unless given.

.EXAMPLE
    ./Run-UiTests.ps1

.EXAMPLE
    ./Run-UiTests.ps1 -CoverageReport out/csharp-coverage.Bsn.Core.Window.xml

.NOTES
    Part of the UI tests of the help window; not a test itself. The files
    it runs are outside './build.ps1' on purpose: that runs every
    *.Tests.ps1 under tests/ and every project under tests/csharp, and
    these tests need the server.
#>
param(
    [string]$Server = $(if ($env:BSN_APPIUM_URL) { $env:BSN_APPIUM_URL } else { 'http://127.0.0.1:4723' }),
    [string]$CoverageReport
)

$ErrorActionPreference = 'Stop'
$env:BSN_APPIUM_URL = $Server

# === the cmdlet's window, in a console of its own (Pester) ===
$configuration = New-PesterConfiguration
$configuration.Run.Path = Join-Path -Path $PSScriptRoot -ChildPath 'Get-BsnHelp.Window.Appium.ps1'
$configuration.Run.PassThru = $true
$configuration.Output.Verbosity = 'Detailed'
$previousErrorActionPreference = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
try {
    $pester = Invoke-Pester -Configuration $configuration
}
finally {
    $ErrorActionPreference = $previousErrorActionPreference
}

# One line of its own, for the log of a runner: read it next to the
# "Container failed" line of Pester, if there is one.
'Tests passed: {0}, failed: {1}, skipped: {2}, not run: {3}, containers failed: {4}' -f $pester.PassedCount, $pester.FailedCount, $pester.SkippedCount, $pester.NotRunCount, $pester.FailedContainersCount
$failed = ($null -eq $pester) -or ($pester.FailedCount -gt 0) -or ($pester.FailedContainersCount -gt 0)

# === the window itself, in the test's own process (NUnit) ===
# The project takes the version of the module's manifest, as the build
# stamps every project it compiles: without it, building the test project
# here would rebuild the assembly of the window without its stamp.
$dotnet = Get-Command -Name dotnet -ErrorAction SilentlyContinue
if (-not $dotnet) {
    Write-Warning -Message 'dotnet was not found: the NUnit UI tests of the help window did not run.'
    $failed = $true
}
else {
    $moduleDirectory = Split-Path -Parent -Path (Split-Path -Parent -Path $PSScriptRoot)
    $moduleVersion = (Import-PowerShellDataFile -LiteralPath (Join-Path -Path $moduleDirectory -ChildPath 'Bsn.Core.psd1')).ModuleVersion
    $arguments = @(
        'test', (Join-Path -Path $PSScriptRoot -ChildPath 'csharp/Bsn.Core.UiTests.csproj'),
        '--configuration', 'Release', '--nologo', ('-p:Version=' + $moduleVersion),
        '--logger', 'console;verbosity=normal'
    )
    $resultsDirectory = $null
    if ($CoverageReport) {
        $resultsDirectory = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath ('Bsn.Core-UiCoverage-' + [guid]::NewGuid().ToString('N'))
        $arguments += @('--collect:XPlat Code Coverage;Format=cobertura', '--results-directory', $resultsDirectory)
    }

    $ErrorActionPreference = 'Continue'
    try {
        $output = @(& $dotnet.Source @arguments 2>&1 | ForEach-Object -Process { [string]$_ })
        $code = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = 'Stop'
    }
    $output | Where-Object { $_.Trim() } | Out-Host

    # The counts of the run, in one line of its own as above. The runner of
    # the SDK prints them in one of two shapes: the summary of the logger
    # ("Passed!  - Failed: 0, Passed: 6, Skipped: 0, Total: 6"), or its own
    # lines ("Total tests: 6", "Passed: 6", and a line for each count that
    # is not zero).
    $passed = $null; $failedCount = $null; $skipped = $null; $total = $null
    foreach ($line in $output) {
        if ($line -match '(Passed|Failed)!\s+- Failed:\s+(\d+), Passed:\s+(\d+), Skipped:\s+(\d+), Total:\s+(\d+)') {
            $failedCount = [int]$Matches[2]; $passed = [int]$Matches[3]; $skipped = [int]$Matches[4]; $total = [int]$Matches[5]
        }
        elseif ($line -match '^\s*Total tests:\s+(\d+)') { $total = [int]$Matches[1] }
        elseif ($line -match '^\s*Passed:\s+(\d+)') { $passed = [int]$Matches[1] }
        elseif ($line -match '^\s*Failed:\s+(\d+)') { $failedCount = [int]$Matches[1] }
        elseif ($line -match '^\s*Skipped:\s+(\d+)') { $skipped = [int]$Matches[1] }
    }
    if ($null -ne $total) {
        'NUnit UI tests: passed {0}, failed {1}, skipped {2}, total {3}' -f [int]$passed, [int]$failedCount, [int]$skipped, $total
        # Skipped means a test said why it could not run, and said it above:
        # another window has the keyboard, there is no server, GTK_A11Y is
        # missing. On a runner nobody sits at, a skip is a test that did not
        # run: read the line there.
    }
    else {
        Write-Warning -Message 'dotnet test printed no counts: the NUnit UI tests of the help window may not have run.'
        $failed = $true
    }
    if ($code -ne 0) { $failed = $true }

    if ($resultsDirectory) {
        $cobertura = Get-ChildItem -LiteralPath $resultsDirectory -Filter 'coverage.cobertura.xml' -Recurse -File -ErrorAction SilentlyContinue |
            Select-Object -First 1
        if ($cobertura) {
            $report = [System.IO.Path]::GetFullPath($CoverageReport)
            New-Item -ItemType Directory -Path (Split-Path -Parent -Path $report) -Force | Out-Null
            Copy-Item -LiteralPath $cobertura.FullName -Destination $report -Force
            "Cobertura report of the NUnit UI tests: $report"
        }
        else {
            Write-Warning -Message 'coverlet produced no Cobertura report for the UI tests.'
        }
        Remove-Item -LiteralPath $resultsDirectory -Recurse -Force -ErrorAction SilentlyContinue
    }
}

exit $(if ($failed) { 1 } else { 0 })
