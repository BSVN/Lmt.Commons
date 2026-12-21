<#
.SYNOPSIS
    Disposes isolated help sessions.

.DESCRIPTION
    Every help session holds an open runspace. Without this function they
    would stay open until the process ends, and every Import-Module -Force
    of Bsn.Core would leave the sessions of the previous module instance
    behind. The module loader therefore registers this function as the
    OnRemove handler of Bsn.Core.

.PARAMETER Session
    The one session to dispose. Without it, every session is disposed.

.EXAMPLE
    Close-BsnHelpSession

    Disposes every help session.

.NOTES
    Part of Bsn.Core.
#>
function Close-BsnHelpSession {
    [CmdletBinding()]
    param(
        [pscustomobject]$Session
    )

    if ($Session) {
        $script:HelpSessions.Remove($Session.UICulture)
        $Session.PowerShell.Dispose()
        $Session.Runspace.Dispose()
        return
    }

    foreach ($cultureName in @($script:HelpSessions.Keys)) {
        $sessionToClose = $script:HelpSessions[$cultureName]
        $script:HelpSessions.Remove($cultureName)
        try {
            $sessionToClose.PowerShell.Dispose()
        }
        finally {
            $sessionToClose.Runspace.Dispose()
        }
    }

    # Every session that could use a help-only copy of a module is gone
    # with them.
    Remove-BsnHelpXmlCopy -All
}
