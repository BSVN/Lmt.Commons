<#
.SYNOPSIS
    Computes where a seek lands in a playback window.

.DESCRIPTION
    Pure helper (no console interaction) for the player's seek keys: moves a
    position by a delta and clamps the result to the window [0, Duration].
    Seeking backwards past the start stops at 0:00, seeking forwards past
    the last event stops at the end of the window. Kept as a function of its
    own so the clamping rule is pinned by tests and shared by every key.
#>
function Get-BsnSeekPosition {
    [CmdletBinding()]
    [OutputType([double])]
    param(
        [Parameter(Mandatory = $true)]
        [double]$Position,

        [Parameter(Mandatory = $true)]
        [double]$DeltaSeconds,

        [Parameter(Mandatory = $true)]
        [double]$Duration
    )

    if ($Duration -lt 0) {
        throw 'The playback window duration cannot be negative.'
    }

    $target = $Position + $DeltaSeconds
    if ($target -lt 0) {
        return 0.0
    }
    if ($target -gt $Duration) {
        return $Duration
    }

    return $target
}
