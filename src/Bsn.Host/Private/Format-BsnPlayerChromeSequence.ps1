<#
.SYNOPSIS
    Builds the VT sequences of the playback player's status chrome.

.DESCRIPTION
    Pure helper (no console interaction): returns the escape sequences for
    one chrome operation as a string, so the exact bytes the player sends to
    the console are pinned by tests. The caller writes them.

    The chrome occupies the last -Rows rows of the console, kept out of the
    replayed stream with a DECSTBM scroll region: the replay scrolls inside
    the rows above it and can never reach the status rows, and the status
    can never overwrite replayed output. The replay's cursor is never left
    behind by a paint: DECSC (ESC 7) remembers it, DECRC (ESC 8) puts it
    back. Nothing here queries the terminal (no cursor-position report),
    which keeps the player clear of the standard input the key polling reads.

    Kinds:
    - Enter: hide the cursor, scroll the screen by -Rows rows so the chrome
      gets blank rows (what was on the screen moves into the scrollback
      instead of being overwritten), move the replay cursor along with its
      content, and set the scroll region.
    - Draw: paint the status rows.
    - Reassert: restore the scroll region and the hidden cursor after the
      replayed output touched them (a recorded TUI sets its own region).
    - Clear: scroll the replay area empty (a backward seek rebuilds the
      screen from the sought position) and home the cursor.
    - Exit: drop the scroll region, erase the chrome rows and show the
      cursor again, leaving the cursor on the first row below the replay.
#>
function Format-BsnPlayerChromeSequence {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('Enter', 'Draw', 'Reassert', 'Clear', 'Exit')]
        [string]$Kind,

        [Parameter(Mandatory = $true)]
        [int]$Height,

        [Parameter(Mandatory = $true)]
        [int]$Rows,

        [hashtable]$Play,

        [hashtable]$Info,

        [hashtable]$Glyphs,

        [switch]$Interactive,

        [int]$Width = 80
    )

    $escape = [string][char]27
    $lineFeed = [string][char]10
    $hideCursor = $escape + '[?25l'

    # The replay needs at least one row of its own.
    $safeHeight = [math]::Max($Height, ($Rows + 1))
    $replayBottom = $safeHeight - $Rows       # last row of the replay area
    $chromeTop = $replayBottom + 1            # first status row
    $scrollRegion = '{0}[1;{1}r' -f $escape, $replayBottom

    switch ($Kind) {
        'Enter' {
            $scroll = $lineFeed * $Rows
            return ($hideCursor + $escape + '7' + $escape + '[r' +
                ('{0}[{1};1H' -f $escape, $safeHeight) + $scroll +
                $scrollRegion + $escape + '8' + ('{0}[{1}A' -f $escape, $Rows) + $hideCursor)
        }

        'Draw' {
            $status = Format-BsnPlayerStatus -Play $Play -Info $Info -Glyphs $Glyphs -Width $Width -ConsoleHeight $Height -Interactive:$Interactive.IsPresent
            $rowTexts = @($status.Progress)
            if ($Interactive.IsPresent -and ($Rows -ge 3)) {
                if ($Play.Mode -eq 'Start') {
                    $rowTexts = @($status.Title, $status.Details, $status.Hints)
                }
                else {
                    $rowTexts = @($status.Separator, $status.Progress, $status.Hints)
                }
            }
            while ($rowTexts.Count -lt $Rows) {
                $rowTexts += ''
            }

            $text = $escape + '7' + $hideCursor + $scrollRegion
            $lineWidth = $Width - 1
            for ($row = 0; $row -lt $Rows; $row++) {
                # Filled up to the console column before the last one, so a
                # repaint clears what stood there; measured as the console
                # shows the row, escape sequences excluded.
                $rowText = [string]$rowTexts[$row]
                $visibleLength = Get-BsnConsoleTextWidth -Text $rowText
                if (($lineWidth -gt 0) -and ($visibleLength -gt $lineWidth) -and ($visibleLength -eq $rowText.Length)) {
                    $rowText = $rowText.Substring(0, $lineWidth)
                    $visibleLength = $lineWidth
                }
                if (($lineWidth -gt 0) -and ($visibleLength -lt $lineWidth)) {
                    $rowText += (' ' * ($lineWidth - $visibleLength))
                }
                $text += ('{0}[{1};1H{2}' -f $escape, ($chromeTop + $row), $rowText)
            }

            return ($text + $escape + '8')
        }

        'Reassert' {
            return ($escape + '7' + $scrollRegion + $hideCursor + $escape + '8')
        }

        'Clear' {
            # Line feeds on the bottom row of the replay area scroll it; one
            # per row moves the whole area into the scrollback.
            return ('{0}[{1};1H{2}{0}H' -f $escape, $replayBottom, ($lineFeed * $replayBottom))
        }

        'Exit' {
            return ($escape + '[r' + ('{0}[{1};1H' -f $escape, $chromeTop) + $escape + '[0J' + $escape + '[?25h')
        }
    }
}
