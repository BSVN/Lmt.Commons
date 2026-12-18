BeforeAll {
    $moduleRoot = Split-Path -Parent -Path $PSScriptRoot
    $script:ManifestPath = Join-Path -Path $moduleRoot -ChildPath 'Bsn.Core.psd1'

    # To tell Windows from WSL, where Windows interop puts powershell.exe on
    # the Linux PATH although that Windows program cannot import the module
    # from a Linux path: gate on the operating system, never on the exe.
    Import-Module -Name (Join-Path -Path (Split-Path -Parent -Path $moduleRoot) -ChildPath 'Bsn.Common/Bsn.Common.psd1') -Force -ErrorAction 'Stop'
    $script:BsnWindows = & (Get-Module -Name 'Bsn.Common') { [BsnOperatingSystem]::Windows }
}

Describe 'Get-BsnHelp in a restricted language mode' {
    BeforeAll {
        # A language mode can only be lowered, never raised, so the restricted
        # session needs a process of its own. Built-in cmdlets only in there:
        # the test fixture sets an environment variable at import, which the
        # restricted mode forbids.
        $script:RunnerPath = Join-Path -Path $TestDrive -ChildPath 'restricted-language-runner.ps1'
        @'
param([string]$ManifestPath, [string]$ResultPath)
$ErrorActionPreference = 'Stop'
$result = @{ Error = $null; ImportIssue = $null; Edition = $PSVersionTable.PSEdition }
try {
    [System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::GetCultureInfo('en-US')
    # Lower the whole session, as a system-wide script policy does.
    $ExecutionContext.SessionState.LanguageMode = 'ConstrainedLanguage'
    $result.LanguageMode = "$($ExecutionContext.SessionState.LanguageMode)"

    try {
        Import-Module -Name $ManifestPath -Force
        $result.Commands = @(Get-Command -Module 'Bsn.Core').Name
    }
    catch {
        $result.ImportIssue = $_.Exception.Message.Split([char]10)[0]
    }

    if (-not $result.ImportIssue) {
        # Built-in cmdlets only, no about topics: the Linux and macOS
        # builds of PowerShell ship none.
        $native = Get-Help -Name 'Get-Variable' | Out-String
        $result.PassthroughMatchesGetHelp = ((Get-BsnHelp -Name 'Get-Variable' | Out-String) -eq $native)
        $result.ParameterHelp = ((Get-BsnHelp -Name 'Get-Variable' -Parameter 'Name' | Out-String).Length -gt 0)
        # The culture of the session itself needs no help session, so it still works.
        $result.OwnCultureMatchesGetHelp = ((Get-BsnHelp -Name 'Get-Variable' -UICulture 'en-US' | Out-String) -eq $native)

        # Another culture needs one, which the restricted mode does not allow: one clear error, not a cascade.
        $result.OtherCultureError = '<no error>'
        try {
            $null = Get-BsnHelp -Name 'Get-Variable' -UICulture 'nl-NL'
        }
        catch {
            $result.OtherCultureError = '{0}: {1}' -f $_.FullyQualifiedErrorId, $_.Exception.Message.Split([char]10)[0]
        }
    }
    $result.CultureAfter = [System.Threading.Thread]::CurrentThread.CurrentUICulture.Name
}
catch {
    $result.Error = ($_ | Out-String)
}
Set-Content -LiteralPath $ResultPath -Value ($result | ConvertTo-Json) -Encoding UTF8
'@ | Set-Content -LiteralPath $script:RunnerPath -Encoding UTF8
    }

    It 'imports, works like Get-Help without -UICulture, and says why it cannot switch the culture' {
        # Every PowerShell on this machine: the one running the tests, and
        # Windows PowerShell 5.1 next to it (CI only ever runs pwsh).
        $engines = @((Get-Process -Id $PID).Path)
        if ((Get-BsnOperatingSystem) -eq $script:BsnWindows) {
            $windowsPowerShell = Get-Command -Name 'powershell.exe' -ErrorAction 'SilentlyContinue'
            if ($windowsPowerShell -and $windowsPowerShell.Source -ne $engines[0]) {
                $engines += $windowsPowerShell.Source
            }
        }

        foreach ($enginePath in $engines) {
            $resultPath = Join-Path -Path $TestDrive -ChildPath ('restricted-language-result.' + $engines.IndexOf($enginePath) + '.json')
            & $enginePath -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $script:RunnerPath $script:ManifestPath $resultPath 2>$null
            (Test-Path -LiteralPath $resultPath) | Should -BeTrue -Because "$enginePath produced no result."

            $outcome = Get-Content -LiteralPath $resultPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $engine = '{0} {1}' -f $enginePath, $outcome.Edition
            $outcome.Error | Should -BeNullOrEmpty -Because $engine
            $outcome.ImportIssue | Should -BeNullOrEmpty -Because "the module must import in a restricted session ($engine)."
            $outcome.LanguageMode | Should -Be 'ConstrainedLanguage' -Because $engine

            @($outcome.Commands) | Should -Be @('Get-BsnHelp') -Because $engine
            $outcome.PassthroughMatchesGetHelp | Should -BeTrue -Because "without -UICulture, Get-BsnHelp must be Get-Help ($engine)."
            $outcome.ParameterHelp | Should -BeTrue -Because $engine
            $outcome.OwnCultureMatchesGetHelp | Should -BeTrue -Because "the culture of the session needs no help session ($engine)."
            $outcome.OtherCultureError | Should -BeLike 'BsnHelpSessionNotAvailable*help session of its own*' -Because $engine
            $outcome.CultureAfter | Should -Be 'en-US' -Because $engine
        }
    }

    It 'keeps -UICulture working when a restricted endpoint itself imports the module' {
        # The mirror image of the test above. An endpoint that imports
        # Bsn.Core at startup, as an administrator configures for a locked
        # down endpoint, runs the module in FullLanguage while its callers
        # get NoLanguage. The module measures its own language mode, not
        # the caller's, so it must not refuse here.
        $fixtureManifest = Join-Path -Path $TestDrive -ChildPath 'BsnHelpFixture/BsnHelpFixture.psd1'
        Copy-Item -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath 'Fixture/BsnHelpFixture') -Destination (Split-Path -Parent -Path $fixtureManifest) -Recurse

        $initialSessionState = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2()
        $initialSessionState.LanguageMode = 'NoLanguage'
        $initialSessionState.ImportPSModule($script:ManifestPath)
        $initialSessionState.ImportPSModule($fixtureManifest)

        $runspace = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace($initialSessionState)
        $powerShell = [System.Management.Automation.PowerShell]::Create()
        try {
            $runspace.Open()
            $powerShell.Runspace = $runspace

            # The caller is restricted: a script is refused, commands are not.
            $powerShell.Commands.Clear()
            $null = $powerShell.AddScript('"a script"')
            { $null = $powerShell.Invoke() } | Should -Throw

            $powerShell.Commands.Clear()
            $null = $powerShell.AddCommand('Get-BsnHelp').AddParameter('Name', 'Get-BsnHelpFixtureItem').AddParameter('UICulture', 'nl-NL')
            @($powerShell.Invoke()) | ForEach-Object { $_.Synopsis } | Should -Be 'NL-NL FIXTURE SYNOPSIS van Get-BsnHelpFixtureItem.'
        }
        finally {
            $powerShell.Dispose()
            $runspace.Dispose()
        }
    }
}
