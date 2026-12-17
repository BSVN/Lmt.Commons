BeforeAll {
    $moduleRoot = Split-Path -Parent -Path $PSScriptRoot
    $script:ManifestPath = Join-Path -Path $moduleRoot -ChildPath 'Bsn.Core.psd1'
    Import-Module -Name $script:ManifestPath -Force -ErrorAction 'Stop'

    # All fixtures are copied to the test drive and imported from there, a folder
    # that is not on the module path.
    $script:FixtureRoot = Join-Path -Path $TestDrive -ChildPath 'BsnHelpFixture'
    Copy-Item -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath 'Fixture/BsnHelpFixture') -Destination $script:FixtureRoot -Recurse
    Import-Module -Name (Join-Path -Path $script:FixtureRoot -ChildPath 'BsnHelpFixture.psd1') -Force -ErrorAction 'Stop'

    $noHelpRoot = Join-Path -Path $TestDrive -ChildPath 'BsnNoHelpFixture'
    Copy-Item -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath 'Fixture/BsnNoHelpFixture') -Destination $noHelpRoot -Recurse
    Import-Module -Name (Join-Path -Path $noHelpRoot -ChildPath 'BsnNoHelpFixture.psd1') -Force -ErrorAction 'Stop'

    $script:ScriptHelpRoot = Join-Path -Path $TestDrive -ChildPath 'ScriptHelp'
    Copy-Item -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath 'Fixture/ScriptHelp') -Destination $script:ScriptHelpRoot -Recurse

    $script:OriginalUICulture = [System.Threading.Thread]::CurrentThread.CurrentUICulture
    [System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::GetCultureInfo('en-US')
    $script:GermanSynopsis = 'DE-DE FIXTURE SYNOPSIS von Get-BsnHelpFixtureItem.'
    $script:CommentSynopsis = 'FIXTURE-COMMENT SYNOPSIS of Get-BsnHelpFixturePlain.'

    # The names of all the properties an object carries. Sorted on purpose: the
    # ORDER of the note properties of a help object that comes from a help
    # session can differ from that of an object looked up in this session
    # (measured on PowerShell 7; the names and the values are the same).
    function Get-BsnHelpPropertyNameForTest {
        param([object]$HelpObject)

        return @($HelpObject.PSObject.Properties.Name | Sort-Object)
    }
}

AfterAll {
    [System.Threading.Thread]::CurrentThread.CurrentUICulture = $script:OriginalUICulture
    Remove-Module -Name 'BsnHelpFixture', 'BsnNoHelpFixture' -ErrorAction 'SilentlyContinue'
}

Describe 'Get-BsnHelp returns the objects that Get-Help returns' {
    # Get-BsnHelp hands the help objects over from another session. The text
    # renders either way, so these tests look at the objects themselves: the
    # properties a native Get-Help gives them must all still be there.

    It 'returns an about topic with its properties, not only its text' {
        $topic = Get-BsnHelp -Name 'about_BsnHelpFixture' -UICulture 'de-DE'

        @($topic).Count | Should -Be 1
        $topic.Name | Should -Be 'about_BsnHelpFixture'
        ($topic | Select-Object -ExpandProperty Name) | Should -Be 'about_BsnHelpFixture'
        Get-BsnHelpPropertyNameForTest $topic | Should -Be (Get-BsnHelpPropertyNameForTest (Get-Help -Name 'about_BsnHelpFixture'))
    }

    It 'returns XML command help with every property of the native object' {
        $native = Get-Help -Name 'Get-BsnHelpFixtureItem'
        $wrapped = Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture 'de-DE'

        Get-BsnHelpPropertyNameForTest $wrapped | Should -Be (Get-BsnHelpPropertyNameForTest $native)
        $wrapped.Name | Should -Be 'Get-BsnHelpFixtureItem'
        $wrapped.ModuleName | Should -Be 'BsnHelpFixture'
        $wrapped.Synopsis | Should -Be $script:GermanSynopsis
    }

    It 'returns comment-based help with every property of the native object' {
        $native = Get-Help -Name 'Get-BsnHelpFixturePlain'
        $wrapped = Get-BsnHelp -Name 'Get-BsnHelpFixturePlain' -UICulture 'de-DE'

        Get-BsnHelpPropertyNameForTest $wrapped | Should -Be (Get-BsnHelpPropertyNameForTest $native)
        $wrapped.Synopsis | Should -Be $script:CommentSynopsis
    }

    It 'returns the generated help of a command without any help with every property of the native object' {
        $native = Get-Help -Name 'Get-BsnNoHelpFixtureThing'
        $wrapped = Get-BsnHelp -Name 'Get-BsnNoHelpFixtureThing' -UICulture 'de-DE'

        Get-BsnHelpPropertyNameForTest $wrapped | Should -Be (Get-BsnHelpPropertyNameForTest $native)
        $wrapped.Name | Should -Be 'Get-BsnNoHelpFixtureThing'
        $wrapped.Synopsis | Should -Be $native.Synopsis
    }

    It 'shows the XML help of a script in the requested culture, found from the current location' {
        # A relative path: the help session has to look where the caller stands.
        Push-Location -LiteralPath $script:ScriptHelpRoot
        try {
            (Get-BsnHelp -Name '.\build.ps1' -UICulture 'nl-NL').Synopsis | Should -Be 'NL-NL SCRIPT SYNOPSIS.'
            (Get-BsnHelp -Name '.\build.ps1' -UICulture 'de-DE').Synopsis | Should -Be 'DE-DE SCRIPT SYNOPSIS.'
            (Get-BsnHelp -Name '.\build.ps1' -UICulture 'de-DE' -Full | Out-String) | Should -BeLike '*DE-DE SCRIPT BESCHREIBUNG*'
        }
        finally {
            Pop-Location
        }
    }

    It 'returns the generated syntax help of a script with every property when the culture has no help file' {
        # This object wraps a string. It is where Get-BsnHelp once lost the
        # properties: the text was right, Name and Synopsis were gone.
        Push-Location -LiteralPath $script:ScriptHelpRoot
        try {
            $native = Get-Help -Name '.\build.ps1'
            $wrapped = Get-BsnHelp -Name '.\build.ps1' -UICulture 'fr-FR'

            @($wrapped).Count | Should -Be 1
            Get-BsnHelpPropertyNameForTest $wrapped | Should -Be (Get-BsnHelpPropertyNameForTest $native)
            $wrapped.Name | Should -Be $native.Name
            $wrapped.Synopsis | Should -Be $native.Synopsis
            $wrapped.Synopsis | Should -BeLike 'build.ps1*'
            ($wrapped | Out-String) | Should -Be ($native | Out-String)
        }
        finally {
            Pop-Location
        }
    }
}
