# Contributing to Lmt.Commons

Thank you for your interest in contributing to the **Bsn.* PowerShell module
family**! This document explains how to set up, build, test, and submit
changes. It is written for human contributors; AI coding agents should
additionally follow the detailed guidance in [AGENTS.md](AGENTS.md).

## Repository overview

This is a monorepo producing the `Bsn.*` PowerShell module family published to
the [PowerShell Gallery](https://www.powershellgallery.com/) (one repo, many
independently-versioned modules, azure-powershell model). Each module lives in
`src/<Name>/` with its manifest `src/<Name>/<Name>.psd1` and its tests inside
`src/<Name>/tests/*.Tests.ps1`. New modules are created **only** with the
Plaster template:

```powershell
./tools/New-BsnModule.ps1 -ModuleName Bsn.Example -CmdletName Get-Example -Description '...'
```

## Prerequisites

- Windows PowerShell 5.1 **and** PowerShell 7 (both editions must parse,
  analyze clean, and pass tests)
- .NET SDK (for the C# interop projects, netstandard2.0)
- Build dependencies (Pester, PSScriptAnalyzer, Plaster):

```powershell
./build.ps1 -Bootstrap
```

The bootstrap installs what is missing and then runs the default tasks
(Analyze + Test); it is not the bootstrap alone.

## Build and test

```powershell
./build.ps1                                          # Analyze + Test, all modules
./build.ps1 -Task Analyze, Test -ModulesFilter 'Bsn.SystemManagement'   # single module
./build.ps1 -Task Test -CodeCoverage                 # + JaCoCo coverage reports
./build.ps1 -Task Package                            # stage out/modules, zip out/packages
```

## Ground rules

These rules are enforced by the CI gate (Analyze + Test on
windows/ubuntu/macos, CodeQL, SonarCloud quality gate; a red SonarCloud
gate names its cause only through the project's API, and its findings can
be reproduced with the `SonarAnalyzer.CSharp` package before a push - see
[AGENTS.md](AGENTS.md)):

- **Never modify `ModuleVersion` in any `.psd1` in a PR**, never add release
  dates to `CHANGELOG.md`, and never convert the `## [Unreleased]` section
  into a versioned one. Fixes accumulate under `## [Unreleased]`; the version
  bump, rename, tag, and GitHub Release happen together in the single release
  step.
- **PSScriptAnalyzer must stay clean** (Error + Warning severity) across the
  whole module folder including tests. The ruleset is pinned by
  `PSScriptAnalyzerSettings.psd1` at the repository root (issue #50); the
  VS Code PowerShell extension picks it up automatically, so the editor
  shows the same findings CI enforces. Keep `.ps1` / `.psm1` files
  ASCII-only.
- **Cross-edition compatibility**: code must work under Windows PowerShell
  5.1 and PowerShell 7 (see [AGENTS.md](AGENTS.md) for the known pitfalls,
  e.g. `Set-StrictMode` guards, no piping out of `foreach` statements, and
  reading UTF-8 files with `-Encoding UTF8`).
- **Tests live inside each module** at `src/<Module>/tests/*.Tests.ps1`.
  Never write tests that suspend, sleep, or reboot a real machine - all
  suspend-path tests are mocked.
- **Tests have to run where the behaviour lives.** The Unix system tests
  of `Bsn.Host` run on the Linux and macOS CI runners: do not skip a test
  there for "redirected stdio" (see
  [tests/system/README.md](src/Bsn.Host/tests/system/README.md)); reproduce
  CI conditions locally, for example in WSL with stdin from `/dev/null`.
- **The help window of `Get-BsnHelp -ShowWindow` is tested for real on
  Linux.** The CI runners install GTK 4 and run the tests on a virtual
  display (`xvfb-run`); locally, the tests that open it are skipped, with
  the reason, where there is no GTK 4 or no display. The suite also has
  to pass on Linux with NO display: CI's install step runs it there
  before the test step does, under `./build.ps1 -Bootstrap`. The window is
  C# (`src/Bsn.Core/Bsn.Core.csproj`, .NET MAUI), its unit tests are under
  `src/Bsn.Core/tests/csharp`, and what was measured about it is in
  [AGENTS.md](AGENTS.md) under "Get-BsnHelp -ShowWindow".
- **The UI tests of the help window drive it through Appium, and
  `./build.ps1` does not run them.** They live in
  `src/Bsn.Core/tests/ui`, in two sets. `Get-BsnHelp.Window.Appium.ps1`
  (Pester) drives the window as the cmdlet opens it, in a console of its
  own, and is named without `.Tests` on purpose. `csharp/` is an NUnit
  project on Appium's client for .NET (the package `Appium.WebDriver`)
  that opens the window in the test's own process and drives it from
  outside; `./build.ps1` compiles that project, as every project under
  `src`, and does not run it. Both need an Appium server with the driver
  of the platform (WinCore on Windows, the Linux driver on Linux). CI
  runs both, through `Run-UiTests.ps1`, on `windows-latest` and, in a
  headless KWin, on `ubuntu-latest`; by hand, follow
  `src/Bsn.Core/tests/ui/README.md`. Both drivers send real keyboard and
  mouse input to whichever window of the desktop has the focus, so the
  tests skip when the help window is not the window that has the
  keyboard: do not run them on a desktop somebody is working at. Their
  own summary lines (`Tests passed: ...` of the Pester tests, `NUnit UI
  tests: ...` of the C# ones) stand next to Pester's in the log of the
  job. The unit tests of the Pester set's WebDriver client
  (`Appium.Client.Tests.ps1`, the driver mocked) need no server and run
  in `./build.ps1` like every other test file.
- **Tests have to run at all.** A data-driven `It -ForEach` must not take
  its data from `BeforeAll` or a `$script:` variable: Pester binds that
  data when the test is defined and then silently yields no test, with
  nothing failing. Use inline data, or a `BeforeAll` table walked by one
  test (see [AGENTS.md](AGENTS.md)). When tests are added, check that the
  test count rises by the number added.
- **Helpers of a test file go into `BeforeAll`.** A function defined at
  the top level of a test file is found neither in a test nor in
  `AfterAll`; called from `AfterAll`, the miss fails the container with
  every test passed. When you run Pester by hand, read its `Container
  failed` line next to the counts of the tests (see
  [AGENTS.md](AGENTS.md)).
- **A test leaves the session as it found it, its UI culture included.**
  A test that switches the culture of the session switches it back
  (`AfterEach`), and a function it defined for the session is removed.
  An environment variable that was not set is removed again, not set to
  an empty value: on PowerShell 7,
  `[Environment]::SetEnvironmentVariable($name, $null)` leaves it set to
  an empty string, and every child process the tests start inherits
  that (see [AGENTS.md](AGENTS.md)).
- **A mock has the parameters of the command it replaces.** To intercept
  a native cmdlet that the module calls by its qualified name, also with
  a parameter your platform's cmdlet does not have, the test defines a
  function with the cmdlet's full name and mocks that (see
  [AGENTS.md](AGENTS.md)).
- **A rename covers text, not only identifiers.** Tests pass parameters
  to child processes and to runner scripts as strings, so after renaming
  a parameter search its old name in every file type, not only in code
  identifiers, and let a test runner reject an argument it does not know
  instead of falling back to a default (see [AGENTS.md](AGENTS.md)).
- **Timing tests assert a tolerance.** A sleep is only as precise as the
  OS timer (`Start-Sleep -Milliseconds 15` can measure 14.6 ms), so never
  assert "at least the requested time": check that the wait covers most
  of the slice and does not hang, and measure the margin over hundreds of
  iterations, not a handful of runs (see [AGENTS.md](AGENTS.md)).
- **Every public cmdlet ships three doc artifacts**, updated together:
  comment-based help in the function, `en-US/about_*.help.txt`, and
  `docs/en-US/<Cmdlet>.md`. The Markdown pages feed the online help site
  (https://bsvn.github.io/Lmt.Commons/, built by DocFX), so each page
  must also be registered in the `toc.yml` of its folder (`docs/toc.yml`
  for the root and the `en-US` pages, `docs/fa-IR/toc.yml` for the
  Persian ones). In comment-based help, never
  let a wrapped line start with a help keyword such as `.EXTERNALHELP` or
  `.LINK`: the parser reads it as that directive and silently drops the
  rest of the help.
- **A cmdlet page is also the source of the XML (MAML) command help** that
  the module ships in its culture folders (`<culture>/<Module>-Help.xml`)
  and that `Get-BsnHelp` shows for a culture. Nothing of it is committed:
  `./build.ps1` builds it into the working tree before its tasks, like
  the compiled interop assemblies, and the help site build makes it for
  the `Update-Help` set. So never commit a
  `src/<Module>/<culture>/<Module>-Help.xml` (git ignores them), and run
  `./build.ps1` before you run the tests of a module directly. The build
  fails when a parameter of a command is described neither on its
  English page nor in its comment-based help. A page written for the
  site is adapted for the console on the way (a table becomes a paragraph
  per row, the `Usage` section becomes the examples); the rules and their
  reasons are in [AGENTS.md](AGENTS.md).
- **A wrapper does not inherit the completion of the command it wraps.**
  `Get-BsnHelp` completes its `-Name` and `-Category` like `Get-Help`
  through argument completers on those parameters;
  `src/Bsn.Core/tests/Get-BsnHelp.Completion.Tests.ps1` asserts the
  identity with `Get-Help`. Keep them when you touch the parameter block.
  The reasons are in [AGENTS.md](AGENTS.md).
- **The help ships in English and Persian (`fa-IR`)**, and the Persian
  culture mirrors the English one file for file: add
  `docs/fa-IR/<Cmdlet>.md` together with `docs/en-US/<Cmdlet>.md`, and
  keep the `fa-IR/` about topic of a module in step with its `en-US/`
  one. The tests of Bsn.Core fail on every difference. A few rules keep
  the Persian artifacts working (the reasons are in [AGENTS.md](AGENTS.md)):
  a Persian page starts with the header `_lang: fa-IR`; a Persian about
  topic is UTF-8 with a BOM and keeps its short description on line 5; a
  code block carries no sentence that mixes Persian with Latin text.
- **The modules support updatable help.** Every manifest declares
  `HelpInfoUri` at the top level (the Plaster template sets it for new
  modules; under `PrivateData.PSData` the engine ignores the key), and the
  Docs workflow packages the culture folders of the latest release into the
  help set that `Update-Help` and `Save-Help` download from the help site.
  There is nothing to publish by hand: changed help ships with the next
  module release. Keep a culture folder to `.txt` and `.xml` files - the
  packaging fails on anything else, because the engine would refuse the
  whole package. The reasons are in [AGENTS.md](AGENTS.md).
- **A test file leaves the session as it found it.** A test file that
  imports a module unloads in `AfterAll` what it loaded (`Get-Module`
  before, compared by name and folder): an imported instance of a module
  comes before the module path, so `Update-Help` in a later test file
  updated it instead of that test's own module copy, and two tests hold
  that the worker of the help sessions is never loaded into the session
  that imports Bsn.Core. Read the per-runner `Tests Passed` line and skip
  count when tests are added (see [AGENTS.md](AGENTS.md)).
- **Naming**: private helpers follow `<ApprovedVerb>-Bsn<Noun>`. Public
  cmdlet nouns must be collision-safe: prefix the noun with `Bsn` when
  the bare noun sits in a namespace Microsoft or other vendors plausibly
  own (`Transcript`, `Computer`, ...), e.g. `ConvertTo-BsnTranscript`,
  not `ConvertTo-Transcript`; bare nouns are fine only when already
  distinctive (`Start-InteractiveTranscript`). Command-name collisions
  resolve silently (last import wins) and module auto-loading bypasses
  `Import-Module -Prefix`, so uniqueness is a publish-time guarantee,
  not a per-import opt-in. Existing published names are grandfathered.
- C# interop code lives in real .NET projects per module; keep it
  warning-free for netstandard2.0 (for net10.0 and net10.0-windows in
  `Bsn.Core`, whose help window is .NET MAUI). New testable C# goes in its
  own covered file under the module's `tests/csharp`
  (`src/Bsn.Host/tests/csharp`, `src/Bsn.Core/tests/csharp`). A NuGet dependency ships with the
  module, and the version of a library that PowerShell itself ships with
  decides which PowerShell 7 releases the feature still runs on: read the
  NuGet rules in [AGENTS.md](AGENTS.md) before adding or bumping one, and
  list bundled assemblies in the module's `THIRD-PARTY-NOTICES.txt`.
- Shared helpers belong in `src/Bsn.Common`, not duplicated in consumers.
  A module that needs it declares it in `RequiredModules` and imports it
  in its loader, the copy next to the module first. The dependency of an
  **optional** feature is looked for where the feature is asked for
  instead, never written into the manifest: a requirement there is a
  condition of importing at all, and PowerShell does not find a required
  module that merely sits next to the importing one. `Bsn.Core` is the
  example: only its help window needs `Bsn.Common`
  (`Get-BsnHelpCommonModule`), so `Get-BsnHelp` imports without it (see
  [AGENTS.md](AGENTS.md)).
- **The default playback stays raw**: `Show-InteractiveTranscript`
  without `-Player`/`-Progress` is a byte-for-byte replay of the
  recorded output with nothing else written to the console (issue #19);
  player features are opt-in and pure player logic goes into the
  Pester-tested helpers. See [AGENTS.md](AGENTS.md) for the player's
  structure and test seams, and test private functions under strict mode
  as described there.

## Submitting changes

1. Create a feature branch from `main`:
   `feature/<topic>`, `fix/<topic>`, or `chore/<topic>`.
2. Make your changes and add or update tests. Run
   `./build.ps1 -Task Analyze, Test` locally (ideally on both PowerShell
   editions and, when feasible, more than one OS).
3. Fold your change into the existing `## [Unreleased]` section of
   [CHANGELOG.md](CHANGELOG.md).
4. Push the branch and open a pull request. The PR template will ask for a
   summary, motivation, testing notes, and a checklist - fill it in.
5. Wait for the required checks (CI matrix, CodeQL, SonarCloud Gate). A
   human reviewer merges; do not merge your own PRs.

## Reporting issues

- Use the issue templates (bug report / feature request).
- **Security vulnerabilities are never reported via public issues** - see
  [SECURITY.md](SECURITY.md) for the private reporting process.

## License

This project is licensed under [GPL-3.0](LICENSE). By contributing you agree
that your contributions are licensed under the same license.
