<#
.SYNOPSIS
    Moves an interactive playback to a target position.

.DESCRIPTION
    Seek logic of the playback player (issue #19), shared by every seek key.
    A cast is a terminal byte stream, not a set of screens: the terminal
    state at a position is the output of every event before it. So a seek
    brings the terminal to the target by writing events without any sleep:
    - backward: the replay area is cleared (when the status chrome is
      pinned) and the window's events before the target are replayed
      instantly, so the screen shows what the recording showed then;
    - forward: only the events of the skipped window are written - no
      re-sleeping for output that is already history.
    The playback then continues at the target: the next event waits for its
    distance from the target, and the position clock jumps to it.

    Seeking from the start frame or the ended frame starts playback.
#>
function Invoke-BsnPlayerSeek {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$Play,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$Events,

        [Parameter(Mandatory = $true)]
        [double]$SpanStart,

        [Parameter(Mandatory = $true)]
        [double]$Duration,

        [Parameter(Mandatory = $true)]
        [double]$Target,

        [Parameter(Mandatory = $true)]
        [string]$Label,

        [Parameter(Mandatory = $true)]
        [hashtable]$Chrome
    )

    $target = $Target
    if ($target -lt 0) { $target = 0.0 }
    if ($target -gt $Duration) { $target = $Duration }

    $targetTime = $SpanStart + $target
    $newIndex = Get-BsnCastEventIndex -Events $Events -After $targetTime

    $firstIndex = $Play.Index
    if ($targetTime -lt ($SpanStart + $Play.Position)) {
        if ($Chrome.Pinned) {
            Show-BsnPlayerText -Text (Format-BsnPlayerChromeSequence -Kind 'Clear' -Height $Chrome.Height -Rows $Chrome.Rows) -Kind 'Chrome'
        }
        $firstIndex = 0
    }

    for ($eventIndex = $firstIndex; $eventIndex -lt $newIndex; $eventIndex++) {
        if ([string]$Events[$eventIndex][1] -eq 'o') {
            Show-BsnPlayerText -Text ([string]$Events[$eventIndex][2]) -Kind 'Output'
            $Play.CursorAfterOutput = $true
        }
    }

    $Play.Index = $newIndex
    $Play.Position = $target
    $Play.Reference = $targetTime
    $Play.Fraction = 0.0
    $Play.SeekLabel = $Label
    $Play.SeekWall = $Play.Wall + 1.0
    if (($Play.Mode -eq 'Start') -or ($Play.Mode -eq 'Ended')) {
        $Play.Mode = 'Playing'
    }
}
