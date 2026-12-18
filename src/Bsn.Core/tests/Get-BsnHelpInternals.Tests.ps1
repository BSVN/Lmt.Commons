BeforeAll {
    $moduleRoot = Split-Path -Parent -Path $PSScriptRoot
    $script:ManifestPath = Join-Path -Path $moduleRoot -ChildPath 'Bsn.Core.psd1'
    Import-Module -Name $script:ManifestPath -Force -ErrorAction 'Stop'

    # The internals are private: every test drives them through the defining
    # module's own scope, the same way production code calls them.
    $script:Module = Get-Module -Name 'Bsn.Core'
}

Describe 'Test-BsnSameModuleInstance' {
    It 'returns $false when either side is $null' {
        $moduleInfo = Get-Module -Name 'Bsn.Core'
        & $script:Module { param($left, $right) Test-BsnSameModuleInstance -Left $left -Right $right } $null $moduleInfo | Should -BeFalse
        & $script:Module { param($left, $right) Test-BsnSameModuleInstance -Left $left -Right $right } $moduleInfo $null | Should -BeFalse
        & $script:Module { param($left, $right) Test-BsnSameModuleInstance -Left $left -Right $right } $null $null | Should -BeFalse
    }

    It 'returns $true for the same instance and $false for different instances' {
        $first = Get-Module -Name 'Bsn.Core'
        $other = Get-Module -Name 'Microsoft.PowerShell.Utility' | Select-Object -First 1
        & $script:Module { param($left, $right) Test-BsnSameModuleInstance -Left $left -Right $right } $first $first | Should -BeTrue
        & $script:Module { param($left, $right) Test-BsnSameModuleInstance -Left $left -Right $right } $first $other | Should -BeFalse
    }
}

Describe 'New-BsnHelpSession (worker load failure)' {
    It 'throws with guidance when the worker module cannot be loaded' {
        # Point the loader at a worker path that does not exist: the inner
        # catch must say which worker and which culture failed, and the
        # outer catch must tear the runspace down and rethrow.
        $originalWorkerPath = & $script:Module { $script:HelpWorkerPath }
        try {
            & $script:Module { param($path) $script:HelpWorkerPath = $path } (Join-Path -Path $TestDrive -ChildPath 'does-not-exist/worker.psm1')

            {
                & $script:Module { param($culture) New-BsnHelpSession -UICulture $culture } ([System.Globalization.CultureInfo]::GetCultureInfo('nl-NL'))
            } | Should -Throw -ExpectedMessage "*could not load its worker module*worker.psm1*"
        }
        finally {
            & $script:Module { param($path) $script:HelpWorkerPath = $path } $originalWorkerPath
        }
    }
}
