<#
.SYNOPSIS
    Gets the loaded modules that a help session has to import to see the same commands as the caller.

.DESCRIPTION
    A help session is a fresh session. It finds the commands and about
    topics of every module that is installed on the PowerShell module path
    on its own (Get-Help loads the module for a command, and about topics
    are searched on the module path). What it cannot find on its own are
    modules the caller imported from anywhere else, typically a source
    checkout. Those are returned here, as the module objects themselves
    and not only their paths, so a caller can tell a re-import (new object,
    same path) from the module it already handled.

    Left out are:
    - modules without a file path (dynamic modules and modules created
      from a script block): there is nothing to import from. Their help is
      comment-based help, which has one language anyway.
    - modules under $PSHOME: they ship with PowerShell and every session
      has them.
    - this module: the worker of the help session comes from a file of its
      own, and the help of Get-BsnHelp itself is comment-based.
    - modules whose file Get-Module -ListAvailable returns: auto-loading
      resolves those to the very same file.

    Whether a module is on the module path is cached by its path, because
    Get-Module -ListAvailable costs tens of milliseconds per call even
    when warm.

.EXAMPLE
    Get-BsnHelpMirrorModule

    Returns the modules the caller imported from outside the module path.

.NOTES
    Part of Bsn.Core.
#>
function Get-BsnHelpMirrorModule {
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSModuleInfo])]
    param()

    $psHomePrefix = $PSHOME.TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar) + [System.IO.Path]::DirectorySeparatorChar

    foreach ($module in (Get-Module)) {
        $moduleInfo = $module.PSObject.BaseObject
        if ([string]::IsNullOrEmpty($moduleInfo.Path)) {
            continue
        }

        if ($moduleInfo.ModuleBase.StartsWith($psHomePrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
            continue
        }

        if (Test-BsnSameModuleInstance -Left $moduleInfo -Right $script:ModuleInfo) {
            continue
        }

        if (-not $script:HelpDiscoverableModulePath.ContainsKey($moduleInfo.Path)) {
            $available = Get-Module -ListAvailable -Name $moduleInfo.Name -ErrorAction 'SilentlyContinue' |
                Select-Object -First 1
            $script:HelpDiscoverableModulePath[$moduleInfo.Path] = [bool]($available -and ($available.Path -eq $moduleInfo.Path))
        }
        if ($script:HelpDiscoverableModulePath[$moduleInfo.Path]) {
            continue
        }

        $moduleInfo
    }
}
