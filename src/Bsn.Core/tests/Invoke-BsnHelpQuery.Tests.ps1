BeforeAll {
    $moduleRoot = Split-Path -Parent -Path $PSScriptRoot
    $script:FixtureRoot = Join-Path -Path $TestDrive -ChildPath 'BsnHelpFixture'
    Copy-Item -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath 'Fixture/BsnHelpFixture') -Destination $script:FixtureRoot -Recurse
    Import-Module -Name (Join-Path -Path $script:FixtureRoot -ChildPath 'BsnHelpFixture.psd1') -Force -ErrorAction 'Stop'

    # The worker normally runs inside an isolated help session. Importing it
    # here by path puts its function in this session, which is what those
    # sessions do with it.
    Import-Module -Name (Join-Path -Path $moduleRoot -ChildPath 'Private/Bsn.Core.HelpWorker.psm1') -Force -ErrorAction 'Stop'

    $script:OriginalUICulture = [System.Threading.Thread]::CurrentThread.CurrentUICulture
    [System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::GetCultureInfo('en-US')
    $script:Dutch = [System.Globalization.CultureInfo]::GetCultureInfo('nl-NL')
}

AfterAll {
    [System.Threading.Thread]::CurrentThread.CurrentUICulture = $script:OriginalUICulture
    Remove-Module -Name 'BsnHelpFixture' -ErrorAction 'SilentlyContinue'
    # The worker goes too: left in this session, it is a command of it,
    # and two tests of the suite hold that the session that imports
    # Bsn.Core never gets it (they run again when the suite runs twice in
    # one process).
    Remove-Module -Name 'Bsn.Core.HelpWorker' -ErrorAction 'SilentlyContinue'
}

Describe 'Invoke-BsnHelpQuery' {
    It 'looks the help up in the given UI culture' {
        # About topics are resolved on every lookup, so this holds in the
        # session of the test itself. Command help is a different matter:
        # once resolved, it stays resolved for the session (which is why
        # Get-BsnHelp runs this function in a help session per culture).
        (Invoke-BsnHelpQuery -UICulture $script:Dutch -Arguments @{ Name = 'about_BsnHelpFixture' } | Out-String) |
            Should -BeLike '*NL-NL FIXTURE ONDERWERP*'
    }

    It 'falls back to English for a culture without help' {
        (Invoke-BsnHelpQuery -UICulture ([System.Globalization.CultureInfo]::GetCultureInfo('fr-FR')) -Arguments @{ Name = 'about_BsnHelpFixture' } | Out-String) |
            Should -BeLike '*EN-US FIXTURE ABOUT TOPIC*'
    }

    It 'passes the arguments on to Get-Help' {
        (Invoke-BsnHelpQuery -UICulture ([System.Globalization.CultureInfo]::GetCultureInfo('de-DE')) -Arguments @{ Name = 'Get-BsnHelpFixturePlain' }).Synopsis |
            Should -Be 'FIXTURE-COMMENT SYNOPSIS of Get-BsnHelpFixturePlain.'
    }

    It 'restores the UI culture of the thread after the lookup' {
        $null = Invoke-BsnHelpQuery -UICulture $script:Dutch -Arguments @{ Name = 'about_BsnHelpFixture' }
        [System.Threading.Thread]::CurrentThread.CurrentUICulture.Name | Should -Be 'en-US'
    }

    It 'restores the UI culture of the thread when the lookup fails' {
        { Invoke-BsnHelpQuery -UICulture $script:Dutch -Arguments @{ Name = 'about_BsnHelpFixture'; Category = 'NotACategory' } } |
            Should -Throw
        [System.Threading.Thread]::CurrentThread.CurrentUICulture.Name | Should -Be 'en-US'
    }
}
