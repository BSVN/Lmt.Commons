# AGENTS.md

Guidance for AI coding agents working in this repository.

## What this is

Monorepo producing the `Bsn.*` PowerShell module family for the PowerShell
Gallery. One repo, many independently-versioned modules (azure-powershell
model). License is GPL-3.0 — do not relicense module code.

## Module layout rules (auto-discovery)

- Any folder `src/<Name>/<Name>.psd1` is automatically picked up by
  `build.ps1` and CI. No registration step; don't add module lists anywhere.
- Tests live **inside** each module: `src/<Module>/tests/*.Tests.ps1`. The
  Package task strips `tests/` before publishing.
- Module version source of truth = `ModuleVersion` in each `.psd1`. The
  gallery-compare logic in the Publish task depends on it.
- Every module manifest declares `HelpInfoUri` at the top level (the
  Plaster template sets it), and the culture folders of a module are what
  `Update-Help` installs: the Docs workflow packages them into the
  updatable help set of the help site. The rules are under "Updatable
  help" below.

## Creating modules: Plaster only

New modules are created exclusively with the Plaster template, never by
copying an existing module by hand:

```powershell
./tools/New-BsnModule.ps1 -ModuleName Bsn.Example -CmdletName Get-Example -Description '...'
```

- The template enforces the `Bsn.` prefix and `<Verb>-<Noun>` naming via
  `pattern` attributes in `templates/BsnModule/plasterManifest.xml`.
- **Gotcha:** the Plaster schema attribute is `pattern`, not `validate`.
  Using `validate` fails schema validation with an unhelpful error.
- Template files under `templates/` contain `<%= $PLASTER_PARAM_* %>`
  placeholders, so they are not valid PowerShell and will fail parsing —
  exclude `templates/` from any parse/syntax checks.

## Commands

```powershell
./build.ps1 -Bootstrap                                   # deps: Pester 5.7.1+, PSScriptAnalyzer, Plaster
./build.ps1                                             # Analyze + Test, all modules
./build.ps1 -Task Analyze, Test -ModulesFilter 'Bsn.SystemManagement'   # single module
./build.ps1 -Task Test -CodeCoverage                    # + JaCoCo reports (out/coverage.*.xml, CI uploads to Codecov)
./build.ps1 -Task Package                                # stages out/modules, zips out/packages
./build.ps1 -Task Publish -ApiKey <key>                  # or $env:PS_GALLERY_KEY
./build.ps1 -Task Mirror -MirrorRepository <feed-url>    # second NuGet feed (GitHub Packages); key via -MirrorApiKey or $env:GITHUB_TOKEN
```

- **Quirk when invoking via `pwsh -File`:** `-Task Analyze, Test` splits into
  separate tokens and mis-binds. Use `pwsh -Command "./build.ps1 -Task Analyze, Test"`
  or comma without space. Native console invocation is fine.
- Bootstrap deliberately does **not** pass `-Repository PSGallery` to
  `Install-Module`: on some machines (observed on the maintainer's Windows
  box) that combination fails with "Unable to resolve package source" while
  plain `Install-Module` works. Don't add it back.
- **A green job is not proof that the tests ran.** The Test task treats a
  missing `Invoke-Pester` result as a failure: Pester returns nothing when
  its NUnit report cannot be written (a control character in a failure
  message, which recorded terminal output carries), and a null result used
  to pass as "no failures". The macOS job went green with a failed test the
  moment the Unix system tests started running there. When a change touches
  tests or engines, read each CI job's own `Tests Passed` line and its skip
  count, and compare them across the runners; eight Unix system tests once
  skipped themselves in CI while every job stayed green.
- **The install step of CI runs the whole suite.** `./build.ps1 -Bootstrap`
  installs what is missing and then falls through to the default tasks, so
  every runner runs the suite twice: once in the install step, and once in
  the test step. On Linux only the second is under the virtual display.
  The suite has to pass there with NO display as well, and a failure in
  the install step skips the real test step, so the job shows the one
  failed step and no `xvfb-run` anywhere in its log. Reproduce the
  condition in WSL with `DISPLAY` and `WAYLAND_DISPLAY` unset and
  `XDG_RUNTIME_DIR` pointing at an empty folder: GDK finds WSL's Wayland
  socket by its default name otherwise. The first CI run of the help
  window showed it - one test took "the window cannot be shown" for "the
  assembly is not loaded" (`Test-BsnHelpTextRightToLeft` answers wherever
  the assembly is loaded, and on Linux the state loads it before it looks
  for a display), and the window tests of WSL had only ever run with one.
- **A red macOS job is not proof that the tests failed either.** macOS
  runners are scarce: a `macos-latest` job can wait in the queue and be
  cancelled after fifteen minutes without ever getting a runner - three
  times in a row on #61 (Dec 23), while every `main` push around it got
  one, once only after ten minutes. GitHub annotates such a job "The job
  was not acquired by Runner of type hosted even after multiple
  attempts" and "Due to capacity constraints, jobs targeting macOS arm64
  runners may experience longer queue times"
  (`gh api repos/<repo>/check-runs/<job id>/annotations`); the job has
  no runner name and no steps, and `fail-fast: false` keeps the other
  jobs green. Tell it from a real failure by those signs, never by the
  red mark. Request it again (`gh run rerun <run id> --failed`); if it
  stays cancelled, say that macOS has not run the change - the job on
  `main` after the merge is its macOS verification (for #60: 176 passed,
  7 skipped, exactly as predicted).

## Quality gate (must stay green)

- `Analyze` runs PSScriptAnalyzer at Severity Error+Warning over the whole
  module folder including tests. Any finding fails the build.
- The ruleset is pinned by `PSScriptAnalyzerSettings.psd1` at the repository
  root (issue #50), passed with `-Settings` by the Analyze task and picked
  up by the VS Code PowerShell extension by its file name (that name is
  the extension's default `powershell.scriptAnalysis.settingsPath`), so
  the editor and CI enforce the same rules. It enables the style rules
  (braces, indentation, whitespace, assignment alignment) that
  PSScriptAnalyzer's default settings leave off - measured: a probe script
  full of misindentation, lowercase command names and one-line blocks
  raises only alias and Write-Host findings without a settings file.
  Information-severity findings (PSProvideCommentHelp,
  PSUseOutputTypeCorrectly) are advisory, never build-breaking. Every
  deliberate exclusion (PSUseCorrectCasing, compatibility rules, DSC
  rules, line length, constant-string quotes) carries its reason in the
  settings file; adopt new PSScriptAnalyzer rules there deliberately,
  never silently.
- `Invoke-ScriptAnalyzer -Fix` (PSA 1.25.0) has three traps, each measured:
  run it per `.ps1`/`.psm1` file, never on a module folder - in folder mode
  it also runs the style rules on the about topics parsed as PowerShell and
  rewrites them (content de-indented, BOM added, Persian topics included);
  it writes every file it touches as UTF-8 with a BOM, which the repository
  does not keep (strip the BOM back, except on the files that legitimately
  carry one); and it scaffolds template comment-based help
  ("Short description") for PSProvideCommentHelp findings, including into
  the no-help test fixture - review the diff before committing.
- Test fixtures with hardcoded computer names trip
  `PSAvoidUsingComputerNameHardcoded`; suppress per test file with the
  script-level attribute + empty `param()` at the top (see
  `src/Bsn.SystemManagement/tests/Suspend-Computer.Tests.ps1`).
- Analyzer on C#: keep `src/**/*.cs` warning-free, for netstandard2.0
  (the target of every interop project but Bsn.Core's, which has
  net10.0 and net10.0-windows); `dotnet build` runs as part of every
  build task and fails the pipeline on errors.
- Keep .ps1/.psm1 files ASCII-only (no em-dashes, curly quotes) to avoid
  encoding/BOM analyzer issues.

## Cross-edition compatibility: Windows PowerShell 5.1 AND PowerShell 7

Both editions must parse, analyze clean, and pass tests. Real pitfalls hit
before:

- Under `Set-StrictMode`, `$PSVersionTable.Platform` / `.OS` throw on 5.1
  (keys don't exist). Guard with `$PSVersionTable.ContainsKey('Platform')`
  — see `Get-BsnOperatingSystem` for the pattern.
- No piping directly out of a `foreach` statement (`@(foreach ... } | x)`
  is a 5.1 parse error) — assign first, then pipe.
- `Copy-Item -Path dir\* -Destination <new-path>` requires the destination
  directory to exist, otherwise the first copied file creates a leaf and
  containers fail with "Container cannot be copied onto existing leaf item".
- Pester: config lives under `New-PesterConfiguration`; `Run.TestSuiteName`
  does not exist in 5.9.x (don't use it).
- `Get-Content` without `-Encoding UTF8` reads a BOM-less UTF-8 file as
  ANSI on 5.1, which turns the non-ASCII text cast files carry into
  mojibake - silently, so a test can pass for the wrong reason. Read
  them with `-Encoding UTF8` or `File.ReadAllLines`/`ReadAllText`.
- Under WSL, Windows interop puts `powershell.exe` on the Linux `PATH`:
  `Get-Command powershell.exe` succeeds there and launches a Windows
  program that cannot import the Linux module. Gate Windows-only tests on
  `Get-BsnOperatingSystem`, never on the presence of a Windows executable.

## Module-specific constraints

- C# interop code lives in real .NET projects, one per module
  (`src/<Module>/<Module>.csproj`, netstandard2.0, output to
  `src/<Module>/lib/`) - with one exception by decision: Bsn.Core's help
  window (`Bsn.Core.csproj`) is a .NET MAUI window, which has no
  netstandard2.0 build, and targets `net10.0` and `net10.0-windows` into
  `lib/linux` and `lib/windows` (see "Get-BsnHelp -ShowWindow"). The
  module loaders load the DLL through the shared
  private `Import-BsnInteropAssembly` helper in Bsn.Common (invoked from each
  psm1) - deliberately NOT via `RequiredAssemblies`: same-version reimports
  (`Import-Module -Force`) reuse the loaded assembly, and cross-version
  reimports fail with actionable guidance, because PowerShell cannot host two
  versions of the same assembly in one process (issue #15).
  `build.ps1` compiles every csproj with `dotnet build` before any task
  runs, stamping the assembly version from the module manifest
  (`-p:Version=<ModuleVersion>`; guard tests assert the equality - all
  shipped versions must carry distinct assembly versions);
  `lib/` and `obj/` are gitignored build outputs. Do not embed C# in
  here-strings inside .ps1 files.
- NuGet dependencies of an interop project ship with the module, and the
  PowerShell edition decides which copy is used. The rules below were all
  verified against real releases; do not take them on faith from a green CI:
  - `CopyLocalLockFileAssemblies` puts every dependency DLL in
    `src/<Module>/lib/` (a class library does not copy them by default).
  - PowerShell 7 binds the interop DLL to the library IT ships with, and
    only when that is at least the version the DLL references. The package
    version is therefore the floor for the PowerShell 7 releases the
    feature can run on: System.Text.Json 10.0.x (assembly 10.0.0.0) needs
    PowerShell 7.6+, the 8.0 line 7.4+, the 6.0 line 7.2+. On an older
    release `Import-Module` still succeeds and the first use fails with
    "Unable to find type ...", so Bsn.Host checks it before recording
    (`Test-BsnCastJsonLibrary`) and documents the requirement. A test pins
    the major version: moving it is a decision, not a Dependabot bump.
  - Windows PowerShell 5.1 has none of these libraries: it uses the copies
    in `lib/`, and .NET Framework binds every reference to exactly that
    version, because a PowerShell session has no binding redirects. The
    shipped set must satisfy every reference at exactly the referenced
    version. The System.Text.Json lines before 10.0 do not (they rely on
    redirects), and NuGet refuses the package versions that would close
    them. The test "ships every dependency at exactly the version the
    assemblies reference" pins it, and the test that runs Windows
    PowerShell 5.1 in a child process proves the real load, because CI
    only runs pwsh.
  - Code that runs on both editions may only use members that exist in the
    referenced version, and must not let the library format numbers: the
    copy that ships to .NET Framework prints 0.1 as 0.10000000000000001.
    `CastJson` formats numbers itself.
  - CI's `pwsh` is always the newest release, where everything binds, so a
    binding problem on older releases is invisible there. Before changing
    a package version, run the module under the real oldest release that
    must keep working (the portable zip of a release runs from any
    folder).
  - List bundled third-party assemblies in a `THIRD-PARTY-NOTICES.txt` in
    the module folder: their licenses (the MIT license, for one) require
    shipping the notice with copies.
- Shared helpers are factored into `src/Bsn.Common` (required by the other
  modules via RequiredModules, the Az/VMware-style dependency chain):
  `Get-BsnOperatingSystem` returns the native PowerShell `BsnOperatingSystem`
  enum using the native `RuntimeInformation.IsOSPlatform` API with an
  `$env:OS` fallback for old Windows PowerShell. Do not duplicate it in
  consumer modules; module loaders prefer the repo sibling during development
  and fall back to the gallery copy.
  Bsn.Core is the one module that declares no RequiredModules, on purpose:
  only its help window needs Bsn.Common, Get-BsnHelp alone does not, and a
  requirement in a manifest is a condition of importing at all. PowerShell
  does not find a required module that merely sits next to the importing
  one (measured: Windows PowerShell 5.1 in a restricted session, importing
  Bsn.Core by the path of its manifest: "The required module 'Bsn.Common'
  is not loaded"), so with one the module no longer imported where no
  Bsn.Common 0.1.3 is on the module path, and it must
  (Get-BsnHelp.LanguageMode.Tests.ps1). `Get-BsnHelpCommonModule` looks
  for it when the window is asked for, and answers the newest at hand
  whose loader takes `-RelativePath`: loaded, else next to the module,
  else on the module path; too old or missing is the window's reason, as
  a missing display is. A module imported from inside a module is that
  module's own, on both editions (measured with a module of the lab's
  own): the caller's `Get-Module` does not list it, `Get-Module -All`
  shows it as nested, and its commands are not the caller's - so that
  lookup leaves the session as it found it, an older copy loaded in it
  included. The rule: the dependency of an optional feature is looked for
  where the feature is asked for, never written into the manifest.
- PowerShell keyword types (`enum`/`class`) have empirically verified rules
  in this repo (bisected on PS 5.1 and PS 7 - see CHANGELOG):
  - Define the type in the same compilation unit (file) as code that uses
    it bare: `Bsn.Common.psm1` defines the enum and its function together.
  - Consumer files that need the type must start with
    `using module Bsn.Common` and then use the bare name.
  - NEVER put a bare keyword-type literal inside an attribute in a
    dot-sourced file (e.g. `[OutputType([BsnOperatingSystem])]`):
    attribute binding happens at compile time and cannot resolve dynamic
    enums, and the binding failure poisons the first call of that function.
    This is the exact bug that originally forced a C# enum; use the string
    form `[OutputType('BsnOperatingSystem')]` instead. Note: attribute
    binding in CONSUMER modules was observed to be nondeterministic
    (passes and fails across harnesses with identical shape) - treat it
    as broken everywhere, not just in the defining module.
  - Bare literals in function bodies DO work cross-module once the
    defining module is loaded - the consumer module loaders import
    Bsn.Common before dot-sourcing function files, so this always holds.
  - Native enum PARAM TYPE CONSTRAINTS and Pester's `Mock` - the
    verified model (both editions, see pester/Pester#3065):
    - Constraints written as bare names in files whose `using module`
      header binds them at compile time are fine, INCLUDING under Mock,
      when mocked with `-ModuleName` into a scope that resolves the enum
      and invoked module-internally (this repo's shape: -Platform on the
      mocked Test-BsnRecordingEnvironment uses the real enum).
    - Mocked from test scope without -ModuleName: the proxy's param block
      recompiles via [scriptblock]::Create in Pester's scope and the call
      fails with 'Unable to find type'. Fix: `-RemoveParameterType
      <Param>` (Pester's built-in switch for exactly this).
    - A constraint that never bound at compile time (e.g. a
      module-qualified literal in a dot-sourced file) fails earlier, at
      Mock setup, inside the CommandMetadata cast.
    - `using module` at the top of the TEST file does NOT help the proxy;
      type accelerators do not either.
    - Repo policy (DRY): enums are native keyword enums in the defining
      module's psm1 (BsnRecordingFormat in Bsn.Host.psm1, BsnOperatingSystem
      in Bsn.Common.psm1) - one pattern everywhere. Assembly-backed (C#)
      enums remain the fallback if a type must survive test-scope mocking
      without -RemoveParameterType or be referenceable cross-scope.
  - Avoid relying on `using module Bsn.Common` resolving by luck: it
    resolves the module name through PSModulePath at parse time, so the
    consumer module loaders self-heal `PSModulePath` (prepend the repo
    `src` directory when the Bsn.Common sibling exists) BEFORE
    dot-sourcing function files - keep that self-heal in place.
- The Bsn.Host ConPTY engine (`src/Bsn.Host/src/PtyRecorder.cs`) must
  restore the console input mode AND the console output codepage in
  `finally` (the recording temporarily switches the real console to
  UTF-8 so the live proxy view decodes correctly on OEM-codepage
  consoles), close the PTY-side pipe
  handles after CreatePseudoConsole (EchoCon pattern), and emit cast files
  as UTF-8 without BOM with LF line endings.
  `Show-InteractiveTranscript` follows the same save/switch/restore
  discipline for its playback writes (Windows PowerShell 5.1 encodes
  `[Console]` output through the console output codepage, which turns
  CP437-unrepresentable characters into '?'). Cast files support asciicast
  v2 (absolute event times) and v3 (intervals since the previous event,
  millisecond precision, trailing 'x' exit event). Both engines write
  their header and event lines through `CastJson`
  (`src/Bsn.Host/src/CastJson.cs`, System.Text.Json, pinned by the NUnit
  `CastJsonTests`): one compact JSON value per line, numbers formatted by
  the class itself - do not assemble cast lines by hand in either engine.
  The header's layout is declared with `JsonPropertyName` attributes on
  `CastJson`'s header type (and on `AuditMetadata`); System.Text.Json
  serializes the header from them.
  `ConvertTo-BsnAsciicast` and `Get-BsnCastTimeline` are the pure,
  Pester-tested conversion/parsing logic - extend tests there rather than
  smoke-testing the native engine.
  Unix script(1) engine rules, each learned from a real defect:
  - The recorded command goes to script(1) as ONE argument
    (`ProcessStartInfo.ArgumentList`, also in the probe of
    `Resolve-BsnScriptInvocation`), never inside an argument string: a
    quote in `-Command` broke the invocation and produced a cast without
    events.
  - util-linux's script(1) writes "Script started on" and "Script done
    on" messages into `--log-out`, and its `--log-timing` covers only the
    session's output. `Select-BsnSessionOutput` leaves the messages out
    before the timing is applied; without it the whole session lands in
    the cast as one untimed block. macOS's BSD script(1) leaves both out
    in quiet mode.
  - Both flavours flush their log as it goes (`-f` on util-linux, `-t 0`
    on BSD, whose default is 30 seconds): the engine kills script(1) on a
    stop request, and a buffered log would lose the end of the session.
  - The engine PROBES the installed script(1) binary
    (`Resolve-BsnScriptInvocation`) because util-linux 2.39+ (Ubuntu
    24.04/26.04) rejects combining `--log-out` with a trailing positional
    typescript file ('unexpected number of arguments') - which made
    recordings come back empty - while 2.37 and older accept both shapes;
    do not hardcode either invocation shape or parse util-linux version
    strings. The Unix system tests plus the `Resolve-BsnScriptInvocation`
    and `Start-BsnUnixPtyRecording` unit tests keep this pinned, and the
    CI matrix runs a pinned ubuntu-24.04 image (util-linux 2.39) next to
    ubuntu-latest so two util-linux generations are covered.
- Cast header audit metadata (the `bsn` block a recording stamps with
  who ran the session, where, and which module and PowerShell recorded
  it) has ONE definition: `AuditMetadata` in
  `src/Bsn.Host/src/AuditMetadata.cs`, an interop-assembly type whose
  fields declare their block keys with `JsonPropertyName` attributes;
  `CastJson.Header` serializes it into the header, and the output is
  pinned byte for byte by the NUnit `AuditMetadataTests`. Do not
  hand-build the block: `Start-InteractiveTranscript` creates the object,
  the engine wrappers take it as `-AuditMetadata` (the ConPTY engine
  receives the typed object, not JSON text), and both cast writers hand
  it to `CastJson.Header`. Readers probe the block key by
  key with `Get-BsnObjectProperty`, and casts without it must keep
  converting. A new field therefore touches the C# property (with its
  attribute and a row in the tests' `FieldCases()`), the gather site in
  `Start-InteractiveTranscript`, and the readers.
- `src/Bsn.SystemManagement/scripts/Suspend-Action.ps1` must remain fully
  self-contained (it is shipped alone to remote machines via
  `Invoke-Command -FilePath`, which cannot carry the module's DLL): its
  small inline P/Invoke copy of SetSuspendState is the one justified
  exception to the no-embedded-C# rule. Locally, Windows suspend calls the
  compiled `Bsn.SystemManagement.Interop.PowerProf` assembly instead.
- `Get-BsnHelp` (Bsn.Core) resolves help in a chosen UI culture in an
  isolated help session: a runspace per culture, in the same process.
  Keep it that way. Every rule below was measured on Windows PowerShell
  5.1 and PowerShell 7 (see `Get-BsnHelpSession`):
  - Never switch the UI culture around a Get-Help call in the caller's
    session. About topics follow such a switch, command help does not:
    the engine writes the help file it resolved into
    `CommandInfo.HelpFile` (read-only outside the engine) and reuses it
    on the next lookup. After the first lookup the command help of a
    session therefore stays in its first language - and native
    `Get-Help` is left serving the wrong language for the rest of the
    session.
  - One session per culture. Help resolved in nl-NL stays resolved for
    that session, so reusing it for fr-FR returns Dutch instead of the
    English fallback.
  - Switch the culture inside the session, in a `finally` block
    (`Private/Bsn.Core.HelpWorker.psm1`). An isolated session does not
    necessarily run its pipelines on the calling thread (a console
    session is STA, the isolated one is not), so a culture set on the
    calling thread never reaches the engine. The worker is a separate
    `.psm1` that the sessions import by path on purpose: as a nested
    module it would export its function to the caller.
  - The sessions import copies of the caller's modules that
    auto-loading cannot resolve to the same file (imported from off the
    module path), and are rebuilt when one of them is removed or
    imported again. The import runs inside a snapshot of the process
    environment: environment variables belong to the process.
  - Test pitfalls: under `build.ps1` and CI the repository's `src`
    folder is on the module path, and Get-Help searches it recursively
    for about topics, so a checked-in fixture topic turns up for any
    name it mentions (Get-Help's own fallback for a name it does not
    know). Limit "not found" assertions to a `-Category`. And read the
    build's own `Tests Passed` line: a failing `AfterAll` is a container
    failure, which a summary of test results alone does not show.
  - Native Get-Help differs between the editions in what it accepts:
    `-Parameter` is a string on 5.1 and a string array on 7, `-Path` is
    a string on both, and the `-Category` set differs. The wrapper
    forwards exactly the parameters it declares (read from its own AST)
    and lets Get-Help validate the values.
  - A restricted language mode (ConstrainedLanguage, system-wide) lets the
    module neither create a runspace nor switch a thread culture, so the
    loader registers its OnRemove handler and Get-BsnHelp creates a help
    session only when the module's own language mode is FullLanguage
    (`$script:LanguageMode`): a module an administrator trusts in a
    restricted endpoint keeps FullLanguage while its callers do not.
    Everything Get-BsnHelp runs before that check must work in
    ConstrainedLanguage on both editions: cmdlets only, no .NET
    constructors, no method calls on the generic `$PSBoundParameters`
    dictionary (iterate `.Keys`, use the indexer), and no
    `CultureInfo.Equals()` (Windows PowerShell 5.1 forbids it; compare
    with `-eq`). Without `-UICulture` it is then still Get-Help; with it,
    `-UICulture` fails with `BsnHelpSessionNotAvailable`.
  - The sessions are closed by the module's OnRemove handler and by
    nothing else. A runspace that is closed without removing the module
    leaves them open until the process exits (PowerShell has no module
    hook for a closing runspace).
  - Tests hand sessions and module objects to the internals through
    parameters, never through free variables: a scriptblock invoked in
    module scope (`& $module { ... }`) has its free variables compiled
    into `${using:...}` references when it runs outside the session state
    it was created in, and those do not resolve to the test's variables.
  - Pester fails a test on any error record written during it. When an
    internals test needs a code path that forwards errors
    (`Invoke-BsnHelpLookup`), the probe call passes
    `-ErrorAction SilentlyContinue` and asserts over `$Error` instead.
  - The not-found error of an about topic is NOT delivered the same way
    on every machine: the pinned ubuntu-24.04 CI image (CLR 10.0.15)
    elevated the native fallback lookup's HelpNotFoundException to a
    TERMINATING error even under `-ErrorAction SilentlyContinue`, while
    the same CLR build on ubuntu-latest silenced it. Tests that assert
    error delivery therefore assert "an error surfaces" and accept both
    deliveries (`-ErrorVariable` or a caught terminating error), never
    one mechanism.
  - Hand the help objects over through the output of the function, never
    through `$PSCmdlet.WriteObject` (`Invoke-BsnHelpLookup`; Get-BsnHelp
    writes them on as they are). Measured on both editions, with and
    without the enumerate flag: WriteObject strips every instance member
    from a PSObject that wraps a string or a string array and comes from
    another runspace. About topics and the generated syntax help of a
    script are such objects: their text still rendered, and only `Name`,
    `Synopsis` and the like were gone. Objects that wrap a regular object
    (XML and comment-based command help) keep their members either way.
    Tests therefore compare the objects with what `Get-Help` returns
    (`Get-BsnHelp.Objects.Tests.ps1`), never only the rendered text. On
    PowerShell 7 the note properties of an XML help object arrive in
    another order than from a lookup in the caller's session (same names,
    values and text): compare property names sorted.
  - A script gets culture-specific XML help only when it names its help
    file with an `.EXTERNALHELP` comment and the file is in a culture
    folder next to it (`nl-NL\build.ps1-help.xml`). Without that comment
    Get-Help finds neither the culture folders nor a file next to the
    script (both editions).
  - Where localized help really is (measured in December 2026, before
    any of it was promised in docs): `Update-Help` and `Save-Help` offer
    `en-US` only for the PowerShell modules themselves, on Windows
    PowerShell 5.1 as on PowerShell 7. The feature is for modules and
    scripts that ship more. To check against real content anyway: use
    `Save-Help` into a temp folder (the download is a CAB inside a CAB,
    and the inner ".cab" is the XML itself); the file is named after the
    cmdlets' ASSEMBLY (`Microsoft.PowerShell.Commands.Management.dll-Help.xml`),
    not after the module; PowerShell 7 finds it in
    `<Documents>\PowerShell\Help\<culture>\`, while Windows PowerShell
    5.1 takes the help of its in-box cmdlets from `$PSHOME` and did not
    pick it up from the CurrentUser help folder at all. Never run
    `Update-Help` for such a check: it rewrites existing HelpInfo files.
    Copy into a NEW culture folder, and remove exactly that again.
  - The Linux build measured here (WSL, pwsh 7.6) ships no about topics,
    and runs with the invariant culture (`LANG=C.UTF-8`). A test names
    no built-in about topic and sets a session culture itself.
- Updatable help (issue #56): `Update-Help` and `Save-Help` download the
  culture folders of a module from the help site. The rules, each measured
  against the engine's source and on Windows PowerShell 5.1 and
  PowerShell 7:
  - Every module manifest declares `HelpInfoUri` as a TOP-LEVEL key
    (`https://bsvn.github.io/Lmt.Commons/help/<Module>/`; the Plaster
    template ships it). The engine reads that key and no other
    (`ModuleCmdletBase.GetScalarFromData` over the keys of the manifest):
    under `PrivateData.PSData` it is ignored, and `Update-Help` fails with
    "does not support updatable help" - the defect of issue #56. The value
    is a folder URL ending in `/` (or redirecting to one). A URL naming the
    HelpInfo file fails with "does not resolve to a container", one
    without the slash with "cannot contain more than 10 redirections".
  - The engine composes the file names itself and requests
    `<HelpInfoUri><Module>_<GUID>_HelpInfo.xml`, then
    `<HelpContentURI><Module>_<GUID>_<culture>_HelpContent.cab` on
    Windows and the same name with `.zip` on Linux and macOS. A
    cross-platform module ships both. The GUID is part of every name:
    never change it on a published module.
  - `tools/Build-BsnUpdatableHelp.ps1` builds the set from the culture
    folders of the modules (`.txt` and `.xml` files only; any other file
    fails the build, because the engine refuses the whole package over
    it) and declares the module version as the four-part help version
    (`0.3.0` becomes `0.3.0.0`: help changes only with a module release,
    so a newer module always means newer help). `Build-AllDocs.ps1` writes
    it to `site/help` from the latest release tag, after the DocFX builds;
    the pull request gate packages HEAD there to exercise the tooling.
    Nothing is published by hand, and a module on the Gallery supports
    `Update-Help` only from the release that ships the key.
  - By git ref (the default, `-Ref`), the tool extracts the manifests and
    culture folders of the ref and, unless they already hold the XML
    command help, the sources too (`src`, `docs`, the generator with its
    strings) as well, and runs the ref's own
    `tools/Build-BsnCommandHelp.ps1` in the extracted tree before
    packaging. That is why the generator imports no module: this runs on
    the help-site runner, which has no compiled interop assembly. Two
    kinds of ref are packaged as they are, nothing built: one without
    the script (a tag older than the command help), and one that holds
    the help in its culture folders already - the commits of #59 up to
    the change that made the files build outputs, whose generator
    imports the modules. A release tag may be cut there, and the site
    build packages the stable tag with the tooling of `main`: without
    that rule it would fail on every build until a newer tag existed.
    `-SourceDirectory` packages a folder as it is on disk: run
    `./build.ps1` first to have the command help in it.
  - The cabinet is written in PowerShell (an uncompressed MS-CAB: one
    folder, data blocks of at most 32768 bytes). The cabinet API of
    Windows verifies the checksum of every block and reads a block with a
    checksum only when its length is a multiple of four: zero-pad the last
    block and checksum cbData|cbUncomp<<16 with the 32-bit words of the
    data (`expand.exe` answers 0xCA00A009 otherwise). A malformed cabinet
    is NOT an error of `Update-Help`: it reports success, writes the local
    HelpInfo XML and installs nothing (both editions). Tests therefore
    compare the installed bytes, never only the absence of an error.
  - The tests (`src/Bsn.Core/tests/UpdatableHelp.Tests.ps1`) hand the built
    set to the real engine through `HttpListener` on
    `http://localhost:<port>/` (no elevation needed on Windows) on a copy
    of the modules whose manifests point at that server: `-Scope AllUsers`
    must be passed on PowerShell 7 (its default is CurrentUser, which
    writes into the user's help folder; Windows PowerShell 5.1 has no
    `-Scope` and always writes into the module folder), `-Force` bypasses
    the once-a-day check per module, and the call runs under
    `$ErrorActionPreference = 'Stop'`: `Update-Help` has no common
    parameters and writes its errors when the command ends, which Pester
    otherwise counts as a failure it cannot catch.
- Tab completion of `Get-BsnHelp` (issue #53). The engine completes the
  name argument of `Get-Help` through a table keyed by COMMAND NAME
  (`CompletionCompleters`, for `help` and `Get-Help`): commands, script
  files and directories, about topics. Any other command gets the default
  completion of a string, which offers command names only for a word that
  contains a dash - so `Get-BsnHelp Get-Ch` completed and `Get-BsnHelp Sus`
  completed nothing. Measured on Windows PowerShell 5.1 and PowerShell 7:
  - The completer is an `[ArgumentCompleter({ ... })]` script block on the
    parameter (`-Name`, `-Category`). Its block runs in the session that
    completes, NOT in the defining module: it can call engine commands
    (`TabExpansion2`) and nothing of the module, private or not (a private
    helper is not found there, and the strict mode of the module does not
    apply - that of the completing session does). `Register-ArgumentCompleter`
    would run a closure in the module, but registers per runspace and has
    no unregister; the attribute travels with the function.
  - The block hands the word to the engine as if `Get-Help` had been typed
    (`TabExpansion2` on that line) and returns the completion results
    unchanged: text, quotes, type and tooltip. That is the whole contract,
    and what the tests assert: the identity with `Get-Help` for the same
    line, never an expectation written by hand.
  - The engine passes five arguments; the third is the word AS TYPED. A
    quoted word arrives as a complete quoted fragment (`'Sus'`), and for a
    quoted word the engine quotes every result and finds no about topic.
    So a word goes into the line unchanged unless something in it could
    change the parse in argument position (whitespace, a quote, a backtick,
    `$`, `|&;(),{}<>`, a leading `@`, `#` or `[`): only then is it put
    into single quotes. Path separators, `~`, and `=`, `@`, `!`, `+`, `#`
    inside a word do not change it (`a=b`, `a@b`, `a!b`, `a+b`, `a#b`,
    `..\x` arrive as one word). A word with a space reaches a completer
    only behind a quote; unquoted, the parser has already split it.
  - The engine swallows every exception a completer throws and falls back
    to the default completion, which looks like a missing completion and
    not like a defect. A lab bug of exactly that kind (a helper invisible
    from the block) answered "all commands" for every word, because that
    list IS the default completion of an argument. Tests therefore assert
    results, against `Get-Help` on the same line.
  - Windows PowerShell 5.1 finds no about topic of a module on the module
    path for either command; the identity holds there too.
  - `TabExpansion2` is the oracle and the API: PSReadLine and the other
    hosts build on it. A real terminal (tmux with PSReadLine on Linux)
    confirmed the steps of the report: `Get-BsnHelp Sus` + Tab completes.
- `Get-BsnHelp -ShowWindow`, and the window for help that reads right to
  left (issue #54). The rules, each measured on Windows PowerShell 5.1,
  PowerShell 7 and Linux:
  - `Get-Help` has `-ShowWindow` on Windows only: the engine compiles it
    out on Unix (`#if !UNIX` in `help/HelpCommands.cs`; on Linux the
    parameter does not exist). `Get-BsnHelp` declares it everywhere,
    since parameters do not vary by platform; where the native cmdlet has
    none, the window of this module shows the help instead (Linux), or
    the parameter is refused with an error of its own (macOS, or a session
    that cannot show that window). It asks the
    NATIVE CMDLET for that, with `Get-Command -CommandType Cmdlet`: a
    function that carries the full name of a cmdlet answers a lookup by
    name, and has not its parameters. The engine's own sample profile
    (PSReadLine 2.4.5) binds F1 to `Get-Help <name> -ShowWindow` with no
    platform check: on Linux, F1 ends in that binding error.
  - The window of `Get-Help` is `Microsoft.Management.UI.HelpWindow`
    (`src/Microsoft.Management.UI.Internal/`): `HelpWindowHelper` shows
    it on a window of a graphical host (`$Host.PrivateData['Window']`),
    or on a NEW STA THREAD with `ShowDialog()`, so the command returns
    at once and the window lives on. The whole help is ONE paragraph:
    `ParagraphBuilder` collects the text in a StringBuilder with bold
    spans for the section titles and cuts it into runs only where the
    formatting changes. Nothing in it sets a direction: help in a
    right-to-left script comes out in paragraphs that begin at the left
    margin. The request to change that in the engine is
    PowerShell/PowerShell#28682.
  - Windows PowerShell 5.1 opens that window from the ISE only, never
    from a console host, and from the help session it fails (a
    NullReferenceException on the pipeline's MTA thread). On PowerShell 7
    it opens from the help session, in the culture asked for.
  - Whether help reads right to left is decided on its PROSE (synopsis
    and description: `Get-BsnHelpProseText`), counting WORDS of a
    right-to-left script against Latin words (`Test-BsnHelpTextRightToLeft`).
    Not on everything a window shows: the full help of a command is
    mostly code, and code is Latin in every language (Suspend-Computer
    in fa-IR: 1193 Persian letters against 1733 Latin ones in its
    window). Not by letters either: Persian prose names many identifiers
    (315 letters against 268, but 81 words against 37). The culture only
    decides whether to look at all, because its help may have fallen
    back to English, which keeps the window of `Get-Help`.
  - Which window `-ShowWindow` opens is one answer of one function,
    `Get-BsnHelpWindowState`, asked once per instance of the module and
    mocked as such by the routing tests (which therefore run the same on
    every platform and edition):
    Windows PowerShell 5.1: `Get-Help`'s own, always (that edition runs
    on .NET Framework, where the window of this module cannot exist).
    Windows, PowerShell 7.6 and later: the window of this module for help
    that reads right to left, `Get-Help`'s own for the rest (on 7.0 to
    7.5 `Get-Help`'s own for everything, silently: the assembly needs
    .NET 10). Linux, 7.6 and later: the window of this module for every
    help, since `Get-Help` has no `-ShowWindow` there (the request to
    give it one is PowerShell/PowerShell#28683). macOS: refused, by
    choice, and before anything is looked for: `$IsMacOS` comes ahead of
    the lookup of Bsn.Common, so a user there is never sent to install a
    module no window of theirs can use (a test of the macOS runner holds
    it). A restricted language mode: `Get-Help`'s own on Windows,
    refused on Linux.
  - For such help `Get-BsnHelp` opens its own window
    (`Show-BsnHelpWindow`): the window stays left to right; a line with
    a word of a right-to-left script starts at the right, every other
    line at the left. The text is the console rendering of the full view
    (`Out-String -Width 1000`, so that the window wraps), nothing is
    reworded; the assembly cuts it into lines (a header is a line that
    is not indented, code is the metadata of a parameter and the prompt
    line of an example, `PS > command` on PowerShell 7 and
    `PS C:\>command` on Windows PowerShell 5.1; consecutive right-to-left
    text lines are joined into one paragraph). The text can be selected
    and copied, and a search marks exactly its matches in the text and
    moves from one to the next (the document is a `HelpDocumentView`, a
    custom view: see the backends below).
  - Parity with the first window of this module, the one written in
    PowerShell and WPF (up to commit `41de15f`), audited line by line
    against its code when the MAUI window replaced it. The MAUI window
    has all of it: the title `<name> Help`; 820x640, at least 420x240;
    centred on the screen the mouse is on (Windows: on Linux the
    compositor places a window, GTK 4 has no call for it); Segoe UI 14;
    one paragraph per line, a line that reads right to left as a
    right-to-left paragraph; headers bold; code in Consolas (on Linux
    the monospace font of the system); the search's matches in khaki; a
    search box 240 wide that searches as the user types; the count of
    the matches in grey; Escape closes; the window closes with the
    console that opened it; the text can be selected and copied. What
    differs, on purpose: Windows PowerShell 5.1 has no window of this
    module (the routing decision of the maintainer: there `-ShowWindow`
    is `Get-Help`'s own), where the first window opened there too; and
    the windows close when the module is removed, where the first window
    stayed open then.
  - The window is driven from OUTSIDE its process by the UI tests
    (`src/Bsn.Core/tests/ui`, `Get-BsnHelp.Window.Appium.ps1`), through
    an Appium server (https://appium.io): with the WinCore driver on
    Windows (UI Automation) and the Linux driver on Linux (AT-SPI, the
    accessibility bus of GNOME and KDE). `./build.ps1` does not run them
    - their file is named without `.Tests` on purpose; CI runs them on
    windows-latest and, in a headless KWin, on ubuntu-latest
    (`CI.yml`); `tests/ui/README.md` says how to run them by hand. The
    rules, each measured:
    - The tests speak the WebDriver protocol to the server themselves
      (`Appium.Client.ps1`): no client package, and the same file on both
      platforms. Execute methods go to `/session/:id/execute/sync`
      (`/execute/script` is gone from Appium 4), and a POST without
      arguments still takes `{}` as its body.
    - An Appium server started from a script and kept alive holds the
      handles of the shell that ran the script, and the caller of that
      shell does not return until the server is stopped (measured: a
      command of the harness never came back). Start it on `node` with
      the entry file of the package, and stop it in the same step, as CI
      does.
    - Both drivers inject REAL input - WinCore through `SendInput`, the
      Linux driver through its native helper and the compositor - and it
      reaches whichever window of the desktop has the keyboard. So a
      test asks first whether the help window has it (UI Automation's
      `FocusedElement`, by process, on Windows; `/element/active` in the
      session on Linux) and skips with the reason when another window
      has. The first run on the desktop of the maintainer typed Ctrl+A
      and Ctrl+C into whatever had the keyboard there and overwrote the
      clipboard. On Windows the clipboard is read and put back through
      the driver; on Linux the copy is proven by pasting it, because the
      driver's clipboard needs the driver's extension of GNOME Shell.
    - GTK reports no id for a widget made in code: GTK 4.22 has getters
      for the buildable id and for the accessible id, and no setter -
      GtkBuilder sets them, from its files. The GTK backend maps
      `AutomationId` to the widget's name, which AT-SPI does not show.
      So the controls are found on Linux by what AT-SPI reports: their
      names, roles and place in the tree (the panel that holds the label
      `Find:` is the search bar; its `text` is the search box and its
      second label the count; the document is the `text` of the scroll
      pane), and on Windows by `accessibility id`. One table holds both.
    - The document is 1294 px tall in a 640-px window: an element click
      lands at its centre, below the window, on whatever lies there. The
      keyboard reaches it instead - `windows: setFocus` on Windows, Tab
      on Linux, where the window opens with the search box focused - and
      the tests never click it. The buttons are clicked by their action.
    - A search box of WPF takes one line of a pasted text; a search box
      of GTK takes a text of many lines as one.
    - Typing answers when the driver has INJECTED the keys, not when the
      window has made them into text. The first run of the Windows UI
      step on the hosted runner read the count of a search while the
      search box still held its first letter (`32 match(es)`, for a
      search whose count is 13); the same file had passed on three faster
      machines and never shown it. So nothing that depends on typed text
      is read before `Wait-BsnAppiumText` has answered for the box that
      was typed into. The box is what is watched, not the count: the
      window counts in the very handler of the text change
      (`HelpWindowPage.ShowSearch`), so once the box holds the text the
      count is its count. `tests/ui/Appium.Client.Tests.ps1` pins the
      wait in `./build.ps1` on every runner, with the driver mocked - the
      one file under `tests/ui` that runs there, since it needs no
      server. The wait was also proven against a window made slow on
      purpose (a wrapper around `Invoke-BsnAppiumRequest` answering the
      box and the count 1.5 s behind the injected keys): without it the
      test failed with the very message CI printed; with it, 6 of 6 and
      no stale answer reaching a read of the count.
    - To attach on Linux, the app has to publish its tree: the test
      starts the console of the window with `GTK_A11Y=atspi`, as the
      driver does for an app it launches, and the driver switches
      accessibility on at the bus (and leaves it on: put it back on a
      desktop that had it off). A locked screen gives the Linux driver no
      keyboard (Mutter: "Session creation inhibited"); `appium driver
      doctor linux` says so, and `loginctl unlock-session` unlocks the
      screen. The driver's own CI runs on GitHub-hosted `windows-latest`
      runners, as these tests do.
    - In a session that nobody sits at, a bare Mutter leaves a new window
      without the keyboard (`/element/active`: no element has the
      focus), so every test that types skips by the rule above (measured
      in WSL: 2 passed, 4 skipped). The driver's doctor names GNOME's
      remedy (`APPIUM_LINUX_FOCUS_NEW_WINDOWS=1` in the environment of a
      GNOME Shell that loads the driver's extension). KWin needs none of
      it: a headless `kwin_wayland --virtual` gives a new window the
      keyboard and offers the clipboard to every program (measured: 6 of
      6), and two variables in its environment spare the helper a desktop
      file. So CI's session is KWin, as the driver's own
      `.github/scripts/headless-kwin.sh` makes it.
    - Both CI steps were played as the workflow has them - extracted from
      the YAML, with a runner's variables - before they went to CI: 6 of
      6 on Windows, 6 of 6 in WSL. `appium driver install` refuses a
      driver that is installed already, so each step installs only what
      `appium driver list --installed` does not show.
    - `npm install` in a workflow carries `--ignore-scripts`: SonarCloud
      fails the gate without it (S6505), and for Appium 4.1.0 it changes
      nothing. Measured over the tree that command installs, 205 package
      manifests: none has a script npm runs on an install; 15 have
      `prepare`, which npm runs for a package from a folder or a
      repository, never one from the registry. `appium driver install`
      runs npm its own way instead (`appium/build/lib/utils/npm.js`:
      `--no-progress --no-audit --save-exact --global-style
      --no-package-lock`, with scripts): the Linux driver's tree, 88
      packages, has no such script, and the WinCore driver's, 85, exactly
      one - `koffi`, which loads with no native file at all, so the driver
      works either way.
    - Linux UI tests can also run on a real desktop: the Ubuntu 26.04 VM
      of the maintainer (GNOME 50 on Wayland) passed 6 of 6 with the
      screen unlocked. A locked screen gives the driver no keyboard.
    - The NUnit UI tests (`tests/ui/csharp`, `Bsn.Core.UiTests.csproj`)
      drive the window from outside too, on Appium's official client for
      .NET, with the window opened in the test's OWN process by
      `HelpWindowHost` - as the unit tests open it. So coverlet measures
      what the driving exercises (the handlers of the page, the key
      handler of the window, the scroll to a match), and the tests hold
      what the driver reads against what the window says of itself
      (`HelpWindowHost.CurrentMatch` is the seam for the match Next and
      Previous moved to). Their Cobertura report is written by
      `Run-UiTests.ps1 -CoverageReport` to
      `out/csharp-coverage.Bsn.Core.Window.xml` in the UI steps of CI, and
      the uploads of the job take it with the build's. The project is
      under `src`, so `./build.ps1` compiles it on every runner, and under
      `tests/ui`, so the Test task does not run it. Measured:
      - The client is the package `Appium.WebDriver` (9.1.0, on Selenium
        4.50) and its assembly is `Appium.Net`. `AppiumDriver` is
        abstract, and takes capabilities, not options: a one-class
        subclass answers for both desktop drivers, given
        `options.ToCapabilities()` (`WindowsDriver` alone takes the
        options). The driver's name is the `AutomationName` property; the
        same capability given as an option is refused.
      - A driver's own commands go through `ExecuteScript`, with the
        element itself as the argument (`windows: setFocus`), and answer
        a string (`windows: getClipboard`: base64). `windows:
        getFocusedElement` is no command of the WinCore driver.
      - An element has a `Size`, no `Rect`.
      - Selenium's `By.Name` is not the protocol's `name` strategy: it
        sends a CSS selector, which the Linux driver does not have
        ("Locator Strategy 'css selector' is not supported for this
        session"). The label `Find:` has an XPath like the other controls.
      - Code that exists on Windows only (`#if BSN_UITESTS_WINDOWS`) must
        be CALLED under the same `#if`: a runtime `if (OnWindows)` around
        it does not keep the Linux build from compiling it
        (`NativeHandle` was not defined there).
      - On Linux a button that was clicked has the keyboard afterwards:
        before Enter is pressed in the search box, the keyboard is put
        back there - a click in the box, as a user does, then a walk with
        Shift+Tab where the click did not do it.
      - On Linux the tests need `GTK_A11Y=atspi` in the environment
        `dotnet test` is started with; a fixture says so and is ignored
        otherwise.
      - `Run-UiTests.ps1` prints the counts as `NUnit UI tests: passed N,
        failed M, skipped K, total T`, read from either shape the runner
        prints them in: the runner of SDK 10 at normal verbosity (`Total
        tests: 6`, `Passed: 6`, and a line for each count that is not
        zero), or the logger (`Passed!  - Failed: 0, Passed: 6,
        Skipped: 0, Total: 6`). A parser that knows one shape only fails
        a perfect run.
      - The keyboard guard is strict on both platforms now: "no element
        has the keyboard" is no answer to type on - the keys would go to
        whichever window is in front when they arrive. A window just
        shown is not at once the one that has the keyboard, so the answer
        is waited for, up to five seconds, and only a window of the
        test's own process having it is a yes. Before that rule, one run
        in three typed `help` into a box that never held it; the guard
        had let it through on "no element has the keyboard", and where
        the keys went is not known. On a desktop that was in use at the
        moment, two rounds in three then had injected text arrive with
        its first two characters in the other order
        (`Get-BsnHelpn othing-...` for ` nothing-...`), after dozens of
        clean rounds on an idle one: the wait reported the box as it was
        instead of reading a wrong count.
    - A round of these tests opens about ten windows and injects real
      input. Repeated rounds belong in a headless session (the KWin of
      WSL, with a runtime directory of its own, shows nothing on the
      desktop of Windows) or on the runners of CI - never in the
      background on a desktop somebody is working at. (Measured once:
      eight rounds in the background opened the help window about eighty
      times over the maintainer's work.)
  - The window is C# and XAML: `src/Bsn.Core/Bsn.Core.csproj`, two targets
    from one source (`net10.0-windows` into `lib/windows` on the WPF
    backend, `net10.0` into `lib/linux` on the GTK4 backend; both of
    dotnet/maui-labs, experimental: every published version is a
    `0.1.0-preview`). The module loads the folder of the running OS
    through `Import-BsnInteropAssembly -RelativePath` of Bsn.Common,
    lazily, with the first `-ShowWindow` (Get-BsnHelpCommonModule answers
    the Bsn.Common at hand; Bsn.Core requires none in its manifest: see
    the shared helpers above). Rules, each measured (pwsh 7.7.1 on Windows,
    pwsh 7.6.5 in WSL on Ubuntu 26.04 with GTK 4.22):
    - MAUI can be hosted inside pwsh: one application on a thread of
      its own (an STA thread on Windows), started by the first window.
      The command returns once the window is mapped (about half a second
      the first time, about 60 ms for a window after that), the console
      stays free, window after window opens on that thread, and a
      process ends with its console and keeps its exit code with a
      window open (the thread is a background thread; no script block
      runs there).
    - The pointer is the system's: the backends hook no window messages
      and hide no cursor, and the pointer shows over the window as over
      any other (seen on the screen). A reading of `GetCursorInfo` is no
      instrument for it while the pointer is in its hidden-while-typing
      state: it answers "not showing" over every window then.
    - The application outlives its last window ON PURPOSE, because the
      platform allows one per process: `ShutdownMode.OnExplicitShutdown`
      on WPF; one `Hold()` on the GTK application, without which
      `Run()` returns when the last window closes and GTK stays on the
      thread that initialized it.
    - On Linux GTK ends the WHOLE PROCESS when it cannot open a display
      ("Failed to open display", exit code 1): the session's shell. So
      nothing of GTK is started before a display is known to be
      reachable from the environment alone (`LinuxDisplay`: the Wayland
      socket under `$XDG_RUNTIME_DIR`, or the X11 socket of `DISPLAY`).
    - The same end, as silent, comes of `GDK_BACKEND` SET to an empty
      value (measured on GTK 4.22, with a Wayland socket and a DISPLAY at
      hand): empty, blank or commas only - exit code 1 and not a word,
      where `x11,` and `wayland,x11` are fine. GTK does not fall back to
      its defaults then; "not set" and "set to nothing" are different
      sessions to it. `LinuxDisplay` (`src/Help/LinuxDisplay.cs`, compiled
      for both targets and unit tested on every system: it reads the
      environment and two sockets, no GTK) refuses such a session, with
      the whole reason - which says to import Bsn.Core again, because the
      module looks at the session once per import
      (`Get-BsnHelpWindowState`); the reason about a missing display says
      so too. Its tests (`LinuxDisplayTests`) take `GDK_BACKEND` away with
      the display (`WithoutADisplay`): the tests of "the default backends"
      are about a session that asked for none, and a session can have the
      variable - one started for a headless compositor exports
      `GDK_BACKEND=wayland`, and under it those tests failed (measured,
      once the unit tests were run under that session); a test that wants
      a backend sets it after.
    - The application id on the session bus is one per process and a
      valid D-Bus name: no element of it may begin with a digit (GTK
      rejects "io.bsn.bsn-core.1234" and creates no application).
    - A variable set with `$env:X = ...` or
      `Environment.SetEnvironmentVariable` is NOT in the C environment
      on Unix (measured on .NET 10: `getenv` answers "unset" after
      both; a child process does get it). Native libraries read
      `getenv`: call libc `setenv` (the assembly does, for GDK_DISABLE).
      Each reaches one side only (measured): a variable set with libc
      `setenv` is in the parent's `getenv` and in NO child, and one set
      the .NET way is in every child and not in the parent's `getenv`.
    - Taking a variable AWAY is `Remove-Item Env:name` (or
      `[NullString]::Value`), never `$null` (measured on PowerShell
      7.7.1 and 7.6.5): `[Environment]::SetEnvironmentVariable(name,
      $null)` leaves the variable SET to an empty string - a literal, a
      variable and a hashtable value alike - where Windows PowerShell
      5.1 removes it (an empty value deletes there, and 5.1 does not run
      on Unix). In C# a null is a real one. An empty `GDK_BACKEND` is
      the case where the difference ends a process (the bullet above).
    - The console is the user's: GTK's layout warnings and Mesa's
      complaints went to stderr in WSL. The warnings go to the trace now
      (a GLib writer function for GTK 4's structured logging - its
      messages carry a timestamp -, a handler for the older `g_log`).
      Mesa's complaints are not GLib's, and nothing of this module
      catches them: GDK's OpenGL is switched off up front instead
      (`GDK_DISABLE=gl`, `GtkEnvironment`), wherever the user disabled
      nothing of the kind. That was a rule for WSL at first, where the
      compositor hands a client no GPU; the first CI run on the virtual
      X server of the Linux runners (Mesa 26.2) showed that it is a rule
      for every session without a render device - VNC, xrdp, a machine
      without a GPU - only with other words ("MESA-EGL: warning: DRI3
      error: Could not get DRI3 device"). Measured on each: with `gl`
      off, the messages stop and the window comes up.
      `EGL_LOG_LEVEL=fatal` was not enough (ZINK's error stays). The
      variable goes into the C environment for GTK, and is taken out of
      the managed one again once GTK is up (`Release`): a child of the
      session inherits what the session had (measured: the session []
      after, the C environment [gl], the child []).
    - The backends are previews and have gaps, each measured on the WPF
      backend: a `Label` with `FormattedText` is not laid out as one
      text (the spans came out larger than the text and the lines
      overlapped, with or without a font on every span), and a
      `Label`'s background is not drawn (only Border, BoxView, Button,
      Entry, Picker and SearchBar map one). Neither backend has text
      that can be selected: a `Label` is a TextBlock or a Gtk.Label, an
      `Editor` a plain TextBox on WPF (a Gtk.TextView on Linux), and
      MAUI 10 has no selectable label at all. So the document is a
      custom view with a handler per platform
      (`HelpDocumentView`, `HelpDocumentHandler.*.cs`): a WPF
      `FlowDocumentScrollViewer` with a flow document on Windows - the
      control the first window had: selection, a direction per
      paragraph, a background behind each match - and a `Gtk.TextView`
      with tags on Linux, where a `Gtk.TextTag` carries a direction, a
      justification, a weight, a family and a background. How it is
      done, each measured:
      - the handler derives from the backend's base, which is
        `Microsoft.Maui.Handlers.WPFViewHandler<IVirtual, TPlatform>`
        (namespace `Microsoft.Maui.Handlers`, not the backends' own) and
        `...Linux.Gtk4.Handlers.GtkViewHandler<IVirtual, TPlatform>`;
        it overrides `CreatePlatformView()`, holds a `PropertyMapper`
        over `ViewHandler.ViewMapper` keyed by `nameof(...)` of the
        interface's properties, and is registered in
        `builder.ConfigureMauiHandlers(h => h.AddHandler<...>())` after
        the backend's own registration. The mapper runs for the initial
        values too, so it is where the document is first made.
      - the virtual view is a `View` that implements an interface with
        the properties (`IHelpDocumentView`: Lines, Search,
        CurrentMatch), each a `BindableProperty`.
      - WPF and MAUI both have a `Thickness`, a `FlowDirection` and a
        `ScrollBarVisibility`: alias WPF's in that file.
        `FlowDocumentScrollViewer` has neither `IsReadOnly` nor
        `SelectAll()`: it never edits, and it selects through
        `Selection.Select(start, end)`; `Run.Background` marks a match,
        and `Run.BringIntoView()` brings it into view.
      - GirCore hands text positions out as `out var` (`GetEndIter(out
        var end)`); a tag goes on the buffer's table
        (`buffer.TagTable.Add(tag)`); its offsets count characters, so
        a match's range is read from the buffer around the insert, not
        counted from the string.
    - Facts of the WPF backend, each measured on the window:
      - It makes the window handler ITSELF for its first window (a
        `new WindowHandler()` in the backend's
        `ApplicationExtensions.CreatePlatformWindow`) and takes one from
        the handlers for the next: a handler of this module registered
        for `Window` would run for every window but the first. Both kinds
        run the handler's static `Mapper` when they are given the window,
        before `Show()`: one entry there does for every window. It
        centres them (`CenterWindowsOnScreen`), as the first window of
        this module was centred by its XAML: measured without the entry
        at 78,78 and at 130,130, where Windows puts a new window, and
        with it at 3430,376, the centre of the screen the mouse is on.
        The entry has to be in before the backend makes that handler:
        added in `ConfigureMauiHandlers`, it came too late for the first
        window (the second centred, the first not); the constructor of
        the application is early enough.
      - It maps no `AutomationId` of its stock controls to UI Automation
        (measured: the search box had none). Every handler chains to
        `ViewHandler.ViewMapper`: one entry there (`MapAutomationIds`)
        gives every control its id, by which a UI test finds it.
      - The document is taller than the window, since it is in a scroll
        viewer: 1294 px in a 640-px window. A click "on the element"
        lands at its centre, below the window, on whatever lies there. A
        test gives the document the keyboard with `windows: setFocus`
        (WinCore) or with Tab (AT-SPI), and never clicks it.
    - The Enter key on Linux. The GTK4 backend raises no `Completed` for
      an entry: measured with GTK itself and no driver in the way (a probe
      in the test's own process under the headless KWin) - the entry's own
      `activate`, which a Return key in a GtkEntry emits, moved the search
      nowhere. So Enter in the search box did nothing on Linux, from the
      first version of the window on. Nothing could see it: the Pester UI
      tests press Enter, then click Next and Previous, and assert only that
      the count is unchanged, which is true whether Enter worked or did
      nothing; the first test to ask the window which match it is on
      (`HelpWindowHost.CurrentMatch`, the NUnit UI tests) failed on its
      first run on Linux. Return is handled by the key controller of the
      window now (`HelpWindowPlatform.HookEscape`, the one that handles
      Escape): Next when the keyboard is in the search box, or in no
      widget of the window. Measured on the way:
      - The chain of the focus runs from the window DOWN and ends inside
        the entry, which has a child of its own (`Entry > Text`): the
        question is whether the entry is anywhere in the chain, not
        whether it is the last link. (With the last link compared, the
        fix did nothing.)
      - The Linux driver maps the W3C keys itself: `'\uE007'` - Selenium's
        `Keys.Enter`, and what the Pester client sends for ENTER - is the
        keypad's Enter there (evdev 96), and `'\uE006'` is Return (28). A
        key handler on Linux takes `KEY_KP_Enter` as well as `KEY_Return`
        and `KEY_ISO_Enter`.
      - Right after the window was shown in the headless KWin, no widget
        has the keyboard (`HasFocus` false on the entry), though the
        window is active: a Return that reaches no widget is Next too.
      - `GTK_IM_MODULE=simple` changes nothing here (tried before the
        cause was known).
    - Names that cost a compile each: `CreateWindow` takes
      `Microsoft.Maui.IActivationState` (the root namespace, not
      `ApplicationModel`); MAUI 10 has no timer class, a timer is what
      `Dispatcher.CreateTimer()` answers; the property is
      `Entry.Placeholder`; a MAUI `Window` takes a `Page`, not a
      `Content`.
    - Building the Windows target on Linux needs
      `<EnableWindowsTargeting>true</EnableWindowsTargeting>`
      (NETSDK1100), and CI builds every csproj on every runner. No MAUI
      workload is needed, with or without XAML - measured in WSL on SDK
      10.0.116 with no workload installed: a XAML page with
      `InitializeComponent()` compiles into this assembly as the project
      stands, because the backends bring the XAML compiler's package along
      (`Microsoft.Maui.Controls.Build.Tasks` carries `buildTransitive`
      targets and the source generator; the assembly that comes out holds
      `XamlFilePathAttribute` and the page as an embedded resource). What
      needs the workload is `<UseMaui>true</UseMaui>`, which an app needs
      and this library does not use: with it, `dotnet build` fails with
      NETSDK1147 ("the following workloads must be installed"). (An
      earlier note here said XAML belonged to the workloads; that was
      assumed, not measured, and kept the page in C# until it was
      measured.) The page is XAML since (`HelpWindowPage.xaml`, its
      handlers in the code-behind, the custom document view declared in
      the page too). Measured with the conversion: the XAML compiler
      declares its part of a page `public`, so a page with XAML is a
      public class (CS0262, "conflicting accessibility modifiers", with
      an internal one); the handlers a page's XAML names may be private
      methods; and nothing of the project file has to say the XAML is
      there - the page compiles as any source (measured in WSL without
      a workload, for the Linux target; the Windows target and macOS are
      CI's to say).
    - On the Windows target, WPF's own XAML compiler is in the build too
      (`UseWPF` is on for the WPF backend), and it claims every `*.xaml`
      of a project by default: it read the MAUI page as a WPF one (MC3074,
      "The tag 'ContentPage' does not exist"). `EnableDefaultPageItems` is
      false for that target: the page is MAUI's XAML, for MAUI's compiler,
      on both targets.
    - MAUI 10.0.41 depends on Microsoft.Extensions.Validation 10.0.0
      (CVE-2026-136568): the project references the patched version
      directly. MAUI 10 means .NET 10, the floor of the window on
      PowerShell 7 (7.6); MAUI 11 would raise that floor to 7.7.
  - A capture of the screen is not an instrument for a window: with the
    display off, the client area of a WPF window comes out blank
    (hardware-composed content stops updating while GDI-drawn title
    bars go on), for `Get-Help`'s own window as for this one, and
    `CopyFromScreen` shows it blank even with the display on. Take a
    window's picture with `PrintWindow` and its flag 2, or let the
    toolkit render its own tree (WPF `RenderTargetBitmap`; GTK
    `WidgetPaintable` through the native's renderer), which needs no
    display at all.
  - CI runs Pester on PowerShell 7 only, so a line that only Windows
    PowerShell 5.1 executes is never covered anywhere. Write such a
    branch as a comment where it belongs (why nothing happens there),
    not as an `else` that no runner executes.
  - With `-ShowWindow` the lookup of the help session is the ordinary
    one: a window is all that `-ShowWindow` answers, so that call cannot
    say whether the session has the help at all (and for a name it does
    not have, the caller's lookup has to run, or nothing would be
    reported), and the help objects are what the window shows. Asked
    from the session for a second time with `-ShowWindow` it would open a
    SECOND window, in the culture of the caller.
- XML command help of the culture folders (issue #55): `<culture>/<Module>-Help.xml`
  is built from the cmdlet pages of the online help by
  `tools/Build-BsnCommandHelp.ps1` (for `en-US` and `fa-IR`). It is a
  build output, like `lib/`: nothing of it is in the repository
  (`.gitignore`). `./build.ps1` runs the script into the working tree
  before any task, so the modules that get tested and packaged have it,
  and `Build-BsnUpdatableHelp.ps1 -Ref` runs the copy of a git ref in the
  tree it extracts, so the `Update-Help` set has it. A checkout that was
  never built has none, and `Get-BsnHelp` shows comment-based help
  there. (PR #59 committed the eight files first: 7,138 of its 10,961
  lines were generated XML. The maintainer chose generation at
  packaging; do not put build outputs back into git.)
  `Get-BsnHelp` shows these files where native `Get-Help` shows the
  comment-based help, which it gives precedence in every lookup. The
  rules, each measured on Windows PowerShell 5.1, PowerShell 7 and Linux:
  - The script reads the modules' files and imports no module
    (`Get-BsnCommandSignature`). It has to: the help-site runner has no
    compiled interop assembly, and importing Bsn.Host there fails ("The
    interop assembly is missing"). The binding facts of a parameter
    (position, parameter set, mandatory, pipeline input) come from the
    engine itself: each function is defined once more as a stand-in with
    its CmdletBinding, Parameter, Alias and SupportsWildcards attributes
    and nothing else - no type, no body, no other attribute, which would
    need the module's types at compile time - and the engine's statements
    about the stand-in are its statements about the function. Types come
    from the parser (`TypeName.GetReflectionType()`; `$null` for a type
    of the module itself, which the engine then states by its name as
    written). A test holds the signature against the engine's statements
    for every command of the repository and, on a module of the test's
    own, against attribute shapes the repository does not use yet.
  - A file that starts with `using module Bsn.Common`
    (`Bsn.Host/Private/Enter-BsnPlayerChrome.ps1`) resolves the module
    through the module path when the file is PARSED, so the reader puts
    the folder that holds the modules on the path for its parses
    (`Get-BsnModuleFunctionDefinition`) and takes it off again; nothing
    is loaded by that (measured on Windows PowerShell 5.1, PowerShell 7
    and Linux: with the path set, no module appears in `Get-Module`;
    without it, every engine answers "Could not find the module"). On a
    machine with the gallery copy of Bsn.Common on its path the build
    passed without that, by accident; in WSL it failed on that file with
    "does not parse", as it would have on every CI runner. A test runs
    the build in a fresh process whose module path holds the engine's
    own modules only, which fails without the rule on any machine.
  - Windows PowerShell 5.1: `Get-ChildItem -LiteralPath <dir> -Recurse
    -Include *.ps1` does not filter (it returned a `.help.txt`), so
    extensions are filtered in code. `ArrayTypeName` (for `string[]`)
    does not convert to `[TypeName]`: a parameter taking one is untyped.
  - `CommandParameterInfo.SupportsWildcards` is `$null` on both editions
    with and without `[SupportsWildcards()]`: globbing prints `false`.
  - A test file that needs the XML help where `Get-Help` reads it
    (`Get-BsnHelp.XmlHelp.Tests.ps1`) fails in `BeforeAll` with the way
    out when the working tree was never built.
  - The script is ASCII-only like every script of the repository, with its
    Persian strings (the section titles of the pages, the sentences for
    `-WhatIf` and `-Confirm`) in `Build-BsnCommandHelp.strings.json` next
    to it, read as UTF-8: Windows PowerShell 5.1 reads a BOM-less script
    as ANSI, which turned the titles into mojibake there. A test holds
    that every title is a heading of a page of its culture.
  - The file has the shape of the help PowerShell ships in-box
    (`$PSHOME\en-US\*.dll-help.xml`), which is what Get-Help reads:
    the elements in its order and namespaces (`command:relatedLinks`, not
    `maml:`), `pipelineInput` in the engine's vocabulary (`True (ByValue,
    ByPropertyName)`), full type names (`System.String[]`), and nothing
    that changes without the pages (no module version: a release would
    make every file stale). The common parameters are left to the engine
    because their set differs between the editions (`-ProgressAction`
    exists on PowerShell 7 only): the build gives the same bytes on both.
  - Update-Help validates each element under `helpItems` on its own
    against `maml.xsd` read as a STRING (`UpdateHelpCommand`), and read
    that way the schema declares nothing (its includes cannot resolve):
    the check rejects malformed XML and a file of the wrong shape, and no
    content. `developerCommand.xsd` describes another model, which the
    in-box help fails as well, and loading the schemas by path instead
    gives a verdict that depends on the .NET runtime. The build replays
    the engine's procedure and checks the in-box structure by hand; its
    checker has a test per way a file can be wrong, on both editions.
  - A page is written for the web site, so the build adapts it: a table
    becomes a paragraph per row, the `Usage` section is the examples of a
    page without an `Examples` section, an `Outputs` section becomes
    `<command:returnValues>`, parameter descriptions start with a capital
    letter, and a bullet may name several parameters, separated by the
    comma of the page's language (the Persian pages use the Arabic comma,
    U+060C: with an ASCII comma alone they lost their description).
  - A parameter the page does not describe takes the description of the
    comment-based help in the English file (the source of truth of the
    English documentation), then a sentence of the culture; the English
    build fails over a parameter that neither describes. A file of another
    culture leaves it without one: a file carries its own language only
    (the pages of Bsn.Host describe no parameters today). The keys of
    `CommentHelpInfo.Parameters` are the names in upper case behind a
    comparer that minds the case: compare the keys, never look a name up.
  - `Get-BsnHelp` resolves such a command in the help session against a
    help-only copy of the module (a file-level copy without the comment
    blocks: redefining the function in memory never hides comment help,
    the engine finds it through the file). The lookup keeps only XML help
    (`MamlCommandHelpInfo#<file>#<Command>` in the type names;
    comment-based help is `MamlCommandHelpInfo|HelpInfo`, no help is
    `ExtendedCmdletHelpInfo`) and falls back to the caller's comment-based
    help otherwise. The copy is imported through its root module file: the
    manifest would make the fresh session resolve RequiredModules on the
    module path.
  - Which instance: Import-Module of a second folder holding a module of
    the same name ADDS an instance (it replaces none), and the caller's
    command resolves to the one loaded last. `Get-Module` lists modules by
    path, not by load order. `Get-Command -Name X -ListImported` answers
    the winner, but it loads the module of a module path into the caller
    when nothing loaded exports X, `-ListImported` or not, so it is asked
    only when a loaded module exports the name (`Get-Module` and
    `ExportedCommands` load nothing). The session mirrors modules in
    `Get-Module` order, so it is made to resolve the name like the caller,
    by importing the caller's instance again, and then to the copy (the
    import that comes last wins). From inside a module scope,
    `Get-Command -Name X -All` returns ONE command for a name that two
    modules export, and `function:global:X` is the module's own scope:
    ask the session's global scope.
  - The copies live in `<temp>\Bsn.Core-HelpCopy-<pid>-<guid>`, one per
    module for every culture, and go with the help sessions. A process
    that ends without removing the module leaves them behind:
    `PowerShell.Exiting` does not fire under `-File` or `-Command`, so the
    next copy made removes the copies of processes no longer running.
  - `$script:XmlCopies` is an array, not a generic list: the module loader
    has to run in ConstrainedLanguage, which forbids creating one.
  - A copy is told from another by plain reference, `[object]::ReferenceEquals`
    on the objects. NOT through `.PSObject.BaseObject`: for a
    `[pscustomobject]` that answers the same for two different objects
    (measured on both editions), which made every copy look like every
    other one - the stale check never fired, "tried in this session"
    matched any record, and removing one copy dropped them all. It worked
    in the real flows only because a re-imported module rebuilt the
    sessions for another reason; a test with a real copy next to a fake
    one showed it.
  - Pester's coverage cannot see the help sessions. The worker's
    functions therefore need in-process tests that import the worker by
    path (`Invoke-BsnHelpQuery.Tests.ps1`,
    `Get-BsnHelpCommandModule.Tests.ps1`): Codecov's patch figure showed
    the second worker function at 4 % while every lookup exercised it.
    A fresh `PowerShell` object reports one command whatever was added,
    so "was an import attempted" is read from the function's verbose
    message.
  - A test file leaves the session as it found it. An imported instance
    of a module comes before the module path: `Update-Help` in a later
    test file updated it instead of that test's module copy (its helper
    unloads the module now), and the unit tests of the worker left
    `Bsn.Core.HelpWorker` in the session that two tests hold it never
    enters.
- The playback player of `Show-InteractiveTranscript` (issue #19) keeps its
  contract in code structure. Without `-Player`/`-Progress` the cmdlet
  runs `Invoke-BsnRawCastPlayback`, which writes nothing but the cast's own
  output events: keep that loop byte-for-byte raw (it is what CI and piped
  consumers rely on). The player engine (`Invoke-BsnPlayerPlayback`)
  touches the console only through seam functions (`Show-BsnPlayerText`,
  `Read-BsnPlayerKey`, `Wait-BsnPlaybackSlice`, `Test-BsnPlayerConsole`,
  `Enter/Exit-BsnPlayerChrome`); the Pester tests drive it with a scripted
  key sequence and a fake clock by mocking exactly those, and the system
  tests run it on a real terminal (tmux) and a real hidden conhost. Pure
  logic (window slicing, seek clamping, event index, status text, VT
  sequences) lives in pure helpers pinned by exact-string tests. The status
  bar is a DECSTBM scroll region plus DECSC/DECRC cursor save/restore (the
  Write-Progress technique) and nothing in the player may query the
  terminal: a cursor-position report is answered on standard input, where
  the key polling reads. A fresh pwsh 7 console starts WITHOUT VT
  processing (PSReadLine turns it on for its prompt), so the player enables
  it through `ConsoleOutputInterop` and restores the console mode it found.
  `-Loop` is a switch and `-LoopCount` carries the pass count: a
  PowerShell parameter cannot be both a switch and take a value.
- Test private functions under `Set-StrictMode -Version Latest` inside
  `& $module { ... }`: a script block invoked in the module scope does NOT
  inherit the strict mode of the module loader, so without it the tests
  pass while the same function fails in production (it let an undefined
  variable through the first player unit tests; the real-terminal run
  caught it). The player tests show the pattern.
- `It -ForEach` binds its data when the `It` is DEFINED, not when it runs.
  An inline array or a plain variable assigned in the block body expands;
  a variable from `BeforeAll` - and any `$script:`-scoped variable anywhere
  - silently yields ZERO tests: nothing fails, the container is `NotRun`,
  so even a guard in `AfterAll` never runs. Verified on Pester 5.9.1 on
  both editions; `BeforeDiscovery` also works. For a table of cases prefer
  a `BeforeAll` variable walked by one `It` that reports every mismatch,
  or inline `-ForEach` data used through `$_` only. Codecov's patch comment
  exposed the first occurrence (a "tested" function at 0% coverage); when
  tests are added, also check that each runner's test count rises by the
  number added.
- A helper of a test file is defined inside `BeforeAll`, never at the top
  level of the file. Measured on Pester 5.9.1 on both editions: a
  function defined at the top level is found neither in a test nor in
  `AfterAll` (nor is a `$script:` variable assigned there), while what
  `BeforeAll` defines is found in both - `AfterAll` runs in the scope
  `BeforeAll` ran in. Called from `AfterAll`, the miss fails the
  CONTAINER with every test passed: `FailedCount` is 0,
  `FailedContainersCount` is 1, and the container's one error record is
  a null, so the result object says nothing of the cause (Pester's own
  output prints `Container failed: 1`). Find it by writing the error to
  a file from the `AfterAll` (host output is swallowed at `None`), and
  read `FailedContainersCount` next to the counts of the tests whenever
  Pester is run by hand.
- A Pester mock is a proxy with the parameters of the command it
  replaces: where a native cmdlet lacks a parameter, a mock of it cannot
  take that parameter either (measured: a mock of
  `Microsoft.PowerShell.Core\Get-Help` refused `-ShowWindow` on Linux).
  To intercept a module-qualified native command in a test, the test
  file defines a function with the cmdlet's FULL name
  (`function global:Microsoft.PowerShell.Core\Get-Help`): it shadows the
  qualified call from inside a module, on both editions and on Linux; a
  `Mock -ModuleName` of it takes the function's parameters; not mocked,
  it forwards through the cmdlet's own CommandInfo
  (`& (Get-Command Get-Help -CommandType Cmdlet) @params` - `Get-Module
  Microsoft.PowerShell.Core` lists nothing). Defined in `BeforeAll`,
  removed in `AfterAll` with `Remove-Item -Path 'function:<full name>'`.
- `Assert-MockCalled` has no `-Because`; only `Should` has.
- `Should -Throw -ExpectedMessage` matches a WILDCARD pattern: `[...]` in
  the expected message is a character class there, and one that does not
  close fails the assertion itself ("The specified wildcard character
  pattern is not valid") rather than the test's subject. A message that
  names a text in brackets (the wait of the UI tests says `does not hold
  [text]`) is matched around them; and a backtick before `[` inside a
  double-quoted string is eaten as a string escape, so it escapes
  nothing for that match.
- A test that gives the session another UI culture puts it back in
  `AfterEach`: for a later test, `-UICulture` for that culture then
  equals the culture of the session, and the lookup takes the path of the
  session's own culture, silently.
- A test that takes an environment variable away puts it back exactly:
  absent where it was absent. `[Environment]::SetEnvironmentVariable(
  $name, $null)` does not on PowerShell 7 - it leaves an empty value
  (under "Get-BsnHelp -ShowWindow" above) - and the test process keeps
  it: every child it starts inherits it. That is how the child of
  "closes with the console that ends with it open" came back with exit
  code 1 and not a word, after the test of the window without a
  display: GTK had been left `GDK_BACKEND=""`. The window's Pester file
  restores its three variables exactly, and its last test holds the
  file to that (a failure in `AfterAll` only fails the container).
- `@(...)` flattens an array by one level: `@([string[]]@('a','b'))` is
  two strings, where one row is `, ([string[]]@('a','b'))`. And
  `& $module { ... } $a, $b.c` passes ONE array, not two arguments: a
  script block takes its arguments after `param()`.
- An attribute may not stand between a function's comment and the
  `function` keyword inside a block (a parse error, which fails the
  container before any test runs). A suppression attribute goes right
  after the brace, before `[CmdletBinding()]`, as `New-BsnHelpSession`
  has it.
- `Remove-Item -LiteralPath 'function:global:X'` is a silent no-op on
  both editions (measured): `Remove-Item -Path 'function:X'` removes the
  function.
- The container of a file holds one error record that is `$null` even
  when it passes (seen on untouched files too): read
  `FailedContainersCount`, and Pester's own `Container failed: N` line.
- `ConsoleKeyInfo` test data: the constructor takes three booleans (shift,
  alt, control), not a `ConsoleModifiers` value, and modifier flags must be
  resolved by name (`ConsoleModifiers` is Alt = 1, Shift = 2, Control = 4).
  .NET Framework has no `ConsoleModifiers.None` and no `ConsoleKey.None`
  (.NET Core added them): use the zero flag there, and run the tests on
  Windows PowerShell 5.1 as well as PowerShell 7.
- A rename has to cover text, not only identifiers. Tests start child
  processes with command lines and write their runner scripts from
  here-strings, where a parameter name is a string: renaming the player
  switch to `-Player` replaced the runner's comparison (`$Mode -eq
  'Player'`) but not the text that passes the mode (`-Mode Interactive`),
  and the runner's `else` mapped every mode it did not know to
  `-Progress`, so the tmux test turned into a different test that only
  the Unix runners execute. After a rename search the old name as a bare
  word in every file type, and let a runner throw on what it does not
  know.
- A sleep is only as precise as the OS timer: measured with the
  Stopwatch, `Start-Sleep -Milliseconds 15` returns after 14.58 ms on
  Windows (12 of 300 calls on PowerShell 7, 21 of 300 on Windows
  PowerShell 5.1), so "waited at least the requested time" is false as
  an assertion. Assert a wait with a tolerance (most of the slice, and
  no hang), and measure the margin over a few hundred iterations before
  trusting a timing test: at a 4 % failure rate, five clean runs in a
  row are the normal outcome.
- A Windows PowerShell 5.1 child process started with `Start-Process`
  from PowerShell 7 inherits the module path of PowerShell 7 (measured,
  side by side with the call operator `& powershell.exe`, for which
  PowerShell 7 builds the child's own path). Under that path 5.1 does
  not find the script functions of its own Microsoft.PowerShell.Utility
  (`Import-PowerShellDataFile` is "not recognized" while compiled
  cmdlets still work), and the user's `Documents\PowerShell\Modules`
  comes first, where gallery copies of the modules live on a machine
  that installed them: Get-Help found `about_Bsn.Core` there a second
  time, in the words of another version, which was the local-only
  failure of `Get-BsnHelp.WindowsPowerShell.Tests.ps1` (measured: the
  test passes with that one folder taken out of the inherited path).
  A 5.1 runner script therefore sets its module path itself, from the
  `Machine` environment.
- A git pathspec is not a .gitignore pattern: in `git rm`/`git ls-files`
  a `*` crosses directory separators (`src/*/*/*-Help.xml` hit the help
  files of the test fixtures), in `.gitignore` it does not. Check what a
  pathspec lists before removing with it.
- Naming: private helpers are `<ApprovedVerb>-Bsn<Noun>` (e.g.
  `Get-BsnOperatingSystem`). Public cmdlet nouns follow the same
  collision-avoidance rule: when the bare noun sits in a namespace
  Microsoft or other vendors plausibly own (`Transcript` next to
  `Start-Transcript`, `Computer` next to `Stop-Computer`), prefix it
  with `Bsn` (`ConvertTo-BsnTranscript`, never `ConvertTo-Transcript`);
  bare nouns are fine only when already distinctive
  (`Start-InteractiveTranscript`). Rationale: command-name collisions
  resolve silently (the last-imported module wins), and module
  auto-loading bypasses `Import-Module -Prefix`, so unique nouns are a
  producer-side guarantee - the same reason the ecosystem ships
  `Get-AzVM` / `Get-ADUser` instead of relying on per-import prefixes.
  Existing published names are grandfathered (`Suspend-Computer`
  predates this rule); it binds every new cmdlet.
- Every public cmdlet ships three doc artifacts: comment-based help in the
  function (source of truth, renders via Get-Help), `en-US/about_*.help.txt`,
  and `docs/en-US/<Cmdlet>.md`. Update all three together. A cmdlet page
  is also the source of the XML command help the module ships in its
  culture folders; `./build.ps1` builds that from the pages before its
  tasks and nothing of it is committed (see "XML command help" under
  `Get-BsnHelp` above). The
  `docs/en-US/*.md` pages also power the online help site
  (https://bsvn.github.io/Lmt.Commons/, built with DocFX): register every
  new page in the `toc.yml` of its folder (`docs/toc.yml` for the root and
  the `en-US` pages, `docs/fa-IR/toc.yml` for the Persian ones), keep the
  English Markdown ASCII-only, and
  read the DocFX notes under "Docs" below for what its build does and does
  not fail on.
- The help ships in two cultures, `en-US` and `fa-IR` (Persian, issue #48),
  and `fa-IR` mirrors `en-US` file for file: every page of `docs/en-US/`
  has a page of the same name in `docs/fa-IR/`, and every module ships in
  `fa-IR/` each about topic its `en-US/` folder holds. Add the Persian file
  in the same change as the English one;
  `src/Bsn.Core/tests/HelpCultures.Tests.ps1` fails on every difference.
  What a culture can and cannot carry was measured:
  - About topics resolve per culture: `Get-Help about_<Module>` under a
    Persian UI culture and `Get-BsnHelp about_<Module> -UICulture fa-IR`
    show the Persian topic, on both editions and on Linux. Command help
    does not: comment-based help wins over a culture's XML help file in
    every lookup (both editions). `Get-BsnHelp` gets around that for its
    lookups with the XML command help of the culture folders (issue #55,
    "XML command help" above); `Get-Help` itself keeps showing the English
    comment-based help.
  - The synopsis of an about topic is line 5 of the file, and line 5
    alone: a short description wrapped onto line 6 is cut mid-sentence.
    Every view prints the rest of the file as it is, headings included, so
    the Persian topics name their sections in Persian.
  - A Persian about topic is UTF-8 **with BOM**: Get-Help strips either,
    and Windows PowerShell 5.1 reads a BOM-less text file as ANSI.
  - A Persian page starts with the header `_lang: fa-IR`. DocFX renders
    it right-to-left from that, stylesheet included, and ignores the key
    in `fileMetadata`. `docs/en-US/index.md` is a redirect stub that gives
    the English culture a root of its own; the locale selector maps a
    culture root to the other culture's root.
  - Code blocks stay left-to-right. A Persian sentence with a Latin word
    or a digit in it is laid out run by run there and reads backwards, so
    a code block carries either code alone or a comment that is Persian
    script only; explanations belong in the text around it.
  - The page chrome of the Persian pages comes from the `start` hook in
    `docs/template/public/main.js` (DocFX resolves its UI text once per
    site), and the locale list from `public/locales.json`, which
    `tools/Build-DocsSite.ps1` writes for every version holding more than
    one culture.
- In a comment-based help block, a wrapped line must never start with a
  help keyword. The parser takes any line that begins with `.EXTERNALHELP`
  (or `.LINK`, `.PARAMETER`, ...) as that directive. One sentence in the
  help of Get-BsnHelp wrapped so that a line began with
  `.EXTERNALHELP comment and ...`: the engine took the rest of the line as
  an external help file, and Get-Help silently showed generated syntax
  help instead, with an empty HelpUri. Each module's guard tests (the
  HelpUri and the Synopsis of every public command) catch this; so does a
  search for dot-word lines in the help blocks that are not keywords.
  A comment line WITH TEXT directly above a function's `<# .SYNOPSIS #>`
  block hides the help as well, on both editions (measured): the parser
  takes the whole run of comments before the function as the block, and
  only a block comment that starts with a help keyword counts. A bare
  `#` line or a blank line does no harm; text above the block does.

## CI / publishing

- CI (`.github/workflows/CI.yml`) runs Analyze+Test on windows/ubuntu/macos
  for every push/PR. Never make tests that actually suspend/sleep a machine —
  all suspend-path tests are mocked. On Linux the runners also get GTK 4
  and Xvfb, and the test step runs under `xvfb-run -a pwsh -NoProfile
  -Command "./build.ps1 ..."`: so the help window of Get-BsnHelp opens
  for real there. Without a display GTK would end the process, and the
  cmdlet refuses before that (which is tested with the display taken
  away).
- Docs (`.github/workflows/Docs.yml`): builds the online help site from
  `docs/` with DocFX and deploys it to GitHub Pages on pushes to main;
  PRs touching `docs/`, `docfx.json` or the workflow run the same build.
  DocFX is pinned in `.config/dotnet-tools.json` (restore with
  `dotnet tool restore`, run with `dotnet docfx docfx.json`). The gate is
  narrower than its settings suggest (measured with docfx 2.82.0): the
  build script passes `--warningsAsErrors` on the command line because
  DocFX ignores `build.warningsAsErrors` read from docfx.json, and that
  fails a broken link; a page missing from `docs/toc.yml` raises nothing
  at all, so `src/Bsn.Core/tests/HelpCultures.Tests.ps1` checks that every
  content page is registered. The site is versioned: the root serves the
  latest release tag (the `/en-US/` HelpUri targets - keep that path
  stable), `/main/` the development docs, and `/vX.Y.Z/` one set per
  release, added automatically when a release is published. Each version
  holds its cultures side by side (`/en-US/`, `/fa-IR/`) as its ref has
  them. Builds run through `tools/Build-AllDocs.ps1` (orchestration) and
  `tools/Build-DocsSite.ps1` (single version); the main set is the
  checked-out tree (the merge commit of a pull request in the gate, so
  the gate builds the pages the pull request changes), each culture
  folder carries its own `toc.yml` next to its pages, the navigation
  template is pruned to the pages that exist at each ref, a version takes
  the `docs/index.md` of its ref as its home page, and refs older than
  the site get one synthesized from the navigation, so old tags build
  cleanly without their own tooling.
- CodeQL (`.github/workflows/CodeQL.yml`) analyzes the C# interop code
  (manual build mode: the repo has no .sln, so the workflow builds each
  csproj explicitly) on pushes/PRs to main plus a weekly schedule.
  CodeQL does not support PowerShell - the PSScriptAnalyzer gate in
  build.ps1 (Error+Warning severity, which includes the security rules)
  is the PowerShell-side static analysis.
- Codecov's patch check (`codecov/patch`) counts every line of the diff
  that no coverage report lists as production code that is not covered -
  unless it knows the file for a test by its NAME: `*.Tests.ps1` and
  `*Tests.cs` are left out (PRs #39, #58 and #59 read 100% with hundreds
  of test lines added). A test file named without `.Tests` on purpose -
  the UI tests of the help window - is counted, and made the patch of #61
  read 54% where its code read 85%; `codecov.yml` names
  `src/*/tests/ui/**` in `ignore` for that. The bot's comment on the PR
  says how many lines are missing and names the first ten files; its API
  answers scripts with 403. The figure is computed here from the reports
  of a local run with coverage: `git diff -U0 origin/main...HEAD` (the
  new side) against Pester's JaCoCo (a `sourcefile` is named by its path
  INSIDE the module, `Private/X.ps1`, and the package says the folder)
  and coverlet's Cobertura (which lists only the classes that were
  loaded: the Linux-only files are in the Linux report alone), a line
  hit when any report says so, as Codecov joins the runners.
- SonarCloud (`.github/workflows/SonarCloud.yml`): the project runs on
  SonarCloud **Automatic Analysis** (org `bsvn`, key `BSVN_Lmt.Commons`)
  - it indexes PowerShell files (line counts) and fully analyzes the C#
  and workflow YAML. The CI workflow remains in place but self-skips
  (no SONAR_TOKEN); it activates automatically if the project is ever
  switched to CI-based analysis. First findings fixed: S2445 (lock on
  writable field -> readonly in CastWriter) and S7637 (pin third-party
  actions to full commit SHAs - codecov-action; Dependabot keeps SHA
  pins updated). Later ones, on the help window of Get-BsnHelp: S6444 (a
  Regex without a match timeout: every pattern of `HelpText` has one,
  `HelpText.MatchTimeout`) and S5443 (`/tmp/.X11-unix`, a publicly
  writable directory: the X server keeps its sockets there and nothing is
  written - switched off for that one loop with
  `#pragma warning disable S5443` and its reason, which keeps the analyzer
  from raising the finding at all, where a `//NOSONAR` comment only tells
  the scanner to look away).
- SonarCloud Gate (`.github/workflows/SonarGate.yml`): on every PR to
  main, first waits for SonarCloud's own `SonarCloud Code Analysis` check
  run of the PR head commit (the workflow starts while Automatic Analysis
  is still running, and the quality-gate API would serve the previous
  push's stale result), then fails the check unless the quality-gate API
  returns OK (public SonarCloud read API, no SonarCloud token). Make it
  (plus the CI matrix and CodeQL checks) a required status check via
  branch protection to enforce it before merges.
- A red SonarCloud gate says only "quality gate FAILED" in its log. The
  cause is read from the public API, with no token:
  `api/qualitygates/project_status?projectKey=BSVN_Lmt.Commons&pullRequest=<n>`
  (one condition per metric: `metricKey` and `status`) and
  `api/issues/search?componentKeys=BSVN_Lmt.Commons&pullRequest=<n>&resolved=false`
  (every finding with its rule; the findings typed VULNERABILITY decide
  the security rating, minor ones included). And the findings can be
  answered before a push: SonarCloud's analyzer is the NuGet package
  `SonarAnalyzer.CSharp`, and a lab project outside the repository that
  compiles the files in question with the package and
  `dotnet_diagnostic.<rule>.severity = warning` in an `.editorconfig`
  gave the same findings, rule for rule and line for line (it also raises
  what the package enables and the project's profile does not: S3267
  came up in the lab and not in SonarCloud).
- System tests (`src/Bsn.Host/tests/system/`): full end-to-end tests
  that exercise the real recording engines (no mocks). Windows uses a
  hidden-console runner process (CI has redirected stdio which breaks
  ConPTY); Linux and macOS record in-process, because script(1)
  allocates its own pseudo-terminal - which is also why no Unix system
  test may skip for redirected stdio: eight of them did, and CI stayed
  green while the engine could not record a command with a quote and
  mistimed every Linux recording. The Unix tests have to run on the CI
  runners; reproduce locally in WSL (stdin from /dev/null, output
  redirected is what CI looks like). Cross-check against independent
  tools: asciinema (Linux/macOS, reference asciicast implementation), tmux
  pipe-pane (Linux/macOS, independent PTY), and console-logger (Windows,
  independent ConPTY wrapper from rhubarb-geek-nz/console-logger, cited
  in RFC 421); CI installs asciinema and tmux on every Unix runner, and
  the cross-check tests skip only when their tool is unavailable.
  `tests/unit/Start-BsnUnixPtyRecording.Tests.ps1` drives the Unix engine
  through both script(1) flavours with shell shims, so the BSD path runs
  on Linux CI and the util-linux path on macOS CI. See
  tests/system/README.md for the full architecture diagram.
- C# unit tests (NUnit + coverlet) live in `src/<Module>/tests/csharp`
  (Bsn.Host, Bsn.Core) and run inside the build's Test task
  (`dotnet test`, Cobertura
  coverage uploaded to Codecov under the `csharp` flag). The module
  csproj excludes `tests/**` from the shipped assembly. `codecov.yml`
  explicitly ignores the C# sources that cannot be unit tested
  (`PtyRecorder.cs` ConPTY engine/CastWriter/console P/Invoke,
  `PowerProf.cs` Win32 interop) - do not replace those explicit
  per-file ignores with a blanket C# ignore, and keep new testable C#
  in its own covered file (e.g. `TerminalQueryFilter.cs`, `CastJson.cs`).
  The same holds for PowerShell that runs where Pester's coverage cannot
  observe it (another process, another runspace): its file is ignored by
  name with the reason, and what CAN run in the tests stays in a measured
  file. Bsn.Core needs no such ignore: its window is C#, opened for real
  by its NUnit tests where the platform can show it.
- Dependabot (`.github/dependabot.yml`): weekly github-actions updates
  grouped into a single PR (labels `dependencies`/`ci`, commit prefix
  `ci`); weekly nuget updates per interop project (live for Bsn.Host's
  System.Text.Json, dormant for Bsn.SystemManagement until it takes a
  package, live for Bsn.Core's MAUI and the preview backends of
  dotnet/maui-labs: a newer backend may need another line of MAUI, and
  MAUI 11 raises the floor of the help window to PowerShell 7.7). A major
  bump of System.Text.Json raises the PowerShell 7
  floor of Bsn.Host (see the NuGet rules above) and fails the test that
  pins the major version: treat it as a compatibility decision, not a
  routine update.
  PowerShell module deps (Pester etc.) have no Dependabot ecosystem -
  MinimumVersion gates in the bootstrap are the manual mechanism, and the
  same applies to the DocFX tool pinned in `.config/dotnet-tools.json`
  (bump manually). The
  `dependencies` and `ci` labels must exist in the repo or Dependabot
  errors when opening PRs.
- Publishing (`.github/workflows/Publish.yml`) triggers on a **published
  GitHub Release**. It runs the full gate, then publishes every module whose
  manifest version is newer than the gallery version (idempotent, safe to
  re-run). Manual dispatch supports `dry_run`.
- Release names: the GitHub Release name is exactly the tag (e.g. `v0.2.4`) -
  never add descriptive sentences or summaries to the name; descriptions
  belong in the release notes body.
- Version changes: pull requests must never modify `ModuleVersion` in any
  psd1, never add release dates to `CHANGELOG.md`, and never convert the
  `## [Unreleased]` section into a dated versioned section. Fixes accumulate
  under `## [Unreleased]` no matter how many PRs stack up (fold into the same
  unreleased changeset instead of opening a new version), and the version
  bump + `Unreleased`-to-versioned rename + tag + GitHub Release happen
  together in the single intentional release step - usually right after the
  last fix PR merges.
- A capability a PR adds ships with the NEXT version of its module, so no
  text may name the manifest's current number as the one that has it: the
  number is still the last release's until the release step bumps it.
  Measured once: the messages of the help window said "needs Bsn.Common
  0.1.2 or newer" while the 0.1.2 on the Gallery never had the parameter
  (it came with 0.1.3); the release PR of v0.3.1 corrected nine files.
  Ask for the capability, as `Get-BsnHelpCommonModule` does
  (`Parameters.ContainsKey`), and in words name the first version that is
  published with it. At release time, grep for the old number.
- Gallery auth = `PS_GALLERY_KEY` repo secret (already configured). Never
  put the API key in any repo file, workflow, or commit.
- Every release also mirrors all modules to GitHub Packages
  (`nuget.pkg.github.com/BSVN`) via the Mirror task, using the workflow's
  `GITHUB_TOKEN` with `permissions: packages: write` (packages published
  this way auto-link to the repository and appear on the org packages
  page). The Mirror task is idempotent: a 409 conflict means the version
  already exists and is skipped.

## Git etiquette

- **Never push directly to `main`.** Always create a feature branch, push
  it, open a PR, wait for the checks (CI matrix, CodeQL, SonarCloud Gate).
- **Never merge PRs yourself.** The human reviewer merges manually. The
  agent creates the PR, verifies checks pass, and reports readiness - the
  merge button belongs to the human.
- Branch naming: `feature/<topic>`, `fix/<topic>`, or `chore/<topic>`.
- Commit locally on the feature branch by default; push the branch and
  open the PR when the work is ready for review.
- **Follow the community process files on every issue and PR.**
  - Issue creation: always use the issue templates under
    `.github/ISSUE_TEMPLATE/` (bug report / feature request forms);
    blank issues are disabled on purpose. Security vulnerabilities are
    never reported as issues - follow `SECURITY.md` (private
    vulnerability reporting).
  - PR submitting: fill in every section and checklist item of
    `.github/PULL_REQUEST_TEMPLATE.md` and follow `CONTRIBUTING.md`
    (prerequisites, ground rules, PR flow). Behavior in all community
    spaces follows `CODE_OF_CONDUCT.md`.
  - Keeping those files consistent is part of repo hygiene: when a new
    contributor-facing rule is added to AGENTS.md, mirror it in
    `CONTRIBUTING.md` and/or the templates so humans and agents read the
    same requirements.
