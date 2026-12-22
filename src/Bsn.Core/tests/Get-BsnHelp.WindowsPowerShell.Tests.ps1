BeforeAll {
    $moduleRoot = Split-Path -Parent -Path $PSScriptRoot
    $script:ManifestPath = Join-Path -Path $moduleRoot -ChildPath 'Bsn.Core.psd1'
    $script:FixtureSource = Join-Path -Path $PSScriptRoot -ChildPath 'Fixture/BsnHelpFixture'

    # What the session has loaded when this file starts, put back in
    # AfterAll: the module imported below is not left to the files after.
    $script:ModulesBefore = @(Get-Module | ForEach-Object -Process { $_.Name + '|' + $_.ModuleBase })

    # CI only runs pwsh. This test runs the module in Windows PowerShell 5.1
    # in a child process, so the second edition is covered where it exists.
    # It is gated on the operating system, never on powershell.exe being on
    # PATH: under WSL, Windows interop puts powershell.exe on the Linux PATH,
    # but that Windows program cannot import the module from a Linux path.
    Import-Module -Name (Join-Path -Path (Split-Path -Parent -Path $moduleRoot) -ChildPath 'Bsn.Common/Bsn.Common.psd1') -Force -ErrorAction 'Stop'
    $script:BsnWindows = & (Get-Module -Name 'Bsn.Common') { [BsnOperatingSystem]::Windows }
}

AfterAll {
    foreach ($module in @(Get-Module)) {
        if ($script:ModulesBefore -notcontains ($module.Name + '|' + $module.ModuleBase)) {
            Remove-Module -ModuleInfo $module -Force -ErrorAction 'SilentlyContinue'
        }
    }
}

Describe 'Get-BsnHelp in Windows PowerShell 5.1' {
    It 'shows help in a chosen UI culture, without touching Get-Help of the session' {
        if ((Get-BsnOperatingSystem) -ne $script:BsnWindows) {
            Set-ItResult -Skipped -Because 'Windows PowerShell 5.1 exists only on Windows.'
        }
        $windowsPowerShell = Get-Command -Name 'powershell.exe' -ErrorAction 'SilentlyContinue'
        if (-not $windowsPowerShell) {
            Set-ItResult -Skipped -Because 'Windows PowerShell 5.1 was not found on PATH.'
        }

        $fixtureRoot = Join-Path -Path $TestDrive -ChildPath 'BsnHelpFixture'
        Copy-Item -LiteralPath $script:FixtureSource -Destination $fixtureRoot -Recurse

        $runnerPath = Join-Path -Path $TestDrive -ChildPath 'windows-powershell-runner.ps1'
        $resultPath = Join-Path -Path $TestDrive -ChildPath 'windows-powershell-result.json'
        $stderrPath = Join-Path -Path $TestDrive -ChildPath 'windows-powershell-stderr.txt'
        @'
param([string]$ManifestPath, [string]$FixtureManifest, [string]$ResultPath)
$ErrorActionPreference = 'Stop'
# A module path of this edition's own: the modules of the repository,
# then those of the machine. Started with Start-Process, this process
# inherits the module path of the PowerShell 7 that runs the test, and
# that one starts with the user's folder - where the gallery copies of
# the modules are on a machine that installed them. Get-Help then finds
# the about topic of a module a second time there, in the words of
# another version (measured).
$sourceDirectory = Split-Path -Parent -Path (Split-Path -Parent -Path $ManifestPath)
$machinePath = [System.Environment]::GetEnvironmentVariable('PSModulePath', 'Machine')
if (-not $machinePath) { $machinePath = Join-Path -Path $PSHOME -ChildPath 'Modules' }
$env:PSModulePath = $sourceDirectory + [System.IO.Path]::PathSeparator + $machinePath
try {
    [System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::GetCultureInfo('en-US')
    Import-Module -Name $ManifestPath -Force
    # From a folder off the module path: the usual case for a source checkout.
    Import-Module -Name $FixtureManifest -Force
    $dutch = [System.Globalization.CultureInfo]::GetCultureInfo('nl-NL')

    # Get-Help takes ONE parameter name per call in this edition.
    $parameterHelp = Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture $dutch -Parameter 'Name', 'Value' | Out-String

    $persianTopicPath = Join-Path -Path (Split-Path -Parent -Path $ManifestPath) -ChildPath 'fa-IR/about_Bsn.Core.help.txt'
    $persianHelp = Get-BsnHelp -Name 'about_Bsn.Core' -UICulture 'fa-IR'

    $result = [ordered]@{
        Edition = $PSVersionTable.PSEdition
        Version = $PSVersionTable.PSVersion.ToString()

        # The precondition that breaks a culture switch inside one session:
        # the help of the command is already resolved here, in English.
        NativeFirst = (Get-Help -Name 'Get-BsnHelpFixtureItem').Synopsis
        Dutch = (Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture $dutch).Synopsis
        NativeAfter = (Get-Help -Name 'Get-BsnHelpFixtureItem').Synopsis

        About = ((Get-BsnHelp -Name 'about_BsnHelpFixture' -UICulture $dutch | Out-String) -like '*NL-NL FIXTURE ONDERWERP*')
        Fallback = (Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture 'fr-FR').Synopsis

        ParameterName = ($parameterHelp -like '*NL-NL FIXTURE PARAMETERBESCHRIJVING van Name*')
        ParameterValue = ($parameterHelp -like '*NL-NL FIXTURE PARAMETERBESCHRIJVING van Value*')

        PassThrough = (Get-BsnHelp -Name 'Get-BsnHelpFixturePlain').Synopsis
        CultureAfter = [System.Threading.Thread]::CurrentThread.CurrentUICulture.Name

        # The Persian about topic this module ships in fa-IR (issue #48).
        # Get-Help finds it through the module path, imported or not.
        PersianTopic = $persianHelp.Synopsis
        PersianShortDescription = ([System.IO.File]::ReadAllLines($persianTopicPath))[4].Trim()
        PersianIsPersian = [regex]::IsMatch(($persianHelp | Out-String), '[\u0600-\u06FF]')
    }
}
catch {
    $result = [ordered]@{ Error = ($_ | Out-String) }
}
[System.IO.File]::WriteAllText($ResultPath, ($result | ConvertTo-Json), [System.Text.UTF8Encoding]::new($false))
if ($result.Contains('Error')) { exit 1 }
'@ | Set-Content -LiteralPath $runnerPath -Encoding UTF8

        $process = Start-Process -FilePath $windowsPowerShell.Source -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File',
            ('"{0}"' -f $runnerPath),
            ('"{0}"' -f $script:ManifestPath),
            ('"{0}"' -f (Join-Path -Path $fixtureRoot -ChildPath 'BsnHelpFixture.psd1')),
            ('"{0}"' -f $resultPath)
        ) -WindowStyle 'Hidden' -RedirectStandardError $stderrPath -PassThru
        if (-not $process.WaitForExit(120000)) {
            $process.Kill()
            throw 'Windows PowerShell 5.1 did not finish within 120 seconds.'
        }
        if (-not (Test-Path -LiteralPath $resultPath)) {
            $stderr = if (Test-Path -LiteralPath $stderrPath) { Get-Content -LiteralPath $stderrPath -Raw } else { '<no stderr>' }
            throw ("Windows PowerShell 5.1 produced no result (exit code {0}). Stderr: {1}" -f $process.ExitCode, $stderr)
        }

        $outcome = Get-Content -LiteralPath $resultPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $outcome.Error | Should -BeNullOrEmpty
        $outcome.Edition | Should -Be 'Desktop'
        $outcome.Version | Should -BeLike '5.1.*'

        $outcome.NativeFirst | Should -Be 'EN-US FIXTURE SYNOPSIS of Get-BsnHelpFixtureItem.'
        $outcome.Dutch | Should -Be 'NL-NL FIXTURE SYNOPSIS van Get-BsnHelpFixtureItem.'
        $outcome.NativeAfter | Should -Be 'EN-US FIXTURE SYNOPSIS of Get-BsnHelpFixtureItem.'
        $outcome.About | Should -BeTrue
        $outcome.Fallback | Should -Be 'EN-US FIXTURE SYNOPSIS of Get-BsnHelpFixtureItem.'
        $outcome.ParameterName | Should -BeTrue
        $outcome.ParameterValue | Should -BeTrue
        $outcome.PassThrough | Should -Be 'FIXTURE-COMMENT SYNOPSIS of Get-BsnHelpFixturePlain.'
        $outcome.CultureAfter | Should -Be 'en-US'

        # The synopsis of an about topic is its short description (line 5),
        # decoded from the UTF-8 file with its BOM.
        $outcome.PersianTopic | Should -Be $outcome.PersianShortDescription
        $outcome.PersianIsPersian | Should -BeTrue
    }
}
