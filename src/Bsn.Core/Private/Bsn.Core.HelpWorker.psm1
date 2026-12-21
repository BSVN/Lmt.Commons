#Requires -Version 5.1
<#
    Worker module of Get-BsnHelp (Bsn.Core).

    It is never loaded into the caller's session. Each isolated help session
    (see Get-BsnHelpSession) imports this file by path, and Get-BsnHelp calls
    its single exported function there to run one Get-Help lookup.

    The UI culture is switched on the thread that runs THIS pipeline and
    restored in a finally block. That has to happen here and not in the
    caller: an isolated session does not necessarily run its pipelines on
    the calling thread (a console session is STA, the isolated one is not,
    so its pipelines get their own thread), so a culture set on the calling
    thread never reaches the help engine.
#>

Set-StrictMode -Version 'Latest'

<#
.SYNOPSIS
    Runs one Get-Help lookup in a given UI culture, inside the help session.

.DESCRIPTION
    Switches the UI culture of the current thread to -UICulture for the
    duration of a Microsoft.PowerShell.Core\Get-Help call and always
    restores it afterwards, even when the lookup fails.

    The engine resolves help content from culture-named folders using the
    thread's UI culture, falling back to the parent culture and finally to
    en-US and en, so a culture without installed help still returns the
    English content.

    This function is meant to be called in a help session that serves ONE
    culture. Help once resolved in a culture stays resolved for that
    session (the engine records the help file it used on the command), so
    a session must never be reused for a second culture.

.PARAMETER UICulture
    The UI culture to resolve the help content in.

.PARAMETER Arguments
    The arguments to pass to Get-Help, as a hashtable that is splatted onto
    the call.

.EXAMPLE
    Invoke-BsnHelpQuery -UICulture nl-NL -Arguments @{ Name = 'Get-ChildItem' }

    Returns the help for Get-ChildItem in Dutch, or in English when no
    Dutch help is installed.

.NOTES
    Part of Bsn.Core. Not exported from Bsn.Core itself.
#>
function Invoke-BsnHelpQuery {
    [CmdletBinding()]
    [OutputType('System.Management.Automation.PSObject')]
    param(
        [Parameter(Mandatory = $true)]
        [System.Globalization.CultureInfo]$UICulture,

        [Parameter(Mandatory = $true)]
        [hashtable]$Arguments
    )

    $originalUICulture = [System.Threading.Thread]::CurrentThread.CurrentUICulture
    try {
        [System.Threading.Thread]::CurrentThread.CurrentUICulture = $UICulture
        Microsoft.PowerShell.Core\Get-Help @Arguments
    }
    finally {
        [System.Threading.Thread]::CurrentThread.CurrentUICulture = $originalUICulture
    }
}

<#
    Describes the module of a command, for the XML help of a culture folder.

    Get-Help prefers the comment-based help of a command over the XML
    help it finds for it in a culture folder. The help session can get
    around that with a copy of the module without the comment blocks
    (Import-BsnHelpXmlCopy in Bsn.Core) - but only the session knows
    which module a name resolves to here, and loading that module is the
    session's job, not the caller's: a lookup must not import a module
    into the caller's session. So the caller asks the session first.

    Returns nothing for a name that is not a function of a module here
    (an about topic, a cmdlet, a function of the caller's session only).
    Otherwise, for every module that exports the name, an object with
    the name of the module, its folder, the path of its root module
    file, whether the function has comment-based help, and whether the
    module ships an XML help file in a culture folder. That is more than
    one module: a second folder holding a module of the same name gives
    the session a second instance of it (Import-Module of such a folder
    adds an instance, it does not replace one), and once the session
    holds a help-only copy of a module, that copy exports the name too.
    Which of them matters is not for this function to say: the caller
    names the instance (Import-BsnHelpXmlCopy in Bsn.Core).

    The modules are asked for the command, not Get-Command: from inside
    this module's scope, Get-Command -Name -All returns one command for
    a name that two modules export (measured on both editions). Nothing
    is loaded and no help is resolved here. The session loads the module
    of a name on the module path before, with Get-Command in its own
    global scope (Invoke-BsnHelpLookup in Bsn.Core).

    The name of the command, as the -Name of Get-Help gives it.

    Get-BsnHelpCommandModule -Name 'Suspend-Computer'

    Part of Bsn.Core. Not exported from Bsn.Core itself.
#>
function Get-BsnHelpCommandModule {
    [CmdletBinding()]
    [OutputType('pscustomobject')]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Name
    )

    if (-not $Name -or $Name -match '[\*\?\[\]]') {
        return
    }

    $seenRoots = @{}
    foreach ($module in @(Get-Module)) {
        if (-not $module.ExportedCommands.ContainsKey($Name)) {
            continue
        }
        $command = $module.ExportedCommands[$Name]
        if ($command.CommandType -ne [System.Management.Automation.CommandTypes]::Function) {
            continue
        }
        if ([string]::IsNullOrEmpty($module.ModuleBase) -or [string]::IsNullOrEmpty($module.Path)) {
            continue
        }
        if ($seenRoots.ContainsKey($module.Path)) {
            continue
        }
        if (-not (Test-Path -LiteralPath $module.ModuleBase -PathType Container)) {
            continue
        }
        $seenRoots[$module.Path] = $true

        $hasCommentHelp = $false
        if ($command.ScriptBlock -and $command.ScriptBlock.Ast) {
            $hasCommentHelp = ($null -ne $command.ScriptBlock.Ast.GetHelpContent())
        }

        # The engine looks for the XML help in the culture folders
        # directly below the folder of the module.
        $hasXmlHelp = $false
        foreach ($cultureFolder in @(Get-ChildItem -LiteralPath $module.ModuleBase -Directory -ErrorAction SilentlyContinue)) {
            if (@(Get-ChildItem -LiteralPath $cultureFolder.FullName -File -Filter '*-Help.xml' -ErrorAction SilentlyContinue).Count -gt 0) {
                $hasXmlHelp = $true
                break
            }
        }

        [pscustomobject]@{
            ModuleName     = $module.Name
            ModuleBase     = $module.ModuleBase
            RootModulePath = $module.Path
            HasCommentHelp = $hasCommentHelp
            HasXmlHelp     = $hasXmlHelp
        }
    }
}

Export-ModuleMember -Function 'Invoke-BsnHelpQuery', 'Get-BsnHelpCommandModule'
