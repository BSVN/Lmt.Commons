<#
.SYNOPSIS
    Formats a playback position as a compact clock.

.DESCRIPTION
    Pure helper (no console interaction) for the player's status line:
    minutes and seconds below one hour (02:13), hours on top from one hour
    (1:02:13), so the line stays short on narrow consoles. Fractions of a
    second are dropped; digits are always Western, whatever the locale.
#>
function Format-BsnPlaybackClock {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [double]$Seconds
    )

    $invariantCulture = [System.Globalization.CultureInfo]::InvariantCulture
    $wholeSeconds = 0
    if ($Seconds -gt 0) {
        $wholeSeconds = [int][math]::Floor($Seconds)
    }

    $hours = [int][math]::Floor($wholeSeconds / 3600)
    $minutes = [int][math]::Floor(($wholeSeconds % 3600) / 60)
    $seconds = $wholeSeconds % 60

    if ($hours -gt 0) {
        return [string]::Format($invariantCulture, '{0}:{1:00}:{2:00}', $hours, $minutes, $seconds)
    }

    return [string]::Format($invariantCulture, '{0:00}:{1:00}', $minutes, $seconds)
}
