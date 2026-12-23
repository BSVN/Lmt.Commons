BeforeAll {
    $moduleRoot = Split-Path -Parent -Path $PSScriptRoot
    $script:ManifestPath = Join-Path -Path $moduleRoot -ChildPath 'Bsn.Core.psd1'
    Import-Module -Name $script:ManifestPath -Force -ErrorAction 'Stop'

    # The fixture is copied to the test drive, which is not on the PowerShell
    # module path: the caller imports it from a folder that auto-loading does
    # not know, as it happens for a source checkout.
    $script:FixtureRoot = Join-Path -Path $TestDrive -ChildPath 'BsnHelpFixture'
    $script:FixtureManifest = Join-Path -Path $script:FixtureRoot -ChildPath 'BsnHelpFixture.psd1'
    Copy-Item -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath 'Fixture/BsnHelpFixture') -Destination $script:FixtureRoot -Recurse
    Import-Module -Name $script:FixtureManifest -Force -ErrorAction 'Stop'

    # The tests need a session culture that is known, and that the Dutch
    # lookups differ from.
    $script:OriginalUICulture = [System.Threading.Thread]::CurrentThread.CurrentUICulture
    [System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::GetCultureInfo('en-US')

    $script:Dutch = [System.Globalization.CultureInfo]::GetCultureInfo('nl-NL')
    $script:EnglishSynopsis = 'EN-US FIXTURE SYNOPSIS of Get-BsnHelpFixtureItem.'
    $script:DutchSynopsis = 'NL-NL FIXTURE SYNOPSIS van Get-BsnHelpFixtureItem.'
    $script:GermanSynopsis = 'DE-DE FIXTURE SYNOPSIS von Get-BsnHelpFixtureItem.'
    $script:CommentSynopsis = 'FIXTURE-COMMENT SYNOPSIS of Get-BsnHelpFixturePlain.'

    # The help sessions are private state of the module: read them in its scope.
    function Get-BsnHelpSessionForTest {
        param([string]$CultureName)

        return & (Get-Module -Name 'Bsn.Core') { param($name) $script:HelpSessions[$name] } $CultureName
    }

    function Get-BsnHelpSessionCountForTest {
        return & (Get-Module -Name 'Bsn.Core') { $script:HelpSessions.Count }
    }
}

AfterAll {
    [System.Threading.Thread]::CurrentThread.CurrentUICulture = $script:OriginalUICulture
    Remove-Module -Name 'BsnHelpFixture' -ErrorAction 'SilentlyContinue'
    Remove-Item -LiteralPath 'function:Get-BsnHelpFixtureSessionOnly' -ErrorAction 'SilentlyContinue'
}

Describe 'Get-BsnHelp parameters' {
    BeforeAll {
        # The parameters Get-BsnHelp declares itself; everything else in its
        # parameter collection is a common parameter.
        $script:Command = Get-Command -Name 'Get-BsnHelp'
        $script:NativeCommand = Get-Command -Name 'Microsoft.PowerShell.Core\Get-Help'
        $declared = @($script:Command.ScriptBlock.Ast.Body.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
        $common = @($script:Command.Parameters.Keys | Where-Object { $declared -notcontains $_ })
        $script:NativeContentParameter = @($script:NativeCommand.Parameters.Keys | Where-Object { $common -notcontains $_ })
        $script:OwnContentParameter = @($script:Command.Parameters.Keys | Where-Object { $common -notcontains $_ })
    }

    It 'declares exactly the content parameters of Get-Help, plus -UICulture and -ShowWindow' {
        # -Online is left to Get-Help. -ShowWindow is Get-Help's own where
        # Get-Help has it, on Windows; elsewhere Get-BsnHelp declares it all
        # the same and refuses it, for Get-Help has none there (issue #54).
        $expected = @($script:NativeContentParameter + 'UICulture', 'ShowWindow' | Where-Object { $_ -inotin @('Online') } | Sort-Object -Unique)
        $expected | Should -Not -BeNullOrEmpty
        Compare-Object -ReferenceObject $expected -DifferenceObject @($script:OwnContentParameter | Sort-Object -Unique) | Should -BeNullOrEmpty
    }

    It 'uses the parameter set names of Get-Help for the view switches' {
        $expected = @($script:NativeCommand.ParameterSets.Name + 'ShowWindow' | Where-Object { $_ -inotin @('Online') } | Sort-Object -Unique)
        $expected | Should -Not -BeNullOrEmpty
        Compare-Object -ReferenceObject $expected -DifferenceObject @($script:Command.ParameterSets.Name | Sort-Object -Unique) | Should -BeNullOrEmpty
    }

    It 'gives every forwarded parameter the type it has in Get-Help, except -Parameter' {
        # Windows PowerShell 5.1 takes one name in -Parameter (a string),
        # PowerShell 7 takes several (a string array): Get-BsnHelp takes the
        # array everywhere and splits where Get-Help takes one.
        foreach ($parameterName in $script:OwnContentParameter) {
            if ($parameterName -in @('UICulture', 'Parameter')) { continue }
            if (-not $script:NativeCommand.Parameters[$parameterName]) { continue }
            $script:Command.Parameters[$parameterName].ParameterType | Should -Be $script:NativeCommand.Parameters[$parameterName].ParameterType -Because "the type of -$parameterName must be splattable onto Get-Help"
        }
        $script:Command.Parameters['Parameter'].ParameterType | Should -Be ([string[]])
        $script:Command.Parameters['ShowWindow'].ParameterType | Should -Be ([System.Management.Automation.SwitchParameter])
    }

    It 'takes the UI culture as a CultureInfo, with -Language as its alias' {
        $parameter = $script:Command.Parameters['UICulture']
        $parameter.ParameterType | Should -Be ([System.Globalization.CultureInfo])
        $parameter.Aliases | Should -Contain 'Language'
    }

    It 'accepts a culture by name' {
        (Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture 'nl-NL').Synopsis | Should -Be $script:DutchSynopsis
        (Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -Language 'nl-NL').Synopsis | Should -Be $script:DutchSynopsis
    }

    It 'rejects a name that is not a culture identifier' {
        { Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture 'not a culture' } | Should -Throw -ExpectedMessage '*not a culture*'
    }

    It 'rejects the invariant culture, which names no language' {
        { Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture ([System.Globalization.CultureInfo]::InvariantCulture) } |
            Should -Throw -ExpectedMessage '*must name a language*'
    }

    It 'takes -Full, -Detailed and -Examples from different parameter sets, like Get-Help' {
        { Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -Full -Examples } | Should -Throw -ErrorId 'AmbiguousParameterSet*'
    }

    It 'looks -Parameter names up one after the other where Get-Help takes one name' {
        # On Windows PowerShell 5.1, Get-Help -Parameter takes ONE name. The
        # branch that splits the names cannot run on PowerShell 7, where CI
        # measures coverage, so the native command metadata is mocked here:
        # Get-BsnHelp sees a string parameter and looks the names up one by
        # one, exactly as a 5.1 user experiences it.
        Mock -ModuleName 'Bsn.Core' Get-Command {
            [pscustomobject]@{
                Parameters = @{ Parameter = [pscustomobject]@{ ParameterType = [string] } }
            }
        }

        $help = @(Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture 'de-DE' -Parameter 'Name', 'Value')
        $help.Count | Should -Be 2
        @($help | ForEach-Object { $_.Name }) | Should -Be @('Name', 'Value')
    }

    It 'refuses -UICulture with a clear error when the module runs in a restricted language mode' {
        # The module measures its own language mode ($script:LanguageMode), so
        # the guard is testable in-process: nobody may create a help session
        # in a restricted mode, and the refusal must say why. The module is
        # imported again first, so the test starts without any help session.
        Import-Module -Name $script:ManifestPath -Force
        $bsnCoreModule = Get-Module -Name 'Bsn.Core'
        $originalLanguageMode = & $bsnCoreModule { $script:LanguageMode }
        try {
            & $bsnCoreModule { param($mode) $script:LanguageMode = $mode } 'ConstrainedLanguage'

            { Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture 'nl-NL' } |
                Should -Throw -ErrorId 'BsnHelpSessionNotAvailable*' -ExpectedMessage "*language mode of this module (ConstrainedLanguage)*"
            Get-BsnHelpSessionCountForTest | Should -Be 0
            [System.Threading.Thread]::CurrentThread.CurrentUICulture.Name | Should -Be 'en-US'
        }
        finally {
            & $bsnCoreModule { param($mode) $script:LanguageMode = $mode } $originalLanguageMode
        }
    }
}

Describe 'Get-BsnHelp without -UICulture' {
    It 'returns the help of the session culture, exactly like Get-Help' {
        (Get-BsnHelp -Name 'Get-BsnHelpFixturePlain').Synopsis | Should -Be $script:CommentSynopsis
        (Get-BsnHelp -Name 'Get-BsnHelpFixtureItem').Synopsis | Should -Be $script:EnglishSynopsis
    }

    It 'renders the same views as Get-Help' {
        foreach ($view in @{ Full = $true }, @{ Detailed = $true }, @{ Examples = $true }) {
            $expected = Microsoft.PowerShell.Core\Get-Help -Name 'Get-BsnHelpFixtureItem' @view | Out-String -Width 120
            $actual = Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' @view | Out-String -Width 120
            $actual | Should -Be $expected -Because ('the {0} view should be that of Get-Help' -f ($view.Keys -join ','))
        }
    }

    It 'shows the same parameter help as Get-Help' {
        $expected = Microsoft.PowerShell.Core\Get-Help -Name 'Get-BsnHelpFixtureItem' -Parameter 'Name' | Out-String -Width 120
        $actual = Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -Parameter 'Name' | Out-String -Width 120
        $actual | Should -Be $expected
    }

    It 'shows the same help overview as Get-Help when no name is given' {
        $expected = Microsoft.PowerShell.Core\Get-Help | Out-String -Width 120
        $actual = Get-BsnHelp | Out-String -Width 120
        $actual | Should -Be $expected
    }

    It 'passes the content filters of Get-Help through' {
        (Get-BsnHelp -Name 'Get-BsnHelpFixture*' -Category 'Function').Count | Should -Be 2
        { Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -Category 'NoSuchCategory' } | Should -Throw -ErrorId 'ParameterArgumentValidationError*'
    }

    It 'needs no help session' {
        Import-Module -Name $script:ManifestPath -Force
        Get-BsnHelpSessionCountForTest | Should -Be 0
        $null = Get-BsnHelp -Name 'Get-BsnHelpFixtureItem'
        $null = Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -Full
        Get-BsnHelpSessionCountForTest | Should -Be 0
    }
}

Describe 'Get-BsnHelp with -UICulture' {
    It 'shows an about topic in the requested culture' {
        (Get-BsnHelp -Name 'about_BsnHelpFixture' -UICulture $script:Dutch | Out-String) | Should -BeLike '*NL-NL FIXTURE ONDERWERP*'
    }

    It 'shows an about topic in a third culture in that culture' {
        (Get-BsnHelp -Name 'about_BsnHelpFixture' -UICulture 'de-DE' | Out-String) | Should -BeLike '*DE-DE FIXTURE THEMA*'
        (Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture 'de-DE').Synopsis | Should -Be $script:GermanSynopsis
    }

    It 'shows the command help of a module with XML help in the requested culture' {
        (Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture $script:Dutch).Synopsis | Should -Be $script:DutchSynopsis
    }

    It 'shows the examples and the parameter help in the requested culture' {
        (Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture $script:Dutch -Examples | Out-String) | Should -BeLike '*NL-NL FIXTURE VOORBEELDOPMERKINGEN*'
        (Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture $script:Dutch -Full | Out-String) | Should -BeLike '*NL-NL FIXTURE BESCHRIJVING*'
        (Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture $script:Dutch -Parameter 'Name' | Out-String) | Should -BeLike '*NL-NL FIXTURE PARAMETERBESCHRIJVING van Name*'
    }

    It 'shows the help of several parameters at once, on every PowerShell version' {
        # Get-Help takes one parameter name per call on Windows PowerShell 5.1
        # and several on PowerShell 7.
        $text = Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture $script:Dutch -Parameter 'Name', 'Value' | Out-String -Width 120
        $text | Should -BeLike '*NL-NL FIXTURE PARAMETERBESCHRIJVING van Name*'
        $text | Should -BeLike '*NL-NL FIXTURE PARAMETERBESCHRIJVING van Value*'
    }

    It 'shows comment-based help as it is: it has one language' {
        (Get-BsnHelp -Name 'Get-BsnHelpFixturePlain' -UICulture $script:Dutch).Synopsis | Should -Be $script:CommentSynopsis
    }

    It 'falls back to English for a culture without installed help' {
        (Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture 'fr-FR').Synopsis | Should -Be $script:EnglishSynopsis
    }

    It 'falls back from a culture to its parent and then to English' {
        # nl-BE -> nl -> (neutral) -> en-US -> en
        (Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture 'nl-BE').Synopsis | Should -Be $script:EnglishSynopsis
        (Get-BsnHelp -Name 'about_BsnHelpFixture' -UICulture 'nl-BE' | Out-String) | Should -BeLike '*EN-US FIXTURE ABOUT TOPIC*'
    }

    It 'shows the help overview when no name is given' {
        @(Get-BsnHelp -UICulture $script:Dutch).Count | Should -BeGreaterThan 0
    }

    It 'finds the help of a built-in cmdlet' {
        # The help session loads the module of the cmdlet on its own.
        (Get-BsnHelp -Name 'Get-ChildItem' -UICulture $script:Dutch).Name | Should -Be 'Get-ChildItem'
    }

    It 'takes the name from the pipeline, by value and by property name' {
        $byValue = @('Get-BsnHelpFixtureItem' | Get-BsnHelp -UICulture $script:Dutch)
        $byValue.Count | Should -Be 1
        $byValue[0].Synopsis | Should -Be $script:DutchSynopsis

        $byPropertyName = @(Get-Command -Name 'Get-BsnHelpFixturePlain' | Get-BsnHelp -UICulture $script:Dutch)
        $byPropertyName.Count | Should -Be 1
        $byPropertyName[0].Synopsis | Should -Be $script:CommentSynopsis
    }
}

Describe 'Get-BsnHelp keeps the session clean' {
    # The engine records the help file it resolved for a command on the
    # command object and reuses it on the next lookup, whatever the culture
    # is then. Switching the culture of the session itself would therefore
    # return stale help after the first lookup, and would leave Get-Help of
    # the session in the wrong language. These tests pin the isolation.

    BeforeAll {
        # A fresh fixture instance, so nothing has resolved its help yet.
        Import-Module -Name $script:FixtureManifest -Force
        # The precondition that breaks a culture switch in this session:
        # the help of the command is already resolved, in English.
        $null = Get-Help -Name 'Get-BsnHelpFixtureItem'
        (Get-Help -Name 'Get-BsnHelpFixtureItem').Synopsis | Should -Be $script:EnglishSynopsis
    }

    It 'shows the requested culture although this session already resolved the help in another culture' {
        (Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture $script:Dutch).Synopsis | Should -Be $script:DutchSynopsis
    }

    It 'leaves Get-Help of this session in the language of the session' {
        $null = Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture $script:Dutch
        (Get-Help -Name 'Get-BsnHelpFixtureItem').Synopsis | Should -Be $script:EnglishSynopsis
        (Microsoft.PowerShell.Core\Get-Help -Name 'Get-BsnHelpFixtureItem' -Full | Out-String) | Should -BeLike '*EN-US FIXTURE DESCRIPTION*'
    }

    It 'leaves the UI culture of the session unchanged' {
        $null = Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture $script:Dutch
        [System.Threading.Thread]::CurrentThread.CurrentUICulture.Name | Should -Be 'en-US'
    }

    It 'does not turn later calls without -UICulture into culture-specific ones' {
        $null = Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture $script:Dutch
        (Get-BsnHelp -Name 'Get-BsnHelpFixtureItem').Synopsis | Should -Be $script:EnglishSynopsis
    }

    It 'does not load the worker of the help sessions into this session' {
        $null = Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture $script:Dutch
        Get-Command -Name 'Invoke-BsnHelpQuery' -ErrorAction 'SilentlyContinue' | Should -BeNullOrEmpty
        (Get-Command -Module 'Bsn.Core').Name | Should -Be @('Get-BsnHelp')
    }

    It 'needs no help session for the culture of the session itself' {
        Import-Module -Name $script:ManifestPath -Force
        $null = Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture 'en-US'
        Get-BsnHelpSessionCountForTest | Should -Be 0
        $null = Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture 'en'
        Get-BsnHelpSessionCountForTest | Should -Be 1
    }

    It 'treats a culture as foreign when the session runs in another culture' {
        Import-Module -Name $script:ManifestPath -Force
        $originalUICulture = [System.Threading.Thread]::CurrentThread.CurrentUICulture
        try {
            [System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::GetCultureInfo('fr-FR')
            (Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture 'en-US').Synopsis | Should -Be $script:EnglishSynopsis
            Get-BsnHelpSessionCountForTest | Should -Be 1
        }
        finally {
            [System.Threading.Thread]::CurrentThread.CurrentUICulture = $originalUICulture
        }
    }
}

Describe 'Get-BsnHelp help sessions' {
    BeforeEach {
        # Every test starts with a module instance that has no sessions yet.
        Import-Module -Name $script:ManifestPath -Force
    }

    AfterEach {
        # Tests in this block throw sessions and module instances away.
        Import-Module -Name $script:ManifestPath -Force -ErrorAction 'SilentlyContinue'
        Import-Module -Name $script:FixtureManifest -Force -ErrorAction 'SilentlyContinue'
    }

    It 'keeps one help session per culture and reuses it' {
        $null = Get-BsnHelp -Name 'about_BsnHelpFixture' -UICulture $script:Dutch
        $first = Get-BsnHelpSessionForTest -CultureName 'nl-NL'
        $null = Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture $script:Dutch
        (Get-BsnHelpSessionForTest -CultureName 'nl-NL') | Should -Be $first
        Get-BsnHelpSessionCountForTest | Should -Be 1
    }

    It 'gives every culture a session of its own, so a later culture still falls back correctly' {
        # One session must never serve two cultures: help resolved in nl-NL
        # stays resolved for the session it was resolved in.
        (Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture $script:Dutch).Synopsis | Should -Be $script:DutchSynopsis
        $dutchSession = Get-BsnHelpSessionForTest -CultureName 'nl-NL'
        (Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture 'fr-FR').Synopsis | Should -Be $script:EnglishSynopsis
        $frenchSession = Get-BsnHelpSessionForTest -CultureName 'fr-FR'
        $frenchSession | Should -Not -Be $dutchSession
        $frenchSession.Runspace | Should -Not -Be $dutchSession.Runspace
    }

    It 'closes the help sessions when the module is removed' {
        $null = Get-BsnHelp -Name 'about_BsnHelpFixture' -UICulture $script:Dutch
        $session = Get-BsnHelpSessionForTest -CultureName 'nl-NL'
        Remove-Module -Name 'Bsn.Core'
        $session.Runspace.RunspaceStateInfo.State | Should -Be ([System.Management.Automation.Runspaces.RunspaceState]::Closed)
    }

    It 'closes the help sessions of the previous instance when the module is imported again' {
        $null = Get-BsnHelp -Name 'about_BsnHelpFixture' -UICulture $script:Dutch
        $session = Get-BsnHelpSessionForTest -CultureName 'nl-NL'
        Import-Module -Name $script:ManifestPath -Force
        $session.Runspace.RunspaceStateInfo.State | Should -Be ([System.Management.Automation.Runspaces.RunspaceState]::Closed)
        Get-BsnHelpSessionCountForTest | Should -Be 0
    }

    It 'throws a broken session away with a terminating error, and works again after that' {
        $null = Get-BsnHelp -Name 'about_BsnHelpFixture' -UICulture $script:Dutch
        $session = Get-BsnHelpSessionForTest -CultureName 'nl-NL'
        $session.Runspace.Close()

        { Get-BsnHelp -Name 'about_BsnHelpFixture' -UICulture $script:Dutch } | Should -Throw -ErrorId 'BsnHelpSessionFailed*'
        (Get-BsnHelpSessionForTest -CultureName 'nl-NL') | Should -BeNullOrEmpty

        (Get-BsnHelp -Name 'about_BsnHelpFixture' -UICulture $script:Dutch | Out-String) | Should -BeLike '*NL-NL FIXTURE ONDERWERP*'
    }
}

Describe 'Get-BsnHelp and the modules of the caller' {
    BeforeAll {
        $script:OriginalModulePath = $env:PSModulePath
    }

    BeforeEach {
        $env:PSModulePath = $script:OriginalModulePath
        # A fresh fixture instance: the help sessions have to be rebuilt
        # around it, so every test starts from nothing.
        Import-Module -Name $script:FixtureManifest -Force
    }

    AfterEach {
        $env:PSModulePath = $script:OriginalModulePath
        Import-Module -Name $script:FixtureManifest -Force -ErrorAction 'SilentlyContinue'
    }

    It 'finds a module the caller imported from a folder off the module path' {
        (Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture 'de-DE' -ErrorAction 'Stop').Synopsis | Should -Be $script:GermanSynopsis
        (Get-BsnHelp -Name 'about_BsnHelpFixture' -UICulture 'de-DE' | Out-String) | Should -BeLike '*DE-DE FIXTURE THEMA*'
    }

    It 'finds a module on the module path without importing it into the session of the caller' {
        Remove-Module -Name 'BsnHelpFixture' -ErrorAction 'SilentlyContinue'
        $env:PSModulePath = '{0}{1}{2}' -f (Split-Path -Parent -Path $script:FixtureRoot), [System.IO.Path]::PathSeparator, $script:OriginalModulePath

        (Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture $script:Dutch -ErrorAction 'Stop').Synopsis | Should -Be $script:DutchSynopsis
        (Get-BsnHelp -Name 'about_BsnHelpFixture' -UICulture $script:Dutch | Out-String) | Should -BeLike '*NL-NL FIXTURE ONDERWERP*'

        (Get-Module -Name 'BsnHelpFixture') | Should -BeNullOrEmpty
    }

    It 'rebuilds the session when such a module is imported again, and shows the edited help' {
        (Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture 'de-DE').Synopsis | Should -Be $script:GermanSynopsis
        $sessionBefore = Get-BsnHelpSessionForTest -CultureName 'de-DE'

        $helpFile = Join-Path -Path $script:FixtureRoot -ChildPath 'de-DE/BsnHelpFixture-Help.xml'
        $original = [System.IO.File]::ReadAllText($helpFile)
        try {
            [System.IO.File]::WriteAllText($helpFile, $original.Replace('DE-DE FIXTURE SYNOPSIS', 'DE-DE EDITED SYNOPSIS'), [System.Text.UTF8Encoding]::new($false))

            # Until the module is imported again, the session serves what it
            # resolved before, like Get-Help itself does.
            (Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture 'de-DE').Synopsis | Should -Be $script:GermanSynopsis

            Import-Module -Name $script:FixtureManifest -Force
            (Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture 'de-DE').Synopsis | Should -Be 'DE-DE EDITED SYNOPSIS von Get-BsnHelpFixtureItem.'
            (Get-BsnHelpSessionForTest -CultureName 'de-DE') | Should -Not -Be $sessionBefore
        }
        finally {
            [System.IO.File]::WriteAllText($helpFile, $original, [System.Text.UTF8Encoding]::new($false))
        }
    }

    It 'stops showing a module the caller removed' {
        # Limited to command help on purpose. Under the build, the repository's
        # src folder is on the module path, and Get-Help searches about topics
        # there recursively: the checked-in copy of the fixture is then found
        # for any name an about topic mentions, which is Get-Help's own
        # fallback for a name it does not know.
        (Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -Category 'Function' -UICulture 'de-DE' -ErrorAction 'Stop').Synopsis | Should -Be $script:GermanSynopsis
        Remove-Module -Name 'BsnHelpFixture'

        $output = Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -Category 'Function' -UICulture 'de-DE' -ErrorVariable 'lookupErrors' -ErrorAction 'SilentlyContinue'
        $output | Should -BeNullOrEmpty
        ($lookupErrors | Where-Object { $_.FullyQualifiedErrorId -like 'HelpNotFound*' }) | Should -Not -BeNullOrEmpty
    }

    It 'degrades to generated help when a culture help file is corrupt' {
        # Measured engine behavior: the first culture file that EXISTS in the
        # fallback chain wins - when it cannot be parsed, the lookup degrades
        # to the generated help of the command instead of reading another
        # culture's file. The module is imported again first, so no help
        # session has cached the command's help file from an earlier test.
        Import-Module -Name $script:ManifestPath -Force
        $helpFile = Join-Path -Path $script:FixtureRoot -ChildPath 'de-DE/BsnHelpFixture-Help.xml'
        $original = [System.IO.File]::ReadAllText($helpFile)
        try {
            [System.IO.File]::WriteAllText($helpFile, '<broken', [System.Text.UTF8Encoding]::new($false))

            $help = @(Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture 'de-DE')

            $help.Count | Should -Be 1
            $help[0].Synopsis.Trim() | Should -Be 'Get-BsnHelpFixtureItem [[-Name] <string>] [[-Value] <string>] [<CommonParameters>]'
        }
        finally {
            [System.IO.File]::WriteAllText($helpFile, $original, [System.Text.UTF8Encoding]::new($false))
        }
    }

    It 'does not let the import it makes in the help session leak into the environment of the process' {
        # Environment variables belong to the process: the fixture appends to
        # one on every import, so a leaked second import would show. The
        # variable is deleted before the lookup on purpose: the session's
        # import then ADDS it, which Restore-BsnProcessEnvironment has to
        # remove again - the other half of its job.
        $env:BSNHELP_FIXTURE_IMPORT_LOG = $null
        try {
            Import-Module -Name $script:FixtureManifest -Force
            $env:BSNHELP_FIXTURE_IMPORT_LOG | Should -Be 'x'
            $env:BSNHELP_FIXTURE_IMPORT_LOG = $null

            $null = Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture 'fi-FI'

            $env:BSNHELP_FIXTURE_IMPORT_LOG | Should -BeNullOrEmpty
        }
        finally {
            Remove-Item -LiteralPath 'env:BSNHELP_FIXTURE_IMPORT_LOG' -ErrorAction 'SilentlyContinue'
        }
    }

    It 'looks a function that exists only in the session of the caller up in that session' {
        # The help session cannot see it, and its help is comment-based
        # anyway, which has one language.
        function global:Get-BsnHelpFixtureSessionOnly {
            <#
            .SYNOPSIS
                SESSION-ONLY SYNOPSIS of a function that exists only in the session of the caller.
            #>
            param()
        }

        (Get-BsnHelp -Name 'Get-BsnHelpFixtureSessionOnly' -UICulture $script:Dutch).Synopsis |
            Should -Be 'SESSION-ONLY SYNOPSIS of a function that exists only in the session of the caller.'
    }
}

Describe 'Get-BsnHelp errors, streams and preferences' {
    It 'reports a topic that does not exist as an error, like Get-Help' {
        # The lookup reports the not-found error and comes back with no
        # help. Where that error surfaces depends on the engine build
        # (measured): usually -ErrorAction SilentlyContinue silences the
        # fallback lookup's HelpNotFoundException into -ErrorVariable, but
        # the pinned ubuntu-24.04 CI image elevated it to a terminating
        # error under the same preference. The test accepts both
        # deliveries; anything else still fails it.
        $wrappedThrew = $false
        $wrapped = $null
        $wrappedErrors = @()
        try {
            $wrapped = Get-BsnHelp -Name 'about_BsnHelpFixtureDoesNotExist' -UICulture $script:Dutch -ErrorVariable 'wrappedErrors' -ErrorAction 'SilentlyContinue'
        }
        catch [Microsoft.PowerShell.Commands.HelpNotFoundException] {
            $wrappedThrew = $true
        }

        $wrapped | Should -BeNullOrEmpty
        ($wrappedThrew -or @($wrappedErrors | Where-Object { $_.FullyQualifiedErrorId -like 'HelpNotFound*' }).Count -gt 0) |
            Should -BeTrue -Because 'the not-found error must surface one way or the other'
    }

    It 'stops on that error with -ErrorAction Stop, like Get-Help' {
        { Get-BsnHelp -Name 'about_BsnHelpFixtureDoesNotExist' -UICulture $script:Dutch -ErrorAction 'Stop' } | Should -Throw -ErrorId 'HelpNotFound*'
    }

    It 'writes a verbose trail of a culture-specific lookup' {
        $verbose = Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture 'nb-NO' -Verbose 4>&1 |
            Where-Object { $_ -is [System.Management.Automation.VerboseRecord] } |
            ForEach-Object { $_.Message }
        ($verbose -join [System.Environment]::NewLine) | Should -BeLike "*UI culture 'nb-NO'*"
    }

    It 'takes -UICulture from $PSDefaultParameterValues, which sets a default language' {
        # Entries written for Get-Help itself do not reach Get-BsnHelp (a
        # module function does not see them), keys for Get-BsnHelp do.
        $PSDefaultParameterValues['Get-BsnHelp:UICulture'] = 'nl-NL'
        try {
            (Get-BsnHelp -Name 'Get-BsnHelpFixtureItem').Synopsis | Should -Be $script:DutchSynopsis
        }
        finally {
            $PSDefaultParameterValues.Remove('Get-BsnHelp:UICulture')
        }
    }
}
