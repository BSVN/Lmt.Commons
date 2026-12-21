BeforeAll {
    $moduleRoot = Split-Path -Parent -Path $PSScriptRoot
    $script:ManifestPath = Join-Path -Path $moduleRoot -ChildPath 'Bsn.Core.psd1'
    # What the session has loaded when this file starts, to put it back at
    # the end (AfterAll): a module left imported here is one a later test
    # file resolves its commands to.
    $script:ModulesBefore = @(Get-Module | ForEach-Object -Process { $_.Name + '|' + $_.ModuleBase })
    Import-Module -Name $script:ManifestPath -Force -ErrorAction 'Stop'

    # Get-BsnHelpCommandModule reports, for a command name, the modules of
    # the session that export it. It normally runs inside the isolated help
    # sessions, where no coverage and no assertion of this session reach.
    # Importing the worker here by path puts the function in this session,
    # which is what those sessions do with it.
    Import-Module -Name (Join-Path -Path $moduleRoot -ChildPath 'Private/Bsn.Core.HelpWorker.psm1') -Force -ErrorAction 'Stop'

    # The fixture module: a function with comment-based help and XML help
    # in its culture folders, and one with XML help only.
    $script:FixtureRoot = Join-Path -Path $TestDrive -ChildPath 'BsnHelpFixture'
    Copy-Item -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath 'Fixture/BsnHelpFixture') -Destination $script:FixtureRoot -Recurse
    $script:Fixture = Import-Module -Name (Join-Path -Path $script:FixtureRoot -ChildPath 'BsnHelpFixture.psd1') -Force -PassThru

    # A second module of another shape: a function with comment-based help,
    # one without, an exported alias, and no culture folder at all. The
    # help block comes first: a comment line with text above a help block
    # hides the help (measured on both editions).
    $script:TwinRoot = Join-Path -Path $TestDrive -ChildPath 'BsnHelpTwin'
    $null = New-Item -ItemType Directory -Path $script:TwinRoot -Force
    [System.IO.File]::WriteAllText((Join-Path -Path $script:TwinRoot -ChildPath 'BsnHelpTwin.psm1'), @'
<#
.SYNOPSIS
TWIN COMMENT SYNOPSIS.
#>
function Get-BsnTwinDocumented { param([string]$Value) $Value }
# A module for the tests of Get-BsnHelpCommandModule. Never published.
function Get-BsnTwinBare { param([string]$Value) $Value }
New-Alias -Name 'Get-BsnTwinAlias' -Value 'Get-BsnTwinBare'
Export-ModuleMember -Function 'Get-BsnTwinDocumented', 'Get-BsnTwinBare' -Alias 'Get-BsnTwinAlias'
'@, (New-Object System.Text.UTF8Encoding($false)))
    $script:Twin = Import-Module -Name (Join-Path -Path $script:TwinRoot -ChildPath 'BsnHelpTwin.psm1') -Force -PassThru -DisableNameChecking -WarningAction 'SilentlyContinue'
}

AfterAll {
    Remove-Module -Name 'BsnHelpFixture', 'BsnHelpTwin', 'BsnHelpVanishing', 'Bsn.Core.HelpWorker' -Force -ErrorAction 'SilentlyContinue'
    # Modules that appeared and are not test modules of this file would be
    # a leak of their own; they go too.
    foreach ($module in @(Get-Module)) {
        if ($module.Name -eq 'Bsn.Core') { continue }
        if ($script:ModulesBefore -notcontains ($module.Name + '|' + $module.ModuleBase)) {
            Remove-Module -ModuleInfo $module -Force -ErrorAction 'SilentlyContinue'
        }
    }
}

Describe 'Get-BsnHelpCommandModule' {
    It 'describes the module of a function of a loaded module: its folder, its root module file, and what documents the command' {
        $facts = @(Get-BsnHelpCommandModule -Name 'Get-BsnHelpFixturePlain')

        $facts.Count | Should -Be 1
        $facts[0].ModuleName | Should -Be 'BsnHelpFixture'
        $facts[0].ModuleBase | Should -Be $script:Fixture.ModuleBase
        $facts[0].RootModulePath | Should -Be $script:Fixture.Path
        $facts[0].HasCommentHelp | Should -BeTrue -Because 'the function is documented as comments'
        $facts[0].HasXmlHelp | Should -BeTrue -Because 'the module has a culture folder with a -Help.xml file'
    }

    It 'says that a command without comment-based help has none, and that a module without XML help has none' {
        $bare = @(Get-BsnHelpCommandModule -Name 'Get-BsnHelpFixtureItem')
        $bare.Count | Should -Be 1
        $bare[0].HasCommentHelp | Should -BeFalse
        $bare[0].HasXmlHelp | Should -BeTrue

        $documented = @(Get-BsnHelpCommandModule -Name 'Get-BsnTwinDocumented')
        $documented.Count | Should -Be 1
        $documented[0].HasCommentHelp | Should -BeTrue
        $documented[0].HasXmlHelp | Should -BeFalse -Because 'the module has no culture folder'

        (Get-BsnTwinDocumented -Value 'still the function itself') | Should -Be 'still the function itself'
    }

    It 'returns nothing for what is not a function of a module' {
        function Get-BsnTestSessionOnlyFunction { }

        foreach ($name in 'about_BsnHelpFixture', 'Get-ChildItem', 'Get-BsnTwinAlias', 'Get-BsnTestSessionOnlyFunction', '', 'Get-BsnHelpFixture*') {
            @(Get-BsnHelpCommandModule -Name $name).Count | Should -Be 0 -Because ("'{0}' is not a function of a module" -f $name)
        }
    }

    It 'reports every module that exports the name, one for each root module file' {
        # A second folder holding a module of the same name gives the
        # session a second instance of it, and both export the command.
        $second = Join-Path -Path $TestDrive -ChildPath 'second'
        Copy-Item -LiteralPath $script:FixtureRoot -Destination $second -Recurse
        try {
            Import-Module -Name (Join-Path -Path $second -ChildPath 'BsnHelpFixture.psd1') -Force | Out-Null

            $facts = @(Get-BsnHelpCommandModule -Name 'Get-BsnHelpFixturePlain')
            $facts.Count | Should -Be 2
            @($facts | ForEach-Object -Process { $_.RootModulePath }) | Should -Contain (Join-Path -Path $second -ChildPath 'BsnHelpFixture.psm1')
            @($facts | ForEach-Object -Process { $_.RootModulePath }) | Should -Contain $script:Fixture.Path
        }
        finally {
            Get-Module -Name 'BsnHelpFixture' | Where-Object -FilterScript { $_.ModuleBase -eq $second } | Remove-Module -Force
        }
    }

    It 'returns nothing for a module whose folder is gone' {
        $vanishing = Join-Path -Path $TestDrive -ChildPath 'vanishing'
        $null = New-Item -ItemType Directory -Path $vanishing -Force
        [System.IO.File]::WriteAllText((Join-Path -Path $vanishing -ChildPath 'BsnHelpVanishing.psm1'), "function Get-BsnVanishing { }`nExport-ModuleMember -Function 'Get-BsnVanishing'`n", (New-Object System.Text.UTF8Encoding($false)))
        try {
            Import-Module -Name (Join-Path -Path $vanishing -ChildPath 'BsnHelpVanishing.psm1') -Force | Out-Null
            @(Get-BsnHelpCommandModule -Name 'Get-BsnVanishing').Count | Should -Be 1

            Remove-Item -LiteralPath $vanishing -Recurse -Force
            @(Get-BsnHelpCommandModule -Name 'Get-BsnVanishing').Count | Should -Be 0 -Because 'there is no folder left to make a copy of or to read help from'
        }
        finally {
            Remove-Module -Name 'BsnHelpVanishing' -Force -ErrorAction 'SilentlyContinue'
        }
    }
}
