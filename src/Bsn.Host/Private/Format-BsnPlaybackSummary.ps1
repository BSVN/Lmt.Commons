<#
.SYNOPSIS
    Formats the one-line report of a finished playback.

.DESCRIPTION
    Pure helper (no console interaction): the summary a playback with
    -Progress prints when it could not show a live status bar (standard
    output redirected - CI, a piped consumer - or a console without VT
    processing), so an unattended run still reports what was played.
#>
function Format-BsnPlaybackSummary {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [double]$Played,

        [Parameter(Mandatory = $true)]
        [double]$RecordingDuration,

        [double]$WindowStart = 0,

        [Nullable[double]]$WindowEnd,

        [int]$EventCount = 0,

        [double]$Speed = 1,

        [int]$Passes = 1
    )

    $invariantCulture = [System.Globalization.CultureInfo]::InvariantCulture
    $speedText = [string]::Format($invariantCulture, '{0:0.0#}', $Speed)
    $passesText = ''
    if ($Passes -gt 1) {
        $passesText = ', {0} passes' -f $Passes
    }

    $wholeRecording = ($WindowStart -le 0) -and ($null -eq $WindowEnd)
    if ($wholeRecording) {
        return ('Played {0} ({1} events{2}) at speed x{3}.' -f (Format-BsnPlaybackClock -Seconds $Played), $EventCount, $passesText, $speedText)
    }

    $windowEndText = 'end'
    if ($null -ne $WindowEnd) {
        $windowEndText = Format-BsnPlaybackClock -Seconds $WindowEnd
    }

    return ('Played {0} of {1} ({2}-{3}, {4} events{5}) at speed x{6}.' -f (Format-BsnPlaybackClock -Seconds $Played), (Format-BsnPlaybackClock -Seconds $RecordingDuration), (Format-BsnPlaybackClock -Seconds $WindowStart), $windowEndText, $EventCount, $passesText, $speedText)
}
