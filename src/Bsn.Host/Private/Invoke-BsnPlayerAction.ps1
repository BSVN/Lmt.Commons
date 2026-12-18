<#
.SYNOPSIS
    Applies one player action to the state of an interactive playback.

.DESCRIPTION
    Action logic of the playback player (issue #19), kept out of the
    playback loop so every key's effect is pinned by tests. Mutates the
    playback state ($Play) and returns what the loop has to do next:
    - None: the key does not apply in this state (nothing to redraw).
    - Changed: speed or state changed (redraw at once; a wait in progress is
      recomputed from the current position).
    - Seek: the position jumped (Invoke-BsnPlayerSeek rebuilt the screen).
    - Restart: replay requested - the pass ends and a new one starts.
    - Quit: the playback ends.

    Pause freezes the playback clock; resume continues from the same
    timestamp, because the wait of the pending event is recomputed from the
    frozen position. A speed change does the same with the new speed. At the
    ended frame only replay, quit and seeking back apply; from the start
    frame every key but quit also starts the playback.
#>
function Invoke-BsnPlayerAction {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$Play,

        [Parameter(Mandatory = $true)]
        [string]$Action,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$Events,

        [Parameter(Mandatory = $true)]
        [double]$SpanStart,

        [Parameter(Mandatory = $true)]
        [double]$Duration,

        [Parameter(Mandatory = $true)]
        [hashtable]$Chrome
    )

    switch ($Action) {
        'Quit' {
            $Play.Quit = $true
            return 'Quit'
        }

        'Replay' {
            $Play.Restart = $true
            return 'Restart'
        }

        'Pause' {
            switch ($Play.Mode) {
                'Start' { $Play.Mode = 'Playing' }
                'Paused' {
                    # Resume from the same timestamp: the pending event waits
                    # for its distance from the frozen position.
                    $Play.Mode = 'Playing'
                    $Play.Reference = $SpanStart + $Play.Position
                    $Play.Fraction = 0.0
                }
                'Playing' { $Play.Mode = 'Paused' }
                default { return 'None' }
            }
            return 'Changed'
        }

        { ($_ -eq 'Faster') -or ($_ -eq 'Slower') } {
            $direction = if ($Action -eq 'Faster') { 1 } else { -1 }
            $Play.Speed = Get-BsnPlaybackSpeedStep -Speed $Play.Speed -Direction $direction
            # The rest of the current wait runs at the new speed.
            $Play.Reference = $SpanStart + $Play.Position
            $Play.Fraction = 0.0
            if ($Play.Mode -eq 'Start') { $Play.Mode = 'Playing' }
            return 'Changed'
        }

        default {
            $delta = 0.0
            $label = ''
            switch ($Action) {
                'Back5' { $delta = -5.0; $label = '-5s' }
                'Forward5' { $delta = 5.0; $label = '+5s' }
                'Back30' { $delta = -30.0; $label = '-30s' }
                'Forward30' { $delta = 30.0; $label = '+30s' }
                'Home' { $delta = $null; $label = 'start' }
                'End' { $delta = $null; $label = 'end' }
                default { return 'None' }
            }

            if ($null -eq $delta) {
                $target = if ($Action -eq 'Home') { 0.0 } else { $Duration }
            }
            else {
                $target = Get-BsnSeekPosition -Position $Play.Position -DeltaSeconds $delta -Duration $Duration
            }

            Invoke-BsnPlayerSeek -Play $Play -Events $Events -SpanStart $SpanStart -Duration $Duration -Target $target -Label $label -Chrome $Chrome
            return 'Seek'
        }
    }
}
