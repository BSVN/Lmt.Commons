<#
.SYNOPSIS
    Moves a help session to the caller's current location.

.DESCRIPTION
    Get-Help resolves relative names and -Path values against the current
    location of the session it runs in. A help session starts in the
    working directory of the process, which is not necessarily where the
    caller is, so a relative script path such as .\build.ps1 would look in
    the wrong directory (and miss the culture-specific help file next to
    the script). The session is therefore moved to the caller's location
    before a lookup, and only when that location changed since the last
    one.

.PARAMETER Session
    The help session.

.EXAMPLE
    Set-BsnHelpSessionLocation -Session $session

.NOTES
    Part of Bsn.Core.
#>
function Set-BsnHelpSessionLocation {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Moves the location of an internal help session, not that of the caller; nothing to confirm.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Session
    )

    $location = $PWD.Path
    if ($Session.Location -ceq $location) {
        return
    }

    $powerShell = $Session.PowerShell
    $powerShell.Commands.Clear()
    $powerShell.Streams.ClearStreams()
    $null = $powerShell.AddCommand('Set-Location').AddParameter('LiteralPath', $location).AddParameter('ErrorAction', 'SilentlyContinue')
    try {
        $null = $powerShell.Invoke()
    }
    finally {
        $powerShell.Streams.ClearStreams()
        $powerShell.Commands.Clear()
    }

    # Recorded even when the location does not exist in the session (its
    # provider may be missing): retrying it on every lookup would not help.
    $Session.Location = $location
}
