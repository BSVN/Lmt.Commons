<#
.SYNOPSIS
    Maps a pressed console key to a playback player action.

.DESCRIPTION
    Pure helper (no console interaction): turns a ConsoleKeyInfo into the
    name of the player action it triggers, or $null when the key is no
    player key. Mapping by key (arrows, Home/End, PageUp/PageDown, Space,
    Enter, Escape) works on every host; the letter and sign keys are matched
    on their character, so '+' also matches the '=' key (a US keyboard needs
    Shift for '+'), and both '-' and '_' slow down.

    Ctrl and Alt combinations are not player keys: Ctrl+C is the host's stop
    request, which ends the playback through the regular pipeline stop.

    Keys: Space/p/Enter pause-resume, Left/Right -/+5 s, Up/PageUp and
    Down/PageDown +30 s / -30 s, Home start, End end, r replay, +/- speed,
    q/Esc quit.
#>
function ConvertTo-BsnPlayerAction {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [System.ConsoleKeyInfo]$KeyInfo
    )

    if ([int]$KeyInfo.KeyChar -eq 3) {
        # Ctrl+C: the host's stop request. It normally arrives as a pipeline
        # stop and never reaches this function; a host that delivers it as a
        # key gets the same clean exit.
        return 'Quit'
    }

    $controlModifiers = ([System.ConsoleModifiers]::Control -bor [System.ConsoleModifiers]::Alt)
    if (($KeyInfo.Modifiers -band $controlModifiers) -ne 0) {
        return $null
    }

    switch ($KeyInfo.Key) {
        'Spacebar' { return 'Pause' }
        'Enter' { return 'Pause' }
        'LeftArrow' { return 'Back5' }
        'RightArrow' { return 'Forward5' }
        'UpArrow' { return 'Forward30' }
        'PageUp' { return 'Forward30' }
        'DownArrow' { return 'Back30' }
        'PageDown' { return 'Back30' }
        'Home' { return 'Home' }
        'End' { return 'End' }
        'Escape' { return 'Quit' }
    }

    $keyCharacter = ([string]$KeyInfo.KeyChar).ToLowerInvariant()
    switch ($keyCharacter) {
        'p' { return 'Pause' }
        'q' { return 'Quit' }
        'r' { return 'Replay' }
        '+' { return 'Faster' }
        '=' { return 'Faster' }
        '-' { return 'Slower' }
        '_' { return 'Slower' }
    }

    return $null
}
