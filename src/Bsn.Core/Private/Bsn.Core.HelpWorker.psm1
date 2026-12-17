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

Export-ModuleMember -Function 'Invoke-BsnHelpQuery'
