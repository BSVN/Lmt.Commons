<#
.SYNOPSIS
    Steps the playback speed up or down one rung of the speed ladder.

.DESCRIPTION
    Pure helper (no console interaction) for the player's speed keys (+/-):
    the ladder is a fixed set of speeds, so a press lands on a round value
    (1 -> 1.5 -> 2 -> 3 ...) instead of drifting, whatever the -Speed
    preset started from: a step goes to the next rung strictly above (or
    below) the current speed. At the ends of the ladder the speed stays.
#>
function Get-BsnPlaybackSpeedStep {
    [CmdletBinding()]
    [OutputType([double])]
    param(
        [Parameter(Mandatory = $true)]
        [double]$Speed,

        [Parameter(Mandatory = $true)]
        [ValidateSet(-1, 1)]
        [int]$Direction
    )

    $speedLadder = @(0.1, 0.25, 0.5, 0.75, 1, 1.25, 1.5, 2, 3, 4, 6, 8, 16, 32, 64, 100)

    $epsilon = 0.000001
    if ($Direction -gt 0) {
        foreach ($rung in $speedLadder) {
            if ($rung -gt ($Speed + $epsilon)) {
                return [double]$rung
            }
        }
    }
    else {
        for ($rungIndex = $speedLadder.Count - 1; $rungIndex -ge 0; $rungIndex--) {
            if ($speedLadder[$rungIndex] -lt ($Speed - $epsilon)) {
                return [double]$speedLadder[$rungIndex]
            }
        }
    }

    return $Speed
}
