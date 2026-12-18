<#
.SYNOPSIS
    Plays a cast window back with the optional status bar and key handling.

.DESCRIPTION
    The player engine behind Show-InteractiveTranscript (issue #19), used
    when -Player or -Progress is asked for. The default raw replay has
    its own loop (Invoke-BsnRawCastPlayback) and stays byte-for-byte what it
    always was; this one adds what the raw loop must never do - read keys,
    paint a status bar, jump in the timeline.

    How it keeps time: the replay never sleeps a whole inter-event gap in
    one go, only slices of at most the poll interval. Between slices it
    reads the keys that are waiting and repaints the status (about once a
    second, and at once on every state change - never per event, so a
    fast-scrolling cast does not flicker). The position clock interpolates
    from the previous event to the pending one over the wait, so pausing
    freezes it exactly where it is and resuming continues from the same
    timestamp; a seek or a speed change re-waits the pending event from the
    current position.

    States: Start (interactive only: the start frame waits for the first
    key), Playing, Paused, Ended (interactive without a loop: waits for
    replay or quit). -Loop repeats the window until quit, -LoopCount <n>
    that many times (both arrive here as a pass count, 0 = until quit).

    All console access goes through seam functions (Read-BsnPlayerKey,
    Wait-BsnPlaybackSlice, Show-BsnPlayerText, Test-BsnPlayerConsole,
    Enter/Exit-BsnPlayerChrome), so the Pester tests drive the whole loop
    with a scripted key sequence and a fake clock.
#>
function Invoke-BsnPlayerPlayback {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [object]$Span,

        [Parameter(Mandatory = $true)]
        [hashtable]$Info,

        [Parameter(Mandatory = $true)]
        [hashtable]$Glyphs,

        [Parameter(Mandatory = $true)]
        [hashtable]$Console,

        [double]$Speed = 1,

        [double]$IdleTimeLimit = 0,

        [switch]$Player,

        [switch]$Progress,

        [int]$LoopCount = 1
    )

    $events = [object[]]$Span.Events
    $eventCount = $events.Count
    $spanStart = [double]$Span.Start
    $duration = [double]$Span.Duration

    # Key polling and status refresh granularity.
    $pollSeconds = 0.05
    $statusRefreshSeconds = 1.0
    # Replayed sequences that change what the chrome relies on: a scroll
    # region (final 'r') or a terminal mode such as the alternate screen or
    # the cursor visibility (final 'h'/'l').
    $terminalModePattern = [regex]::new('\x1b\[[0-9;?]*[hlr]')

    # What the console allows decides the shape of the player: a status bar
    # needs console output, VT processing and room for its rows; keys need
    # console input. Below 40 columns nothing is pinned - a bar that wraps
    # would corrupt the replayed stream.
    $chrome = @{
        Pinned      = $false
        Token       = $null
        Rows        = 0
        Width       = [int]$Console.Width
        Height      = [int]$Console.Height
        Player = $Player.IsPresent
    }
    if ($Console.OutputConsole) {
        if ($Player.IsPresent) { $chrome.Rows = 3 }
        elseif ($Progress.IsPresent) { $chrome.Rows = 1 }
    }
    if (($chrome.Rows -gt 0) -and ($Console.Width -ge 40) -and ($Console.Height -gt $chrome.Rows)) {
        $chrome.Token = Enter-BsnPlayerChrome
        $chrome.Pinned = ($null -ne $chrome.Token)
    }
    $keysUsable = $Player.IsPresent -and $Console.InputInteractive

    if (($chrome.Rows -gt 0) -and (-not $chrome.Pinned)) {
        Write-Verbose -Message 'The console cannot show a status bar (no VT processing, redirected output, or too small): the playback continues without the live bar.'
    }
    if ($Player.IsPresent -and (-not $keysUsable)) {
        Write-Verbose -Message 'Standard input cannot deliver keys: the playback continues without key handling.'
    }

    try {
        if ($chrome.Pinned) {
            Show-BsnPlayerText -Text (Format-BsnPlayerChromeSequence -Kind 'Enter' -Height $chrome.Height -Rows $chrome.Rows) -Kind 'Chrome'
        }

        $play = @{
            Mode             = 'Playing'
            Index            = 0
            Reference        = $spanStart
            Fraction         = 0.0
            Position         = 0.0
            Speed            = [double]$Speed
            SeekLabel        = $null
            SeekWall         = -1.0
            Wall             = 0.0
            Quit             = $false
            Restart          = $false
            Pass             = 1
            LastDrawn        = $null
            StartShown       = $false
            CursorAfterOutput = $false
        }
        if ($Player.IsPresent -and $keysUsable) {
            # Only the very first pass opens on the start frame; a looped or
            # replayed pass starts playing right away. Without usable keys
            # nothing could ever leave the frame, so the playback then plays
            # like the hands-free player from the start.
            $play.Mode = 'Start'
        }

        while (-not $play.Quit) {
            if ($play.Pass -gt 1) {
                $play.Mode = 'Playing'
                $play.Index = 0
                $play.Reference = $spanStart
                $play.Fraction = 0.0
                $play.Position = 0.0
                $play.SeekLabel = $null
                $play.Wall = 0.0
                if ($chrome.Pinned) {
                    Show-BsnPlayerText -Text (Format-BsnPlayerChromeSequence -Kind 'Clear' -Height $chrome.Height -Rows $chrome.Rows) -Kind 'Chrome'
                }
            }
            $play.Restart = $false
            $nextStatusWall = 0.0
            $forceStatus = $true

            while ($true) {
                # End of the window: the loop decides between a repeat and
                # the end state here, so a seek to the end lands in the same
                # place as the last event.
                if ($play.Index -ge $eventCount) {
                    if ($play.Mode -ne 'Ended') {
                        $play.Mode = 'Ended'
                        $play.Position = $duration
                        $forceStatus = $true
                    }
                    if (($LoopCount -eq 0) -or ($play.Pass -lt $LoopCount)) {
                        # Straight into the next pass: no ended frame in between.
                        $play.Restart = $true
                        $forceStatus = $false
                    }
                    elseif (-not ($Player.IsPresent -and $keysUsable)) {
                        # Only an interactive player waits on the ended frame.
                        $play.Quit = $true
                    }
                }

                if (($forceStatus -or ($play.Wall -ge $nextStatusWall)) -and ($chrome.Pinned -or $Player.IsPresent)) {
                    Show-BsnPlayerStatus -Play $play -Info $Info -Glyphs $Glyphs -Chrome $chrome -Force:$forceStatus
                    $forceStatus = $false
                    $nextStatusWall = $play.Wall + $statusRefreshSeconds
                }
                if ($play.Restart -or $play.Quit) {
                    break
                }

                # What is the playback waiting for? Playing: the pending
                # event, for the rest of its wait. Otherwise (start frame,
                # paused, ended): only for keys.
                $waiting = $false
                $eventTime = 0.0
                $gap = 0.0
                $delay = 0.0
                $remaining = 0.0
                if (($play.Index -lt $eventCount) -and ($play.Mode -eq 'Playing')) {
                    $eventTime = [double]$events[$play.Index][0]
                    $gap = $eventTime - $play.Reference
                    if ($gap -lt 0) { $gap = 0.0 }
                    $effectiveGap = $gap
                    if (($IdleTimeLimit -gt 0) -and ($effectiveGap -gt $IdleTimeLimit)) {
                        $effectiveGap = $IdleTimeLimit
                    }
                    $delay = $effectiveGap / $play.Speed
                    $remaining = $delay * (1.0 - $play.Fraction)

                    if ($remaining -le 0) {
                        # Due: show it.
                        $timelineEvent = $events[$play.Index]
                        if ([string]$timelineEvent[1] -eq 'o') {
                            $eventData = [string]$timelineEvent[2]
                            Show-BsnPlayerText -Text $eventData -Kind 'Output'
                            $play.CursorAfterOutput = $true
                            if ($chrome.Pinned -and ($eventData.IndexOf([char]27) -ge 0) -and ($terminalModePattern.IsMatch($eventData))) {
                                Show-BsnPlayerText -Text (Format-BsnPlayerChromeSequence -Kind 'Reassert' -Height $chrome.Height -Rows $chrome.Rows) -Kind 'Chrome'
                            }
                        }
                        $play.Position = $eventTime - $spanStart
                        $play.Reference = $eventTime
                        $play.Fraction = 0.0
                        $play.Index++
                        continue
                    }

                    $waiting = $true
                }

                # Keys are read before the slice, so a press is handled
                # within one poll interval.
                if ($keysUsable) {
                    # @( ): a single action comes back from the pipeline as a
                    # bare string, and nothing as $null.
                    $pendingActions = @()
                    $keysLost = $false
                    try {
                        $pendingActions = @(Read-BsnPlayerKey)
                    }
                    catch {
                        # The console input went away (a closed terminal, a
                        # host that cannot read keys): keep playing rather
                        # than fail or hang. Nothing can leave the start
                        # frame or a pause without keys, so play on; the
                        # ended frame is then left like the hands-free
                        # player's (see above).
                        $keysUsable = $false
                        $keysLost = $true
                        Write-Verbose -Message ('Keys can no longer be read ({0}): the playback continues without key handling.' -f $_.Exception.Message)
                        if (($play.Mode -eq 'Start') -or ($play.Mode -eq 'Paused')) {
                            $play.Mode = 'Playing'
                        }
                    }

                    if ($keysLost) {
                        # Show the new state first, then re-evaluate the wait.
                        $forceStatus = $true
                        continue
                    }

                    if ($pendingActions.Count -gt 0) {
                        $outcome = 'None'
                        foreach ($action in $pendingActions) {
                            $result = Invoke-BsnPlayerAction -Play $play -Action $action -Events $events -SpanStart $spanStart -Duration $duration -Chrome $chrome
                            if ($result -ne 'None') {
                                $outcome = $result
                            }
                            if ($play.Quit -or $play.Restart) {
                                break
                            }
                        }
                        if ($outcome -ne 'None') {
                            # Show the new state first, then re-evaluate the
                            # wait - except on quit, which leaves right away.
                            if (-not $play.Quit) {
                                $forceStatus = $true
                            }
                            continue
                        }
                    }
                }

                $slice = $pollSeconds
                if ($waiting) {
                    $slice = [math]::Min($remaining, $pollSeconds)
                }
                $milliseconds = [int][math]::Round($slice * 1000)
                if ($milliseconds -ge 1) {
                    $slept = Wait-BsnPlaybackSlice -Milliseconds $milliseconds
                }
                else {
                    # Too short to sleep: account the nominal duration, as
                    # the raw replay does for sub-millisecond gaps.
                    $slept = $slice
                }
                if (($slept -le 0) -or [double]::IsNaN($slept)) {
                    $slept = $slice
                }
                $play.Wall += $slept

                if ($waiting) {
                    $play.Fraction = [math]::Min(1.0, ($play.Fraction + ($slept / $delay)))
                    $play.Position = [math]::Min($duration, (($play.Reference - $spanStart) + ($gap * $play.Fraction)))
                }
            }

            $play.Pass++
        }

        if ($Progress.IsPresent -and (-not $Player.IsPresent) -and (-not $chrome.Pinned)) {
            $windowEnd = $null
            if ([double]$Span.End -lt [double]$Info.RecordingDuration) {
                $windowEnd = [Nullable[double]]([double]$Span.End)
            }
            $windowStart = 0.0
            if ([double]$Span.Start -gt 0) { $windowStart = [double]$Span.Start }
            $summary = Format-BsnPlaybackSummary -Played $duration -RecordingDuration ([double]$Info.RecordingDuration) -WindowStart $windowStart -WindowEnd $windowEnd -EventCount $eventCount -Speed $play.Speed -Passes ($play.Pass - 1)
            if ($play.CursorAfterOutput) {
                # The replayed output does not end with a line break: the
                # summary starts on a line of its own.
                $summary = [Environment]::NewLine + $summary
            }
            Show-BsnPlayerText -Text $summary -Kind 'Line'
        }
    }
    finally {
        if ($chrome.Pinned) {
            Show-BsnPlayerText -Text (Format-BsnPlayerChromeSequence -Kind 'Exit' -Height $chrome.Height -Rows $chrome.Rows) -Kind 'Chrome'
            Exit-BsnPlayerChrome -Token $chrome.Token
        }
    }
}
