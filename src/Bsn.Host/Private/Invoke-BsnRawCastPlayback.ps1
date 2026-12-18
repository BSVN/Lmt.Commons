<#
.SYNOPSIS
    Replays the events of a cast window exactly as recorded.

.DESCRIPTION
    The default playback loop of Show-InteractiveTranscript: the raw
    replay, with the original timing. It writes nothing but the cast's own
    output events - no keys are read, no status is drawn - so the replay
    stays a byte-for-byte re-emission of the recording (issue #19: the
    default must not change). The time window (-Start/-End, sliced by
    Select-BsnCastSpan) and -Loop work here as well, without any UI.
#>
function Invoke-BsnRawCastPlayback {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$Events,

        [double]$StartTime = 0,

        [double]$Speed = 1,

        [double]$IdleTimeLimit = 0,

        [int]$LoopCount = 1
    )

    $pass = 0
    do {
        $pass++
        # The clock starts at the window start: an event waits for its
        # distance from there, exactly as the default (start 0) waits for
        # its own timestamp.
        $previousTime = $StartTime
        foreach ($timelineEvent in $Events) {
            $eventTime = [double]$timelineEvent[0]
            $delaySeconds = $eventTime - $previousTime
            if (($IdleTimeLimit -gt 0) -and ($delaySeconds -gt $IdleTimeLimit)) {
                $delaySeconds = $IdleTimeLimit
            }
            $delaySeconds = $delaySeconds / $Speed

            if ($delaySeconds -gt 0) {
                Start-Sleep -Milliseconds ([int]($delaySeconds * 1000))
            }

            if ([string]$timelineEvent[1] -eq 'o') {
                Show-BsnPlayerText -Text ([string]$timelineEvent[2]) -Kind 'Output'
            }

            $previousTime = $eventTime
        }
    } while (($LoopCount -eq 0) -or ($pass -lt $LoopCount))
}
