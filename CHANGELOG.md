# Changelog

All notable changes to the modules in this repository are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and the modules adhere to [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [Bsn.Host 0.3.2] - 2027-01-02

### Changed

- **PSScriptAnalyzer now runs a pinned ruleset that includes the style
  rules** (braces, indentation, whitespace, assignment alignment), on
  every module, in the `Analyze` task of `build.ps1` and in the VS Code
  PowerShell extension alike: the ruleset lives in
  `PSScriptAnalyzerSettings.psd1` at the repository root, the name the
  extension picks up by itself and the path the build passes with
  `-Settings`. PSScriptAnalyzer's default settings run no style rule at
  all (measured: a probe full of misindentation, lowercase command names
  and one-line blocks raises only alias and `Write-Host` findings), so
  the repository passed its analyzer gate without anything checking
  style. Findings at Error and Warning severity keep failing the build;
  Information-severity findings (missing comment help, undeclared output
  types) stay advisory. The existing code was brought in line with the
  now-enforced rules (whitespace and indentation only; no behavior
  change), and every deliberate rule exclusion carries its measured
  reason in the settings file - `PSUseCorrectCasing` stays off because
  its per-command `Get-Command` lookups trip the parallel-rule execution
  race of PowerShell/PSScriptAnalyzer#2229 (measured here: 2 of 10 runs
  crashed with it enabled, 0 of 12 without it).
  [#50](https://github.com/BSVN/Lmt.Commons/issues/50)

### Fixed

- **Recordings carry the run-as identity** (`runas_user` in the
  capture-time `bsn` block), so the transcript's `RunAs User` line is no
  longer blank for a recording: `ConvertTo-BsnTranscript` fills it from
  the recording, and `-RunAsUser` still overrides. On Windows the value
  is the process identity (`DOMAIN\account`, as Start-Transcript's own
  line carries it); on Unix it is the account the process runs as. The
  audit records of `ConvertTo-BsnAuditRecord` / `Export-BsnAuditLog`
  carry the same value in their session block (`runas_user`, blank for
  casts without the key). Casts without the key convert exactly as
  before. [#40](https://github.com/BSVN/Lmt.Commons/issues/40)
- **The help says how to update it, and what an older installed version
  does to it.** No text told a reader that `Update-Help` works for the
  `Bsn.*` modules since the releases of v0.3.1 (`Bsn.Common` 0.1.3,
  `Bsn.Core` 0.2.0, `Bsn.Host` 0.3.1 and `Bsn.SystemManagement` 0.3.1),
  and upgrading into those releases brings two traps that the about
  topics and the online help pages now name, in English and in Persian.
  `Update-Help` examines every installed version of a module and fails
  for the whole module with "The specified module does not support
  updatable help" while a version from before those is still installed
  beside the newer one - and `Update-Module` keeps it - on Windows
  PowerShell 5.1 as on PowerShell 7:
  `Get-InstalledModule <Module> -AllVersions | Sort-Object Version
  -Descending | Select-Object -Skip 1 | Uninstall-Module` removes every
  version but the newest (without `-AllVersions` the cmdlet lists the
  newest one only). And a session keeps the version of a module it has
  loaded, so `Get-BsnHelp` shows the English help of an older version
  until a new session is opened or the module is removed. Follow-up to
  [#56](https://github.com/BSVN/Lmt.Commons/issues/56).

## [Bsn.Core 0.2.1] - 2027-01-02

### Fixed

- The help-update guidance listed under Bsn.Host 0.3.2 applies to this
  module as well: its about topic now says how to update the help of the
  `Bsn.*` modules and what an older installed version does to it, in
  English and in Persian (follow-up to
  [#56](https://github.com/BSVN/Lmt.Commons/issues/56)). No cmdlet
  changed.

## [Bsn.SystemManagement 0.3.2] - 2027-01-02

### Fixed

- The help-update guidance listed under Bsn.Host 0.3.2 applies to this
  module as well: its about topic now says how to update the help of the
  `Bsn.*` modules and what an older installed version does to it, in
  English and in Persian (follow-up to
  [#56](https://github.com/BSVN/Lmt.Commons/issues/56)). Nothing in the
  module itself changed.

## [Bsn.Common 0.1.4] - 2027-01-02

### Fixed

- The help-update guidance listed under Bsn.Host 0.3.2 applies to this
  module as well: its about topic now says how to update the help of the
  `Bsn.*` modules and what an older installed version does to it, in
  English and in Persian (follow-up to
  [#56](https://github.com/BSVN/Lmt.Commons/issues/56)). No cmdlet
  changed.

## [Bsn.Host 0.3.1] - 2026-12-25

### Fixed

- **`Update-Help` and `Save-Help` work for every `Bsn.*` module**, in every
  culture a module ships (`Update-Help -Module Bsn.SystemManagement
  -UICulture fa-IR`), on Windows PowerShell 5.1 and on PowerShell 7 - on
  Windows from a cabinet, on Linux and macOS from a zip. They failed with
  "the specified module does not support updatable help": a module supports
  them only when its manifest says where to download the help from, and no
  `Bsn.*` manifest did. Each manifest now names that location
  (`HelpInfoUri`, a top-level manifest key; under `PrivateData.PSData` the
  engine ignores it, on both editions), and the online help site hosts the
  help set under `https://bsvn.github.io/Lmt.Commons/help/<Module>/`: the
  HelpInfo XML and one package per culture folder, holding the about topics
  of the module. The Docs workflow builds it from the latest release tag
  (`tools/Build-BsnUpdatableHelp.ps1`; the cabinet is written in
  PowerShell, so the set builds on the Linux runner), and the Plaster
  template ships the key for new modules. What installs is what a culture
  folder holds: the about topics and, from the Persian command help on
  (see below), the XML help file of the culture. It takes effect with the
  next release of a module;
  the manifests already on the PowerShell Gallery cannot be changed. The
  tests run the real engine against a server on localhost on every CI
  runner (the zip on Linux and macOS, the cabinet on Windows in both
  editions, and `Save-Help` with the offline install through
  `Update-Help -SourcePath`).
  [#56](https://github.com/BSVN/Lmt.Commons/issues/56)

## [Bsn.Core 0.2.0] - 2026-12-25

### Fixed

- **`Get-BsnHelp` completes its name argument with Tab, like `Get-Help`
  does.** `Get-BsnHelp Sus` + Tab offers the `Suspend-*` commands,
  `Get-BsnHelp about_Bsn` + Tab the about topics, and
  `Get-BsnHelp -Category` + Tab the help categories of the PowerShell
  version in use, on Windows PowerShell 5.1 as on PowerShell 7. Nothing
  was completed for `Sus` before: the engine completes the name argument of
  `Get-Help` by command name only (a table for `help` and `Get-Help`), so
  a wrapper got the default completion of a string, which offers command
  names only for a word that contains a dash. The completer on the
  parameters now hands the word to the engine as if `Get-Help` had been
  typed and passes the results on unchanged. The tests assert the identity
  with `Get-Help` for every shape of the word through `TabExpansion2`, the
  API every host completes through.
  [#53](https://github.com/BSVN/Lmt.Commons/issues/53)
- **`Get-BsnHelp <command> -UICulture fa-IR` shows the Persian help of the
  command**, synopsis, description, parameters, examples and all
  (`Get-BsnHelp Suspend-Computer -UICulture fa-IR -Full`), on Windows
  PowerShell 5.1, on PowerShell 7 and on Linux. It showed the English
  text: the help of a `Bsn.*` command is written as comments in its
  script file, and `Get-Help` gives comment-based help precedence over
  the XML help file of a culture in every lookup. The cmdlet pages of the
  online help are now also built into the XML (MAML) help that every
  module ships in its culture folders (`<culture>/<Module>-Help.xml`, for
  `en-US` and `fa-IR`, by `tools/Build-BsnCommandHelp.ps1`; the files are
  build outputs and the repository keeps none: `./build.ps1` writes them
  into the working tree before its tasks, and the help site build into
  the `Update-Help` set), and `Get-BsnHelp`
  resolves a command of such a module in its help session against a copy
  of the module without the comment blocks, so the engine finds the XML
  help of the culture. `Get-Help` itself is not touched: it shows the
  comment-based help, as before. The help shown is that of the instance
  of the module the command resolves to in the session (a second folder
  holding a module of the same name gives a second instance), the copies
  go when `Bsn.Core` is removed, and the command help of a culture
  travels with the updatable help of the module, since `Update-Help`
  installs what a culture folder holds. A parameter that a page does not
  describe keeps the description of the comment-based help in the English
  file; the Persian file leaves it without one, because a file carries
  its own language only (the pages of `Bsn.Host` describe no parameters
  yet).
  [#55](https://github.com/BSVN/Lmt.Commons/issues/55)
- **`Get-BsnHelp` has `-ShowWindow`; help that reads right to left gets a
  window laid out line by line, and Linux gets a window at all.**
  `Get-BsnHelp X -ShowWindow` was refused ("A parameter cannot be found
  that matches parameter name 'ShowWindow'"): the switch was left out when
  the wrapper was written, because it opens help outside the console. It
  exists now, in a parameter set of its own, as in `Get-Help`. Which
  window it opens depends on where it runs. On Windows, for help that
  reads left to right, it is the window of `Get-Help`, with `-UICulture`
  in the culture asked for on PowerShell 7 (Windows PowerShell 5.1 opens
  that window from the ISE only, and has no window of `Bsn.Core`: there
  `-ShowWindow` is `Get-Help`'s own, whatever the help reads like). On
  Windows, for help that reads right to left, on PowerShell 7.6 and
  later, it is a window of `Bsn.Core`: the window of `Get-Help` lays
  everything out left to right (the engine puts the whole help into one
  paragraph and sets no direction anywhere), so Persian help came out in
  paragraphs that began at the left margin. The window of `Bsn.Core`
  stays left to right; a line with Persian text starts at the right, and
  section headers, the syntax, the examples and lines of English only
  start at the left. The help decides, not the culture asked for: help
  that fell back to English gets the window of `Get-Help`. On Linux,
  where `Get-Help` has no `-ShowWindow`, the window of `Bsn.Core` shows
  every help: it needs PowerShell 7.6 or later, GTK 4.12 or newer and a
  display, and over SSH without one `Get-BsnHelp` says so instead of
  failing, because GTK ends the whole process when it cannot open a
  display. The same end comes of `GDK_BACKEND` set to an empty value,
  which `[Environment]::SetEnvironmentVariable('GDK_BACKEND', $null)`
  leaves behind on PowerShell 7 (it sets the variable to an empty
  string instead of removing it): there, too, `Get-BsnHelp` says so. And
  the console of a Linux session stays clean where no render device is at
  hand (a virtual X server, VNC, xrdp, WSL): what Mesa says of that does
  not reach it. On
  macOS `Get-BsnHelp` opens no window, by choice. The window has a box
  to search in that marks exactly its matches in the text and
  moves from one to the next; its text can be selected and copied. It
  closes with the Escape key and with the console
  that opened it, and the command returns once it is up. On Windows it
  opens centred on the screen, as the first window of this module did.
  It is a .NET MAUI
  window in C# (`src/Bsn.Core/Bsn.Core.csproj`, on the WPF and the GTK4
  desktop backend of dotnet/maui-labs), on one thread of its own per
  process. The window is loaded through Bsn.Common 0.1.3, the version
  whose loader takes a path relative to the module root. Bsn.Core does
  not require it in its manifest, as the other modules do: only the
  window needs it, and a requirement there is a condition of importing at
  all. The window looks for it when it is asked for - loaded, else next
  to the module, else on the module path - and says so when the one at
  hand is older or missing; `Get-BsnHelp` without the window needs none.
  In a restricted
  language mode `Get-BsnHelp` leaves the window
  to `Get-Help` on Windows and refuses it on Linux. The request to lay
  out the window of `Get-Help` right to left in the engine itself is
  tracked in
  [PowerShell/PowerShell#28682](https://github.com/PowerShell/PowerShell/issues/28682),
  the request to give it a window on Linux and macOS in
  [PowerShell/PowerShell#28683](https://github.com/PowerShell/PowerShell/issues/28683).
  [#54](https://github.com/BSVN/Lmt.Commons/issues/54)
- The `Update-Help` and `Save-Help` change listed under Bsn.Host 0.3.1
  applies to this module as well: its manifest names where its help is
  downloaded from, so `Update-Help -Module Bsn.Core` works, in Persian
  too.
  [#56](https://github.com/BSVN/Lmt.Commons/issues/56)

## [Bsn.SystemManagement 0.3.1] - 2026-12-25

### Fixed

- The help changes listed under Bsn.Host 0.3.1 and Bsn.Core 0.2.0 apply
  to this module as well: `Update-Help -Module Bsn.SystemManagement
  -UICulture fa-IR` installs its Persian help
  ([#56](https://github.com/BSVN/Lmt.Commons/issues/56)), and its culture
  folders now carry the XML command help, so
  `Get-BsnHelp Suspend-Computer -UICulture fa-IR -Full` shows the Persian
  help of the command
  ([#55](https://github.com/BSVN/Lmt.Commons/issues/55)). Nothing in the
  module itself changed.

## [Bsn.Common 0.1.3] - 2026-12-25

### Added

- `Import-BsnInteropAssembly` takes `-RelativePath`, for a project with
  one target per platform: the help window of `Bsn.Core` 0.2.0 loads its
  assembly through it, from the folder of the running system under
  `lib`. ([#54](https://github.com/BSVN/Lmt.Commons/issues/54))

### Fixed

- The `Update-Help` and `Save-Help` change listed under Bsn.Host 0.3.1
  applies to this module as well
  ([#56](https://github.com/BSVN/Lmt.Commons/issues/56)), and
  `about_Bsn.Common`, page and topic in both cultures, says that
  `Bsn.Core` is the one module that does not require it in its manifest
  ([#54](https://github.com/BSVN/Lmt.Commons/issues/54)).

## [Bsn.Host 0.3.0] - 2026-12-19

### Added

- **Persian help (`fa-IR`) alongside the English help.** The help of the
  `Bsn.*` modules ships in two cultures, and `fa-IR` mirrors `en-US` file
  for file. Every module carries its `about_` topic in Persian:
  `Get-BsnHelp about_Bsn.Host -UICulture fa-IR` shows it, and so does
  `Get-Help` in a session with a Persian UI culture, on Windows
  PowerShell 5.1, on PowerShell 7 and on Linux. The online help site
  holds the Persian page of every English page under `/fa-IR/`, rendered
  right-to-left by DocFX from a `_lang: fa-IR` page header, with the page
  chrome in Persian, a Persian home page and a Persian navigation of its
  own (`docs/fa-IR/toc.yml`): the header navigation of the English pages
  stays English, and switching languages is the locale selector's job. The locale selector of the DocFX modern template sits in
  the page header next to the version selector, opens the same page in
  the other culture and falls back to that culture's home page; the site
  tooling builds every help culture a version's ref has. Command help
  stays English in every culture: comment-based help takes precedence
  over the XML help file of a culture in every lookup (measured on both
  editions), so the Persian cmdlet documentation lives on the site.
  `docs/en-US/index.md` is a redirect stub that gives the English culture
  a root of its own, which the selector needs. A new test file of
  Bsn.Core guards the mirror, the encoding and layout of the Persian
  topics, their lookup through `Get-BsnHelp`, the page header and the
  navigation of the site.
  [#48](https://github.com/BSVN/Lmt.Commons/issues/48)

- **`Show-InteractiveTranscript` gains an optional playback player**, every
  feature an explicit opt-in while the default stays the raw, byte-for-byte
  replay with the recorded timing (no key read, no status drawn - CI,
  redirected standard I/O and piping keep working unchanged):
  - `-Player`: pause/resume (Space or `p`; the clock freezes and
    resume continues from the same timestamp), seeking (`Left`/`Right`
    5 s, `Down`/`PageDown` and `Up`/`PageUp` 30 s, `Home`/`End` for the
    start and end of the window; seeking forward writes the skipped
    output at once, seeking backward clears the screen and replays the
    window from its start up to the target, because a cast is a terminal
    byte stream and not a set of screens), on-the-fly speed keys
    (`+`/`-` on a fixed ladder, on top of the `-Speed` preset), replay
    (`r`), quit (`q`, `Esc`, `Ctrl+C`) and a status bar with key hints.
    The bar occupies the last console rows in a VT scroll region of its
    own (the Write-Progress technique), so the replayed output can never
    overwrite it and it can never overwrite the output; it is repainted
    about once a second and on every key, never per output event, and it
    is width-aware (hints below 60 columns are dropped, nothing is pinned
    below 40).
  - `-Progress`: the status line (clock, bar, percentage, speed) without
    reading any key.
  - `-Start`/`-End` (`TimeSpan`): plays only that part of the recording,
    with the original timing inside the window; works in the raw
    replay, without `-Player`.
  - `-Loop` (repeat until quit) and `-LoopCount <n>` (repeat `n` times).
  - Degradation instead of hangs: `-Player` with redirected standard
    input fails up front with a clear error; where no status bar can be
    pinned (redirected output, a console without VT processing, a narrow
    console) `-Player` keeps its keys and reports state changes as
    plain lines, and `-Progress` prints one summary line after the
    playback; keys that are unavailable, or stop arriving mid-playback,
    turn the player into the hands-free player instead of leaving it
    waiting for a key.
  - The console is handed back exactly as it was found after every
    outcome (quit, end, Ctrl+C): the output encoding (as before), plus -
    on Windows, where a fresh PowerShell 7 console starts without it -
    the VT processing the status bar needs and the cursor visibility.
  - Pure logic (window slicing, seek clamping, event index, status text,
    VT sequences) lives in Pester-tested helpers next to
    `Get-BsnCastTimeline`; the playback loop is unit-tested through its
    console seams with a scripted key sequence and a fake clock, and
    end-to-end on a real terminal (tmux on the Linux/macOS CI runners)
    and a real Windows console host (hidden-console system test).
  - Documented in English and in Persian (`fa-IR`): the page of the
    cmdlet, the playback section of `about_Bsn.Host` (site page and
    module topic) and the quick start carry the player in both
    cultures.
  [#19](https://github.com/BSVN/Lmt.Commons/issues/19)

- **Capture-time audit metadata in the cast header (the `bsn` block)**:
  `Start-InteractiveTranscript` stamps the session context into the
  recording at capture time - a GUID `session_id` minted when the
  recording starts, `recorded_by` module version, `host`, `user`, `pid`
  and the recording PowerShell's `psversion`/`psedition` - under a `bsn`
  key of the cast header. The asciicast spec treats unknown header keys
  as ignorable, so such casts stay fully ecosystem-compatible
  (`asciinema` untouched). Downstream consumers derive the session
  context from the recording instead of asking for it:
  `ConvertTo-BsnTranscript` auto-fills the Start-Transcript header
  fields (Username, Machine, Process ID, PSVersion, PSEdition) and the
  Bsn audit frame's session id / recorded-by, with explicit parameters
  still overriding; the audit converters consume the same block. Both
  engines stamp the block from one typed object, `AuditMetadata` in the
  interop assembly: `Start-InteractiveTranscript` creates it, the engine
  wrappers pass it on as `-AuditMetadata`, and the cast writer both
  engines share writes it into the header.

- `ConvertTo-BsnAuditRecord` and `Export-BsnAuditLog`: structured audit
  export of recordings - the machine-readable index of the recorded
  evidence ("the log is the index, the cast is the evidence"), issue
  #21. The pure converter emits canonical `bsn.audit/1` JSON records
  (taxonomy: session open/close, input, output, resize, marker, summary;
  RFC 3339 UTC timestamps computed from the header timestamp plus event
  offsets; `cast_sha256` + `event_index` + `offset_ms` in every record
  so any SIEM hit replays bit-exact from the cast; optional
  `transcript_sha256` tying records to the readable transcript). The
  exporter forwards them through four targets: NDJSON (local sink, UTF-8
  no BOM, LF), syslog (RFC 5424 with PRI = facility * 8 + severity,
  structured correlation data, MSGID per taxonomy, RFC 6587
  octet-counted TCP frames; UDP is the default transport on the
  conventional port 514, with `-Transport TLS` (port 6514) recommended
  for production collectors), Splunk HEC (HTTPS only, batched, token
  via `-Token` or `BSN_SPLUNK_HEC_TOKEN`, optional `-Ack` delivery
  confirmation) and
  Transcript (the #22 readable rendering with the audit frame). Input
  records are opt-in and masked by a documented heuristic by default;
  output records are opt-in, ANSI-stripped and size-capped. Supports
  `-WhatIf`/`-Confirm`; forwarder failures are loud terminating errors.
  Transports are thin and fully mocked in tests - no network in CI.
  [#21](https://github.com/BSVN/Lmt.Commons/issues/21)

- `ConvertTo-BsnTranscript`: converts an asciicast (.cast) recording
  into a Start-Transcript-style plain-text transcript - the readable,
  auditor-facing rendering of the recorded evidence (issue #22). The
  conversion is pure (built on the shared `Get-BsnCastTimeline` parser,
  no console replay): output ('o') events are concatenated in timeline
  order, CSI/OSC/VT escape sequences are stripped and carriage-return
  overtype/backspace are resolved (progress bars collapse to their final
  frame), so line-oriented shell sessions produce clean text with the
  echoed commands naturally in place. Full-screen TUI redraws remain
  columnar residue - documented limitation; the cast stays the exact
  evidence. `-HeaderMode Standard` (default) mimics the
  Start-Transcript frame (unknown engine fields blank unless supplied
  via parameters; Host Application derived from the cast header);
  `-HeaderMode Bsn` adds the audit frame: deterministic session id,
  recorded-by version, terminal size, cast file path and the SHA-256 of
  the cast the text was rendered from (plus the exit code for v3
  casts). `-AnnotateCommands` inserts recorded input ('i') events as
  typed-command lines for sessions where echo was absent. Output
  standardizes on UTF-8 without BOM with CRLF line endings on both
  PowerShell editions (`-Encoding` switches it); `-OutPath` writes the
  file, the pipeline emits the transcript text.
  [#22](https://github.com/BSVN/Lmt.Commons/issues/22)

- An online help site for the whole `Bsn.*` family at
  https://bsvn.github.io/Lmt.Commons/ (issue #29): the
  `docs/en-US/*.md` artifacts are built with DocFX (pinned in
  `.config/dotnet-tools.json`, warnings-as-errors gate) into a
  searchable site and deployed to GitHub Pages by the new `Docs`
  workflow on pushes to `main`; pull requests touching `docs/` run the
  same build gate.
  [#29](https://github.com/BSVN/Lmt.Commons/issues/29)

- Completed the per-cmdlet online-help artifacts:
  `docs/en-US/Show-InteractiveTranscript.md`,
  `docs/en-US/Stop-InteractiveTranscript.md` and
  `docs/en-US/Get-BsnOperatingSystem.md` (every exported cmdlet is now
  covered), plus per-module `about_Bsn.*.md` web pages and the site
  home. `Start-InteractiveTranscript.md` is retitled from the old
  module-overview heading to the cmdlet name.
  [#29](https://github.com/BSVN/Lmt.Commons/issues/29)

- `Get-Help <cmdlet> -Online` now opens the cmdlet's page on the online
  help site: every public cmdlet carries a HelpUri derived from its
  comment-based help (`.LINK` section), and guard tests in each module
  keep the HelpUris in sync with the site URLs.
  [#29](https://github.com/BSVN/Lmt.Commons/issues/29)

- Versioned documentation: the site hosts one docs set per release tag
  plus `main`. The site root always serves the latest release (so the
  `/en-US/<Cmdlet>.html` HelpUri targets stay stable and version-correct
  for released modules), `/main/` serves the development docs, and
  `/vX.Y.Z/` serves one set per release - added automatically when a
  release is published. A learn.microsoft.com-style version switcher in
  the page header (with a plain-text fallback in the footer) lets readers
  jump between `main` and releases, landing on the same page when it
  exists in the target version; the canonical version list is published
  as `versions.json` at the site root. Builds are orchestrated by
  `tools/Build-AllDocs.ps1`/`tools/Build-DocsSite.ps1`; pull requests
  still gate only the `main` set.
  [#29](https://github.com/BSVN/Lmt.Commons/issues/29)

### Changed

- The version switcher of the online help site is now the built-in
  selector of the DocFX modern template (shipped in docfx 2.82.0,
  resolving our feature request dotnet/docfx#11210) instead of a
  hand-injected footer script: it reads `versions.json` at the site root
  (the manifest the build already generated, same shape), detects the
  current version by longest URL prefix (stable release at the root,
  others in subfolders), navigates to the same page when it exists in
  the target version - probing the target with a page request where the
  version never had the page, so readers land on the nearest page
  instead of a 404 (the `pages.json` page-list optimization from the
  same feature ships in a later docfx release) - and renders as a
  first-class navbar dropdown.
  Enabled through the new `docs/template` custom template layer;
  the footer switcher strip is gone.
  [#29](https://github.com/BSVN/Lmt.Commons/issues/29)

- **The build no longer lets a failed test through when Pester cannot
  write its report.** When a failure message holds a character that XML
  cannot carry (recorded terminal output does), Pester's NUnit report
  fails to export and `Invoke-Pester` returns nothing; the build then
  counted no failures and printed an empty "test(s) passed". The Test task
  now treats a missing result and a module without tests as failures.

- **Recording on PowerShell 7 now needs PowerShell 7.6 or later.** The
  module writes cast files with a .NET library that PowerShell 7 supplies
  itself, and PowerShell 7.0 to 7.5 carry a copy that is too old for it.
  On those releases `Start-InteractiveTranscript` fails before anything is
  recorded, with a message that says why; the cmdlets that read, play and
  convert recordings keep working. Windows PowerShell 5.1 is not affected.

- Cast files are written as compact JSON: `[0.5,"o","x"]` instead of
  `[0.5, "o", "x"]`, and control characters as `\u001B` rather than
  `\u001b`. The content is the same and every asciicast reader accepts
  it; recordings from the Windows and the Unix engine are now alike in
  structure and escaping.

- The Bsn.Host package grows by about 1.3 MB: it now carries the .NET
  assemblies of that library, listed in the module's
  `THIRD-PARTY-NOTICES.txt`.

### Fixed

- **Linux/macOS: a recorded command that contains quotes could not be
  recorded.** The Unix engine handed the command to `script(1)` inside a
  quoted argument string, so a quote, a pipe or an ampersand in `-Command`
  broke the invocation ("unexpected number of arguments") and left a cast
  without events. The command is now passed as one argument, exactly as
  given.

- **Linux: recordings were mistimed and carried script(1)'s own
  messages.** util-linux's `script` writes a "Script started on" line and
  a "Script done on" line into its log, around the session's output, and
  its timing log covers only that output. The converter paired the timing
  with the log from its first byte, which timed the start message and
  left the whole session as one untimed block at the end of the cast - a
  long session replayed as nothing, then everything at once. The messages
  are left out and the session is timed as it happened; transcripts no
  longer begin with "Script started on ...".

- **macOS: a stopped recording could lose up to 30 seconds.** BSD
  `script` flushes its log every 30 seconds by default, and the engine
  kills it on a stop request; the log is now flushed after every write.

- **macOS: a recording made without a terminal began with a stray
  `^D`.** When its input is at its end - in CI, from a scheduled job -
  BSD `script` sends the end-of-file character into the session, and the
  terminal echoes it into the recording. The engine now gives `script` an
  input pipe that stays open when the caller has no terminal.

- The Unix system tests now run on the Linux and macOS CI runners, which
  previously skipped all but two of them: the truth-table check, the
  session and stop tests, the 60,000-character multi-byte burst, the vim
  TUI recording and the metacharacter recording, plus the cross-checks
  against asciinema and tmux (CI now installs both on macOS). Unit tests
  drive the engine through both `script(1)` flavours, util-linux's and
  BSD's, with shell shims on every Unix runner.

- Four defects of the docs tooling and of two about topics, found while
  adding the Persian culture
  ([#48](https://github.com/BSVN/Lmt.Commons/issues/48)):
  - The Docs check of a pull request did not build the pages of the pull
    request: the main set was built from `origin/main`, so the gate only
    ever checked the tooling against the base branch. It now builds the
    checked-out tree, which is the merge commit of the pull request.
  - The hand-written home page `docs/index.md` never reached the deployed
    site: the build extracted only `docs/en-US` from a ref, so every
    version, `main` included, showed the synthesized home page. A version
    now takes the `docs/index.md` of its ref as its home page; refs older
    than the site still get the synthesized one.
  - A broken link did not fail the Docs workflow: docfx 2.82 ignores
    `build.warningsAsErrors` when it is read from docfx.json. The build
    script now passes `--warningsAsErrors` on the command line. A page
    missing from `docs/toc.yml` raises no DocFX message at all, even with
    that flag; the tests of Bsn.Core check the navigation for that.
  - The synopsis of `about_Bsn.Host` and `about_Bsn.SystemManagement` was
    cut mid-sentence. The synopsis of an about topic is line 5 of its
    file and line 5 alone, and both topics wrapped the short description
    onto a second line.

- The versioned docs deployment no longer times out: DocFX source maps
  (~138 MB of the ~211 MB site) are now stripped from the build output
  (the site drops to ~73 MB), and the GitHub Pages deploy step's polling
  window is raised to 30 minutes to absorb the slower backend processing
  of a multi-version site.
  [#29](https://github.com/BSVN/Lmt.Commons/issues/29)

## [Bsn.Core 0.1.0] - 2026-12-19

### Added

- **New module `Bsn.Core` with `Get-BsnHelp`**: Get-Help in a chosen UI
  culture. `Get-BsnHelp` wraps the native `Get-Help` and adds
  `-UICulture` (alias `-Language`), so help that a module or script
  ships in another language can be read without changing the culture of
  the session: `about_` topics and XML (MAML) help from culture folders,
  falling back to the parent culture and then to en-US/en. Comment-based
  help keeps its single language, and help has to exist for a culture:
  at the time of writing, Microsoft publishes the help of the PowerShell
  modules themselves in English only. `Get-BsnHelp` is the interim for
  the `-UICulture` parameter proposed for `Get-Help` itself
  ([PowerShell/PowerShell#28384](https://github.com/PowerShell/PowerShell/issues/28384)),
  and the only way to get it on Windows PowerShell 5.1, which never
  receives that change. Without `-UICulture` it is `Get-Help`. A
  culture-specific lookup never switches the culture of the session,
  because the help engine records the help file it resolved for a
  command on the command object and reuses it on later lookups whatever
  the culture is: an in-session switch returns stale help after the
  first lookup and leaves native `Get-Help` serving the wrong language
  for the rest of the session. The lookup runs in an isolated help
  session per culture instead - a runspace in the same process, closed
  on `Remove-Module`, rebuilt when a module that was imported from off
  the module path is removed or imported again - and follows the
  caller's current location. The help objects reach the caller with
  every property `Get-Help` gives them. In a restricted language mode it
  still imports and works like `Get-Help` without `-UICulture`;
  `-UICulture` then says why it cannot switch. The module is
  self-contained and has no RequiredModules. Covered on both editions in
  CI by tests that run Windows PowerShell 5.1 in a child process, in a
  normal and in a restricted session.
  [#33](https://github.com/BSVN/Lmt.Commons/issues/33)

## [Bsn.SystemManagement 0.3.0] - 2026-12-19

### Added

- `Suspend-Computer -After <seconds>`: suspends the target after a delay
  counted on the target computer (default 0 = immediate). Works locally
  and over PowerShell remoting without installing the module remotely;
  press Ctrl+C during the countdown to cancel a pending suspension.
  [#17](https://github.com/BSVN/Lmt.Commons/issues/17)

- The help changes listed under Bsn.Host 0.3.0 apply to this module as
  well: its about topic ships in Persian, and `Suspend-Computer` opens
  its page on the online help site with `Get-Help -Online`. Nothing else
  in the module changed.

## [Bsn.Common 0.1.2] - 2026-12-19

### Added

- The help changes listed under Bsn.Host 0.3.0: `Get-BsnOperatingSystem`
  opens its page on the online help site with `Get-Help -Online`
  ([#29](https://github.com/BSVN/Lmt.Commons/issues/29)), and the module
  ships its `about_Bsn.Common` topic in Persian
  ([#48](https://github.com/BSVN/Lmt.Commons/issues/48)). No functional
  change.

## [Bsn.Host 0.2.4] - 2026-11-08

### Fixed

- Playback of TUI recordings no longer leaves garbage like
  `[4;600;1200t` typed at the prompt (issue #20). Root cause: recorded
  TUI applications query the terminal they are attached to - XTWINOPS
  pixel-size requests (`ESC[14t`), DSR cursor-position requests
  (`ESC[6n`), device attributes, kitty keyboard protocol queries
  (`ESC[?u`), XTVERSION (`ESC[>0q`) and OSC default-color queries
  (`ESC]11;?`) - and those queries were captured into the cast. Any
  player re-broadcasts them; the real terminal writes its answers into
  the console input buffer, where PSReadLine consumes them as typed
  text. Fixed at the root, in the recorder: `CastWriter` now streams
  output through a stateful `TerminalQueryFilter` that drops
  response-eliciting sequences at CAPTURE time (the filter state
  persists across chunk boundaries, so sequences split across reads are
  filtered correctly; a truncated trailing sequence is flushed verbatim
  at the end of the stream). The same filtering is applied by
  `ConvertTo-BsnAsciicast` for Unix `script(1)` conversions, so casts
  from both engines are query-free by construction. Set forms, answers
  and ordinary content are preserved: SGR, cursor movement, alternate
  screen, OSC titles, XTWINOPS SET forms (`CSI 4;height;width t`),
  kitty push/pop, DECSCUSR and DECRPM answers.
  [#20](https://github.com/BSVN/Lmt.Commons/issues/20)

- **Every recording on Ubuntu 24.04 and 26.04 (util-linux 2.39 / 2.41)
  came back empty**: the script(1) engine combined `--log-out <file>`
  with a trailing positional typescript file (`/dev/null`), which
  util-linux 2.39 rejects with "unexpected number of arguments" - the
  recording process exited immediately and produced a 0-event cast.
  (Ubuntu 22.04 / util-linux 2.37 accepts both shapes; Ubuntu 20.04 /
  2.34 has no `--log-timing` at all and uses the approximated-timing
  branch, so it was never affected.) The engine now **probes the
  installed script(1) binary** once with a no-op child and picks the
  invocation shape it accepts - the historically tested positional form
  where supported, the options-only form where not - so no util-linux
  version string parsing is involved and future releases are handled by
  the same probe. Found while verifying WSL2/Ubuntu 26.04 end to end:
  `echo`-level recordings now capture markers, kernel release and zero
  U+FFFD.

### Added

- A C# unit test project (`src/Bsn.Host/tests/csharp`, NUnit +
  coverlet) covering the capture-time query filter: every query family
  dropped, set forms/answers preserved, sequences split across chunk
  boundaries handled, end-of-stream flush semantics. Run through the
  build's Test task with Cobertura coverage uploaded to Codecov (flag
  `csharp`); the C# sources that cannot be unit tested are explicitly
  ignored in `codecov.yml`.

- A CI-runnable Linux/macOS system test for `-Command` recordings via
  the script(1) engine - the engine's first end-to-end CI coverage. It
  asserts markers, kernel name and zero U+FFFD in the cast, and pins
  the invocation-compatibility regression.

- Unit tests for the invocation probe with fake script(1) binaries
  (accepting/rejecting), covering both invocation shapes.

- CI matrix: adds a pinned `ubuntu-24.04` image alongside
  `ubuntu-latest` (26.04) so two util-linux generations exercise the
  script(1) engine on every pull request.

## [Bsn.Host 0.2.3] - 2026-11-07

### Fixed

- The LIVE recording view (what you watch while the recording runs) no
  longer turns box-drawing text into CP437 mojibake on OEM-codepage
  consoles (cmd, Windows PowerShell 5.1 hosts, fresh hidden consoles).
  The cast file was always correct - every 0.2.2 capture test passed -
  but the ConPTY proxy writes the stream to the real console as raw
  UTF-8 bytes, and the console decodes those bytes with its own output
  codepage (OEM 437), rendering `E2 94 80` as `Gamma-ohmega-acute`.
  The engine now switches the console output codepage to UTF-8 for the
  duration of the recording and restores the original value afterwards
  (same restore discipline as the console input mode). Reportedly hit
  with OpenCode after installing 0.2.2 from the gallery.
  [#5](https://github.com/BSVN/Lmt.Commons/issues/5)
- `Show-InteractiveTranscript` playback no longer degrades characters
  outside CP437 (e.g. OpenCode's heavy box-drawing border `U+2503`)
  to literal `?` on OEM-codepage consoles: Windows PowerShell 5.1
  hosts write `[Console]` output through the console output codepage,
  which mangled exactly those characters while ASCII and CP437 blocks
  survived. The playback now switches the console output encoding to
  UTF-8 for its duration and restores it afterwards. The cast file
  was always lossless UTF-8 - pwsh 7 playback was never affected.
  [#5](https://github.com/BSVN/Lmt.Commons/issues/5)

### Added

- A live-view system test reproducing the exact topology: conlog wraps a
  runner whose console sits at the OEM codepage while a byte-writing
  child records - the captured live view must render the box characters
  themselves with zero CP437 mojibake, and the console codepage must be
  restored after the recording.
  [#5](https://github.com/BSVN/Lmt.Commons/issues/5)
- A playback system test playing a real recording back through
  powershell.exe 5.1 inside a conlog pseudoconsole at the OEM codepage:
  corners, borders and text must render and no CP437-unrepresentable
  character may degrade to `?`; plus unit tests asserting the console
  output encoding is restored after playback and that heavy box
  characters survive a CP437-encoding console losslessly.
  [#5](https://github.com/BSVN/Lmt.Commons/issues/5)

## [Bsn.Host 0.2.2] - 2026-11-07

### Fixed

- Recordings of byte-writing TUI applications (OpenCode, other
  Go/Bubble Tea and Node TUIs, `cmd /c type`) are no longer corrupted
  to codepage mojibake: the recorded session now bootstraps the console
  codepage to UTF-8 before the command runs (the programmatic
  `chcp 65001` via `[Console]::OutputEncoding`/`InputEncoding`).
  Root cause: a fresh pseudo console starts with the OEM output
  codepage (probe: 437), and OEM-codepage-decoding conhosts decode a
  child's stdout BYTES with it - one box-drawing character
  (U+2500, UTF-8 `E2 94 80`) arrived as three CP-decoded characters.
  pwsh's own output was immune (`WriteConsoleW`), which is why
  synthetic pwsh probes passed while real byte-writing TUIs were
  corrupted. [#5](https://github.com/BSVN/Lmt.Commons/issues/5)
- Interop assembly loading is now managed by the module loader (via the
  shared Bsn.Common helper) instead of the manifest's
  `RequiredAssemblies`: re-importing with `Import-Module -Force` reuses
  the already-loaded assembly instead of failing with
  `FileLoadException`, and importing after `Update-Module` fails with
  actionable guidance ("restart the session") instead of a raw
  `FileLoadException`. A session restart is still required to switch
  assembly versions in one process: PowerShell/.NET cannot host two
  versions of the same assembly name, so a same-session update is a
  platform limitation, not a module defect.
  [#15](https://github.com/BSVN/Lmt.Commons/issues/15)
- The interop assembly is now stamped with the module version as its
  `AssemblyVersion` at build time (build.ps1 passes
  `-p:Version=<ModuleVersion from the psd1>`, which stays the single
  source of truth). Previously every shipped module version carried the
  default `AssemblyVersion` 1.0.0.0, so the loader could not tell an
  already-loaded old version from the same version, silently reusing
  mismatched interop code. Guard tests in Bsn.Host and
  Bsn.SystemManagement assert the built DLL version equals the manifest
  version.
  [#15](https://github.com/BSVN/Lmt.Commons/issues/15)

### Added

- System tests reproducing each reported corruption scenario against
  the real ConPTY engine: the OEM-codepage probe (the recorded session
  must report codepage 65001), a raw byte-writing child (Go/Node TUI
  output semantics) asserted character-for-character, a real OpenCode
  TUI session (when installed), and metacharacter round-trip through
  the real engine (issues #5 and #7).

## [Bsn.SystemManagement 0.2.1] - 2026-11-07

### Fixed

- Same interop assembly loading change as Bsn.Host 0.2.2 (loader-managed
  via Bsn.Common 0.1.1, version-stamped assembly).
  `Suspend-Computer` behavior is unchanged.
  [#15](https://github.com/BSVN/Lmt.Commons/issues/15)

## [Bsn.Common 0.1.1] - 2026-11-07

### Added

- Private `Import-BsnInteropAssembly` helper used by the Bsn.* module
  loaders (which pass their module root; the DLL is resolved from
  `<module>/lib/<name>.dll`): reuses an already-loaded same-version
  interop assembly on `Import-Module -Force`, and fails with actionable
  guidance when a different version is already in the session.
  Unit tests cover the missing-DLL, fresh-load, same-version reuse and
  cross-version guidance paths.
  [#15](https://github.com/BSVN/Lmt.Commons/issues/15)

## [Bsn.Host 0.2.1] - 2026-11-07

### Fixed

- Cast recordings no longer corrupt multi-byte UTF-8 characters at
  4096-byte chunk boundaries: the ConPTY engine and the Unix converter
  keep persistent `System.Text.Decoder` instances for the output and
  input streams, so multi-byte sequences split across reads decode
  correctly (verified with an oh-my-posh nerd-font prompt stress test:
  zero U+FFFD in the cast).
  [#5](https://github.com/BSVN/Lmt.Commons/issues/5)
- Cast files are written with incremental flushes (AutoFlush in the
  ConPTY CastWriter; header + per-event flush in the converter), so a
  recording whose process dies abnormally still leaves a valid,
  playable cast instead of losing the header and tail to stream
  buffering. [#6](https://github.com/BSVN/Lmt.Commons/issues/6)
- `Start-InteractiveTranscript -Command` values containing pipes,
  quotes and other shell metacharacters are no longer mangled: the
  command is wrapped in `pwsh -EncodedCommand` (Base64) instead of
  `cmd.exe /d /c`. [#7](https://github.com/BSVN/Lmt.Commons/issues/7)
- Starting a recording from a host with BOTH stdin and stdout
  redirected (CI, scripted harnesses) is now a terminating error with
  guidance instead of silently producing an empty cast that reports
  success. [#8](https://github.com/BSVN/Lmt.Commons/issues/8)

### Notes

- Bsn.Host 0.2.0 was never published to the PowerShell Gallery: the
  v0.2.0 release tag predates this module's version bump, so the
  idempotent Publish task correctly skipped it. 0.2.1 is the first
  gallery release containing the fixes above.

## [Bsn.SystemManagement 0.2.0] - 2026-11-06

### Changed

- Local Windows suspend now calls the compiled
  `Bsn.SystemManagement.Interop.PowerProf` assembly (netstandard2.0,
  loaded via RequiredAssemblies); the self-contained
  `scripts/Suspend-Action.ps1` remains the remote-execution payload and
  the Unix implementation.
- Now depends on the shared `Bsn.Common` module (RequiredModules) for
  operating-system detection via the native `BsnOperatingSystem` enum.

## [Bsn.Host 0.1.0] - 2026-11-05

### Added

- `BsnRecordingFormat` consolidated to a native PowerShell enum in
  `Bsn.Host.psm1` (DRY: one enum pattern repo-wide, no C#/native split):
  after the corrected Pester model, the native constraint survives this
  repo's `Mock -ModuleName` + module-internal invocation shape exactly as
  the C# version did. Names and binding behavior are unchanged.
- `Test-BsnRecordingEnvironment`'s `-Platform` parameter is now typed as
  the real native `BsnOperatingSystem` enum (the ValidateSet-string
  workaround is gone): a bare constraint bound at compile time via the
  file's `using module` header survives `Mock -ModuleName` with
  module-internal invocation - the Pester interaction model fully
  verified on PS 5.1 and PS 7 (test-scope mocking needs
  `-RemoveParameterType`; setup-time failures indicate never-bound
  constraints; `using module` in test files and type accelerators do not
  help the generated proxy; assembly enums are always safe).
- `-RecordingFormat` is now typed as the `Bsn.Host.BsnRecordingFormat`
  enum (defined in Bsn.Host.csproj, the RFC 421 RecordingOutputFormat
  shape): assembly-backed so Pester mocks of the renderer stay safe,
  while names (Asciicast/Gif/WebM/Mp4) still bind exactly as before.
  Completes the keyword-enum investigation: native-enum param constraints
  break Pester's Mock in every scope (accelerator, test-file `using
  module` and same-module placements all falsified on PS 5.1 and PS 7);
  assembly enums are Mock-safe.
- `-CastVersion <2|3>`: asciicast v3 output per the updated
  PowerShell-RFC#421 draft (interval-based events at millisecond
  precision, `term` header object, final `x` exit-status event) alongside
  v2 (default, widest ecosystem compatibility). Both engines,
  `Show-InteractiveTranscript` (normalizes v3 intervals to absolute times,
  skips v3 comment lines) and `Optimize-BsnCastIdleTime` (direct interval
  clamping for v3) support both versions.
- `-ShowRecordingIndicator`: optional recording-aware prompt in the nested
  shell (dot glyph + 'REC PS'), Windows interactive-shell mode only.
- `Bsn.Host` module (BSN counterpart of Microsoft.PowerShell.Host) with
  `Start-InteractiveTranscript`, which records an interactive terminal
  session - including full-screen TUI applications such as sconfig, vim,
  htop or nmtui - into a replayable asciicast v2 file, implementing the
  community request
  [PowerShell#28353](https://github.com/PowerShell/PowerShell/issues/28353)
  following the parameter and format semantics of
  [PowerShell-RFC#421](https://github.com/PowerShell/PowerShell-RFC/pull/421)
  at the scope a PowerShell Gallery module can deliver:
  - Windows: ConPTY pseudo-console engine (Windows 10 1809+), with optional
    keystroke recording via `-RecordInput`, console-resize forwarding and
    `r` events.
  - Linux: `script(1)` with exact per-chunk timing (util-linux).
  - macOS: `script(1)` with approximated per-line timing (BSD).
  - `-RecordingFormat` (Asciicast/Gif/WebM/Mp4): the cast file is always
    the source of truth; video renders via external `agg`/`ffmpeg` with
    RFC-conformant graceful degradation when tools are missing.
  - `-RecordIdleTimeLimit`: time-compresses long idle gaps for watchable
    playback.

### Changed (review feedback, PR #1)

- C# interop extracted from here-strings into real .NET projects compiled
  by `dotnet build` (`lib/Bsn.Host.dll`, `lib/Bsn.SystemManagement.dll`),
  loaded via `RequiredAssemblies`.
- Shared helpers factored into the new `Bsn.Common` module
  (`Get-BsnOperatingSystem` returning the `BsnOperatingSystem` enum,
  native `RuntimeInformation.IsOSPlatform` detection with a fallback for
  old Windows PowerShell); required by Bsn.Host and Bsn.SystemManagement.
- `BsnOperatingSystem` is a native PowerShell enum in `Bsn.Common.psm1`
  (no compiled assembly): the original C# version was a workaround for a
  misdiagnosed failure. Bisecting on PS 5.1 and PS 7 showed the real root
  cause was `[OutputType([BsnOperatingSystem])]` - a keyword-type literal
  inside an attribute in a dot-sourced file cannot bind (attributes bind
  at compile time and cannot resolve dynamic enums), which poisoned the
  first function call. Consumers use bare names in function bodies
  (bodies resolve cross-module once Bsn.Common is loaded), string-typed
  parameters with ValidateSet where Pester mocks apply, and attribute
  positions use the string form; `using module` is avoided because
  its parse-time PSModulePath resolution breaks path-imported dev flows.
- `Start-InteractiveTranscript`: Start-Transcript-like workflow - the
  default recorded shell is pwsh with Bsn.Host auto-imported, and
  `Stop-InteractiveTranscript` finalizes the recording from inside the
  session via a stop-signal channel understood by both engines.
- `Show-InteractiveTranscript`: plays recordings back in the console
  (`-Speed`, `-IdleTimeLimit`), backed by the pure `Get-BsnCastTimeline`
  parser.
- Environment constraints (Windows 10 1809+, script(1) presence, redirected
  standard I/O, non-console host) are now checked up front with explicit
  messages.
- `Invoke-BsnCastRender` gained cross-platform unit tests using fake
  `agg`/`ffmpeg` shims on PATH.

## [Bsn.SystemManagement 0.1.0] - 2026-11-05

### Added

- Repository infrastructure for generating the `Bsn.*` module family with
  [Plaster](https://github.com/PowerShellOrg/Plaster) and publishing each
  module independently to the PowerShell Gallery.
- `templates/BsnModule` Plaster template that scaffolds a new `Bsn.*` module
  with manifest, loader, `Public/`/`Private/` command structure, about-topic
  and Pester tests.
- `tools/New-BsnModule.ps1` wrapper around `Invoke-Plaster`.
- `build.ps1` multi-module Analyze / Test / Package / Publish pipeline.
- `Bsn.SystemManagement` module (v0.1.0) with `Suspend-Computer`, a
  cross-platform sleep/hibernate cmdlet implementing the community request
  [PowerShell#28164](https://github.com/PowerShell/PowerShell/issues/28164):
  - Windows: documented `SetSuspendState` API via P/Invoke.
  - Linux: `systemctl suspend`/`hibernate` with `loginctl` fallback.
  - macOS: `pmset sleepnow`.
  - Remote computers over PowerShell remoting (WinRM/SSH).

