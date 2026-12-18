<#
.SYNOPSIS
    Measures how many console columns a piece of text occupies.

.DESCRIPTION
    Pure helper (no console interaction) for the player's status line: the
    length of the text without its VT sequences (ESC[...m and the like),
    which the console interprets instead of showing them. A status row with
    an inverse-video tag must be measured this way, or its bar would come
    out shorter than the row allows and its padding would fall short of the
    right console column.
#>
function Get-BsnConsoleTextWidth {
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Text
    )

    # VT sequences the console interprets instead of showing: CSI sequences
    # (ESC [ ... final byte) and the two-byte escapes such as DECSC/DECRC
    # (ESC 7 / ESC 8).
    $visibleText = $Text -replace '\x1b(\[[0-9;?<=>]*[ -/]*[@-~]|[0-~])', ''
    return $visibleText.Length
}
