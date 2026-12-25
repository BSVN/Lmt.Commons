<#
.SYNOPSIS
    Answers the Bsn.Common that the help window of this module loads through.

.DESCRIPTION
    Bsn.Common does two things for the help window of Get-BsnHelp
    -ShowWindow: it says which operating system this is
    (Get-BsnOperatingSystem), and it loads the assembly of the window
    (Import-BsnInteropAssembly), whose parameter -RelativePath exists from
    version 0.1.3.

    Bsn.Core does not require Bsn.Common in its manifest, although
    Bsn.Host and Bsn.SystemManagement do: only the window needs it, and
    Get-BsnHelp alone does not. A requirement in a manifest is a condition
    of importing at all, and PowerShell does not find a required module
    that merely sits next to the importing one (measured: a session
    importing Bsn.Core by the path of its manifest, on Windows PowerShell
    5.1 in a restricted language mode: "The required module 'Bsn.Common' is
    not loaded"). The module would no longer import where no Bsn.Common
    0.1.3 is on the module path, and it must
    (Get-BsnHelp.LanguageMode.Tests.ps1).

    So the window looks for the module when the window is asked for, and
    answers the newest at hand whose loader takes a relative path: one that
    is loaded; else the one next to this module (the repository, or two
    modules installed side by side), as Bsn.Host.psm1 prefers it; else -
    where nothing is loaded - the one on the module path, which
    auto-loading would find too. A module imported here, from inside this
    module, is this module's own: the session of the caller is not given
    it, and keeps whatever Bsn.Common it has (measured on both editions:
    Get-Module in the caller does not list it, Get-Module -All shows it as
    a nested module).

    When nothing at hand is new enough, this throws with the reason the
    user gets. It says to import Bsn.Core again afterwards: the window's
    answer is looked for once per import of the module
    (Get-BsnHelpWindowState).

.EXAMPLE
    Get-BsnHelpCommonModule

    The PSModuleInfo of a Bsn.Common 0.1.3 or newer: the one the window of
    this module loads its assembly through.

.NOTES
    Part of Bsn.Core.
#>
function Get-BsnHelpCommonModule {
    [CmdletBinding()]
    [OutputType('System.Management.Automation.PSModuleInfo')]
    param()

    # The loader is private to Bsn.Common: its parameters are asked for from
    # inside the module.
    $loadsByRelativePath = {
        param($module)
        return (& $module {
                $loader = Get-Command -Name 'Import-BsnInteropAssembly' -ErrorAction 'SilentlyContinue'
                return ($null -ne $loader -and $loader.Parameters.ContainsKey('RelativePath'))
            })
    }

    $loaded = @(Get-Module -Name 'Bsn.Common' | Sort-Object -Property Version -Descending)
    foreach ($candidate in $loaded) {
        if (& $loadsByRelativePath $candidate) {
            return $candidate
        }
    }

    # Nothing loaded that the window can use: the copy next to this module,
    # then - where nothing is loaded at all - the one on the module path.
    $found = @()
    $couldNotLoad = $null
    $sibling = Join-Path -Path (Split-Path -Parent -Path $script:ModuleRoot) -ChildPath 'Bsn.Common/Bsn.Common.psd1'
    if (Test-Path -LiteralPath $sibling -PathType 'Leaf') {
        try {
            $found = @(Import-Module -Name $sibling -ErrorAction 'Stop' -PassThru | Select-Object -First 1)
        }
        catch {
            $couldNotLoad = $_.Exception.Message
        }
    }

    if ($found.Count -eq 0 -and $loaded.Count -eq 0) {
        try {
            $found = @(Import-Module -Name 'Bsn.Common' -ErrorAction 'Stop' -PassThru | Select-Object -First 1)
        }
        catch {
            $couldNotLoad = $_.Exception.Message
        }
    }

    # An older copy may be loaded while a newer one lies next to this
    # module: the newest at hand wins, and the session of the caller keeps
    # what it has.
    $newest = @(@($loaded) + @($found) | Sort-Object -Property Version -Descending)
    foreach ($candidate in $newest) {
        if (& $loadsByRelativePath $candidate) {
            return $candidate
        }
    }

    if ($newest.Count -eq 0) {
        throw ('The help window of this module needs Bsn.Common 0.1.3 or newer, and it could not be loaded: {0} Install it (Install-Module Bsn.Common), then import Bsn.Core again.' -f $couldNotLoad)
    }

    throw ('The help window of this module needs Bsn.Common 0.1.3 or newer, and the Bsn.Common at hand here is version {0} ({1}): update it (Update-Module Bsn.Common), then import Bsn.Core again.' -f $newest[0].Version, $newest[0].ModuleBase)
}
