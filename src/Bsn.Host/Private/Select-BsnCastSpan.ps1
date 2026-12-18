<#
.SYNOPSIS
    Slices a parsed cast timeline to the time window a playback is limited to.

.DESCRIPTION
    Pure helper (no console interaction) behind Show-InteractiveTranscript's
    -Start and -End parameters (issue #19). It keeps the events whose
    absolute time lies in the window [Start, End] and reports the window in
    seconds, so the playback loops can map every event onto a position
    relative to the window start - the clock a status line shows, and the
    space the seek keys move in.

    The window end is the time of the LAST EVENT inside the window, never a
    position beyond it: a player has nothing to show for the silent tail
    after the last event, so -End past the recording end clamps to it. Only
    the window's own events are returned (no pre-roll): -Start plays exactly
    that part of the recording, as asked.

    Both bounds are optional: without -End the window runs to the end of the
    recording; Start defaults to 0.
#>
function Select-BsnCastSpan {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$Events,

        [double]$Start = 0,

        [Nullable[double]]$End
    )

    if ($Start -lt 0) {
        throw 'The playback window cannot start before the beginning of the recording (-Start must not be negative).'
    }
    if (($null -ne $End) -and ($End -lt 0)) {
        throw 'The playback window cannot end before the beginning of the recording (-End must not be negative).'
    }
    if (($null -ne $End) -and ($End -le $Start)) {
        throw ('The playback window is empty: -End ({0:0.###} s) must be after -Start ({1:0.###} s).' -f $End, $Start)
    }

    $windowEvents = [System.Collections.Generic.List[object]]::new()
    foreach ($castEvent in $Events) {
        $eventTime = [double]$castEvent[0]
        if ($eventTime -lt $Start) { continue }
        if (($null -ne $End) -and ($eventTime -gt $End)) { continue }
        $windowEvents.Add($castEvent)
    }

    if ($windowEvents.Count -eq 0) {
        $lastEventTime = 0.0
        if ($Events.Count -gt 0) {
            $lastEventTime = [double]$Events[$Events.Count - 1][0]
        }
        $windowText = if ($null -ne $End) {
            '-Start {0:0.###} s to -End {1:0.###} s' -f $Start, $End
        }
        else {
            '-Start {0:0.###} s to the end' -f $Start
        }
        throw ('None of the recording''s {0} event(s) lies in the playback window ({1}); the recording is {2:0.###} s long. Times are seconds since the recording started.' -f $Events.Count, $windowText, $lastEventTime)
    }

    $windowEnd = [double]$windowEvents[$windowEvents.Count - 1][0]

    return [pscustomobject]@{
        Events   = [object[]]$windowEvents
        Start    = $Start
        End      = $windowEnd
        Duration = ($windowEnd - $Start)
    }
}
