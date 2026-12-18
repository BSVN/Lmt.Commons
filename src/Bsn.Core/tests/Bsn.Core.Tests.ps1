BeforeAll {
    $moduleRoot = Split-Path -Parent -Path $PSScriptRoot
    $script:ManifestPath = Join-Path -Path $moduleRoot -ChildPath 'Bsn.Core.psd1'
    Import-Module -Name $script:ManifestPath -Force -ErrorAction 'Stop'
}

Describe 'Bsn.Core manifest' {
    It 'passes manifest validation' {
        Test-ModuleManifest -Path $script:ManifestPath | Should -Not -BeNullOrEmpty
    }

    It 'exports exactly the intended public functions' {
        $manifest = Test-ModuleManifest -Path $script:ManifestPath
        ($manifest.ExportedFunctions.Keys | Sort-Object) -join ',' | Should -Be 'Get-BsnHelp'
    }

    It 'exposes the online-help HelpUri for every public function' {
        Get-Command -Module 'Bsn.Core' | ForEach-Object {
            $_.HelpUri | Should -Be ('https://bsvn.github.io/Lmt.Commons/en-US/' + $_.Name + '.html')
        }
    }

    It 'runs on Windows PowerShell 5.1 and PowerShell 7, on every platform' {
        $manifest = Test-ModuleManifest -Path $script:ManifestPath
        $manifest.PowerShellVersion | Should -Be ([version]'5.1')
        $manifest.CompatiblePSEditions | Should -Be @('Desktop', 'Core')
    }

    It 'ships its about topic and the worker of its help sessions' {
        # Every public cmdlet ships three doc artifacts (the online help page
        # lives under docs/ of the repository); the worker module is what the
        # isolated help sessions import (see Get-BsnHelpSession).
        $repositoryRoot = Split-Path -Parent -Path (Split-Path -Parent -Path $moduleRoot)
        Test-Path -LiteralPath (Join-Path -Path $moduleRoot -ChildPath 'en-US/about_Bsn.Core.help.txt') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path -Path $repositoryRoot -ChildPath 'docs/en-US/Get-BsnHelp.md') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path -Path $moduleRoot -ChildPath 'Private/Bsn.Core.HelpWorker.psm1') | Should -BeTrue
    }
}

Describe 'Bsn.Core module' {
    It 'loads and exposes its public commands' {
        Get-Command -Name 'Get-BsnHelp' -Module 'Bsn.Core' -ErrorAction 'SilentlyContinue' | Should -Not -BeNullOrEmpty
    }

    It 'keeps the worker of the help sessions out of the session that imports it' {
        # The worker runs inside the isolated help sessions only. Loading it
        # here would export its function to the caller.
        (Get-Module -Name 'Bsn.Core').NestedModules | Should -BeNullOrEmpty
        Get-Command -Name 'Invoke-BsnHelpQuery' -ErrorAction 'SilentlyContinue' | Should -BeNullOrEmpty
    }

    It 'has its comment-based help rendered by Get-Help' {
        $help = Get-Help -Name 'Get-BsnHelp'
        $help.Synopsis | Should -BeLike 'Shows PowerShell help in a chosen UI culture*'

        # Get-Help renders the .PARAMETER sections as one object per
        # parameter, each with its name and description.
        $documented = @($help.Parameters.parameter)
        foreach ($parameterName in 'UICulture', 'Name', 'Full', 'Detailed', 'Examples', 'Parameter', 'Category', 'Path') {
            $entry = @($documented | Where-Object { $_.name -eq $parameterName })
            $entry.Count | Should -Be 1 -Because "the help must document -$parameterName exactly once"
            ($entry[0].description | Out-String) | Should -Not -BeNullOrEmpty -Because "the help must describe -$parameterName"
        }
        @($help.Examples.Example).Count | Should -BeGreaterOrEqual 5
    }
}
