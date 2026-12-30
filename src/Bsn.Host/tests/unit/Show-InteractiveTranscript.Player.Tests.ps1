BeforeAll {
    $moduleRoot = Split-Path -Parent -Path (Split-Path -Parent -Path $PSScriptRoot)
    $manifestPath = Join-Path -Path $moduleRoot -ChildPath 'Bsn.Host.psd1'
    # The module's DLL may already be loaded in this process (e.g., by PSScriptAnalyzer
    # analyzing the manifest), which makes Import-Module fail with FileLoadException.
    # Fall back to importing the psm1 directly - the assembly is already in memory.
    try {
        Import-Module -Name $manifestPath -Force -ErrorAction 'Stop'
    }
    catch [System.IO.FileLoadException] {
        Import-Module -Name (Join-Path $moduleRoot 'Bsn.Host.psm1') -Force -ErrorAction 'Stop'
    }

    $script:HostModule = Get-Module -Name 'Bsn.Host'
    $script:Escape = [string][char]27
    $script:LineFeed = [string][char]10
    # The module loader runs under Set-StrictMode -Version Latest, but a
    # script block invoked in the module scope does not inherit it: every
    # `& $script:HostModule { ... }` below switches it on first, so the
    # private functions are tested under the mode they run in for real.

    # Timeline of a four-second recording: output every second, with a
    # resize and an input event in between (which a replay must not write).
    $script:Events = @(
        , @(0.0, 'o', 'A')
        , @(1.0, 'o', 'B')
        , @(1.5, 'r', '100x40')
        , @(2.0, 'o', 'C')
        , @(2.5, 'i', 'x')
        , @(3.0, 'o', 'D')
    )

    # The state of a playback 02:13 into an 18:45 window, and what the
    # start frame knows about the recording.
    $script:Info = @{
        FileName      = 'session01.cast'
        FileSizeBytes = 1200000
        EventCount    = 12442
        CastWidth     = 80
        CastHeight    = 24
        Duration      = 1125.0
    }

    function Get-PlayState {
        param(
            [string]$Mode = 'Playing',
            [double]$Position = 133.0,
            [double]$Speed = 1.0,
            [string]$SeekLabel = $null,
            [double]$Wall = 0.0
        )

        return @{
            Mode      = $Mode
            Position  = $Position
            Speed     = $Speed
            SeekLabel = $SeekLabel
            SeekWall  = if ($SeekLabel) { 1.0 } else { -1.0 }
            Wall      = $Wall
        }
    }
}

Describe 'Select-BsnCastSpan' {
    It 'returns the whole recording when no window is given' {
        $span = & $script:HostModule { param($e) Set-StrictMode -Version Latest; Select-BsnCastSpan -Events $e } $script:Events

        $span.Events.Count | Should -Be 6
        $span.Start | Should -Be 0
        $span.End | Should -Be 3
        $span.Duration | Should -Be 3
    }

    It 'keeps only the events inside the window, bounds inclusive' {
        $span = & $script:HostModule { param($e) Set-StrictMode -Version Latest; Select-BsnCastSpan -Events $e -Start 1 -End 2.5 } $script:Events

        (@($span.Events | ForEach-Object -Process { $_[0] }) -join ',') | Should -Be '1,1.5,2,2.5'
        $span.Start | Should -Be 1
        $span.End | Should -Be 2.5
        $span.Duration | Should -Be 1.5
    }

    It 'keeps non-output events in the window: they take time in the replay' {
        $span = & $script:HostModule { param($e) Set-StrictMode -Version Latest; Select-BsnCastSpan -Events $e -Start 0.5 -End 2.5 } $script:Events

        (@($span.Events | ForEach-Object -Process { $_[1] }) -join ',') | Should -Be 'o,r,o,i'
    }

    It 'clamps -End past the recording to the last event: there is nothing to show after it' {
        $span = & $script:HostModule { param($e) Set-StrictMode -Version Latest; Select-BsnCastSpan -Events $e -Start 2 -End 99 } $script:Events

        $span.Events.Count | Should -Be 3
        $span.End | Should -Be 3
        $span.Duration | Should -Be 1
    }

    It 'returns the events themselves, not copies' {
        $span = & $script:HostModule { param($e) Set-StrictMode -Version Latest; Select-BsnCastSpan -Events $e -Start 1 } $script:Events

        [object]::ReferenceEquals($span.Events[0], $script:Events[1]) | Should -BeTrue
    }

    It 'rejects a negative -Start and a negative -End' {
        { & $script:HostModule { param($e) Set-StrictMode -Version Latest; Select-BsnCastSpan -Events $e -Start -1 } $script:Events } | Should -Throw '*-Start must not be negative*'
        { & $script:HostModule { param($e) Set-StrictMode -Version Latest; Select-BsnCastSpan -Events $e -End ([Nullable[double]](-1)) } $script:Events } | Should -Throw '*-End must not be negative*'
    }

    It 'rejects an empty window' {
        { & $script:HostModule { param($e) Set-StrictMode -Version Latest; Select-BsnCastSpan -Events $e -Start 2 -End 2 } $script:Events } | Should -Throw '*window is empty*'
        { & $script:HostModule { param($e) Set-StrictMode -Version Latest; Select-BsnCastSpan -Events $e -Start 3 -End 2 } $script:Events } | Should -Throw '*window is empty*'
    }

    It 'rejects a window without events and says where the recording ends' {
        { & $script:HostModule { param($e) Set-StrictMode -Version Latest; Select-BsnCastSpan -Events $e -Start 10 } $script:Events } | Should -Throw '*None of the recording*6 event*s*window*-Start 10 s to the end*recording is 3 s long*'
        { & $script:HostModule { param($e) Set-StrictMode -Version Latest; Select-BsnCastSpan -Events $e -Start 0.5 -End 0.9 } $script:Events } | Should -Throw '*-Start 0.5 s to -End 0.9 s*'
    }

    It 'handles a cast that has no events at all' {
        { & $script:HostModule { param($e) Set-StrictMode -Version Latest; Select-BsnCastSpan -Events $e } @() } | Should -Throw '*0 event*'
    }
}

Describe 'Get-BsnCastEventIndex' {
    It 'returns the index of the first event strictly after the position' {
        $index = & $script:HostModule { param($e) Set-StrictMode -Version Latest; Get-BsnCastEventIndex -Events $e -After 1.2 } $script:Events

        $index | Should -Be 2
    }

    It 'counts an event at the exact position as shown' {
        # At 2.0 the event of 2.0 has been displayed: the next one is 2.5.
        $index = & $script:HostModule { param($e) Set-StrictMode -Version Latest; Get-BsnCastEventIndex -Events $e -After 2 } $script:Events

        $index | Should -Be 4
    }

    It 'returns 0 before the first event and the count after the last' {
        (& $script:HostModule { param($e) Set-StrictMode -Version Latest; Get-BsnCastEventIndex -Events $e -After -1 } $script:Events) | Should -Be 0
        (& $script:HostModule { param($e) Set-StrictMode -Version Latest; Get-BsnCastEventIndex -Events $e -After 0 } $script:Events) | Should -Be 1
        (& $script:HostModule { param($e) Set-StrictMode -Version Latest; Get-BsnCastEventIndex -Events $e -After 3 } $script:Events) | Should -Be 6
        (& $script:HostModule { param($e) Set-StrictMode -Version Latest; Get-BsnCastEventIndex -Events $e -After 99 } $script:Events) | Should -Be 6
    }

    It 'returns 0 for an empty timeline' {
        (& $script:HostModule { param($e) Set-StrictMode -Version Latest; Get-BsnCastEventIndex -Events $e -After 5 } @()) | Should -Be 0
    }

    It 'agrees with a linear scan over a long, unsorted-looking timeline' {
        # 20000 events with uneven gaps and repeated timestamps: the binary
        # search must land exactly where a scan would.
        $random = [System.Random]::new(4242)
        $time = 0.0
        $many = @(foreach ($i in 1..20000) {
                if (($i % 7) -ne 0) { $time += [math]::Round($random.NextDouble() * 0.05, 6) }
                , @($time, 'o', [string]$i)
            })
        foreach ($probe in @(0, 0.001, 12.34, 56.7, $time, $time + 1, 99999)) {
            $expected = 0
            while (($expected -lt $many.Count) -and ([double]$many[$expected][0] -le $probe)) { $expected++ }
            $actual = & $script:HostModule { param($e, $p) Set-StrictMode -Version Latest; Get-BsnCastEventIndex -Events $e -After $p } $many $probe

            $actual | Should -Be $expected -Because ('position {0}' -f $probe)
        }
    }
}

Describe 'Get-BsnSeekPosition' {
    It 'moves the position by the delta' {
        (& $script:HostModule { Set-StrictMode -Version Latest; Get-BsnSeekPosition -Position 10 -DeltaSeconds 5 -Duration 100 }) | Should -Be 15
        (& $script:HostModule { Set-StrictMode -Version Latest; Get-BsnSeekPosition -Position 10 -DeltaSeconds -5 -Duration 100 }) | Should -Be 5
    }

    It 'clamps to the start and to the end of the window' {
        (& $script:HostModule { Set-StrictMode -Version Latest; Get-BsnSeekPosition -Position 3 -DeltaSeconds -30 -Duration 100 }) | Should -Be 0
        (& $script:HostModule { Set-StrictMode -Version Latest; Get-BsnSeekPosition -Position 95 -DeltaSeconds 30 -Duration 100 }) | Should -Be 100
    }

    It 'refuses a negative duration' {
        { & $script:HostModule { Set-StrictMode -Version Latest; Get-BsnSeekPosition -Position 0 -DeltaSeconds 1 -Duration -1 } } | Should -Throw '*cannot be negative*'
    }
}

Describe 'Format-BsnPlaybackClock' {
    It 'formats minutes and seconds below one hour' {
        (& $script:HostModule { Set-StrictMode -Version Latest; Format-BsnPlaybackClock -Seconds 0 }) | Should -Be '00:00'
        (& $script:HostModule { Set-StrictMode -Version Latest; Format-BsnPlaybackClock -Seconds 59.9 }) | Should -Be '00:59'
        (& $script:HostModule { Set-StrictMode -Version Latest; Format-BsnPlaybackClock -Seconds 133 }) | Should -Be '02:13'
        (& $script:HostModule { Set-StrictMode -Version Latest; Format-BsnPlaybackClock -Seconds 3599 }) | Should -Be '59:59'
    }

    It 'switches to hours from one hour' {
        (& $script:HostModule { Set-StrictMode -Version Latest; Format-BsnPlaybackClock -Seconds 3600 }) | Should -Be '1:00:00'
        (& $script:HostModule { Set-StrictMode -Version Latest; Format-BsnPlaybackClock -Seconds 3733.9 }) | Should -Be '1:02:13'
        (& $script:HostModule { Set-StrictMode -Version Latest; Format-BsnPlaybackClock -Seconds 66600 }) | Should -Be '18:30:00'
    }

    It 'treats negative and impossible input as zero' {
        (& $script:HostModule { Set-StrictMode -Version Latest; Format-BsnPlaybackClock -Seconds -5 }) | Should -Be '00:00'
        (& $script:HostModule { Set-StrictMode -Version Latest; Format-BsnPlaybackClock -Seconds ([double]::NaN) }) | Should -Be '00:00'
    }
}

Describe 'Get-BsnConsoleTextWidth' {
    It 'counts plain text by its characters' {
        (& $script:HostModule { Set-StrictMode -Version Latest; Get-BsnConsoleTextWidth -Text 'abc' }) | Should -Be 3
        (& $script:HostModule { Set-StrictMode -Version Latest; Get-BsnConsoleTextWidth -Text '' }) | Should -Be 0
    }

    It 'does not count VT sequences the console interprets instead of showing' {
        (& $script:HostModule { param($e) Set-StrictMode -Version Latest; Get-BsnConsoleTextWidth -Text ($e + '[7m <PAUSED>' + $e + '[27m') } $script:Escape) | Should -Be 9
        (& $script:HostModule { param($e) Set-StrictMode -Version Latest; Get-BsnConsoleTextWidth -Text ($e + '[1;27r' + $e + '8' + 'x') } $script:Escape) | Should -Be 1
    }

    It 'counts every glyph as one column, whatever its code point' {
        (& $script:HostModule { param($u) Set-StrictMode -Version Latest; Get-BsnConsoleTextWidth -Text $u.PausedTag } ((& $script:HostModule { Set-StrictMode -Version Latest; Get-BsnPlayerGlyphSet -Unicode }))) | Should -Be 10
    }
}

Describe 'Get-BsnPlaybackSpeedStep' {
    It 'steps up and down the ladder from the default speed' {
        (& $script:HostModule { Set-StrictMode -Version Latest; Get-BsnPlaybackSpeedStep -Speed 1 -Direction 1 }) | Should -Be 1.25
        (& $script:HostModule { Set-StrictMode -Version Latest; Get-BsnPlaybackSpeedStep -Speed 1.25 -Direction 1 }) | Should -Be 1.5
        (& $script:HostModule { Set-StrictMode -Version Latest; Get-BsnPlaybackSpeedStep -Speed 1.5 -Direction 1 }) | Should -Be 2
        (& $script:HostModule { Set-StrictMode -Version Latest; Get-BsnPlaybackSpeedStep -Speed 1 -Direction -1 }) | Should -Be 0.75
        (& $script:HostModule { Set-StrictMode -Version Latest; Get-BsnPlaybackSpeedStep -Speed 0.5 -Direction -1 }) | Should -Be 0.25
    }

    It 'lands on the next rung strictly above or below a speed between rungs' {
        (& $script:HostModule { Set-StrictMode -Version Latest; Get-BsnPlaybackSpeedStep -Speed 1.2 -Direction 1 }) | Should -Be 1.25
        (& $script:HostModule { Set-StrictMode -Version Latest; Get-BsnPlaybackSpeedStep -Speed 1.2 -Direction -1 }) | Should -Be 1
    }

    It 'stays at the ends of the ladder' {
        (& $script:HostModule { Set-StrictMode -Version Latest; Get-BsnPlaybackSpeedStep -Speed 100 -Direction 1 }) | Should -Be 100
        (& $script:HostModule { Set-StrictMode -Version Latest; Get-BsnPlaybackSpeedStep -Speed 0.1 -Direction -1 }) | Should -Be 0.1
        (& $script:HostModule { Set-StrictMode -Version Latest; Get-BsnPlaybackSpeedStep -Speed 0.05 -Direction -1 }) | Should -Be 0.05
    }

    It 'walks from the slowest to the fastest rung and back' {
        $speed = 0.1
        $up = @(while ($speed -lt 100) {
                $speed = & $script:HostModule { param($s) Set-StrictMode -Version Latest; Get-BsnPlaybackSpeedStep -Speed $s -Direction 1 } $speed
                $speed
            })
        ($up -join ',') | Should -Be '0.25,0.5,0.75,1,1.25,1.5,2,3,4,6,8,16,32,64,100'

        $speed = 100
        $down = @(while ($speed -gt 0.1) {
                $speed = & $script:HostModule { param($s) Set-StrictMode -Version Latest; Get-BsnPlaybackSpeedStep -Speed $s -Direction -1 } $speed
                $speed
            })
        ($down -join ',') | Should -Be '64,32,16,8,6,4,3,2,1.5,1.25,1,0.75,0.5,0.25,0.1'
    }

    It 'accepts only the two directions' {
        $nowhere = 0

        { & $script:HostModule { param($d) Set-StrictMode -Version Latest; Get-BsnPlaybackSpeedStep -Speed 1 -Direction $d } $nowhere } | Should -Throw
    }
}

Describe 'Resolve-BsnLoopCount' {
    It 'plays once when neither -Loop nor -LoopCount is given' {
        (& $script:HostModule { Set-StrictMode -Version Latest; Resolve-BsnLoopCount -Loop:$false -LoopCount 0 }) | Should -Be 1
    }

    It 'maps the bare -Loop switch to endless repetition' {
        (& $script:HostModule { Set-StrictMode -Version Latest; Resolve-BsnLoopCount -Loop -LoopCount 0 }) | Should -Be 0
    }

    It 'takes -LoopCount as the number of passes, with or without -Loop' {
        (& $script:HostModule { Set-StrictMode -Version Latest; Resolve-BsnLoopCount -Loop:$false -LoopCount 3 }) | Should -Be 3
        (& $script:HostModule { Set-StrictMode -Version Latest; Resolve-BsnLoopCount -Loop -LoopCount 3 }) | Should -Be 3
        (& $script:HostModule { Set-StrictMode -Version Latest; Resolve-BsnLoopCount -Loop:$false -LoopCount 1 }) | Should -Be 1
        (& $script:HostModule { Set-StrictMode -Version Latest; Resolve-BsnLoopCount -Loop:$false -LoopCount 2147483647 }) | Should -Be 2147483647
    }
}

Describe 'Get-BsnPlayerGlyphSet' {
    It 'has the documented ASCII fallback set' {
        $glyphs = & $script:HostModule { Set-StrictMode -Version Latest; Get-BsnPlayerGlyphSet }

        $glyphs.Play | Should -Be '>'
        $glyphs.Pause | Should -Be '||'
        $glyphs.End | Should -Be '='
        $glyphs.Fill | Should -Be '#'
        $glyphs.Empty | Should -Be '.'
        $glyphs.Rule | Should -be '-'
        $glyphs.SeekForward | Should -Be '>>>'
        $glyphs.SeekBackward | Should -Be '<<<'
        $glyphs.To | Should -Be '->'
        $glyphs.LeftRight | Should -Be '<-/->'
        $glyphs.UpDown | Should -Be 'Up/Down'
        $glyphs.Times | Should -Be 'x'
        $glyphs.PlusMinus | Should -Be '+-'
        $glyphs.Pipe | Should -Be '|'
        $glyphs.PausedTag | Should -Be ' <PAUSED>'
    }

    It 'keeps the ASCII set free of non-ASCII characters and escape sequences' {
        # The set exists for consoles whose output encoding is not UTF-8:
        # anything beyond ASCII would arrive as '?' or mojibake there, and
        # an escape sequence needs VT processing the console may not have.
        $glyphs = & $script:HostModule { Set-StrictMode -Version Latest; Get-BsnPlayerGlyphSet }

        foreach ($glyph in $glyphs.Values) {
            [string]$glyph | Should -Match '^[ -~]*$'
        }
    }

    It 'maps every ASCII glyph to its Unicode counterpart' {
        $unicode = & $script:HostModule { Set-StrictMode -Version Latest; Get-BsnPlayerGlyphSet -Unicode }

        $unicode.Play | Should -Be ([string][char]0x25B6)
        $unicode.Pause | Should -Be (([string][char]0x275A) * 2)
        $unicode.End | Should -Be ([string][char]0x25A0)
        $unicode.Fill | Should -Be ([string][char]0x2588)
        $unicode.Empty | Should -Be ([string][char]0x2591)
        $unicode.Rule | Should -Be ([string][char]0x2500)
        $unicode.SeekForward | Should -Be (([string][char]0x27E9) * 3)
        $unicode.SeekBackward | Should -Be (([string][char]0x27E8) * 3)
        $unicode.To | Should -Be ([string][char]0x2192)
        $unicode.LeftRight | Should -Be (([string][char]0x2190) + ([string][char]0x2192))
        $unicode.UpDown | Should -Be (([string][char]0x2191) + ([string][char]0x2193))
        $unicode.Times | Should -Be ([string][char]0x00D7)
        $unicode.PlusMinus | Should -Be ([string][char]0x00B1)
        $unicode.Pipe | Should -Be ([string][char]0x2502)
        $asciiKeys = @(((& $script:HostModule { Set-StrictMode -Version Latest; Get-BsnPlayerGlyphSet })).Keys | Sort-Object)
        (@($unicode.Keys | Sort-Object) -join ',') | Should -Be ($asciiKeys -join ',')
    }

    It 'marks the paused state in inverse video in the Unicode set' {
        $unicode = & $script:HostModule { Set-StrictMode -Version Latest; Get-BsnPlayerGlyphSet -Unicode }

        $unicode.PausedTag | Should -Be ($script:Escape + '[7m ' + [string][char]0x27E8 + 'PAUSED' + [string][char]0x27E9 + ' ' + $script:Escape + '[27m')
    }
}

Describe 'ConvertTo-BsnPlayerAction' {
    # The key table lives in BeforeAll and ONE test walks it, reporting every
    # mismatch at once. It is deliberately not a data-driven
    # `It -ForEach $script:keyCases`: Pester binds -ForEach when the It is
    # defined, and data from BeforeAll - or any $script:-scoped variable -
    # silently yields NO tests (the container is then NotRun, so even an
    # AfterAll guard never runs and nothing fails). Measured on Pester 5.9.1
    # on PowerShell 7 and Windows PowerShell 5.1; that is exactly how this
    # table once ran zero times while the suite stayed green (Codecov was the
    # first to notice: 0% coverage on a tested function).
    BeforeAll {
        # One row per key: the character code, the ConsoleKey, the modifier
        # and the action it must trigger ($null = not a player key).
        # ConsoleKeyInfo's constructor takes three booleans (shift, alt,
        # control), not a ConsoleModifiers value: passing the enum there
        # binds its numeric value to `control`, which turned every Shift row
        # of this table into a Ctrl combination while the table was not
        # running. Build the key info through the function below.
        #
        # Modifiers are resolved by NAME (Shift, Control and Alt exist on
        # every runtime); only "no modifier" needs the zero flag, because
        # .NET Framework (Windows PowerShell 5.1) has no ConsoleModifiers.None
        # and no ConsoleKey.None - .NET Core added those. Never spell the
        # flags as numbers: ConsoleModifiers is Alt = 1, Shift = 2,
        # Control = 4.
        $script:noKey = [System.Enum]::ToObject([System.ConsoleKey], 0)

        function ConvertTo-TestKeyInfo {
            param($Case)

            $modifiers = if ($Case.Modifiers -eq 'None') { [System.ConsoleModifiers]0 } else { [System.ConsoleModifiers]$Case.Modifiers }
            return [System.ConsoleKeyInfo]::new(
                [char][int]$Case.Char, [System.ConsoleKey]$Case.Key,
                (($modifiers -band [System.ConsoleModifiers]::Shift) -ne 0),
                (($modifiers -band [System.ConsoleModifiers]::Alt) -ne 0),
                (($modifiers -band [System.ConsoleModifiers]::Control) -ne 0)
            )
        }

        $script:expectedModifiers = @{}
        foreach ($name in 'None', 'Shift', 'Control', 'Alt') {
            $script:expectedModifiers[$name] = if ($name -eq 'None') { [System.ConsoleModifiers]0 } else { [System.ConsoleModifiers]$name }
        }

        $script:keyCases = @(
            @{ Name = 'Space'; Char = 32; Key = 'Spacebar'; Modifiers = 'None'; Action = 'Pause' }
            @{ Name = 'Enter'; Char = 13; Key = 'Enter'; Modifiers = 'None'; Action = 'Pause' }
            @{ Name = 'lowercase p'; Char = 112; Key = 'P'; Modifiers = 'None'; Action = 'Pause' }
            @{ Name = 'uppercase P (Shift)'; Char = 80; Key = 'P'; Modifiers = 'Shift'; Action = 'Pause' }
            @{ Name = 'Left arrow'; Char = 0; Key = 'LeftArrow'; Modifiers = 'None'; Action = 'Back5' }
            @{ Name = 'Right arrow'; Char = 0; Key = 'RightArrow'; Modifiers = 'None'; Action = 'Forward5' }
            @{ Name = 'Up arrow'; Char = 0; Key = 'UpArrow'; Modifiers = 'None'; Action = 'Forward30' }
            @{ Name = 'PageUp'; Char = 0; Key = 'PageUp'; Modifiers = 'None'; Action = 'Forward30' }
            @{ Name = 'Down arrow'; Char = 0; Key = 'DownArrow'; Modifiers = 'None'; Action = 'Back30' }
            @{ Name = 'PageDown'; Char = 0; Key = 'PageDown'; Modifiers = 'None'; Action = 'Back30' }
            @{ Name = 'Home'; Char = 0; Key = 'Home'; Modifiers = 'None'; Action = 'Home' }
            @{ Name = 'End'; Char = 0; Key = 'End'; Modifiers = 'None'; Action = 'End' }
            @{ Name = 'lowercase r'; Char = 114; Key = 'R'; Modifiers = 'None'; Action = 'Replay' }
            @{ Name = 'plus (numpad)'; Char = 43; Key = 'Add'; Modifiers = 'None'; Action = 'Faster' }
            @{ Name = 'plus (Shift+=)'; Char = 43; Key = 'OemPlus'; Modifiers = 'Shift'; Action = 'Faster' }
            @{ Name = 'equals key'; Char = 61; Key = 'OemPlus'; Modifiers = 'None'; Action = 'Faster' }
            @{ Name = 'minus'; Char = 45; Key = 'Subtract'; Modifiers = 'None'; Action = 'Slower' }
            @{ Name = 'minus (OemMinus)'; Char = 45; Key = 'OemMinus'; Modifiers = 'None'; Action = 'Slower' }
            @{ Name = 'underscore'; Char = 95; Key = 'OemMinus'; Modifiers = 'Shift'; Action = 'Slower' }
            @{ Name = 'lowercase q'; Char = 113; Key = 'Q'; Modifiers = 'None'; Action = 'Quit' }
            @{ Name = 'uppercase Q'; Char = 81; Key = 'Q'; Modifiers = 'Shift'; Action = 'Quit' }
            @{ Name = 'Escape'; Char = 27; Key = 'Escape'; Modifiers = 'None'; Action = 'Quit' }
            @{ Name = 'Ctrl+C delivered as a key'; Char = 3; Key = 'C'; Modifiers = 'Control'; Action = 'Quit' }
            @{ Name = 'any other letter'; Char = 122; Key = 'Z'; Modifiers = 'None'; Action = $null }
            @{ Name = 'Ctrl+R (a host shortcut, not a player key)'; Char = 18; Key = 'R'; Modifiers = 'Control'; Action = $null }
            @{ Name = 'Alt+Left'; Char = 0; Key = 'LeftArrow'; Modifiers = 'Alt'; Action = $null }
        )
    }

    It 'maps every key of the table to its action' {
        $mismatches = [System.Collections.Generic.List[string]]::new()
        $keyCount = 0
        foreach ($case in $script:keyCases) {
            $keyCount++
            $info = ConvertTo-TestKeyInfo -Case $case
            $info.Modifiers | Should -Be $script:expectedModifiers[$case.Modifiers] -Because ('the test must press {0} with the intended modifier' -f $case.Name)
            $result = & $script:HostModule { param($k) Set-StrictMode -Version Latest; ConvertTo-BsnPlayerAction -KeyInfo $k } $info

            if ($result -ne $case.Action) {
                $mismatches.Add(('{0}: expected [{1}], got [{2}]' -f $case.Name, $case.Action, $result))
            }
        }

        $keyCount | Should -Be 26 -Because 'the whole table is walked'
        $mismatches.Count | Should -Be 0 -Because ('every key must map to its action (mismatches: {0})' -f ($mismatches -join '; '))
    }

    It 'maps a key that is pressed with no modifier and reported by character only' {
        # .NET Core's Console.ReadKey reports a character it cannot name as
        # ConsoleKey.None (the zero key value, made portably below; .NET
        # Framework has no such report); the sign keys and letters still map.
        $plus = [System.ConsoleKeyInfo]::new('+', $script:noKey, $false, $false, [System.ConsoleModifiers]0)
        $minus = [System.ConsoleKeyInfo]::new('-', $script:noKey, $false, $false, [System.ConsoleModifiers]0)
        $q = [System.ConsoleKeyInfo]::new('Q', $script:noKey, $false, $false, [System.ConsoleModifiers]0)

        (& $script:HostModule { param($k) Set-StrictMode -Version Latest; ConvertTo-BsnPlayerAction -KeyInfo $k } $plus) | Should -Be 'Faster'
        (& $script:HostModule { param($k) Set-StrictMode -Version Latest; ConvertTo-BsnPlayerAction -KeyInfo $k } $minus) | Should -Be 'Slower'
        (& $script:HostModule { param($k) Set-StrictMode -Version Latest; ConvertTo-BsnPlayerAction -KeyInfo $k } $q) | Should -Be 'Quit'
    }
}

Describe 'Format-BsnPlayerStatus' {
    BeforeAll {
        $script:AsciiGlyphs = & $script:HostModule { Set-StrictMode -Version Latest; Get-BsnPlayerGlyphSet }
        $script:UnicodeGlyphs = & $script:HostModule { Set-StrictMode -Version Latest; Get-BsnPlayerGlyphSet -Unicode }

        function Get-Status {
            param($Play, [hashtable]$Glyphs = $script:AsciiGlyphs, [int]$Width = 80, [switch]$Player)

            return & $script:HostModule {
                param($p, $i, $g, $w, $playerMode)
                Set-StrictMode -Version Latest
                Format-BsnPlayerStatus -Play $p -Info $i -Glyphs $g -Width $w -ConsoleHeight 30 -Player:$playerMode
            } $Play $script:Info $Glyphs $Width $Player.IsPresent
        }
    }

    Context 'progress line' {
        It 'shows state, clock, bar, percentage and speed while playing' {
            $status = Get-Status (Get-PlayState -Position 133)

            # 11.8% of a 45-character bar is 5 characters of fill.
            $status.Progress | Should -Be ('> 02:13 / 18:45  [' + ('#' * 5) + ('.' * 40) + ']    11.8%  x1.0')
        }

        It 'never exceeds the console width minus one column' {
            # Below 40 columns the player pins no bar at all (see
            # Invoke-BsnPlayerPlayback), so the fixed fields only have to
            # fit from there up.
            foreach ($width in 200, 120, 100, 80, 60, 45, 40) {
                $status = Get-Status (Get-PlayState -Position 133 -Speed 100) -Width $width
                $visible = & $script:HostModule { param($t) Set-StrictMode -Version Latest; Get-BsnConsoleTextWidth -Text $t } $status.Progress

                $visible | Should -BeLessOrEqual ($width - 1) -Because ('width {0}' -f $width)
            }
        }

        It 'shrinks the bar with the console and drops it when there is no room' {
            (Get-Status (Get-PlayState -Position 133) -Width 60).Progress | Should -Be ('> 02:13 / 18:45  [' + ('#' * 3) + ('.' * 22) + ']    11.8%  x1.0')
            (Get-Status (Get-PlayState -Position 133) -Width 45).Progress | Should -Be ('> 02:13 / 18:45  [#.........]    11.8%  x1.0')
            (Get-Status (Get-PlayState -Position 133) -Width 20).Progress | Should -Be '> 02:13 / 18:45    11.8%  x1.0'
        }

        It 'marks the paused state after the clock' {
            (Get-Status (Get-PlayState -Mode 'Paused')).Progress | Should -Be ('|| 02:13 / 18:45 <PAUSED>  [' + ('#' * 4) + ('.' * 31) + ']    11.8%  x1.0')
        }

        It 'marks the ended state' {
            (Get-Status (Get-PlayState -Mode 'Ended' -Position 1125)).Progress | Should -Be ('= 18:45 / 18:45  [' + ('#' * 44) + ']    100.0%  x1.0')
        }

        It 'formats hours in both clocks and the speed without trailing zeros' {
            $longInfo = @{ Duration = 66600.0; EventCount = 5; FileSizeBytes = 512; CastWidth = 0; CastHeight = 0; FileName = 'x.cast' }
            $status = & $script:HostModule { param($p, $i, $g) Set-StrictMode -Version Latest; Format-BsnPlayerStatus -Play $p -Info $i -Glyphs $g -Width 80 } (Get-PlayState -Position 3733 -Speed 2) $longInfo $script:AsciiGlyphs

            $status.Progress | Should -Be ('> 1:02:13 / 18:30:00  [' + ('#' * 2) + ('.' * 39) + ']    5.6%  x2.0')
        }

        It 'shows the seek jump in place of the state while it is fresh' {
            (Get-Status (Get-PlayState -Position 192 -SeekLabel '+30s' -Wall 0.2)).Progress | Should -Be ('>>> +30s -> 03:12 / 18:45  [' + ('#' * 6) + ('.' * 29) + ']    17.1%  x1.0')
            (Get-Status (Get-PlayState -Position 128 -SeekLabel '-5s' -Wall 0.2)).Progress | Should -BeLike '<<< -5s -> 02:08 / 18:45*'
        }

        It 'returns to the state once the seek label has expired' {
            $status = Get-Status (Get-PlayState -Mode 'Paused' -Position 192 -SeekLabel '+30s' -Wall 1.5)

            $status.Progress | Should -BeLike '|| 03:12 / 18:45 <PAUSED>*'
        }

        It 'reports 100% for a window without duration' {
            $status = & $script:HostModule { param($p, $i, $g) Set-StrictMode -Version Latest; Format-BsnPlayerStatus -Play $p -Info $i -Glyphs $g -Width 80 } (Get-PlayState -Mode 'Ended' -Position 0) @{ Duration = 0.0; EventCount = 1; FileSizeBytes = 1; CastWidth = 0; CastHeight = 0; FileName = 'x.cast' } $script:AsciiGlyphs

            $status.Progress | Should -Match '100\.0%'
        }

        It 'formats numbers Western whatever the locale' {
            $previousCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
            try {
                [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('de-DE')

                (Get-Status (Get-PlayState -Position 133 -Speed 1.25)).Progress | Should -BeLike '*11.8%  x1.25'
            }
            finally {
                [System.Threading.Thread]::CurrentThread.CurrentCulture = $previousCulture
            }
        }
    }

    Context 'key hints' {
        It 'lists the keys of each state, the important ones first' {
            (Get-Status (Get-PlayState -Mode 'Start' -Position 0) -Player).Hints | Should -Be 'Space play | q quit'
            (Get-Status (Get-PlayState) -Player).Hints | Should -Be 'Space pause | <-/-> +-5s | Home/End | r replay | +/- speed | q quit'
            (Get-Status (Get-PlayState -Mode 'Paused') -Player).Hints | Should -Be 'Space resume | <-/-> seek | Home/End | r replay | +/- speed | q quit'
            (Get-Status (Get-PlayState -Mode 'Ended' -Position 1125) -Player).Hints | Should -Be 'r replay | q quit'
        }

        It 'adds the long jumps when the console is wide enough' {
            (Get-Status (Get-PlayState) -Width 120 -Player).Hints | Should -Be 'Space pause | <-/-> +-5s | Up/Down PgUp/PgDn +-30s | Home/End | r replay | +/- speed | q quit'
        }

        It 'drops the least important hints first on a narrow console' {
            (Get-Status (Get-PlayState) -Width 60 -Player).Hints | Should -Be 'Space pause | <-/-> +-5s | Home/End | r replay | q quit'
        }

        It 'drops the hints line entirely below 60 columns' {
            (Get-Status (Get-PlayState) -Width 59 -Player).Hints | Should -Be ''
        }

        It 'has no hints without -Player' {
            (Get-Status (Get-PlayState)).Hints | Should -Be ''
        }
    }

    Context 'start frame' {
        It 'describes the file, its duration and the console' {
            $status = Get-Status (Get-PlayState -Mode 'Start' -Position 0) -Width 80 -Player

            $status.Title | Should -Be 'Bsn.Host transcript player  -  session01.cast'
            $status.Details | Should -Be '  duration 18:45 (12442 events, 1.1 MB)   console 80x30 (cast 80x24)'
        }

        It 'leaves the recorded size out when the header does not carry one' {
            $status = & $script:HostModule { param($p, $i, $g) Set-StrictMode -Version Latest; Format-BsnPlayerStatus -Play $p -Info $i -Glyphs $g -Width 80 -ConsoleHeight 30 -Player } (Get-PlayState -Mode 'Start' -Position 0) @{ Duration = 1125.0; EventCount = 12442; FileSizeBytes = 900; CastWidth = 0; CastHeight = 0; FileName = 'v3.cast' } $script:AsciiGlyphs

            $status.Details | Should -Be '  duration 18:45 (12442 events, 900 B)   console 80x30'
        }

        It 'drops the details row on a narrow console' {
            (Get-Status (Get-PlayState -Mode 'Start' -Position 0) -Width 59 -Player).Details | Should -Be ''
        }
    }

    Context 'separator and Unicode glyphs' {
        It 'draws a rule as wide as the console' {
            (Get-Status (Get-PlayState)).Separator | Should -Be ('-' * 79)
        }

        It 'uses the Unicode glyphs and inverse video for the paused state' {
            $status = Get-Status (Get-PlayState -Mode 'Paused' -Position 133 -Speed 1.5) -Glyphs $script:UnicodeGlyphs -Width 80 -Player

            # 26 visible columns before the bar (the inverse-video tag's
            # escape sequences are not among them): 4 of 34 for 11.8%.
            $status.Progress | Should -Be (([string][char]0x275A) * 2 + ' 02:13 / 18:45' + $script:Escape + '[7m ' + [string][char]0x27E8 + 'PAUSED' + [string][char]0x27E9 + ' ' + $script:Escape + '[27m  [' + (([string][char]0x2588) * 4) + (([string][char]0x2591) * 30) + ']    11.8%  ' + [string][char]0x00D7 + '1.5')
            $status.Hints | Should -Be ('Space resume ' + [string][char]0x2502 + ' ' + [string][char]0x2190 + [string][char]0x2192 + ' seek ' + [string][char]0x2502 + ' Home/End ' + [string][char]0x2502 + ' r replay ' + [string][char]0x2502 + ' +/- speed ' + [string][char]0x2502 + ' q quit')
        }

        It 'renders the inverse-video paused tag to exactly the ASCII text width' {
            # The escape sequences are invisible: a Unicode line and its
            # ASCII counterpart have to be the same length on screen, or the
            # bar would end at a different column on the two consoles.
            $unicode = Get-Status (Get-PlayState -Mode 'Paused' -Position 133) -Glyphs $script:UnicodeGlyphs -Width 80
            $ascii = Get-Status (Get-PlayState -Mode 'Paused' -Position 133)

            $visibleLength = ($unicode.Progress -replace ($script:Escape + '\[[0-9;]*[A-Za-z]'), '').Length
            $visibleLength | Should -Be $ascii.Progress.Length
        }
    }
}

Describe 'Format-BsnPlaybackSummary' {
    It 'reports a whole recording' {
        (& $script:HostModule { Set-StrictMode -Version Latest; Format-BsnPlaybackSummary -Played 1125 -RecordingDuration 1125 -EventCount 12442 -Speed 1 }) | Should -Be 'Played 18:45 (12442 events) at speed x1.0.'
    }

    It 'reports the window, the recording and the number of passes' {
        (& $script:HostModule { Set-StrictMode -Version Latest; Format-BsnPlaybackSummary -Played 150 -RecordingDuration 1125 -WindowStart 600 -WindowEnd ([Nullable[double]]750) -EventCount 731 -Speed 2 -Passes 3 }) | Should -Be 'Played 02:30 of 18:45 (10:00-12:30, 731 events, 3 passes) at speed x2.0.'
    }

    It 'says when the window runs to the end of the recording' {
        (& $script:HostModule { Set-StrictMode -Version Latest; Format-BsnPlaybackSummary -Played 525 -RecordingDuration 1125 -WindowStart 600 -EventCount 900 -Speed 1 }) | Should -Be 'Played 08:45 of 18:45 (10:00-end, 900 events) at speed x1.0.'
    }
}

Describe 'Format-BsnPlayerChromeSequence' {
    BeforeAll {
        function Get-Sequence {
            param([string]$Kind, [int]$Height = 30, [int]$Rows = 3, $Play = $null, [switch]$Player, [int]$Width = 80)

            $parameters = @{ Kind = $Kind; Height = $Height; Rows = $Rows; Width = $Width }
            if ($null -ne $Play) {
                $parameters.Play = $Play
                $parameters.Info = $script:Info
                $parameters.Glyphs = & $script:HostModule { Set-StrictMode -Version Latest; Get-BsnPlayerGlyphSet }
                $parameters.Player = $Player.IsPresent
            }

            return & $script:HostModule { param($p) Set-StrictMode -Version Latest; Format-BsnPlayerChromeSequence @p } $parameters
        }

        $script:RowOne = '> 02:13 / 18:45  [' + ('#' * 5) + ('.' * 40) + ']    11.8%  x1.0'
    }

    It 'enters: hides the cursor, scrolls room for the bar, moves the replay cursor along and sets the scroll region' {
        $sequence = Get-Sequence -Kind 'Enter'

        $sequence | Should -Be ($script:Escape + '[?25l' + $script:Escape + '7' + $script:Escape + '[r' + $script:Escape + '[30;1H' + ($script:LineFeed * 3) + $script:Escape + '[1;27r' + $script:Escape + '8' + $script:Escape + '[3A' + $script:Escape + '[?25l')
    }

    It 'paints the three interactive rows on the last three console rows' {
        $sequence = Get-Sequence -Kind 'Draw' -Play (Get-PlayState) -Player

        $sequence | Should -Be ($script:Escape + '7' + $script:Escape + '[?25l' + $script:Escape + '[1;27r' +
            $script:Escape + '[28;1H' + ('-' * 79) +
            $script:Escape + '[29;1H' + $script:RowOne +
            $script:Escape + '[30;1H' + ('Space pause | <-/-> +-5s | Home/End | r replay | +/- speed | q quit'.PadRight(79)) +
            $script:Escape + '8')
    }

    It 'paints the start frame in place of rule, progress and hints' {
        $sequence = Get-Sequence -Kind 'Draw' -Play (Get-PlayState -Mode 'Start' -Position 0) -Player

        $sequence.Contains($script:Escape + '[28;1H' + 'Bsn.Host transcript player  -  session01.cast'.PadRight(79)) | Should -BeTrue
        $sequence.Contains($script:Escape + '[29;1H' + '  duration 18:45 (12442 events, 1.1 MB)   console 80x30 (cast 80x24)'.PadRight(79)) | Should -BeTrue
        $sequence.Contains($script:Escape + '[30;1H' + 'Space play | q quit'.PadRight(79) + $script:Escape + '8') | Should -BeTrue
    }

    It 'paints a single status row without -Player' {
        $sequence = Get-Sequence -Kind 'Draw' -Rows 1 -Play (Get-PlayState)

        $sequence | Should -Be ($script:Escape + '7' + $script:Escape + '[?25l' + $script:Escape + '[1;29r' + $script:Escape + '[30;1H' + $script:RowOne + $script:Escape + '8')
    }

    It 'blanks the chrome rows a state does not use, so a repaint clears what stood there' {
        # Three chrome rows but no start frame or hints to put in them: the
        # rows beyond the progress line are written as blanks to the full
        # width instead of being skipped.
        $sequence = Get-Sequence -Kind 'Draw' -Rows 3 -Play (Get-PlayState)

        $sequence | Should -Be ($script:Escape + '7' + $script:Escape + '[?25l' + $script:Escape + '[1;27r' +
            $script:Escape + '[28;1H' + $script:RowOne +
            $script:Escape + '[29;1H' + (' ' * 79) +
            $script:Escape + '[30;1H' + (' ' * 79) +
            $script:Escape + '8')
    }

    It 'restores the scroll region and the hidden cursor after replayed terminal modes' {
        (Get-Sequence -Kind 'Reassert') | Should -Be ($script:Escape + '7' + $script:Escape + '[1;27r' + $script:Escape + '[?25l' + $script:Escape + '8')
    }

    It 'clears by scrolling the replay area into the scrollback and homing the cursor' {
        (Get-Sequence -Kind 'Clear') | Should -Be ($script:Escape + '[27;1H' + ($script:LineFeed * 27) + $script:Escape + 'H')
    }

    It 'exits by dropping the scroll region, erasing the bar and showing the cursor' {
        (Get-Sequence -Kind 'Exit') | Should -Be ($script:Escape + '[r' + $script:Escape + '[28;1H' + $script:Escape + '[0J' + $script:Escape + '[?25h')
    }

    It 'keeps at least one row for the replay however small the console' {
        $sequence = Get-Sequence -Kind 'Draw' -Height 3 -Rows 3 -Play (Get-PlayState) -Player

        $sequence.Contains($script:Escape + '[1;1r') | Should -BeTrue
        $sequence.Contains($script:Escape + '[2;1H') | Should -BeTrue
        $sequence.Contains($script:Escape + '[4;1H') | Should -BeTrue
        $sequence.Contains($script:Escape + '[5;1H') | Should -BeFalse
    }

    It 'never lets a row reach the last console column' {
        # The player pins no bar below 40 columns; the builder still has to
        # hold the line on a console that shrinks under a running playback
        # and never wrap into the replay area.
        foreach ($width in 30, 40, 80, 200) {
            $sequence = Get-Sequence -Kind 'Draw' -Rows 1 -Play (Get-PlayState) -Width $width
            $row = [regex]::Match($sequence, ('(?<=1H)[^{0}]*' -f [regex]::Escape($script:Escape))).Value

            $row.Length | Should -Be ($width - 1) -Because ('width {0}' -f $width)
        }
    }

    It 'pads a row with escape sequences up to the console column, not the string length' {
        $unicode = & $script:HostModule { Set-StrictMode -Version Latest; Get-BsnPlayerGlyphSet -Unicode }
        $sequence = & $script:HostModule {
            param($p, $i, $g)
            Set-StrictMode -Version Latest
            Format-BsnPlayerChromeSequence -Kind 'Draw' -Height 30 -Rows 1 -Play $p -Info $i -Glyphs $g -Width 80
        } (Get-PlayState -Mode 'Paused' -Speed 1.5) $script:Info $unicode
        $row = [regex]::Match($sequence, ('(?<=1H).*?(?={0}8)' -f [regex]::Escape($script:Escape))).Value

        (& $script:HostModule { param($t) Set-StrictMode -Version Latest; Get-BsnConsoleTextWidth -Text $t } $row) | Should -Be 79
    }

    It 'never queries the terminal' {
        # A cursor-position report (CSI 6n) would be answered on standard
        # input, where the player polls for keys: nothing may ask for it.
        foreach ($kind in 'Enter', 'Reassert', 'Clear', 'Exit') {
            $sequence = Get-Sequence -Kind $kind

            $sequence.Contains('6n') | Should -BeFalse -Because $kind
        }
    }
}
