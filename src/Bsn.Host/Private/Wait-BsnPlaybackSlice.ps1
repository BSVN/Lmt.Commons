<#
.SYNOPSIS
    Sleeps one slice of a playback wait and reports how long it really took.

.DESCRIPTION
    Time seam of the playback player (issue #19). The player never sleeps a
    whole inter-event gap in one go: it sleeps slices of at most the poll
    interval, so a key press or a pause is noticed within that interval, and
    it accounts for the gap in the time it actually slept. A sleep is only
    as long as the OS timer allows (about 15 ms on Windows PowerShell 5.1),
    so adding up the requested durations would drift; the measured duration
    keeps the replay on the recording's clock however coarse the timer is.
#>
function Wait-BsnPlaybackSlice {
    [CmdletBinding()]
    [OutputType([double])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateRange(0, [int]::MaxValue)]
        [int]$Milliseconds
    )

    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    if ($Milliseconds -gt 0) {
        Start-Sleep -Milliseconds $Milliseconds
    }
    $clock.Stop()

    return $clock.Elapsed.TotalSeconds
}
