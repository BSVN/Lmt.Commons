<#
.SYNOPSIS
    Returns the isolated help session for a UI culture, creating it when needed.

.DESCRIPTION
    WHY there is an isolated session at all

    The help engine picks the language of its content from the UI culture
    of the thread, and switching that culture around a Get-Help call works
    for about topics. It does not work for command help: once the engine
    has found the help file of a command, it records the path of that file
    on the command object (CommandInfo.HelpFile) and uses it again on the
    next lookup, whatever the culture is at that time. The property is
    read-only for everyone outside the engine. So in one session the
    command help of a command stays in the first language it was resolved
    in. A culture switch in the caller's session would therefore return
    stale help after the first lookup, and worse, it would leave the
    native Get-Help of the caller serving the wrong language for the rest
    of the session.

    A help session solves both: it has command objects of its own, and the
    caller's session is never switched to another culture.

    One session per culture

    Help resolved in one culture stays resolved for the session it was
    resolved in, so a session that already served nl-NL does not fall back
    correctly for a later request in fr-FR: it returns what it has. Every
    culture therefore gets a session of its own, kept in $script:HelpSessions
    by culture name for the lifetime of the module.

    Rebuild on module change

    The session imports copies of the modules the caller loaded from
    outside the module path (Get-BsnHelpMirrorModule). When one of them is
    removed or re-imported, the session is rebuilt (see
    Test-BsnHelpSessionStale): a re-import is how a developer picks up
    edited help files, and a rebuilt session resolves them afresh.

    Lifetime

    The sessions are closed when the module is removed (Remove-Module, and
    the previous instance on an Import-Module -Force). A runspace that is
    closed without removing the module leaves them open until the process
    exits: PowerShell has no module hook for that. In a restricted
    language mode no session is ever created (see $script:LanguageMode).

.PARAMETER UICulture
    The culture the session serves.

.EXAMPLE
    $session = Get-BsnHelpSession -UICulture 'nl-NL'

.NOTES
    Part of Bsn.Core.
#>
function Get-BsnHelpSession {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [System.Globalization.CultureInfo]$UICulture
    )

    $cultureName = $UICulture.Name
    $modulesToMirror = @(Get-BsnHelpMirrorModule)
    $session = $script:HelpSessions[$cultureName]

    if ($session -and (Test-BsnHelpSessionStale -Session $session -Modules $modulesToMirror)) {
        Write-Verbose -Message ("A module the help session for '{0}' was built with was removed or re-imported; rebuilding the session." -f $cultureName)
        Close-BsnHelpSession -Session $session
        $session = $null
    }

    if (-not $session) {
        Write-Verbose -Message ("Creating the help session for UI culture '{0}'." -f $cultureName)
        $session = New-BsnHelpSession -UICulture $UICulture
        $script:HelpSessions[$cultureName] = $session
    }

    Import-BsnHelpSessionModule -Session $session -Modules $modulesToMirror
    Set-BsnHelpSessionLocation -Session $session

    return $session
}
