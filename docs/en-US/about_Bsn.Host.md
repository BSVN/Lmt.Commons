# about_Bsn.Host

## Short description

Host-level terminal session recording for PowerShell, capturing
full-screen TUI applications into replayable asciicast v2 files.

## Long description

The `Bsn.Host` module is the BSN counterpart of
`Microsoft.PowerShell.Host`: it covers the host/transcript domain. Its
main cmdlet, [Start-InteractiveTranscript](Start-InteractiveTranscript.md),
records what `Start-Transcript` cannot: the terminal session itself,
including full-screen interactive TUI applications such as `sconfig`,
`vim`, `htop` or `nmtui`.

## Start/stop workflow

[Start-InteractiveTranscript](Start-InteractiveTranscript.md) enters a
recorded interactive session (a nested shell). Everything run inside it -
including TUI applications - is recorded until the session ends:

```powershell
Start-InteractiveTranscript
<anything, including TUI apps>
Stop-InteractiveTranscript      # or 'exit'
```

On Windows the recorded shell (`pwsh`) imports `Bsn.Host` automatically,
so [Stop-InteractiveTranscript](Stop-InteractiveTranscript.md) is
available inside the recording. With `-Command`, recording ends when the
command exits; Ctrl+C aborts while keeping the cast file playable (it is
written incrementally).

A module cannot record the OUTER PowerShell session transparently:
PowerShell exposes no hook, event or handler for intercepting the host's
console I/O at the C# API level - only the host itself can (the subject
of PowerShell-RFC#421). The recorded nested session is the closest a
gallery module can deliver.

## Playback

[Show-InteractiveTranscript](Show-InteractiveTranscript.md) plays
recordings back in the console with original or adjusted timing
(`-Speed`, `-IdleTimeLimit`), and optionally a time window (`-Start`,
`-End`) and repeats (`-Loop`, `-LoopCount <n>`). Recordings also play
anywhere the open asciicast v2 ecosystem works, for example
`asciinema play <file>.cast`. On Windows the console output encoding is
temporarily switched to UTF-8 during playback and restored afterwards,
so characters outside CP437 (heavy box-drawing borders) do not degrade
to `?` on OEM-codepage consoles or in Windows PowerShell 5.1 hosts.

By default the playback is the raw replay - byte for byte the recorded
output, no key read, no status drawn - so CI, redirected standard I/O
and piping keep working unchanged. Every player feature is an explicit
opt-in: `-Player` runs the interactive player (pause/resume,
seeking, speed keys, replay, quit, a status bar in the last console
rows), `-Progress` shows the status line without reading keys.
`-Player` needs a console to read keys from and fails up front
with redirected standard input; where no status bar can be pinned it
reports state changes as plain lines and `-Progress` prints one summary
line after the playback.

## Text transcripts

[ConvertTo-BsnTranscript](ConvertTo-BsnTranscript.md) renders a
recording as a Start-Transcript-style plain-text transcript - the
readable, auditor-facing artifact. `-HeaderMode Bsn` frames it with the
audit block: deterministic session id, recorded-by version, terminal
size, cast file path and the SHA-256 of the cast the text was rendered
from.

## Audit log export (SIEM)

[Export-BsnAuditLog](Export-BsnAuditLog.md) and
[ConvertTo-BsnAuditRecord](ConvertTo-BsnAuditRecord.md) produce the
machine-readable audit index - "the log is the index, the cast is the
evidence". Canonical JSON records (`bsn.audit/1`: session open/close,
input, output, resize, marker, summary; RFC 3339 UTC timestamps;
`cast_sha256` + `event_index` + `offset_ms` per record) are exported to
NDJSON, syslog (RFC 5424 with RFC 6587 framing, UDP by default with TLS
for production collectors), Splunk
HEC (HTTPS only, batched, optional ack) or the audit transcript. Input
records are opt-in and masked by default; `-TranscriptPath` embeds
`transcript_sha256` in every record so a SIEM hit resolves to the
record, the bit-exact cast and the readable txt.

## Recording options (RFC 421 semantics)

| Option | Effect |
|---|---|
| `-CastVersion 2 \| 3` | asciicast format version: `2` (default, widest compatibility) or `3` (per-event intervals at millisecond precision, `term` header object, `x` exit event, per the current RFC 421 draft). Both versions play back. |
| `-ShowRecordingIndicator` | recording-aware prompt in the nested shell (dot glyph + `REC PS`); Windows, interactive-shell mode only |
| `-RecordingFormat Asciicast/Gif/WebM/Mp4` | deliverable format: Asciicast (default, `.cast` only), Gif (rendered via external `agg`), WebM/Mp4 (`agg` + `ffmpeg`). The `.cast` file is always written and remains the source of truth; missing tools degrade to a warning with the cast intact |
| `-RecordIdleTimeLimit <seconds>` | compresses idle gaps longer than the limit in the cast timing, keeping long, idle-heavy sessions watchable |
| `-RecordInput` | additionally records keystrokes as `i` events (Windows only in this release). Off by default because it can capture secrets typed at hidden prompts; when enabled, the fact is noted in the cast header |

Console resizes during a recording are forwarded to the pseudo console
and recorded as `r` events, so full-screen TUI applications that
re-query the terminal size replay correctly.

## Platform support and requirements

| Platform | Engine | Timing |
|---|---|---|
| Windows | ConPTY pseudo-console (requires Windows 10 1809 / Server 2019+; checked before recording with a clear error) | exact, per chunk |
| Linux | `script(1)` (util-linux `--log-timing`) | exact, per chunk |
| macOS | `script(1)` (BSD) | approximated, per line |

When the calling process has redirected standard I/O (CI, scripted
harnesses), a warning is emitted: Windows may route the recorded process
output around the pseudo-console. Run from an interactive console
session for full capture.

On Windows the console output codepage is temporarily switched to UTF-8
while recording (the live proxy writes UTF-8 bytes) and restored
afterwards, so the live view renders byte-writing TUIs correctly even on
OEM-codepage consoles such as `cmd` or the Windows PowerShell 5.1 host.

Recording runs on Windows PowerShell 5.1 and on PowerShell 7.6 or later.
On PowerShell 7.0 to 7.5 `Start-InteractiveTranscript` fails before
anything is recorded, with a message that says why; the cmdlets that read,
play and convert recordings keep working there.

## Scenarios

- Audit and compliance records of privileged interactive sessions
- Support and incident response: reproduce exactly what was on screen
- Training material and shareable session captures

## Background

Implements the community request tracked in
[PowerShell#28353](https://github.com/PowerShell/PowerShell/issues/28353)
following the parameter and format semantics of
[PowerShell-RFC#421](https://github.com/PowerShell/PowerShell-RFC/pull/421)
at module scope. The C# ConPTY engine ships as a compiled assembly
(`lib/Bsn.Host.dll`); shared helpers live in the
[Bsn.Common](about_Bsn.Common.md) module.

## Updating the help

The help of this module ships in two cultures, `en-US` (English) and
`fa-IR` (Persian), and can be downloaded from the
[online help site](https://bsvn.github.io/Lmt.Commons/):

```powershell
Update-Help -Module Bsn.Host -UICulture en-US
Update-Help -Module Bsn.Host -UICulture fa-IR
```

Updatable help starts with Bsn.Host 0.3.1. `Update-Help` examines every
installed version of a module, and a version from before that has no
help location: while an older one is still installed beside the newer
one, `Update-Help` fails for the whole module, although the newest
version supports it, with the message *"The specified module does not
support updatable help"*. `Update-Module` keeps the older versions, so
remove them first:

```powershell
Get-InstalledModule Bsn.Host -AllVersions |
    Sort-Object Version -Descending | Select-Object -Skip 1 |
    Uninstall-Module
```

Without `-AllVersions`, `Get-InstalledModule` lists the newest version
only. If `Update-Help` still fails with that message afterwards, an
older copy is on the module path that PowerShellGet did not install:
`Get-Module -ListAvailable Bsn.Host` shows every copy and where it is;
delete the folder of the older one.

A session keeps the version of a module it has already loaded. After
`Update-Module`, open a new session, or remove the module from the
session (`Remove-Module Bsn.Host`), before you read its new help.

## See also

- [Start-InteractiveTranscript](Start-InteractiveTranscript.md)
- [Stop-InteractiveTranscript](Stop-InteractiveTranscript.md)
- [Show-InteractiveTranscript](Show-InteractiveTranscript.md)
- [about_Bsn.Common](about_Bsn.Common.md)
