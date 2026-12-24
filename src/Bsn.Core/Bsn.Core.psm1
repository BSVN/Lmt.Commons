#Requires -Version 5.1
<#
    Module loader for Bsn.Core: dot-sources every function file under
    Public/ and Private/. The tests/ folder is skipped.

    Private/Bsn.Core.HelpWorker.psm1 is deliberately NOT loaded here. It is
    the worker that every isolated help session imports for a
    culture-specific Get-BsnHelp lookup (see Get-BsnHelpSession); loading
    it into this session would export its function to the caller.
#>

Set-StrictMode -Version 'Latest'

$script:ModuleRoot = $PSScriptRoot
$script:ModuleInfo = $MyInvocation.MyCommand.ScriptBlock.Module
$script:HelpWorkerPath = Join-Path -Path (Join-Path -Path $script:ModuleRoot -ChildPath 'Private') -ChildPath 'Bsn.Core.HelpWorker.psm1'

# Module-qualified name of the worker's function inside a help session. The
# session imports the worker by its file path, so its module name is the
# file name.
$script:HelpWorkerCommand = 'Bsn.Core.HelpWorker\Invoke-BsnHelpQuery'
$script:HelpWorkerModuleCommand = 'Bsn.Core.HelpWorker\Get-BsnHelpCommandModule'

# Culture name -> isolated help session (see Get-BsnHelpSession).
$script:HelpSessions = @{}

# Module file path -> whether Get-Module -ListAvailable finds that very
# file (see Get-BsnHelpMirrorModule). Cached because the lookup is slow.
$script:HelpDiscoverableModulePath = @{}

# The help-only copies of modules on disk (see New-BsnHelpXmlCopy): one
# per module folder, shared by the help sessions of all cultures. A plain
# array: the loader has to run in a restricted language mode too, which
# forbids creating a generic list.
$script:XmlCopies = @()

# The help window of Get-BsnHelp -ShowWindow (issue #54) is a .NET MAUI
# window in the assembly of this module (Bsn.Core.dll, which './build.ps1'
# builds into lib/windows and lib/linux). Nothing of it is loaded here: the
# window needs PowerShell 7.6, a system it is built for, and the full
# language mode, while every other session imports this module for its help
# alone. Get-BsnHelpWindowState looks at all of that, once, the first time
# -ShowWindow is asked for:
$script:HelpWindow = $null         # the System.Type of the host of the window, once loaded
$script:HelpWindowState = $null    # what Get-BsnHelpWindowState found: Usable, Reason
$script:HelpWindowFailure = $null  # why the last window could not be shown

# The language mode of THIS module's session state, which decides what its
# statements may do. A module an administrator trusts in a restricted
# endpoint keeps FullLanguage while its callers do not; under a system-wide
# restriction (ConstrainedLanguage) it does not, and PowerShell then lets
# the module neither create a runspace nor switch a thread culture.
# Get-BsnHelp refuses -UICulture with a message of its own in that case.
$script:LanguageMode = "$($ExecutionContext.SessionState.LanguageMode)"

$functionSearchPaths = @(
    (Join-Path -Path $script:ModuleRoot -ChildPath 'Public'),
    (Join-Path -Path $script:ModuleRoot -ChildPath 'Private')
) | Where-Object -FilterScript { Test-Path -LiteralPath $_ }

$functionFiles = Get-ChildItem -Path $functionSearchPaths -Filter '*.ps1' -Recurse -File -ErrorAction 'SilentlyContinue'
foreach ($functionFile in $functionFiles) {
    . $functionFile.FullName
}

# Every help session holds an open runspace of its own. Close them when
# this module goes away: on Remove-Module, and on Import-Module -Force for
# the previous instance; the help windows of this module close with it. The
# help-only copies of modules are files and go with the sessions; the copies
# of a process that ends without removing the module are removed by the
# next one that makes a copy (Remove-BsnHelpXmlCopy).
#
# In a restricted language mode this assignment is not allowed, so it is
# skipped. Nothing else in the loader needs it, and no help session can be
# created in that mode anyway, so there is none left open to close (nor a
# window: the window needs that mode too).
if ($script:LanguageMode -eq 'FullLanguage') {
    $MyInvocation.MyCommand.ScriptBlock.Module.OnRemove = { Close-BsnHelpSession; Close-BsnHelpWindows }
}
