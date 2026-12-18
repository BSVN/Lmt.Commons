<#
.SYNOPSIS
    Reads the keys waiting in the console's input buffer for the playback player.

.DESCRIPTION
    Console seam of the interactive player (issue #19): a non-blocking poll.
    Returns the player actions (ConvertTo-BsnPlayerAction) for every key that
    is waiting, oldest first - pressing a seek key three times quickly is
    three jumps - and an empty result when no key is waiting. It never blocks
    and never echoes: keys are read with ReadKey($true), which consumes them
    so nothing leaks into the next prompt.

    Both [Console]::KeyAvailable and [Console]::ReadKey throw when the
    process has no console input (redirected standard input, a host without
    a console). That is deliberate: the cmdlet checks for a console before
    the playback starts, and the player treats an exception here as 'keys
    are gone' and continues without them rather than hanging.

    Maps to actions on both editions and platforms: the ConsoleKey values
    (arrows, Home/End, PageUp/PageDown, Space, Escape) come from the Windows
    console API on Windows PowerShell 5.1 and PowerShell 7, and from the
    terminal's escape sequences on PowerShell 7 on Linux/macOS.
#>
function Read-BsnPlayerKey {
    [CmdletBinding()]
    [OutputType([string[]])]
    param()

    $actions = [System.Collections.Generic.List[string]]::new()
    while ([Console]::KeyAvailable) {
        $action = ConvertTo-BsnPlayerAction -KeyInfo ([Console]::ReadKey($true))
        if ($action) {
            $actions.Add($action)
        }

        # A held-down key fills the buffer faster than the player can use
        # it; the rest is picked up by the next poll.
        if ($actions.Count -ge 16) {
            break
        }
    }

    return $actions.ToArray()
}
