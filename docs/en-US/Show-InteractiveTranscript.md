# Show-InteractiveTranscript

Plays back an interactive transcript recording in the console.

`Show-InteractiveTranscript` re-emits the output stream of an asciicast
v2/v3 (`.cast`) file - as recorded by
[Start-InteractiveTranscript](Start-InteractiveTranscript.md) or produced
by `asciinema rec` - in the current console, with the original timing. It
is the PowerShell-native equivalent of `asciinema play`, covering
view-back scenarios directly inside PowerShell.

By default the playback is the **raw replay**: byte for byte the recorded
output with the recorded timing, nothing else written to the console, no
key read. Every player feature is an explicit opt-in (issue
[#19](https://github.com/BSVN/Lmt.Commons/issues/19)), so CI, redirected
standard I/O and piping into another renderer keep working unchanged.

## Syntax

```powershell
Show-InteractiveTranscript [-Path] <string> [-IdleTimeLimit <double>] [-Speed <double>]
    [-Start <timespan>] [-End <timespan>] [-Interactive] [-Progress] [-Loop] [-LoopCount <int>]
```

## Parameters

- **Path** - the asciicast (`.cast`) file to play back. Mandatory,
  position 0, accepts pipeline input (`Get-ChildItem .\audit\*.cast |
  Show-InteractiveTranscript` replays every recording in turn).
- **IdleTimeLimit** - when greater than zero (seconds), pauses longer
  than this limit are shortened to it, mirroring asciinema's
  `--idle-time-limit` behavior. Zero (default) preserves the original
  timing.
- **Speed** - playback speed multiplier; `1` (default) is original
  speed. Accepts `0.1` (ten times slower) to `100` (one hundred times
  faster).
- **Start** - plays the recording from this position on (a `TimeSpan`,
  for example `00:10:00` or `([timespan]::FromSeconds(30))`; a bare
  number is read as ticks). Only the events from that time are played;
  nothing before it is replayed. Default: the beginning of the recording.
- **End** - stops the playback at this position (a `TimeSpan`). Together
  with `-Start` it selects the part of the recording to review. Default:
  the end of the recording.
- **Interactive** - runs the interactive player: pause/resume, seeking,
  speed keys, replay, quit and the status bar with key hints. Requires
  an interactive console (standard input not redirected).
- **Progress** - shows a status line (position, progress bar,
  percentage, speed) during the playback without reading any key.
  Implied by `-Interactive`, which shows the full three-row status bar.
- **Loop** - repeats the playback until it is quit: Ctrl+C, or `q` in
  the interactive player.
- **LoopCount** - repeats the playback this many times (implies
  `-Loop`): `-LoopCount 3` plays the window three times.

## Examples

```powershell
Show-InteractiveTranscript -Path .\audit\session01.cast
```

Replays the recording at original speed: the raw replay, nothing else.

```powershell
Show-InteractiveTranscript -Path .\audit\session01.cast -Speed 4 -IdleTimeLimit 2
```

Replays four times faster and skips pauses longer than two seconds.

```powershell
Show-InteractiveTranscript -Path .\audit\session01.cast -Start 00:10:00 -End 00:12:30
```

Replays only the part of the recording between 10:00 and 12:30, with its
original timing. Works without interactive mode.

```powershell
Show-InteractiveTranscript -Path .\audit\session01.cast -Interactive
```

Opens the interactive player: `Space` plays, then pause with `Space`,
seek with the arrow keys, change speed with `+`/`-`, replay with `r`,
quit with `q`.

```powershell
Show-InteractiveTranscript -Path .\demo\intro.cast -Progress -Loop
```

Plays the demo in a loop with a status line until Ctrl+C.

```powershell
asciinema play .\audit\session01.cast
```

The same file also plays with the open `asciicast` ecosystem - recordings
are standard asciicast v2/v3 files.

## The interactive player

`-Interactive` starts on a **start frame** that names the file, its
duration and the keys, and waits: nothing plays until the first key.

| Key | Action |
|---|---|
| `Space`, `p`, `Enter` | pause / resume. Pausing freezes the playback clock; resuming continues from the same timestamp |
| `Left` / `Right` | seek 5 s back / forward |
| `Down`, `PageDown` / `Up`, `PageUp` | seek 30 s back / forward |
| `Home` / `End` | start / end of the time window |
| `+` (or `=`) / `-` | speed up / slow down one step (0.1, 0.25, 0.5, 0.75, 1, 1.25, 1.5, 2, ... 100) |
| `r` | replay the window from its start |
| `q`, `Esc`, `Ctrl+C` | quit; the console is restored |

A cast is a terminal byte stream, not a set of screens, so a seek brings
the terminal to the target by writing the output up to it without any
wait: **seeking forward** writes only the output of the skipped time (no
re-sleeping for output that is already history); **seeking backward**
clears the screen and replays the output from the start of the window up
to the target, so the screen shows what the recording showed then. The
playback then continues at the target.

The **status bar** occupies the last rows of the console (separator,
progress line, key hints; one row with `-Progress` alone) in a scroll
region of its own: the replayed output never overwrites it, and it never
overwrites the output. The progress line shows the state, the clock
(`elapsed / total` of the time window), a bar, the percentage and the
current speed; right after a seek it shows the jump instead of the state.
The bar is repainted about once a second and on every key, never per
output event. Below 60 columns the hints row is dropped, below 40 columns
nothing is pinned.

## Consoles without the player's requirements

- **`-Interactive` with redirected standard input** (CI, a scheduled job,
  an embedded shell) fails up front with a clear error instead of
  hanging: run it from an interactive console, or leave `-Interactive`
  out - the time window, `-Loop`/`-LoopCount` and `-Progress` work
  without key handling.
- **No status bar possible** (standard output redirected, a console
  without VT processing, less than 40 columns): `-Interactive` keeps its
  keys and reports each state change as a plain line; `-Progress` prints
  one summary line after the playback.
- The status glyphs follow the console encoding: Unicode on a UTF-8
  console, an ASCII set (`>`, `||`, `[#####.....]`, `x1.0`) elsewhere.

## Notes

- Input (`i`) events are not replayed; resize (`r`) events are ignored -
  the current console keeps its own size.
- Both asciicast versions are supported: v2 (absolute event times) and
  v3 (per-event intervals per the RFC 421 draft), with v3 intervals
  normalized to absolute times during playback.
- On Windows the console output encoding is temporarily switched to
  UTF-8 for the playback and restored afterwards: Windows PowerShell
  5.1 hosts write `[Console]` output through the console output codepage,
  which would otherwise render characters outside CP437 (e.g. heavy
  box-drawing borders) as literal `?`. The recorded cast file itself is
  lossless UTF-8 either way. The status bar additionally switches VT
  processing on for its duration and restores the console mode it found.
- All player features work on Windows PowerShell 5.1 and PowerShell 7,
  on Windows, Linux and macOS.
- Recordings of full-screen TUI applications made at the current console
  height lose their bottom rows under the status bar: make the console
  taller than the recorded size (the start frame shows both), or play
  without `-Interactive`/`-Progress`.

## See also

- [Start-InteractiveTranscript](Start-InteractiveTranscript.md)
- [Stop-InteractiveTranscript](Stop-InteractiveTranscript.md)
- [about_Bsn.Host](about_Bsn.Host.md)
