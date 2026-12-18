# System Tests for Bsn.Host

End-to-end tests that exercise the full public API of
`Start-InteractiveTranscript`, `Stop-InteractiveTranscript`, and
`Show-InteractiveTranscript` — no mocks, real pseudo-terminals, real
recordings.

## Architecture

```
                    ┌─────────────────────────────────────────┐
                    │           Scenario Script               │
                    │  (pwsh -NoProfile -File scenario.ps1)   │
                    │                                         │
                    │  SYSMARK-A: recorded session start     │
                    │  SYSMARK-PID: <pid>                    │
                    │  [TUI: alt-screen, clear, draw, exit]  │
                    │  SYSMARK-B: after TUI exit             │
                    └───────────────┬─────────────────────────┘
                                    │
                    ┌───────────────┼───────────────┐
                    │               │               │
                    ▼               ▼               ▼
          ┌─────────────┐  ┌──────────────┐  ┌────────────────┐
          │   Ground    │  │  Our Tool    │  │  Independent   │
          │   Truth     │  │              │  │  Tools         │
          │             │  │  Start-      │  │                │
          │  pwsh >     │  │  Interactive │  │  asciinema rec │
          │  truth.txt  │  │  Transcript  │  │  (Linux)       │
          │             │  │  → .cast    │  │                │
          │  No tool,   │  │              │  │  tmux pipe-pane│
          │  just pipe  │  │              │  │  (Linux)       │
          │  output     │  │              │  │                │
          │             │  │              │  │  conlog.exe    │
          │             │  │              │  │  (Windows)     │
          └──────┬──────┘  └──────┬──────┘  └───────┬────────┘
                 │                │                 │
                 ▼                ▼                 ▼
          ┌─────────────────────────────────────────────┐
          │          Compare (VT-stripped plain text)   │
          │                                             │
          │  Every marker in ground truth must appear   │
          │  in the cast AND in the independent tool's  │
          │  output. Order must be preserved.           │
          └─────────────────────────────────────────────┘
```

## The Scenario

All tests record the same scenario: a PowerShell script that exercises
both simple cmdlet output AND a simulated TUI application.

```
SYSMARK-A: recorded session start        ← plain output (cmdlet)
SYSMARK-PID: 12345                       ← real cmdlet output (varies per run)
ESC[?1049h                              ← TUI enters alternate screen
ESC[2J ESC[H                            ← TUI clears screen, homes cursor
TUI-FRAME: simulated full-screen app    ← TUI draws content
  (short sleep or 120s sleep)            ← depending on test
ESC[?1049l                              ← TUI exits alternate screen
SYSMARK-B: after TUI exit               ← plain output
```

The alternate-screen sequences (`ESC[?1049h` / `ESC[?1049l`) are exactly
what real ncurses-style applications (vim, htop, nmtui, sconfig) emit.

## Test Contexts

### 1. Truth-table: ground truth vs our recording

**What it validates**: The cast captures everything the terminal would
show — no more, no less.

| Step | Action |
|------|--------|
| 1 | Run scenario unrecorded: `pwsh -File scenario.ps1 > truth.txt` |
| 2 | Run scenario recorded: `Start-InteractiveTranscript` → `.cast` |
| 3 | VT-strip both to plain text |
| 4 | **Marker check**: every marker in truth appears in cast |
| 5 | **Line check**: every normalized line in truth appears in cast |
| 6 | **Order check**: markers in same relative sequence |

### 2. Session recording (known-answer test)

**What it validates**: The recording is well-formed and complete.

| Step | Action |
|------|--------|
| 1 | Record the full scenario via `Start-InteractiveTranscript` |
| 2 | Verify: ExitCode=0, StoppedByRequest=false |
| 3 | Verify: cast header (version 2/3, cols/rows > 0) |
| 4 | Verify: alt-screen sequences in raw stream |
| 5 | Verify: markers in correct order in plain text |
| 6 | Verify: no `i` (keystroke) events |

### 3. Stop-channel finalization

**What it validates**: `Stop-InteractiveTranscript` works from inside the
recorded session.

| Step | Action |
|------|--------|
| 1 | Record a 120-second scenario (long sleep) |
| 2 | Thread job creates the stop file after 6 seconds |
| 3 | Verify: StoppedByRequest=true |
| 4 | Verify: DurationSec < 60 (stopped early, not at 120s) |
| 5 | Verify: pre-stop markers present in cast |
| 6 | Verify: post-sleep marker absent from cast |

### 4. Cross-check: asciinema (Linux)

**What it validates**: Our recording agrees with the reference
implementation of the asciicast format.

| Step | Action |
|------|--------|
| 1 | Record with `asciinema rec -q -c "pwsh -File scenario.ps1"` → `.cast` |
| 2 | Record with `Start-InteractiveTranscript` → `.cast` |
| 3 | Parse both casts (both are asciicast v2) |
| 4 | Verify: same markers in both outputs |
| 5 | Verify: both contain alt-screen sequences |

**Why asciinema**: It is the reference implementation of the asciicast
format. If our cast and an asciinema recording of the same session agree,
our format and capture are correct.

**Requires**: `pip install asciinema` (Linux). Skips if not installed.

### 5. Cross-check: tmux pipe-pane (Linux)

**What it validates**: Our recording agrees with tmux's independent PTY
mechanism — a completely different terminal multiplexer infrastructure.

| Step | Action |
|------|--------|
| 1 | Run scenario in detached tmux session, pipe pane output to file |
| 2 | Record with `Start-InteractiveTranscript` |
| 3 | VT-strip both |
| 4 | Verify: same markers in both |

**Why tmux**: tmux uses its own PTY allocation, completely independent
from both `script(1)` and ConPTY. If all three mechanisms agree, the
capture is proven across different PTY implementations.

**Requires**: tmux (pre-installed on ubuntu runners). Skips if not
available or if in a non-interactive CI session.

### 6. Cross-check: console-logger (Windows)

**What it validates**: Our ConPTY wrapper agrees with an independent
third-party ConPTY implementation.

| Step | Action |
|------|--------|
| 1 | Run `conlog.exe pwsh -File scenario.ps1 > conlog.txt` |
| 2 | Record with `Start-InteractiveTranscript` |
| 3 | VT-strip both |
| 4 | Verify: same markers in both |
| 5 | Verify: both contain alt-screen sequences |

**Why console-logger**: Cited in RFC 421 as proof that ConPTY recording
works on Windows. It's an independent implementation by a different
author — if both wrappers agree, our ConPTY handling is correct.

**Requires**: `conlog.exe` on PATH (build from
[github.com/rhubarb-geek-nz/console-logger](https://github.com/rhubarb-geek-nz/console-logger)).
CI builds it from source; skips gracefully if unavailable.

### 7. Playback player on a real console (issue #19)

**What it validates**: the optional player of `Show-InteractiveTranscript`
(`-Interactive`, `-Progress`) against real consoles, not the mocked seams
of its unit tests - and that the console is handed back exactly as it was
found.

The unit tests (`tests/unit/Show-InteractiveTranscript.Player*.Tests.ps1`)
run the playback loop with a scripted key sequence and a fake clock by
mocking the loop's console seams. The system tests add the real thing:

| Step | Action |
|------|--------|
| 1 | Write a line-oriented cast (one line every half second) |
| 2 | Run the player in its own process from a runner that records the console state before and after |
| 3 | Unix (tmux): a detached tmux session is the terminal emulator. Drive it with `tmux send-keys` (Space, Left, p, q) and read the rendered screen with `tmux capture-pane` |
| 4 | Assert the start frame, the clock in the status bar, the rebuilt screen after a backward seek, the `PAUSED` state, and that nothing is written while paused |
| 5 | Windows: the hidden-console runner plays with `-Progress`; assert the VT flag, cursor, code page and window size are restored |

**Why tmux**: it renders the VT chrome of the status bar (scroll region,
cursor save/restore) the way a real terminal does, and a detached session
needs no terminal of its own - so it works under CI's redirected stdio.
`tmux display-message` also reports the replay cursor position, which
proves the bar is painted without moving the cursor into it.

**Why a hidden console on Windows**: CI has no interactive desktop, but
`Start-Process -WindowStyle Hidden` gives the runner a real conhost. It
cannot receive keystrokes there, so the Windows test covers the hands-free
`-Progress` path and the console restoration (a fresh PowerShell 7 console
starts without VT processing, which the status bar needs); the key-driven
path is covered by the tmux test on the Unix runners and by the unit tests
everywhere.

## Platform Support Matrix

| Test | Windows CI | Windows local | Linux CI | Linux local | macOS CI | macOS local |
|------|-----------|---------------|----------|-------------|----------|-------------|
| Truth-table (ground truth) | yes | yes | yes | yes | yes | yes |
| Session recording | yes | yes | yes | yes | yes | yes |
| Stop finalization | yes | yes | yes | yes | yes | yes |
| Multi-byte burst, vim TUI, metacharacters | n/a (oh-my-posh instead of vim) | n/a | yes | yes | yes | yes |
| asciinema cross-check | n/a | n/a | yes | yes* | yes | yes* |
| tmux cross-check | n/a | n/a | yes | yes* | yes | yes* |
| console-logger cross-check | yes | yes | n/a | n/a | n/a | n/a |
| Playback player, real console (issue #19) | yes (`-Progress`, hidden console) | yes | yes (tmux, keys) | yes | yes (tmux, keys) | yes |

\* The cross-checks need their tool: CI installs asciinema and tmux on
every Unix runner; elsewhere they skip when the tool is missing.

The playback player test needs tmux on Unix (CI installs it) and skips
without it.

## How Unix recording works in CI

The Unix engine needs no terminal of its own: `script(1)` allocates a
pseudo-terminal for the recorded session, so the Unix system tests run
under CI's redirected stdio exactly as in a local terminal, in-process:

```
Pester test process (redirected stdio in CI)
  --- Start-InteractiveTranscript
        --- script(1) -- own pseudo-terminal --> sh -c <recorded command>
              --- Output: --log-out / --log-timing (util-linux) or the
                  typescript (BSD), then ConvertTo-BsnAsciicast
```

Two things make that reliable. The engine hands the command to
`script(1)` as one argument (ArgumentList), so quotes and shell
metacharacters in `-Command` survive; and it asks `script(1)` to flush
its log as it goes (`-f` on util-linux, `-t 0` on BSD), so a recording
that is stopped keeps everything printed before the stop.

The engine's two `script(1)` flavours are also driven side by side, on
every Unix runner, by `tests/unit/Start-BsnUnixPtyRecording.Tests.ps1`
with shell shims - so the BSD path is tested on Linux CI and the
util-linux path on macOS CI, whatever `script(1)` the runner has.

## How Windows recording works in CI

GitHub Actions Windows runners have redirected stdio, which causes
Windows to route child process output around the ConPTY (verified
empirically). The workaround: the test spawns a child `pwsh` process
with its own (hidden) console via `Start-Process -WindowStyle Hidden`.
That process gets a real console, so the ConPTY proxy works correctly.

```
Pester test process (redirected stdio)
  └── Start-Process pwsh -WindowStyle Hidden (real console)
        └── Start-InteractiveTranscript
              └── ConPTY → cmd.exe → pwsh scenario.ps1
                    └── Output: cast file + result JSON
```

## Files

| File | Purpose |
|------|---------|
| `InteractiveTranscript.System.Tests.ps1` | All system tests |
| `scenario.ps1` (generated) | The recorded script (markers + TUI simulation) |
| `runner.ps1` (generated) | Windows hidden-console recording runner |
