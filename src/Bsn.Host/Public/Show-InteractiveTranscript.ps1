<#
.SYNOPSIS
    Plays back an interactive transcript recording in the console.

.DESCRIPTION
    Replays an asciicast v2/v3 (.cast) file - as recorded by
    Start-InteractiveTranscript or asciinema - in the current console,
    re-emitting the output stream ('o') events with the original timing.
    This is the PowerShell-native equivalent of 'asciinema play', covering
    view scenarios directly inside PowerShell.

    Input ('i') events are not replayed; resize ('r') events are ignored
    (the current console keeps its own size).

    By default the playback is the raw replay: byte for byte the recorded
    output, with the recorded timing, nothing else written to the console.
    No key is read and no status is drawn, so CI, redirected standard I/O
    and piping into another renderer keep working unchanged. Every player
    feature is an explicit opt-in (issue #19):

    RAW REPLAY (default)
        Show-InteractiveTranscript session01.cast
        With -Speed and -IdleTimeLimit, and optionally a time window
        (-Start/-End) and repeats (-Loop until quit, -LoopCount <n> times).

    INTERACTIVE PLAYER (-Interactive)
        Starts on a start frame (file, duration, keys); Space plays. While
        playing, keys are read between the output events:
        - Space or p: pause / resume. Pausing freezes the playback clock;
          resuming continues from the same timestamp.
        - Left / Right: seek -5 s / +5 s. Up or PageUp / Down or PageDown:
          +30 s / -30 s. Home / End: start / end of the window.
        - + / -: speed up / slow down one step (0.1 ... 100), on top of
          the -Speed preset.
        - r: replay from the start of the window.
        - q, Esc or Ctrl+C: quit; the console is restored.
        Seeking forward writes the output of the skipped time at once (no
        waiting for output that is already history); seeking backward
        clears the screen and replays the output from the start of the
        window up to that point, so the screen shows what the recording
        showed then. A cast is a terminal byte stream, not a set of
        screens: that replay is the only way to reconstruct the past.
        A status bar in the last rows of the console shows the position,
        a progress bar, the percentage and the speed, plus the keys of the
        current state. It lives in a scroll region of its own, so the
        replayed output never overwrites it and it never overwrites the
        output; it is repainted about once a second and on every key, never
        per output event. On Windows it also switches VT processing on for
        its duration and restores the console mode it found (a fresh
        PowerShell 7 console starts without it).

    STATUS LINE WITHOUT KEYS (-Progress)
        A single status row with position, bar, percentage and speed for a
        hands-off playback; no key is read (Ctrl+C still stops it).

    The player needs an interactive console. -Interactive refuses
    redirected standard input up front with a clear error instead of
    hanging. When no status bar can be pinned (standard output redirected,
    a console without VT processing, less than 40 columns), -Interactive
    keeps its keys and reports each state change as a plain line, and
    -Progress prints one summary line after the playback.

    On Windows the console output encoding is temporarily switched to
    UTF-8 for the playback and restored afterwards: Windows PowerShell
    5.1 hosts write [Console] output through the console output codepage,
    which would otherwise render characters outside CP437 (e.g. heavy
    box-drawing borders) as literal '?'. The status bar uses Unicode glyphs
    on such a console and an ASCII set otherwise.

.PARAMETER Path
    The asciicast v2/v3 (.cast) file to play back.

.PARAMETER IdleTimeLimit
    When greater than zero (seconds), pauses longer than this limit are
    shortened to it, mirroring asciinema's --idle-time-limit behaviour.
    Zero (default) preserves original timing.

.PARAMETER Speed
    Playback speed multiplier (1 = original speed). Accepts values from
    0.1 (ten times slower) to 100 (one hundred times faster).

.PARAMETER Start
    Plays the recording from this position on (a TimeSpan, for example
    '00:10:00' or ([timespan]::FromSeconds(30)) - a bare number is read
    as ticks). Only the events from that time are played; nothing before
    it is replayed. Default: the beginning of the recording.

.PARAMETER End
    Stops the playback at this position (a TimeSpan). Together with -Start
    it selects the part of the recording to review. Default: the end of the
    recording.

.PARAMETER Interactive
    Runs the interactive player: pause/resume, seeking, speed keys, replay,
    quit, and the status bar with key hints. Requires an interactive
    console (standard input not redirected).

.PARAMETER Progress
    Shows a status line (position, progress bar, percentage, speed) during
    the playback without reading any key. Implied by -Interactive, which
    shows the full three-row status bar.

.PARAMETER Loop
    Repeats the playback until it is quit: Ctrl+C, or q in the interactive
    player. Without -Loop (and -LoopCount) the recording plays once.

.PARAMETER LoopCount
    Repeats the playback this many times (implies -Loop). -LoopCount 3 plays
    the window three times.

.INPUTS
    System.String
        The cast file path from the pipeline.

.OUTPUTS
    None

.EXAMPLE
    Show-InteractiveTranscript -Path .\audit\session01.cast

    Replays the recording at original speed: the raw replay, nothing else.

.EXAMPLE
    Show-InteractiveTranscript -Path .\audit\session01.cast -Speed 4 -IdleTimeLimit 2

    Replays four times faster, skipping pauses longer than two seconds.

.EXAMPLE
    Show-InteractiveTranscript -Path .\audit\session01.cast -Start 00:10:00 -End 00:12:30

    Replays only the part of the recording between 10:00 and 12:30, with
    its original timing.

.EXAMPLE
    Show-InteractiveTranscript -Path .\audit\session01.cast -Interactive

    Opens the player: Space plays, then pause with Space, seek with the
    arrow keys, change speed with +/-, replay with r, quit with q.

.EXAMPLE
    Show-InteractiveTranscript -Path .\demo\intro.cast -Progress -Loop

    Plays the demo in a loop with a status line until Ctrl+C.

.NOTES
    - Without -Interactive and -Progress no key is read and nothing but
      the recorded output is written to the console.
    - All player features work on Windows PowerShell 5.1 and PowerShell 7,
      on Windows, Linux and macOS.
    - Recordings of full-screen TUI applications made at the current
      console height lose their bottom rows under the status bar: make the
      console taller than the recorded size (the start frame shows both),
      or play without -Interactive/-Progress.

.LINK
    https://bsvn.github.io/Lmt.Commons/en-US/Show-InteractiveTranscript.html
#>
function Show-InteractiveTranscript {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [string]$Path,

        [ValidateRange(0, [double]::MaxValue)]
        [double]$IdleTimeLimit = 0,

        [ValidateRange(0.1, 100)]
        [double]$Speed = 1,

        [timespan]$Start = [timespan]::Zero,

        [Nullable[timeSpan]]$End,

        [switch]$Interactive,

        [switch]$Progress,

        [switch]$Loop,

        [ValidateRange(1, [int]::MaxValue)]
        [int]$LoopCount = 0
    )

    process {
        $timeline = Get-BsnCastTimeline -Path $Path

        # Everything that can be refused is refused here, before the console
        # is touched (issue #19): a bad window, or -Interactive without a
        # console to read keys from.
        if ($Start -lt [timespan]::Zero) {
            throw 'The -Start position cannot be negative.'
        }
        if (($null -ne $End) -and ($End -lt [timespan]::Zero)) {
            throw 'The -End position cannot be negative.'
        }

        $endSeconds = $null
        if ($null -ne $End) {
            $endSeconds = [double]$End.TotalSeconds
        }
        $span = Select-BsnCastSpan -Events $timeline.Events -Start ([double]$Start.TotalSeconds) -End $endSeconds
        $passes = Resolve-BsnLoopCount -Loop:$Loop -LoopCount $LoopCount

        $console = $null
        $playerInfo = $null
        if ($Interactive.IsPresent -or $Progress.IsPresent) {
            $console = Test-BsnPlayerConsole
            if ($Interactive.IsPresent -and (-not $console.InputInteractive)) {
                throw 'Interactive playback reads its keys from the console, but standard input is redirected or there is no console (CI, a scheduled job, an embedded shell). Run Show-InteractiveTranscript -Interactive in an interactive console session, or leave -Interactive out: the time window, -Loop and -Progress also work without key handling.'
            }

            $castFile = Get-Item -LiteralPath $Path
            $castWidth = Get-BsnObjectProperty -Object $timeline.Header -Name 'width'
            $castHeight = Get-BsnObjectProperty -Object $timeline.Header -Name 'height'
            $castTerminal = Get-BsnObjectProperty -Object $timeline.Header -Name 'term'
            if ($null -ne $castTerminal) {
                $castWidth = Get-BsnObjectProperty -Object $castTerminal -Name 'cols'
                $castHeight = Get-BsnObjectProperty -Object $castTerminal -Name 'rows'
            }
            $playerInfo = @{
                FileName           = $castFile.Name
                FileSizeBytes      = $castFile.Length
                EventCount         = @($timeline.Events).Count
                CastWidth          = [int]$castWidth
                CastHeight         = [int]$castHeight
                Duration           = [double]$span.Duration
                RecordingDuration  = [double]$timeline.Events[$timeline.Events.Count - 1][0]
            }
        }

        # Windows PowerShell 5.1 (.NET Framework) writes [Console] output
        # through the console OUTPUT CODEPAGE (WriteFile), so playback
        # characters outside that codepage - e.g. OpenCode's heavy
        # box-drawing border U+2503 on an OEM-codepage (437) console - are
        # replaced with literal '?' before rendering, while ASCII and CP437
        # blocks survive (the recorded cast itself is lossless UTF-8; pwsh 7
        # writes via WriteConsoleW and is unaffected). Switch the console
        # output encoding to UTF-8 for the duration of the playback and
        # restore the original afterwards - the same restore discipline the
        # recording engine uses for the live proxy view (issue #5).
        $previousOutputEncoding = [Console]::OutputEncoding
        $changedOutputEncoding = $false
        if ($previousOutputEncoding.CodePage -ne 65001) {
            try {
                [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
                $changedOutputEncoding = $true
            }
            catch {
                # No attached console or a host that refuses the switch (some
                # IDE/redirected setups): playback continues with the current
                # encoding, which is what previous versions did.
                Write-Verbose -Message ('Could not switch the console output encoding to UTF-8 for playback: ' + $_.Exception.Message)
            }
        }

        try {
            if ($Interactive.IsPresent -or $Progress.IsPresent) {
                # The status glyphs follow the encoding the console ended up
                # with: Unicode on a UTF-8 console, ASCII otherwise.
                $glyphs = Get-BsnPlayerGlyphSet -Unicode:([Console]::OutputEncoding.CodePage -eq 65001)
                Invoke-BsnPlayerPlayback -Span $span -Info $playerInfo -Glyphs $glyphs -Console $console -Speed $Speed -IdleTimeLimit $IdleTimeLimit -Interactive:$Interactive.IsPresent -Progress:$Progress.IsPresent -LoopCount $passes
            }
            else {
                Invoke-BsnRawCastPlayback -Events $span.Events -StartTime $span.Start -Speed $Speed -IdleTimeLimit $IdleTimeLimit -LoopCount $passes
            }
        }
        finally {
            if ($changedOutputEncoding) {
                try {
                    [Console]::OutputEncoding = $previousOutputEncoding
                }
                catch {
                    Write-Verbose -Message ('Could not restore the console output encoding: ' + $_.Exception.Message)
                }
            }
        }
    }
}
