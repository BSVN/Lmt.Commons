<#
.SYNOPSIS
    Normalizes the loop parameters of the playback player.

.DESCRIPTION
    Pure helper (no console interaction). Two parameters decide how often a
    window is played: the -Loop switch (repeat until quit) and -LoopCount (a
    number of passes, which implies looping). Returns 0 for 'until quit', or
    the number of passes (1 = play once, the default when neither is given).
    A pass count wins over the bare switch: -Loop -LoopCount 3 plays three
    times. (PowerShell parameters cannot be both a switch and take a value,
    which is why one -Loop parameter alone could not carry both forms.)
#>
function Resolve-BsnLoopCount {
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory = $true)]
        [System.Management.Automation.SwitchParameter]$Loop,

        [Parameter(Mandatory = $true)]
        [int]$LoopCount
    )

    if ($LoopCount -ge 1) {
        return $LoopCount
    }

    if ($Loop.IsPresent) {
        return 0
    }

    return 1
}
