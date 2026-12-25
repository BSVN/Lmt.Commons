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

    $script:ModuleRoot = $moduleRoot
    $script:HostModule = Get-Module -Name 'Bsn.Host'
    $script:Escape = [string][char]27
    $script:Windows = & (Get-Module -Name 'Bsn.Common') { [BsnOperatingSystem]::Windows }
    # The module loader runs under Set-StrictMode -Version Latest, but a
    # script block invoked in the module scope does not inherit it: every
    # `& $script:HostModule { ... }` below switches it on first, so the
    # player engine is tested under the mode it runs in for real.

    function Write-CastFile {
        param([string]$Name, [object[]]$Events)

        $path = Join-Path -Path $script:WorkDirectory -ChildPath $Name
        $lines = @('{"version": 2, "width": 80, "height": 24, "timestamp": 1793895000, "env": {"TERM": "xterm-256color"}}')
        $lines += @($Events | ForEach-Object -Process { '[{0}, "{1}", {2}]' -f ([double]$_[0]).ToString([System.Globalization.CultureInfo]::InvariantCulture), $_[1], (ConvertTo-Json -InputObject ([string]$_[2]) -Compress) })
        Set-Content -LiteralPath $path -Value $lines -Encoding UTF8
        return $path
    }

    function Get-Window {
        param([string]$Path, [double]$Start = 0, [Nullable[double]]$End = $null)

        $events = @(& $script:HostModule { param($p) Set-StrictMode -Version Latest; (Get-BsnCastTimeline -Path $p).Events } $Path)
        $span = & $script:HostModule { param($e, $s, $en) Set-StrictMode -Version Latest; Select-BsnCastSpan -Events $e -Start $s -End $en } $events $Start $End
        $lastTime = [double]$events[$events.Count - 1][0]
        return @{
            Span = $span
            Info = @{
                FileName          = (Split-Path -Leaf -Path $Path)
                FileSizeBytes     = (Get-Item -LiteralPath $Path).Length
                EventCount        = $events.Count
                CastWidth         = 80
                CastHeight        = 24
                Duration          = [double]$span.Duration
                RecordingDuration = $lastTime
            }
        }
    }

    # Runs the player engine exactly as the cmdlet would, against the fake
    # console the mocks provide. -VerboseLog returns the verbose messages of
    # the playback instead of nothing.
    # One work directory for the whole file: the helpers below are defined
    # here and must not depend on the TestDrive of the block that calls them.
    $script:WorkDirectory = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath ('bsn-player-tests-' + [guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType 'Directory' -Path $script:WorkDirectory -Force

    # A cast with one output event per second (A at 0 s ... L at 11 s).
    $script:CastPath = Write-CastFile -Name 'player.cast' -Events @(0..11 | ForEach-Object -Process { , @([double]$_, 'o', [string][char](65 + $_)) })
    $script:LongCast = Get-Window -Path $script:CastPath
    $script:AsciiGlyphs = & $script:HostModule { Set-StrictMode -Version Latest; Get-BsnPlayerGlyphSet }

    $script:ChildScriptPath = Join-Path -Path $script:WorkDirectory -ChildPath 'show-player-child.ps1'
    @'
param($ModuleRoot, $CastPath, [switch]$Player, [switch]$Progress, [switch]$LoopSwitch, [int]$LoopCount = 0, [string]$Start = '', [string]$End = '')
$ErrorActionPreference = 'Stop'
$env:PSModulePath = (Split-Path -Parent -Path $ModuleRoot) + [System.IO.Path]::PathSeparator + $env:PSModulePath
Import-Module (Join-Path $ModuleRoot 'Bsn.Host.psd1') -Force
$parameters = @{ Path = $CastPath; Speed = 100 }
if ($Player) { $parameters.Player = $true }
if ($Progress) { $parameters.Progress = $true }
if ($LoopSwitch) { $parameters.Loop = $true }
if ($LoopCount -gt 0) { $parameters.LoopCount = $LoopCount }
if ($Start) { $parameters.Start = [timespan]$Start }
if ($End) { $parameters.End = [timespan]$End }
try {
    Show-InteractiveTranscript @parameters
    exit 0
}
catch {
    [Console]::Error.Write($_.Exception.Message)
    exit 1
}
'@ | Set-Content -LiteralPath $script:ChildScriptPath -Encoding UTF8

    function Invoke-TestPlayer {
        param(
            $Window = $script:LongCast,
            [switch]$Player,
            [switch]$Progress,
            [int]$LoopCount = 1,
            [double]$Speed = 1,
            [double]$IdleTimeLimit = 0,
            [switch]$Unicode,
            [switch]$VerboseLog
        )

        $glyphs = if ($Unicode.IsPresent) { & $script:HostModule { Set-StrictMode -Version Latest; Get-BsnPlayerGlyphSet -Unicode } } else { $script:AsciiGlyphs }
        $console = $script:Console
        $output = & $script:HostModule {
            param($span, $info, $glyphs, $console, $speed, $idle, $playerMode, $progress, $loop)
            Set-StrictMode -Version Latest
            Invoke-BsnPlayerPlayback -Span $span -Info $info -Glyphs $glyphs -Console $console -Speed $speed -IdleTimeLimit $idle -Player:$playerMode -Progress:$progress -LoopCount $loop -Verbose 4>&1
        } $Window.Span $Window.Info $glyphs $console $Speed $IdleTimeLimit $Player.IsPresent $Progress.IsPresent $LoopCount
        if ($VerboseLog.IsPresent) {
            # The engine writes nothing to the pipeline: the verbose stream
            # (merged into the output) is all there is.
            return @($output | ForEach-Object -Process { [string]$_ })
        }
    }

    # Fake console helpers.
    function Add-Key {
        param([double]$At, [string]$Action)

        $script:Keys.Add([pscustomobject]@{ At = $At; Action = $Action })
    }

    function Get-OutputWrite {
        param([string]$Text)

        return @($script:Written | Where-Object { $_.Kind -eq 'Output' -and ($_.Text -eq $Text) })
    }

    function Get-OutputText {
        return ( -join @($script:Written | Where-Object { $_.Kind -eq 'Output' } | ForEach-Object -Process { $_.Text }))
    }

    # Emission times on the fake clock: the clock advances in whole
    # milliseconds and keys are read on slice boundaries, so times are exact
    # to about a millisecond.
    function Get-EmittedClock {
        param([string]$Text, [switch]$Last)

        $writes = @(Get-OutputWrite -Text $Text)
        if ($Last.IsPresent) {
            return [math]::Round($writes[$writes.Count - 1].Clock, 3)
        }
        return [math]::Round($writes[0].Clock, 3)
    }

    function Get-EmittedClockList {
        param([string]$Text)

        return @(Get-OutputWrite -Text $Text | ForEach-Object -Process { [math]::Round($_.Clock, 3) })
    }

    function Get-LineList {
        return @($script:Written | Where-Object { $_.Kind -eq 'Line' } | ForEach-Object -Process { $_.Text })
    }

    function Get-ChromeTextList {
        param([string]$Containing = '')

        return @($script:Written | Where-Object { $_.Kind -eq 'Chrome' -and ((-not $Containing) -or $_.Text.Contains($Containing)) } | ForEach-Object -Process { $_.Text })
    }

    # The status paints: chrome writes that start like a Draw (DECSC, hide cursor).
    function Get-StatusPaintList {
        return @($script:Written | Where-Object { $_.Kind -eq 'Chrome' -and $_.Text.StartsWith($script:Escape + '7' + $script:Escape + '[?25l') })
    }

    function Get-WriteAfterOutput {
        param([string]$Text)

        for ($position = 0; $position -lt ($script:Written.Count - 1); $position++) {
            if (($script:Written[$position].Kind -eq 'Output') -and ($script:Written[$position].Text -eq $Text)) {
                return $script:Written[$position + 1]
            }
        }
        return $null
    }

    # The fake clock advances in whole milliseconds and keys are read on
    # slice boundaries, so times are exact only to about a slice.
    function Assert-Near {
        param([double]$Actual, [double]$Expected, [double]$Tolerance = 0.0005, [string]$Because = '')

        if ([math]::Abs($Actual - $Expected) -gt $Tolerance) {
            throw ('Expected {0} to be within {1} of {2}.{3}' -f $Actual, $Tolerance, $Expected, $(if ($Because) { ' ' + $Because } else { '' }))
        }
    }

    # The cmdlet in a child process with every standard stream redirected:
    # standard output is then exactly what the playback wrote. The streams
    # are read as raw bytes on purpose - Start-Process -RedirectStandard*
    # routes a child's output through a PowerShell helper whose file
    # redirection re-encodes it line by line on Unix (it appends the line
    # break the recording does not end with), which would defeat a
    # byte-for-byte comparison.
    function Invoke-PlayerChild {
        param(
            [string]$Shell,
            [switch]$Player,
            [switch]$Progress,
            [switch]$LoopSwitch,
            [int]$LoopCount = 0,
            [string]$Start = '',
            [string]$End = ''
        )

        if ($Shell -eq 'pwsh') {
            $shellPath = (Get-Process -Id $PID).Path
        }
        else {
            $shellPath = (Get-Command -Name 'powershell.exe' -ErrorAction 'Stop').Source
        }
        $childArguments = @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $script:ChildScriptPath),
            '-ModuleRoot', ('"{0}"' -f $script:ModuleRoot),
            '-CastPath', ('"{0}"' -f $script:CastPath)
        )
        if ($Player.IsPresent) { $childArguments += '-Player' }
        if ($Progress.IsPresent) { $childArguments += '-Progress' }
        if ($LoopSwitch.IsPresent) { $childArguments += '-LoopSwitch' }
        if ($LoopCount -gt 0) { $childArguments += @('-LoopCount', [string]$LoopCount) }
        if ($Start) { $childArguments += @('-Start', $Start) }
        if ($End) { $childArguments += @('-End', $End) }

        $startInfo = [System.Diagnostics.ProcessStartInfo]::new()
        $startInfo.FileName = $shellPath
        $startInfo.Arguments = ($childArguments -join ' ')
        $startInfo.UseShellExecute = $false
        $startInfo.CreateNoWindow = $true
        $startInfo.RedirectStandardOutput = $true
        $startInfo.RedirectStandardError = $true
        $startInfo.RedirectStandardInput = $true

        $process = [System.Diagnostics.Process]::new()
        $process.StartInfo = $startInfo
        $outputStream = [System.IO.MemoryStream]::new()
        $errorStream = [System.IO.MemoryStream]::new()
        try {
            $null = $process.Start()
            # Closed right away: a redirected standard input, as in CI.
            $process.StandardInput.Close()
            $outputCopy = $process.StandardOutput.BaseStream.CopyToAsync($outputStream)
            $errorCopy = $process.StandardError.BaseStream.CopyToAsync($errorStream)
            if (-not ($outputCopy.Wait(120000) -and $errorCopy.Wait(120000))) {
                if (-not $process.HasExited) { $process.Kill() }
                throw 'The player child process did not finish within 120 seconds.'
            }
            $null = $process.WaitForExit(30000)

            return @{
                ExitCode = $process.ExitCode
                Output   = [System.Text.Encoding]::UTF8.GetString($outputStream.ToArray())
                Error    = [System.Text.Encoding]::UTF8.GetString($errorStream.ToArray())
            }
        }
        finally {
            $outputStream.Dispose()
            $errorStream.Dispose()
            $process.Dispose()
        }
    }
}

AfterAll {
    if (Test-Path -LiteralPath $script:WorkDirectory) {
        Remove-Item -LiteralPath $script:WorkDirectory -Recurse -Force -ErrorAction 'SilentlyContinue'
    }
}

Describe 'Invoke-BsnPlayerPlayback' {
    BeforeEach {
        # The fake console: a log of what the player writes, a fake clock the
        # sleeps advance, and a script of keys that fire at clock times.
        $script:Written = [System.Collections.Generic.List[object]]::new()
        $script:Clock = 0.0
        $script:Keys = [System.Collections.Generic.List[object]]::new()
        $script:Slices = [System.Collections.Generic.List[int]]::new()
        $script:KeyReads = 0
        $script:KeyReaderFails = $false
        $script:KeyReaderFailsAfter = [double]::PositiveInfinity
        $script:Console = @{ InputInteractive = $true; OutputConsole = $true; Width = 80; Height = 30 }
        $script:ChromeToken = [pscustomobject]@{ PreviousMode = 7 }
        $script:ExitedChrome = $false

        Mock Show-BsnPlayerText -ModuleName 'Bsn.Host' {
            param($Text, $Kind)
            $script:Written.Add([pscustomobject]@{ Kind = $Kind; Text = $Text; Clock = $script:Clock })
        }
        Mock Wait-BsnPlaybackSlice -ModuleName 'Bsn.Host' {
            param($Milliseconds)
            $script:Clock += $Milliseconds / 1000.0
            $script:Slices.Add($Milliseconds)
            if ($script:Clock -gt 120) {
                throw 'The fake clock passed 120 s: the player did not advance (a wait never completed, or it waits for a key the test never sent).'
            }
            return $Milliseconds / 1000.0
        }
        Mock Read-BsnPlayerKey -ModuleName 'Bsn.Host' {
            $script:KeyReads++
            if ($script:KeyReaderFails -or ($script:Clock -ge $script:KeyReaderFailsAfter)) {
                throw [System.InvalidOperationException]::new('Cannot read keys when application does not have a console.')
            }
            $due = @($script:Keys | Where-Object { $_.At -le ($script:Clock + 0.000001) })
            foreach ($key in $due) {
                $script:Keys.Remove($key)
            }
            return [string[]]@($due | ForEach-Object -Process { $_.Action })
        }
        Mock Test-BsnPlayerConsole -ModuleName 'Bsn.Host' { return $script:Console }
        Mock Enter-BsnPlayerChrome -ModuleName 'Bsn.Host' { return $script:ChromeToken }
        Mock Exit-BsnPlayerChrome -ModuleName 'Bsn.Host' { $script:ExitedChrome = $true }
    }

    AfterEach {
        # Every scripted key must have reached the player: a test whose key
        # was never read would pass for the wrong reason.
        @($script:Keys).Count | Should -Be 0 -Because 'the player did not consume the whole key script (it ended early, or stopped reading keys)'
    }

    Context 'interactive player on a VT console' {
        It 'waits on the start frame until a key starts the playback, then keeps the recorded timing' {
            Add-Key -At 0.6 -Action 'Pause'
            Add-Key -At 12 -Action 'Quit'

            Invoke-TestPlayer -Player

            $script:Written[0].Kind | Should -Be 'Chrome' -Because 'the chrome is entered before anything is written'
            $script:Written[0].Text.StartsWith($script:Escape + '[?25l') | Should -BeTrue -Because 'the cursor is hidden first'
            $startFrame = @(Get-StatusPaintList)[0]
            $startFrame.Text.Contains('Bsn.Host transcript player  -  player.cast') | Should -BeTrue
            $startFrame.Text.Contains('Space play | q quit') | Should -BeTrue -Because 'the start frame names the keys'
            $startFrame.Clock | Should -Be 0

            (Get-OutputText) | Should -Be 'ABCDEFGHIJKL'
            (Get-EmittedClock 'A') | Should -Be 0.6 -Because 'nothing plays before the first key'
            (Get-EmittedClock 'B') | Should -Be 1.6
            (Get-EmittedClock 'F') | Should -Be 5.6
            $script:ExitedChrome | Should -BeTrue
            $script:Written[$script:Written.Count - 1].Text | Should -Be ($script:Escape + '[r' + $script:Escape + '[28;1H' + $script:Escape + '[0J' + $script:Escape + '[?25h')
        }

        It 'ends on the ended frame when the window is played out, and exits on quit' {
            Add-Key -At 0 -Action 'Pause'
            Add-Key -At 12 -Action 'Quit'

            Invoke-TestPlayer -Player

            (Get-EmittedClock 'L') | Should -Be 11
            $ended = @(Get-StatusPaintList | Where-Object { $_.Text.Contains('= 00:11 / 00:11') })
            $ended.Count | Should -BeGreaterThan 0 -Because 'the ended frame shows the completed window'
            $ended[0].Text.Contains('r replay | q quit') | Should -BeTrue -Because 'the hints shrink to what still applies'
            [math]::Round($script:Written[$script:Written.Count - 1].Clock, 3) | Should -Be 12 -Because 'the player stays on the ended frame until quit'
            $script:ExitedChrome | Should -BeTrue
        }

        It 'pauses: the clock freezes and nothing is written until resume continues from the same timestamp' {
            Add-Key -At 0 -Action 'Pause'
            Add-Key -At 1.4 -Action 'Pause'
            Add-Key -At 2.4 -Action 'Pause'
            Add-Key -At 5 -Action 'Quit'

            Invoke-TestPlayer -Player

            # Between 1.4 s and 2.4 s of wall time the recording stands at
            # 1.4 s; the event of 2 s then follows 0.6 s after the resume.
            (Get-EmittedClock 'B') | Should -Be 1
            (Get-EmittedClock 'C') | Should -Be 3.0
            (Get-EmittedClock 'D') | Should -Be 4.0
            @($script:Written | Where-Object { $_.Kind -eq 'Output' -and ([math]::Round($_.Clock, 3) -gt 1.4) -and ([math]::Round($_.Clock, 3) -lt 3.0) }).Count | Should -Be 0 -Because 'a paused playback writes nothing'
            $paused = @(Get-StatusPaintList | Where-Object { $_.Text.Contains('<PAUSED>') })
            $paused.Count | Should -BeGreaterThan 0 -Because 'the status bar marks the paused state'
            $paused[0].Text.Contains('|| 00:01 / 00:11') | Should -BeTrue -Because 'the clock shows where the playback froze'
            $paused[0].Text.Contains('Space resume') | Should -BeTrue -Because 'the hints list the keys of the paused state'
            @($paused | Where-Object { $_.Clock -ge 1.4 -and $_.Clock -le 2.4 }).Count | Should -Be 1 -Because 'the bar is repainted once for the state change, not while it stays paused'
        }

        It 'seeks forward: writes the skipped output at once and continues from the target' {
            Add-Key -At 0 -Action 'Pause'
            Add-Key -At 2.6 -Action 'Forward5'
            Add-Key -At 3.2 -Action 'Quit'

            Invoke-TestPlayer -Player

            (Get-OutputText) | Should -Be 'ABCDEFGHI'
            (Get-EmittedClock 'C') | Should -Be 2
            foreach ($skipped in 'D', 'E', 'F', 'G', 'H') {
                (Get-EmittedClock $skipped) | Should -Be 2.6 -Because ('the output up to 7.6 s is written without waiting ({0})' -f $skipped)
            }
            (Get-EmittedClock 'I') | Should -Be 3.0 -Because 'the event of 8 s follows its 0.4 s distance from the target'
            @(Get-StatusPaintList | Where-Object { $_.Text.Contains('>>> +5s -> 00:07 / 00:11') }).Count | Should -BeGreaterThan 0 -Because 'the status shows the jump where the state glyph was'
            @(Get-ChromeTextList -Containing ($script:Escape + '[27;1H')).Count | Should -Be 0 -Because 'a forward seek does not rebuild the screen'
        }

        It 'seeks backward: clears the screen and replays the window from its start up to the target' {
            Add-Key -At 0 -Action 'Pause'
            Add-Key -At 3.2 -Action 'Back5'
            Add-Key -At 5 -Action 'Quit'

            Invoke-TestPlayer -Player

            $clears = @($script:Written | Where-Object { $_.Kind -eq 'Chrome' -and $_.Text.StartsWith($script:Escape + '[27;1H') })
            $clears.Count | Should -Be 1 -Because 'a backward seek rebuilds the screen: the replay area is cleared once'
            [math]::Round($clears[0].Clock, 3) | Should -Be 3.2
            (Get-OutputText) | Should -Be 'ABCDAB'
            (Get-EmittedClockList 'A') | Should -Be @(0, 3.2) -Because 'the output before the target (0 s) is replayed at once'
            (Get-EmittedClockList 'B') | Should -Be @(1, 4.2) -Because 'the playback continues at the target: the event of 1 s follows its 1 s distance'
            @(Get-StatusPaintList | Where-Object { $_.Text.Contains('<<< -5s -> 00:00 / 00:11') }).Count | Should -BeGreaterThan 0
        }

        It 'seeks backward to a position inside the window the same way' {
            Add-Key -At 0 -Action 'Pause'
            Add-Key -At 5.5 -Action 'Back5'
            Add-Key -At 7 -Action 'Quit'

            Invoke-TestPlayer -Player

            (Get-EmittedClockList 'A') | Should -Be @(0, 5.5)
            (Get-EmittedClockList 'B') | Should -Be @(1, 6.0) -Because 'target 0.5 s: the event of 1 s follows its 0.5 s distance'
            @(Get-StatusPaintList | Where-Object { $_.Text.Contains('<<< -5s -> 00:00 / 00:11') }).Count | Should -BeGreaterThan 0
        }

        It 'clamps the long jumps to the window and maps Home/End to its start and end' {
            Add-Key -At 0 -Action 'Pause'
            Add-Key -At 0.3 -Action 'Forward30'
            Add-Key -At 0.6 -Action 'Home'
            Add-Key -At 0.9 -Action 'Back30'
            Add-Key -At 1.2 -Action 'End'
            Add-Key -At 2 -Action 'Quit'

            Invoke-TestPlayer -Player

            # +30 s from 0.3 s lands on the end of the 11 s window: B..L at once.
            (Get-EmittedClockList 'L') | Should -Be @(0.3, 1.2)
            @(Get-StatusPaintList | Where-Object { $_.Text.Contains('>>> +30s -> 00:11 / 00:11') }).Count | Should -BeGreaterThan 0
            # Home: the screen is rebuilt to the start of the window and the
            # playback continues from there.
            (Get-EmittedClockList 'A') | Should -Be @(0, 0.6, 0.9)
            (Get-EmittedClockList 'B') | Should -Be @(0.3, 1.2)
            # -30 s from 0.9 s stays at the start: the screen is rebuilt once
            # more, and nothing beyond that is written twice.
            (Get-OutputText) | Should -Be ('ABCDEFGHIJKL' + 'A' + 'A' + 'BCDEFGHIJKL')
            @(Get-StatusPaintList | Where-Object { $_.Text.Contains('<<< -30s -> 00:00 / 00:11') }).Count | Should -BeGreaterThan 0
            @(Get-StatusPaintList | Where-Object { $_.Text.Contains('>>> end -> 00:11 / 00:11') }).Count | Should -BeGreaterThan 0
            # End: the rest is written at once and the player ends.
            (Get-EmittedClock 'L' -Last) | Should -Be 1.2
        }

        It 'changes the speed of the rest of the current wait' {
            Add-Key -At 0 -Action 'Pause'
            Add-Key -At 0.4 -Action 'Faster'
            Add-Key -At 1.0 -Action 'Faster'
            Add-Key -At 1.6 -Action 'Slower'
            Add-Key -At 2.5 -Action 'Quit'

            Invoke-TestPlayer -Player

            # 1.25x from 0.4 s: the remaining 0.6 s to B take 0.48 s.
            Assert-Near (Get-EmittedClock 'B') 0.88 -Because '1.25x'
            # The key read on the next slice boundary (1.03 s) sets 1.5x from
            # position 1.1875 s: the remaining 0.8125 s to C take 0.5417 s.
            Assert-Near (Get-EmittedClock 'C') 1.5717 -Tolerance 0.002 -Because '1.5x'
            # 1.25x from position 2.075 s (read at 1.6217 s): 0.925 s left, 0.74 s.
            Assert-Near (Get-EmittedClock 'D') 2.3617 -Tolerance 0.002 -Because '1.25x'
            @(Get-StatusPaintList | Where-Object { $_.Text.Contains('x1.5') }).Count | Should -BeGreaterThan 0 -Because 'the status shows the current speed'
            @(Get-StatusPaintList | Where-Object { $_.Text.Contains('x1.25') }).Count | Should -BeGreaterThan 0
        }

        It 'quits on request: nothing after the quit is written and the console is restored' {
            Add-Key -At 0 -Action 'Pause'
            Add-Key -At 1.5 -Action 'Quit'

            Invoke-TestPlayer -Player

            (Get-OutputText) | Should -Be 'AB'
            $script:Written[$script:Written.Count - 1].Kind | Should -Be 'Chrome'
            $script:Written[$script:Written.Count - 1].Text.EndsWith($script:Escape + '[?25h') | Should -BeTrue -Because 'the cursor is shown again'
            $script:ExitedChrome | Should -BeTrue
        }

        It 'replays from the ended frame: a new pass that starts playing right away' {
            Add-Key -At 0 -Action 'Pause'
            Add-Key -At 11.5 -Action 'Replay'
            Add-Key -At 13 -Action 'Quit'

            Invoke-TestPlayer -Player

            (Get-EmittedClockList 'A') | Should -Be @(0, 11.5)
            (Get-EmittedClock 'B' -Last) | Should -Be 12.5 -Because 'the replayed pass keeps the recorded timing'
            @(Get-StatusPaintList | Where-Object { $_.Text.Contains('Bsn.Host transcript player') -and ($_.Clock -gt 11) }).Count | Should -Be 0 -Because 'only the very first pass opens on the start frame'
            @($script:Written | Where-Object { $_.Kind -eq 'Chrome' -and $_.Text.StartsWith($script:Escape + '[27;1H') }).Count | Should -Be 1 -Because 'the replay clears the screen once'
        }

        It 'resumes playing when seeking back from the ended frame' {
            Add-Key -At 0 -Action 'Pause'
            Add-Key -At 11.5 -Action 'Back5'
            Add-Key -At 13.5 -Action 'Quit'

            Invoke-TestPlayer -Player

            # Target 6 s: A..G are replayed at once, the event of 7 s follows 1 s later.
            (Get-EmittedClockList 'G') | Should -Be @(6, 11.5)
            (Get-EmittedClockList 'H') | Should -Be @(7, 12.5)
        }

        It 'repeats -Loop <n> times without waiting at the end, then shows the ended frame' {
            Add-Key -At 0 -Action 'Pause'
            Add-Key -At 23.5 -Action 'Quit'

            Invoke-TestPlayer -Player -LoopCount 3

            (Get-EmittedClockList 'A') | Should -Be @(0, 11, 22)
            (Get-EmittedClockList 'L') | Should -Be @(11, 22)
            @(Get-StatusPaintList | Where-Object { $_.Text.Contains('= 00:11 / 00:11') -and ($_.Clock -lt 33) }).Count | Should -Be 0 -Because 'a pass that is repeated goes straight into the next one'
        }

        It 'repeats the bare -Loop switch until quit' {
            Add-Key -At 0 -Action 'Pause'
            Add-Key -At 12.5 -Action 'Quit'

            Invoke-TestPlayer -Player -LoopCount 0

            (Get-OutputText) | Should -Be ('ABCDEFGHIJKL' + 'AB')
            $script:ExitedChrome | Should -BeTrue
        }

        It 'keeps the speed of the previous pass on a loop' {
            Add-Key -At 0 -Action 'Pause'
            Add-Key -At 0.2 -Action 'Faster'
            Add-Key -At 0.4 -Action 'Faster'
            Add-Key -At 8.2 -Action 'Quit'

            Invoke-TestPlayer -Player -LoopCount 0

            # Pass 1 runs at 1.5x, ends after 7.4333 s of wall time and goes
            # straight into pass 2, again at 1.5x.
            Assert-Near (Get-EmittedClock 'A' -Last) 7.4333 -Tolerance 0.01
            Assert-Near (Get-EmittedClock 'B' -Last) 8.1 -Tolerance 0.01
            (Get-OutputText) | Should -Be ('ABCDEFGHIJKL' + 'AB')
        }
    }

    Context 'status line without keys (-Progress)' {
        It 'plays at once, paints a single status row, reads no key and exits the chrome at the end' {
            Invoke-TestPlayer -Progress

            Should -Invoke Read-BsnPlayerKey -ModuleName 'Bsn.Host' -Times 0 -Exactly
            (Get-OutputText) | Should -Be 'ABCDEFGHIJKL'
            (Get-EmittedClock 'A') | Should -Be 0 -Because 'without the start frame the playback plays at once'
            (Get-EmittedClock 'L') | Should -Be 11
            # One status row: the replay area keeps rows 1..29, the scroll
            # makes one blank row at the bottom, the cursor goes up one row.
            $script:Written[0].Text | Should -Be ($script:Escape + '[?25l' + $script:Escape + '7' + $script:Escape + '[r' + $script:Escape + '[30;1H' + [string][char]10 + $script:Escape + '[1;29r' + $script:Escape + '8' + $script:Escape + '[1A' + $script:Escape + '[?25l')
            $paints = @(Get-StatusPaintList)
            $paints[0].Text.Contains('> 00:00 / 00:11') | Should -BeTrue
            $paints[0].Text.Contains('x1.0') | Should -BeTrue
            $paints[0].Text.Contains($script:Escape + '[30;1H') | Should -BeTrue -Because 'the one status row is the last console row'
            @($paints | Where-Object { $_.Text.Contains('= 00:11 / 00:11') }).Count | Should -BeGreaterThan 0
            $script:Written[$script:Written.Count - 1].Text | Should -Be ($script:Escape + '[r' + $script:Escape + '[30;1H' + $script:Escape + '[0J' + $script:Escape + '[?25h')
            $script:ExitedChrome | Should -BeTrue
        }

        It 'repaints about once a second, never per output event' {
            $burst = @(foreach ($i in 0..39) { , @(([double]$i * 0.025), 'o', ('{0:X2}' -f $i)) })
            $burst += , @(5.0, 'o', 'END')
            $window = Get-Window -Path (Write-CastFile -Name 'burst.cast' -Events $burst)

            Invoke-TestPlayer -Progress -Window $window

            (Get-OutputText) | Should -Be ((@(foreach ($i in 0..39) { '{0:X2}' -f $i }) -join '') + 'END')
            $firstSecond = @(Get-StatusPaintList | Where-Object { $_.Clock -lt 1.5 })
            $firstSecond.Count | Should -BeLessOrEqual 3 -Because ('40 events arrived in the first second; the bar was painted {0} times (a repaint per event would be 40+)' -f $firstSecond.Count)
            $firstSecond.Count | Should -BeGreaterOrEqual 2 -Because 'the bar is painted at the start and on the one-second tick'
            @(Get-StatusPaintList).Count | Should -BeLessOrEqual 9 -Because 'a 5 s playback repaints at the start, on each one-second tick and at the end'
        }

        It 'follows the playback: the clock, the bar and the percentage advance' {
            Invoke-TestPlayer -Progress

            $bar = @(Get-StatusPaintList | ForEach-Object -Process { $_.Text })
            $bar[0].Contains('> 00:00 / 00:11') | Should -BeTrue
            $bar[0] | Should -BeLike ('*  0.0%  x1.0' + $script:Escape + '8')
            $bar[0].Contains($script:Escape + '[1;29r' + $script:Escape + '[30;1H') | Should -BeTrue -Because 'the one status row sits on the last console row, below the 29-row replay area'
            $midway = @($bar | Where-Object { $_.Contains('> 00:05 / 00:11') })[0]
            $midway | Should -BeLike '*  4[56].[0-9]%*' -Because 'the percentage follows the position'
            $fillAt = { param($paint) ([regex]::Match($paint, '\[(#+)')).Groups[1].Value.Length }
            (& $fillAt $midway) | Should -BeGreaterThan (& $fillAt $bar[0]) -Because 'the bar grows with the position'
            $bar[$bar.Count - 1].Contains('= 00:11 / 00:11') | Should -BeTrue
            $bar[$bar.Count - 1] | Should -BeLike '*100.0%*'
        }

        It 'loops -Loop <n> times and clears the screen between the passes' {
            Invoke-TestPlayer -Progress -LoopCount 2

            (Get-OutputText) | Should -Be ('ABCDEFGHIJKL' * 2)
            # With one status row the replay area ends on row 29: that is
            # where the clear starts its scrolling.
            @(Get-ChromeTextList -Containing ($script:Escape + '[29;1H')).Count | Should -Be 1 -Because 'a looped pass clears the replay area'
            $script:ExitedChrome | Should -BeTrue
        }

        It 'honours -IdleTimeLimit: long pauses are shortened and the clock still reaches the next event' {
            $sparse = Write-CastFile -Name 'sparse.cast' -Events @(@(0.0, 'o', 'A'), @(10.0, 'o', 'B'))
            $window = Get-Window -Path $sparse

            Invoke-TestPlayer -Progress -IdleTimeLimit 1 -Window $window

            (Get-EmittedClock 'B') | Should -Be 1 -Because 'a 10 s pause is cut to the 1 s limit'
            @(Get-StatusPaintList | Where-Object { $_.Text.Contains('= 00:10 / 00:10') -and $_.Text.Contains('100.0%') }).Count | Should -BeGreaterThan 0
        }

        It 'accounts sub-millisecond gaps without sleeping at all' {
            # Gaps below half a millisecond round to zero: the event is due
            # at once, and the clock still accounts the nominal gap (as the
            # raw replay does) so the position never stands still.
            $dense = @'
{"version": 2, "width": 80, "height": 24, "timestamp": 1793895000}
[0, "o", "a"]
[0.0003, "o", "b"]
[0.0006, "o", "c"]
[0.0009, "o", "d"]
[1, "o", "E"]
'@ -split "`r?`n"
            $densePath = Join-Path -Path $script:WorkDirectory -ChildPath 'dense.cast'
            Set-Content -LiteralPath $densePath -Value $dense -Encoding UTF8
            $window = Get-Window -Path $densePath

            Invoke-TestPlayer -Progress -Window $window

            (Get-OutputText) | Should -Be 'abcdE'
            @($script:Slices | Where-Object { $_ -lt 1 }).Count | Should -Be 0 -Because 'a gap too short to sleep is not handed to the sleep at all'
            @(Get-OutputWrite -Text 'd')[0].Clock | Should -Be 0 -Because 'the four dense events are written back to back'
            # The three sub-millisecond gaps are still accounted for on the
            # clock (0.9 ms in all), so the gap to E is waited from there.
            Assert-Near (Get-EmittedClock 'E') 0.9991 -Because 'the nominal sub-millisecond gaps count, and the 1 s gap to E is waited in full'
        }
    }

    Context 'time window' {
        It 'plays a window relative to its start: the clock and the seeks are window-relative' {
            Add-Key -At 0 -Action 'Pause'
            Add-Key -At 4.0 -Action 'Back5'
            Add-Key -At 5.2 -Action 'Quit'

            $window = Get-Window -Path $script:CastPath -Start 2
            Invoke-TestPlayer -Player -Window $window

            # C (2 s) plays at once; at 4.0 s G is due and plays, then the
            # seek rebuilds the screen for window time 0 (= 2 s): C again.
            (Get-OutputText) | Should -Be 'CDEFGCD'
            (Get-EmittedClock 'C') | Should -Be 0 -Because 'the first event of the window plays at once'
            (Get-EmittedClockList 'C') | Should -Be @(0, 4.0) -Because 'seeking back rebuilds the screen from the start of the window, not of the recording'
            (Get-EmittedClockList 'D') | Should -Be @(1, 5.0)
            @(Get-StatusPaintList | Where-Object { $_.Text.Contains('<<< -5s -> 00:00 / 00:09') }).Count | Should -BeGreaterThan 0 -Because 'the total is the window length'
        }
    }

    Context 'degradation' {
        It 'without a pinnable bar the interactive player keeps its keys and reports each state change as a plain line' {
            $script:ChromeToken = $null
            Add-Key -At 0.6 -Action 'Pause'
            Add-Key -At 1.7 -Action 'Pause'
            Add-Key -At 2.7 -Action 'Pause'
            Add-Key -At 3.2 -Action 'Quit'

            Invoke-TestPlayer -Player

            @(Get-ChromeTextList).Count | Should -Be 0 -Because 'no VT chrome without a console that can pin it'
            $lines = Get-LineList
            $lines.Count | Should -Be (3 + 3) -Because 'the start frame (3 rows) and one line per state change (play, pause, resume)'
            $lines[0] | Should -Be 'Bsn.Host transcript player  -  player.cast'
            $lines[1] | Should -BeLike '  duration 00:11 (12 events, * B)   console 80x30 (cast 80x24)'
            $lines[2] | Should -Be 'Space play | q quit'
            $lines[3] | Should -BeLike '> 00:00 / 00:11*'
            # The replayed output ends mid-line: a status line printed after
            # it starts on a line of its own.
            $lines[4] | Should -BeLike ('*' + '|| 00:01 / 00:11 <PAUSED>*') -Because 'paused at 1.1 s'
            $lines[4].StartsWith([Environment]::NewLine) | Should -BeTrue
            $lines[5] | Should -BeLike '> 00:01 / 00:11*' -Because 'resume continues from the same timestamp, right after the pause line'
            Should -Invoke Exit-BsnPlayerChrome -ModuleName 'Bsn.Host' -Times 0 -Exactly
            (Get-OutputText) | Should -Be 'AB'
        }

        It 'with redirected standard output -Progress prints exactly one summary line after the playback' {
            $script:Console = @{ InputInteractive = $false; OutputConsole = $false; Width = 0; Height = 0 }

            Invoke-TestPlayer -Progress

            @(Get-ChromeTextList).Count | Should -Be 0
            @(Get-LineList).Count | Should -Be 1
            @(Get-LineList)[0] | Should -Be ([Environment]::NewLine + 'Played 00:11 (12 events) at speed x1.0.') -Because 'the summary follows the replayed output, which does not end with a line break'
            (Get-OutputText) | Should -Be 'ABCDEFGHIJKL'
            Should -Invoke Enter-BsnPlayerChrome -ModuleName 'Bsn.Host' -Times 0 -Exactly
        }

        It 'reports the window, the passes and the speed in that summary line' {
            $script:Console = @{ InputInteractive = $false; OutputConsole = $false; Width = 0; Height = 0 }
            $window = Get-Window -Path $script:CastPath -Start 2 -End 5

            Invoke-TestPlayer -Progress -Window $window -LoopCount 2 -Speed 4

            @(Get-LineList).Count | Should -Be 1
            @(Get-LineList)[0] | Should -Be ([Environment]::NewLine + 'Played 00:03 of 00:11 (00:02-00:05, 4 events, 2 passes) at speed x4.0.')
            (Get-OutputText) | Should -Be ('CDEF' * 2)
        }

        It 'pins nothing below 40 columns' {
            $script:Console = @{ InputInteractive = $true; OutputConsole = $true; Width = 39; Height = 30 }
            Add-Key -At 0 -Action 'Pause'
            Add-Key -At 0.5 -Action 'Quit'

            Invoke-TestPlayer -Player

            Should -Invoke Enter-BsnPlayerChrome -ModuleName 'Bsn.Host' -Times 0 -Exactly
            Should -Invoke Exit-BsnPlayerChrome -ModuleName 'Bsn.Host' -Times 0 -Exactly
            (Get-OutputText) | Should -Be 'A'
        }

        It 'pins nothing without a row left for the replay' {
            $script:Console = @{ InputInteractive = $true; OutputConsole = $true; Width = 80; Height = 1 }

            Invoke-TestPlayer -Progress

            Should -Invoke Enter-BsnPlayerChrome -ModuleName 'Bsn.Host' -Times 0 -Exactly
            @(Get-LineList).Count | Should -Be 1
            @(Get-LineList)[0] | Should -Be ([Environment]::NewLine + 'Played 00:11 (12 events) at speed x1.0.') -Because 'the summary follows the replayed output, which does not end with a line break'
        }

        It 'keeps playing when keys can no longer be read, like the hands-free player' {
            $script:KeyReaderFails = $true

            $verbose = Invoke-TestPlayer -Player -VerboseLog

            (Get-OutputText) | Should -Be 'ABCDEFGHIJKL'
            (Get-EmittedClock 'A') | Should -Be 0 -Because 'nothing can leave the start frame: the playback starts by itself'
            $script:Written[$script:Written.Count - 1].Kind | Should -Be 'Chrome' -Because 'the ended frame would wait for a key that can never come: the playback ends instead'
            $script:ExitedChrome | Should -BeTrue
            ($verbose -join ' ') | Should -BeLike '*Keys can no longer be read*'
        }

        It 'resumes a paused playback when keys can no longer be read' {
            Add-Key -At 0 -Action 'Pause'
            Add-Key -At 1.2 -Action 'Pause'
            # The console input disappears right after the pause: nothing
            # could ever resume it, so the player resumes by itself.
            $script:KeyReaderFailsAfter = 1.3

            Invoke-TestPlayer -Player

            (Get-OutputText) | Should -Be 'ABCDEFGHIJKL'
            $resumed = (Get-EmittedClock 'C')
            Assert-Near $resumed 2.15 -Tolerance 0.06 -Because 'the event of 2 s follows the rest of its wait (0.8 s) from the frozen position 1.2 s'
            $script:ExitedChrome | Should -BeTrue
        }

        It 'uses the Unicode glyph set when asked for it' {
            Add-Key -At 0 -Action 'Pause'
            Add-Key -At 0.5 -Action 'Pause'
            Add-Key -At 1 -Action 'Quit'

            Invoke-TestPlayer -Player -Unicode

            # Paint 0 is the start frame; paint 1 follows the first key (playing).
            $playing = @(Get-StatusPaintList)[1].Text
            $playing.Contains([string][char]0x25B6 + ' 00:00 / 00:11') | Should -BeTrue -Because 'the play glyph'
            $playing.Contains($script:Escape + '[7m') | Should -BeFalse -Because 'nothing is paused while playing'
            $paused = @(Get-StatusPaintList | Where-Object { $_.Text.Contains($script:Escape + '[7m') })
            $paused.Count | Should -BeGreaterThan 0 -Because 'the paused state is marked in inverse video'
        }

        It 'plays like the hands-free player when standard input cannot deliver keys from the start' {
            # Show-InteractiveTranscript refuses this combination up front;
            # the engine itself must still not sit on a start frame that no
            # key could ever leave.
            $script:Console = @{ InputInteractive = $false; OutputConsole = $true; Width = 80; Height = 30 }

            $verbose = Invoke-TestPlayer -Player -VerboseLog

            ($verbose -join ' ') | Should -BeLike '*Standard input cannot deliver keys*'
            @(Get-StatusPaintList | Where-Object { $_.Text.Contains('Bsn.Host transcript player') }).Count | Should -Be 0 -Because 'no start frame without keys'
            (Get-OutputText) | Should -Be 'ABCDEFGHIJKL'
            (Get-EmittedClock 'L') | Should -Be 11 -Because 'the playback runs to the end and leaves'
            $script:ExitedChrome | Should -BeTrue
        }

        It 'names the keys of the ended frame as a plain line when no bar can be pinned' {
            $script:ChromeToken = $null
            Add-Key -At 0 -Action 'Pause'
            Add-Key -At 12 -Action 'Quit'

            Invoke-TestPlayer -Player

            $lines = @(Get-LineList)
            # The ended state is reported right after the last output, so
            # that line starts with its own line break.
            $lines[-2] | Should -BeLike '*= 00:11 / 00:11*' -Because 'the ended state is reported'
            $lines[-2].StartsWith([Environment]::NewLine) | Should -BeTrue
            $lines[-1] | Should -Be 'r replay | q quit' -Because 'the hints shrink to what still applies'
        }

        It 'falls back to the nominal slice when the sleep seam reports no elapsed time' {
            # A timer that measured nothing must not stall the clock: the
            # slice counts for what was asked for.
            $script:SleepCalls = 0
            Mock Wait-BsnPlaybackSlice -ModuleName 'Bsn.Host' {
                param($Milliseconds)
                $script:SleepCalls++
                $script:Clock += $Milliseconds / 1000.0
                if ($script:SleepCalls -eq 1) { return 0 }
                return $Milliseconds / 1000.0
            }
            Add-Key -At 0 -Action 'Pause'
            Add-Key -At 1.5 -Action 'Quit'

            Invoke-TestPlayer -Player

            $script:SleepCalls | Should -BeGreaterThan 1
            (Get-OutputText) | Should -Be 'AB'
            (Get-EmittedClock 'B') | Should -Be 1 -Because 'the first slice counted for its nominal duration, so B is not late'
        }
    }

    Context 'replayed terminal modes' {
        BeforeAll {
            $esc = [string][char]27
            $modeCast = Write-CastFile -Name 'modes.cast' -Events @(
                , @(0.0, 'o', ($esc + '[?1049h'))
                , @(0.5, 'o', 'plain')
                , @(1.0, 'o', ($esc + '[1;24r'))
                , @(1.5, 'o', ($esc + '[H'))
                , @(2.0, 'o', ($esc + '[?25l'))
            )
            $script:ModeWindow = Get-Window -Path $modeCast
            $script:Reassert = $script:Escape + '7' + $script:Escape + '[1;29r' + $script:Escape + '[?25l' + $script:Escape + '8'
        }

        It 'restores the scroll region and the hidden cursor after a replayed sequence changed them' {
            Invoke-TestPlayer -Progress -Window $script:ModeWindow

            $afterAltScreen = Get-WriteAfterOutput ($script:Escape + '[?1049h')
            $afterAltScreen.Text | Should -Be $script:Reassert -Because 'the alternate screen is a terminal mode change'
            (Get-WriteAfterOutput ($script:Escape + '[1;24r')).Text | Should -Be $script:Reassert -Because 'the recorded TUI set its own scroll region'
            (Get-WriteAfterOutput ($script:Escape + '[?25l')).Text | Should -Be $script:Reassert -Because 'the recording hid the cursor'
        }

        It 'leaves the chrome alone after plain output and cursor moves' {
            Invoke-TestPlayer -Progress -Window $script:ModeWindow

            (Get-WriteAfterOutput 'plain').Text | Should -Not -Be $script:Reassert -Because 'nothing needs restoring after plain text'
            (Get-WriteAfterOutput ($script:Escape + '[H')).Text | Should -Not -Be $script:Reassert -Because 'a cursor move is not a terminal mode'
            @(Get-ChromeTextList -Containing $script:Reassert).Count | Should -Be 3
        }

        It 'does not restore anything while no bar is pinned' {
            $script:ChromeToken = $null

            Invoke-TestPlayer -Progress -Window $script:ModeWindow

            @(Get-ChromeTextList).Count | Should -Be 0
        }
    }
}

Describe 'Show-InteractiveTranscript (player parameters)' {
    BeforeEach {
        $script:Console = @{ InputInteractive = $true; OutputConsole = $true; Width = 80; Height = 30 }
        $script:PlayerCalls = [System.Collections.Generic.List[object]]::new()
        $script:RawCalls = [System.Collections.Generic.List[object]]::new()
        $script:Written = [System.Collections.Generic.List[object]]::new()

        Mock Show-BsnPlayerText -ModuleName 'Bsn.Host' {
            param($Text, $Kind)
            $script:Written.Add([pscustomobject]@{ Kind = $Kind; Text = $Text })
        }
        Mock Test-BsnPlayerConsole -ModuleName 'Bsn.Host' { return $script:Console }
        Mock Invoke-BsnPlayerPlayback -ModuleName 'Bsn.Host' {
            param($Span, $Info, $Glyphs, $Console, $Speed, $IdleTimeLimit, $Player, $Progress, $LoopCount)
            $script:PlayerCalls.Add(@{
                    Span = $Span; Info = $Info; Glyphs = $Glyphs; Console = $Console; Speed = $Speed
                    IdleTimeLimit = $IdleTimeLimit; Player = $Player.IsPresent; Progress = $Progress.IsPresent; LoopCount = $LoopCount
                })
        }
        Mock Invoke-BsnRawCastPlayback -ModuleName 'Bsn.Host' {
            param($Events, $StartTime, $Speed, $IdleTimeLimit, $LoopCount)
            $script:RawCalls.Add(@{ Events = @($Events); StartTime = $StartTime; Speed = $Speed; IdleTimeLimit = $IdleTimeLimit; LoopCount = $LoopCount })
        }
    }

    It 'runs the raw replay by default' {
        Show-InteractiveTranscript -Path $script:CastPath -Speed 100

        Should -Invoke Invoke-BsnPlayerPlayback -ModuleName 'Bsn.Host' -Times 0 -Exactly
        $script:RawCalls[0].StartTime | Should -Be 0
        $script:RawCalls[0].Speed | Should -Be 100
        $script:RawCalls[0].IdleTimeLimit | Should -Be 0
        $script:RawCalls[0].LoopCount | Should -Be 1
        $script:RawCalls[0].Events.Count | Should -Be 12
    }

    It 'gives the raw replay the window, the speed and the loop count' {
        Show-InteractiveTranscript -Path $script:CastPath -Start 00:00:02 -End 00:00:05 -Speed 2 -LoopCount 3 -IdleTimeLimit 0.5

        $script:RawCalls[0].Events.Count | Should -Be 4 -Because 'the events at 2, 3, 4 and 5 s'
        $script:RawCalls[0].StartTime | Should -Be 2
        $script:RawCalls[0].Speed | Should -Be 2
        $script:RawCalls[0].IdleTimeLimit | Should -Be 0.5
        $script:RawCalls[0].LoopCount | Should -Be 3
    }

    It 'takes the bare -Loop switch as an endless replay and -LoopCount as a pass count' {
        Show-InteractiveTranscript -Path $script:CastPath -Loop
        $script:RawCalls[0].LoopCount | Should -Be 0

        Show-InteractiveTranscript -Path $script:CastPath -LoopCount 3
        $script:RawCalls[1].LoopCount | Should -Be 3

        Show-InteractiveTranscript -Path $script:CastPath -Loop -LoopCount 2
        $script:RawCalls[2].LoopCount | Should -Be 2
    }

    It 'passes the window, loop count, speed and glyph set to the player' {
        Show-InteractiveTranscript -Path $script:CastPath -Player -Start 00:00:01 -End 00:00:03 -Loop -LoopCount 2 -Speed 2 -IdleTimeLimit 0.5

        $call = $script:PlayerCalls[0]
        $call.LoopCount | Should -Be 2
        $call.Speed | Should -Be 2
        $call.IdleTimeLimit | Should -Be 0.5
        $call.Player | Should -BeTrue
        $call.Progress | Should -BeFalse
        (@($call.Span.Events | ForEach-Object -Process { $_[0] }) -join ',') | Should -Be '1,2,3' -Because 'the events at 1 .. 3 s (bounds inclusive)'
        $call.Span.Start | Should -Be 1
        $call.Info.Duration | Should -Be 2
        $call.Info.RecordingDuration | Should -Be 11
        $call.Info.EventCount | Should -Be 12 -Because 'the start frame speaks of the whole recording'
        $call.Info.FileName | Should -Be 'player.cast'
        $call.Info.CastWidth | Should -Be 80
        $call.Info.CastHeight | Should -Be 24
        $call.Info.FileSizeBytes | Should -Be (Get-Item -LiteralPath $script:CastPath).Length
        $call.Console.Width | Should -Be 80
        $call.Glyphs.Play | Should -BeGreaterThan '' -Because 'a glyph set is chosen from the console encoding'
        (@($call.Glyphs.Keys | Sort-Object) -join ',') | Should -Be (@((& $script:HostModule { Set-StrictMode -Version Latest; Get-BsnPlayerGlyphSet }).Keys | Sort-Object) -join ',')
    }

    It 'reads the recorded size from a v3 header as well' {
        $v3Path = Join-Path -Path $script:WorkDirectory -ChildPath 'v3.cast'
        @'
{"version": 3, "term": {"cols": 132, "rows": 43, "type": "xterm-256color"}, "timestamp": 1793895000}
[0, "o", "v3"]
'@ | Set-Content -LiteralPath $v3Path -Encoding UTF8

        Show-InteractiveTranscript -Path $v3Path -Player

        $script:PlayerCalls[0].Info.CastWidth | Should -Be 132
        $script:PlayerCalls[0].Info.CastHeight | Should -Be 43
    }

    It 'routes -Progress without -Player to the player as well' {
        Show-InteractiveTranscript -Path $script:CastPath -Progress

        $script:PlayerCalls[0].Player | Should -BeFalse
        $script:PlayerCalls[0].Progress | Should -BeTrue
        Should -Invoke Invoke-BsnRawCastPlayback -ModuleName 'Bsn.Host' -Times 0 -Exactly
    }

    It 'refuses -Player without console input before the console is touched' {
        $script:Console.InputInteractive = $false

        { Show-InteractiveTranscript -Path $script:CastPath -Player } | Should -Throw '*standard input is redirected or there is no console*leave -Player out*'

        Should -Invoke Invoke-BsnPlayerPlayback -ModuleName 'Bsn.Host' -Times 0 -Exactly
        Should -Invoke Invoke-BsnRawCastPlayback -ModuleName 'Bsn.Host' -Times 0 -Exactly
        $script:Written.Count | Should -Be 0
    }

    It 'refuses an invalid window and an invalid loop count up front' {
        { Show-InteractiveTranscript -Path $script:CastPath -Start '-00:00:01' } | Should -Throw '*-Start position cannot be negative*'
        { Show-InteractiveTranscript -Path $script:CastPath -End '-00:00:01' } | Should -Throw '*-End position cannot be negative*'
        { Show-InteractiveTranscript -Path $script:CastPath -Start 00:00:05 -End 00:00:05 } | Should -Throw '*window is empty*'
        { Show-InteractiveTranscript -Path $script:CastPath -Start 00:00:05 -End 00:00:02 } | Should -Throw '*window is empty*'
        { Show-InteractiveTranscript -Path $script:CastPath -Start 00:20:00 } | Should -Throw '*None of the recording*recording is 11 s long*'
        { Show-InteractiveTranscript -Path $script:CastPath -LoopCount 0 } | Should -Throw '*less than the minimum allowed range*'
        { Show-InteractiveTranscript -Path $script:CastPath -LoopCount -1 } | Should -Throw '*less than the minimum allowed range*'
        { Show-InteractiveTranscript -Path $script:CastPath -LoopCount 'often' } | Should -Throw '*Cannot convert value*'

        Should -Invoke Invoke-BsnRawCastPlayback -ModuleName 'Bsn.Host' -Times 0 -Exactly
        Should -Invoke Invoke-BsnPlayerPlayback -ModuleName 'Bsn.Host' -Times 0 -Exactly
        $script:Written.Count | Should -Be 0
    }

    It 'restores the console output encoding after an interactive playback' {
        # Same restore discipline as the raw replay (issue #5), for the new code path.
        if ('System.Text.CodePagesEncodingProvider' -as [type]) {
            [System.Text.Encoding]::RegisterProvider([System.Text.CodePagesEncodingProvider]::Instance)
        }
        $previousEncoding = [Console]::OutputEncoding
        try {
            [Console]::OutputEncoding = [System.Text.Encoding]::GetEncoding(437)

            Show-InteractiveTranscript -Path $script:CastPath -Player
            Show-InteractiveTranscript -Path $script:CastPath -Progress

            [Console]::OutputEncoding.CodePage | Should -Be 437 -Because 'the playback must restore the console output encoding it found'
        }
        finally {
            [Console]::OutputEncoding = $previousEncoding
        }
    }
}

Describe 'Show-InteractiveTranscript (raw replay through the console seam)' {
    BeforeEach {
        # Only the console seam is mocked here: the real raw loop runs, and
        # everything it writes shows up in order.
        $script:Written = [System.Collections.Generic.List[object]]::new()
        Mock Show-BsnPlayerText -ModuleName 'Bsn.Host' {
            param($Text, $Kind)
            $script:Written.Add([pscustomobject]@{ Kind = $Kind; Text = $Text })
        }
    }

    It 'writes nothing but the recorded output, in order, by default' {
        Show-InteractiveTranscript -Path $script:CastPath -Speed 100

        @($script:Written | ForEach-Object -Process { $_.Kind } | Select-Object -Unique) | Should -Be 'Output'
        ( -join @($script:Written | ForEach-Object -Process { $_.Text })) | Should -Be 'ABCDEFGHIJKL'
    }

    It 'writes only the window, repeated as asked' {
        Show-InteractiveTranscript -Path $script:CastPath -Speed 100 -Start 00:00:02 -End 00:00:04 -LoopCount 2

        ( -join @($script:Written | ForEach-Object -Process { $_.Text })) | Should -Be ('CDE' * 2)
        @($script:Written | Where-Object { $_.Kind -ne 'Output' }).Count | Should -Be 0
    }

    It 'shortens long pauses to -IdleTimeLimit, exactly as before the player existed' {
        # The raw loop's sleep requests, captured in place of the real sleeps.
        $script:Sleeps = [System.Collections.Generic.List[int]]::new()
        Mock Start-Sleep -ModuleName 'Bsn.Host' {
            param($Milliseconds)
            $script:Sleeps.Add([int]$Milliseconds)
        }

        Show-InteractiveTranscript -Path $script:CastPath -Speed 100

        $script:Sleeps.Count | Should -Be 11 -Because 'one pause after the first event'
        ($script:Sleeps | Measure-Object -Maximum).Maximum | Should -Be 10 -Because 'a 1 s gap at 100x is asked for as 10 ms'

        # The limit is in recording time, applied before the speed: at
        # original speed the 1 s gaps are cut to 4 ms each.
        $script:Sleeps.Clear()
        Show-InteractiveTranscript -Path $script:CastPath -IdleTimeLimit 0.004

        (@($script:Sleeps | Where-Object { $_ -ne 4 })).Count | Should -Be 0 -Because 'every gap is cut to the 4 ms limit'
        ( -join @($script:Written | ForEach-Object -Process { $_.Text })).EndsWith('ABCDEFGHIJKL') | Should -BeTrue -Because 'the clamp changes timing only, never the output'
    }
}

Describe 'Show-InteractiveTranscript (player in a child process)' {
    It 'keeps the default a byte-for-byte raw replay: nothing but the recorded output on standard output' {
        $run = Invoke-PlayerChild -Shell 'pwsh'

        $run.ExitCode | Should -Be 0
        $run.Output | Should -BeExactly 'ABCDEFGHIJKL'
        $run.Error | Should -Be ''
    }

    It 'plays a window and repeats it in the raw replay, byte for byte' {
        $run = Invoke-PlayerChild -Shell 'pwsh' -Start '00:00:01' -End '00:00:03' -LoopCount 2

        $run.ExitCode | Should -Be 0 -Because $run.Error
        $run.Output | Should -BeExactly ('BCD' * 2)
    }

    It 'prints exactly one summary line after a -Progress playback with redirected output' {
        $run = Invoke-PlayerChild -Shell 'pwsh' -Progress

        $run.ExitCode | Should -Be 0 -Because $run.Error
        $run.Output | Should -BeExactly ('ABCDEFGHIJKL' + [Environment]::NewLine + 'Played 00:11 (12 events) at speed x100.0.' + [Environment]::NewLine)
    }

    It 'fails -Player with redirected standard input up front, writing nothing' {
        $run = Invoke-PlayerChild -Shell 'pwsh' -Player

        $run.ExitCode | Should -Be 1
        $run.Output | Should -Be ''
        $run.Error | Should -BeLike '*standard input is redirected*leave -Player out*'
    }

    It 'does the same in Windows PowerShell 5.1' {
        if (-not (Get-Command -Name 'powershell.exe' -ErrorAction 'SilentlyContinue')) {
            Set-ItResult -Skipped -Because 'Windows PowerShell 5.1 was not found on PATH.'
        }
        if ((Get-BsnOperatingSystem) -ne $script:Windows) {
            Set-ItResult -Skipped -Because 'powershell.exe on PATH is a Windows program that cannot import a Unix module copy (WSL interop).'
        }

        $raw = Invoke-PlayerChild -Shell 'powershell.exe'
        $raw.ExitCode | Should -Be 0 -Because $raw.Error
        $raw.Output | Should -BeExactly 'ABCDEFGHIJKL'

        $window = Invoke-PlayerChild -Shell 'powershell.exe' -Start '00:00:01' -End '00:00:03' -LoopCount 2
        $window.Output | Should -BeExactly ('BCD' * 2)

        $progress = Invoke-PlayerChild -Shell 'powershell.exe' -Progress
        $progress.Output | Should -BeExactly ('ABCDEFGHIJKL' + [Environment]::NewLine + 'Played 00:11 (12 events) at speed x100.0.' + [Environment]::NewLine)

        $playerRun = Invoke-PlayerChild -Shell 'powershell.exe' -Player
        $playerRun.ExitCode | Should -Be 1
        $playerRun.Output | Should -Be ''
        $playerRun.Error | Should -BeLike '*standard input is redirected*'
    }
}

Describe 'Invoke-BsnPlayerAction (outside the playback loop)' {
    BeforeEach {
        $script:Chrome = @{ Pinned = $false; Height = 30; Rows = 3 }
    }

    It 'reports an action it does not know as a no-op and leaves the playback untouched' {
        $play = @{ Mode = 'Playing'; Index = 3; Reference = 3.0; Fraction = 0.0; Position = 3.0; Speed = 1; SeekLabel = $null; SeekWall = -1.0; Wall = 0.0; Quit = $false; Restart = $false; CursorAfterOutput = $false }

        $result = & $script:HostModule { param($p, $c) Set-StrictMode -Version Latest; Invoke-BsnPlayerAction -Play $p -Action 'Frobnicate' -Events @() -SpanStart 0 -Duration 11 -Chrome $c } $play $script:Chrome

        $result | Should -Be 'None'
        $play.Mode | Should -Be 'Playing'
        $play.Position | Should -Be 3
        $play.Quit | Should -BeFalse
        $play.Restart | Should -BeFalse
    }

    It 'ignores the pause key on the ended frame, where only replay and quit apply' {
        $play = @{ Mode = 'Ended'; Index = 11; Reference = 11.0; Fraction = 0.0; Position = 11.0; Speed = 1; SeekLabel = $null; SeekWall = -1.0; Wall = 0.0; Quit = $false; Restart = $false; CursorAfterOutput = $true }

        $result = & $script:HostModule { param($p, $c) Set-StrictMode -Version Latest; Invoke-BsnPlayerAction -Play $p -Action 'Pause' -Events @() -SpanStart 0 -Duration 11 -Chrome $c } $play $script:Chrome

        $result | Should -Be 'None' -Because 'nothing changes, so nothing is repainted'
        $play.Mode | Should -Be 'Ended' -Because 'the player stays on the ended frame'
    }

    It 'takes replay from the ended frame' {
        $play = @{ Mode = 'Ended'; Index = 11; Reference = 11.0; Fraction = 0.0; Position = 11.0; Speed = 1; SeekLabel = $null; SeekWall = -1.0; Wall = 0.0; Quit = $false; Restart = $false; CursorAfterOutput = $true }

        $result = & $script:HostModule { param($p, $c) Set-StrictMode -Version Latest; Invoke-BsnPlayerAction -Play $p -Action 'Replay' -Events @() -SpanStart 0 -Duration 11 -Chrome $c } $play $script:Chrome

        $result | Should -Be 'Restart'
        $play.Restart | Should -BeTrue
        $play.Quit | Should -BeFalse
    }
}

Describe 'Wait-BsnPlaybackSlice (the real seam, unmocked)' {
    # The playback tests mock this seam to drive a fake clock; these call
    # the real one, which is what keeps the replay on the recording's clock
    # however coarse the OS timer is.
    It 'waits about the requested time and reports how long the wait really took' {
        # A sleep is only as precise as the OS timer, so the wait is
        # asserted with a tolerance, not as "at least the request":
        # measured with the Stopwatch, a 15 ms sleep came back after
        # 14.6 ms on a Windows Server 2025 CI runner, and Windows
        # PowerShell 5.1 rounds it up to the timer tick (about 15.6 ms).
        # What must hold: the caller is delayed for most of the slice,
        # nothing hangs, and the report is a duration of that wait
        # (in seconds, never more than the call took).
        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        $slept = & $script:HostModule { Set-StrictMode -Version Latest; Wait-BsnPlaybackSlice -Milliseconds 15 }
        $clock.Stop()

        $slept | Should -BeGreaterThan 0.005 -Because 'the seam waits for most of the 15 ms slice'
        $slept | Should -BeLessThan 5 -Because 'it is a 15 ms slice, not a hang'
        $slept | Should -BeLessOrEqual $clock.Elapsed.TotalSeconds -Because 'the report cannot cover more time than the call took'
        $clock.Elapsed.TotalSeconds | Should -BeGreaterThan 0.005 -Because 'the caller is really delayed for the slice'
    }

    It 'returns without waiting for a zero-length slice' {
        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        $slept = & $script:HostModule { Set-StrictMode -Version Latest; Wait-BsnPlaybackSlice -Milliseconds 0 }
        $clock.Stop()

        $slept | Should -BeGreaterOrEqual 0
        $slept | Should -BeLessThan 1 -Because 'a zero-length slice does not sleep'
        $clock.Elapsed.TotalSeconds | Should -BeLessThan 1 -Because 'the caller gets control back at once'
    }

    It 'rejects a negative slice' {
        { & $script:HostModule { Wait-BsnPlaybackSlice -Milliseconds -1 } } | Should -Throw '*less than the minimum*'
    }
}
