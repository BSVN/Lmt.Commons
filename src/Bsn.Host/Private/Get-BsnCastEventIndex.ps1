<#
.SYNOPSIS
    Finds the first event of a cast timeline after a given time.

.DESCRIPTION
    Pure helper (no console interaction) for the player's seek logic: returns
    the index of the first event whose time is greater than -After, or the
    number of events when no event follows it. The events before that index
    are exactly the ones already shown at that position - the set a backward
    seek replays and a forward seek skips. Binary search, because a long
    session carries tens of thousands of events and every seek needs this.
#>
function Get-BsnCastEventIndex {
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$Events,

        [Parameter(Mandatory = $true)]
        [double]$After
    )

    $low = 0
    $high = $Events.Count
    while ($low -lt $high) {
        $middle = ($low + $high) -shr 1
        if ([double]$Events[$middle][0] -le $After) {
            $low = $middle + 1
        }
        else {
            $high = $middle
        }
    }

    return $low
}
