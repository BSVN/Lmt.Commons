<#
.SYNOPSIS
    Paints the status of a running playback.

.DESCRIPTION
    Console-facing half of the status line (issue #19); the text comes from
    the pure Format-BsnPlayerStatus. Two shapes, decided by the chrome:
    - a status bar pinned to the bottom rows of the console (VT chrome): the
      rows are repainted in place. Repainted only when the text changed, so
      a fast-scrolling cast never flickers; the caller paces the calls to
      about once a second, plus immediately on every state change (-Force).
    - no bar possible (no VT processing, redirected output, narrow console):
      the interactive player prints its state as plain lines instead, and
      only when the state changes (-Force) - the replayed stream is never
      touched otherwise. Without -Interactive nothing is printed here; the
      playback's end is reported by a single summary line.
#>
function Show-BsnPlayerStatus {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$Play,

        [Parameter(Mandatory = $true)]
        [hashtable]$Info,

        [Parameter(Mandatory = $true)]
        [hashtable]$Glyphs,

        [Parameter(Mandatory = $true)]
        [hashtable]$Chrome,

        [switch]$Force
    )

    $size = Test-BsnPlayerConsole
    if ($size.Height -gt 0) { $Chrome.Height = $size.Height }
    if ($size.Width -gt 0) { $Chrome.Width = $size.Width }

    if ($Chrome.Pinned) {
        $sequence = Format-BsnPlayerChromeSequence -Kind 'Draw' -Height $Chrome.Height -Rows $Chrome.Rows -Play $Play -Info $Info -Glyphs $Glyphs -Interactive:$Chrome.Interactive -Width $Chrome.Width
        if ($Force.IsPresent -or ($sequence -ne $Play.LastDrawn)) {
            Show-BsnPlayerText -Text $sequence -Kind 'Chrome'
            $Play.LastDrawn = $sequence
        }
        return
    }

    if (-not $Force.IsPresent) { return }
    if (-not $Chrome.Interactive) { return }

    $status = Format-BsnPlayerStatus -Play $Play -Info $Info -Glyphs $Glyphs -Width $Chrome.Width -ConsoleHeight $Chrome.Height -Interactive

    # The replayed output does not end with a line break: a status line
    # printed right after it starts on a line of its own.
    $leadingBreak = ''
    if ($Play.CursorAfterOutput) {
        $leadingBreak = [Environment]::NewLine
        $Play.CursorAfterOutput = $false
    }

    if (($Play.Mode -eq 'Start') -and (-not $Play.StartShown)) {
        foreach ($startRow in @($status.Title, $status.Details, $status.Hints)) {
            if ($startRow) {
                Show-BsnPlayerText -Text ($leadingBreak + $startRow) -Kind 'Line'
                $leadingBreak = ''
            }
        }
        $Play.StartShown = $true
        return
    }

    Show-BsnPlayerText -Text ($leadingBreak + $status.Progress) -Kind 'Line'
    if (($Play.Mode -eq 'Ended') -and $status.Hints) {
        Show-BsnPlayerText -Text $status.Hints -Kind 'Line'
    }
}
