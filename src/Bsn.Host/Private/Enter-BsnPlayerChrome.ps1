using module Bsn.Common

<#
.SYNOPSIS
    Switches the console into the mode the playback player's status bar needs.

.DESCRIPTION
    Console seam (issue #19). The status bar is drawn with VT sequences,
    which a Windows console interprets only while virtual terminal processing
    is enabled on its output handle - and a console host does not
    necessarily enable it (a fresh PowerShell 7 console starts without the
    flag; PSReadLine turns it on when it first renders a prompt). This
    function enables it and returns a token carrying the mode it found;
    Exit-BsnPlayerChrome restores that mode, so the console is handed back
    exactly as it was, like the console output encoding the playback also
    switches and restores.

    Returns $null when the console cannot do VT (a console older than
    Windows 10, legacy console mode, redirected output): the player then
    gives its feedback as plain lines instead of a status bar. On Linux and
    macOS every terminal is a VT terminal; nothing needs switching there.

    Kept apart from the sequence builder so the tests can run the playback
    loop without touching the console mode of the test host.
#>
function Enter-BsnPlayerChrome {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    if ((Get-BsnOperatingSystem) -eq [BsnOperatingSystem]::Windows) {
        $previousMode = [Bsn.Host.Interop.ConsoleOutputInterop]::EnableVirtualTerminalProcessing()
        if ($null -eq $previousMode) {
            return $null
        }

        return [pscustomobject]@{
            PreviousMode = $previousMode
        }
    }

    return [pscustomobject]@{
        PreviousMode = $null
    }
}
