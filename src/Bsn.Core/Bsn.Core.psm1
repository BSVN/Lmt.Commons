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

# The windows Get-BsnHelp opened for help that reads right to left
# (Show-BsnHelpWindow): the thread, the task, the pipeline and the
# runspace of each, until it is closed (Remove-BsnClosedHelpWindows). A
# plain array, for the same reason as above.
$script:HelpWindows = @()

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
# the previous instance. The help-only copies of modules are files and go
# with them; the copies of a process that ends without removing the module
# are removed by the next one that makes a copy (Remove-BsnHelpXmlCopy).
#
# In a restricted language mode this assignment is not allowed, so it is
# skipped. Nothing else in the loader needs it, and no help session can be
# created in that mode anyway, so there is none left open to close.
if ($script:LanguageMode -eq 'FullLanguage') {
    $MyInvocation.MyCommand.ScriptBlock.Module.OnRemove = { Close-BsnHelpSession; Remove-BsnClosedHelpWindows }
}
