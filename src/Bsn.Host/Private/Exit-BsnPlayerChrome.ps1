<#
.SYNOPSIS
    Restores the console output mode Enter-BsnPlayerChrome switched.

.DESCRIPTION
    Console seam (issue #19): puts back the console output mode the token
    carries (Windows only; elsewhere the token carries no mode). Runs in the
    playback's finally block, so the console is restored after a quit, the
    end of the replay and Ctrl+C alike.
#>
function Exit-BsnPlayerChrome {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Token
    )

    if ($null -ne $Token.PreviousMode) {
        [Bsn.Host.Interop.ConsoleOutputInterop]::RestoreMode([int]$Token.PreviousMode)
    }
}
