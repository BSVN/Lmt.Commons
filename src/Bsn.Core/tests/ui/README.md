# UI tests of the help window of Get-BsnHelp

`Get-BsnHelp.Window.Appium.ps1` drives the help window of `Get-BsnHelp
-ShowWindow` the way a user does, **from outside the process that shows
it**, through an [Appium](https://appium.io) server:

- on Windows with the **WinCore** driver, which automates WPF through UI
  Automation;
- on Linux with the **Linux** driver, which reads and drives GTK through
  AT-SPI, the accessibility bus of GNOME and KDE.

A second set does the same for the window itself, in C#: `csharp/` is
an NUnit project on Appium's client for .NET (the package
`Appium.WebDriver`). It opens the window in the test's own process, by
`HelpWindowHost` - as the unit tests under `tests/csharp` do - and drives
it from outside. So it can hold what the driver reads against what the
window says of itself, and coverlet measures what the driving exercises:
with `-CoverageReport` the runner writes that report next to the build's.

Every other test of the window asks it from within its process. These two
look at it from without: what a user sees, types, selects and closes.

The Pester tests speak the WebDriver protocol to the server themselves
(`Appium.Client.ps1`): no client package is needed, and the file is the
same on both platforms. Only the way a session is attached differs, and
the way a control is found (below).

## What they hold the window to

1. It opens for the help of a topic with its search box, Previous, Next
   and the document, and the document is the help of the topic, in the
   culture asked for, down to its synopsis.
2. The search searches as the user types, counts its matches, and counts
   nothing for a word that is not there.
3. Next, Previous and Enter move from match to match, and the window
   stays.
4. The text can be selected and copied: everything selected at once is
   the help, and what is copied can be pasted back.
5. Escape closes the window, and the console that opened it lives on and
   ends with its own exit code.
6. A second window opens beside the first, each with the help it was
   asked for.

The window under test is opened by a `pwsh` of its own (`Subject.ps1`),
exactly as a user opens it, and that console lives on while the window
is open. The C# tests hold the window to the same six things, with the
window in their own process, and to what only that can show: that what
the driver reads is what the window says of itself - the count of the
matches, the match that Next and Previous moved to.

## Running them

The server is not started by the tests: start one with the driver of the
platform, then run the runner, which runs both sets. Node.js 22.22 or
newer is needed by Appium 4, the .NET SDK 10 for the C# tests. Each set
prints its own line at the end (`Tests passed: ...`, `NUnit UI tests:
...`): read them, and the reasons above a skip.

### Windows

```powershell
npm install --global appium@4.1.0
appium driver install wincore
appium                                   # listens on http://127.0.0.1:4723
./src/Bsn.Core/tests/ui/Run-UiTests.ps1  # in another terminal
```

### Linux, on a desktop

Appium has to run inside the session that owns the desktop, with its
D-Bus session and its display, and the screen has to be unlocked: a
locked screen gives the driver no keyboard. The C# tests need
`GTK_A11Y=atspi` in the environment the runner is started with: GTK
publishes its tree to the driver only when it is asked before it starts.

```sh
npm install --global appium@4.1.0
appium driver install --source=npm @appium/linux-driver
appium driver doctor linux                # says what the session offers
appium
GTK_A11Y=atspi pwsh -NoProfile -File src/Bsn.Core/tests/ui/Run-UiTests.ps1
```

The driver switches accessibility on for the session and leaves it on
(`gsettings set org.gnome.desktop.interface toolkit-accessibility false`
puts that back), and its clipboard and window commands need an extension
of GNOME Shell that it offers to install; the tests do not need either.

### Linux, without a desktop (what CI does)

A KWin of its own on a virtual screen gives the driver what it needs:
the accessibility bus, the keyboard for a new window, and the clipboard.
(A bare Mutter gives the accessibility commands but leaves a new window
without the keyboard, so everything that types would skip.)

```sh
sudo apt-get install -y --no-install-recommends kwin-wayland kwin-common at-spi2-core dbus-x11
npm install --global appium@4.1.0
appium driver install --source=npm @appium/linux-driver
dbus-run-session -- bash -c '
  export WAYLAND_DISPLAY=wayland-0 GDK_BACKEND=wayland GTK_A11Y=atspi
  export KWIN_WAYLAND_NO_PERMISSION_CHECKS=1 KWIN_SCREENSHOT_NO_PERMISSION_CHECKS=1
  kwin_wayland --virtual --no-lockscreen --width 1280 --height 800 --socket wayland-0 &
  until [ -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" ]; do sleep 0.2; done
  appium &
  pwsh -NoProfile -File src/Bsn.Core/tests/ui/Run-UiTests.ps1
'
```

That is the driver's own script for a headless KWin
(`.github/scripts/headless-kwin.sh` in appium-linux-driver), in short.
The CI workflow runs the tests on `windows-latest` and, this way, on
`ubuntu-latest`, with `-CoverageReport out/csharp-coverage.Bsn.Core.Window.xml`:
the window runs in the test's own process in the C# tests, so coverlet
measures what their driving exercises, and that report goes next to the
build's, where the uploads of the job take it.

### Their own tests in the build

`Appium.Client.Tests.ps1` needs no server - the driver's answers are
given by a mock - so `./build.ps1` runs it on every runner, like any
other test file. It pins the one rule of the client that CI taught (the
last one below): that a typing is not at once a text.

## Rules of these tests

- **`./build.ps1` does not run them, and does not count them as
  coverage.** It runs every `*.Tests.ps1` under `tests/` on every runner,
  and driving the window needs an Appium server: without one those tests
  would only skip, and skipped tests that nobody missed are worse than
  tests that are not there. So the Pester file that drives the window is
  named without `.Tests`, and the C# project lives under `tests/ui`, not
  under `tests/csharp`, where the Test task runs the NUnit projects. (The
  build does compile that project, as every project under `src`.) The
  client's own tests, which need no server, do carry the name. No
  coverage report can list a test, and Codecov leaves out a file it knows
  for a test by that name only: `codecov.yml` names this folder.
- **They never type into a window of someone's work.** Both drivers inject
  real input, which reaches whichever window of the desktop has the
  keyboard. Before a test sends any, it asks whether the help window is
  the window that has the keyboard, and skips with the reason when
  another one has - and when none has, too: a window just shown is not at
  once the one that has the keyboard, and on "no element has it" the keys
  would go to whichever window is in front when they arrive. So the
  answer is waited for, a moment, and only the help window having the
  keyboard is a yes. The focus is looked at, never taken.
- **How a control is found.** On Windows every control carries an
  `AutomationId` and UI Automation reports it. GTK reports no id for a
  widget made in code (GTK 4 has a getter for the id AT-SPI shows, and no
  setter), so on Linux the controls are found by what AT-SPI does report:
  the label `Find:`, the buttons `Previous` and `Next`, the search box as
  the text of the panel that holds the label, the count of the matches as
  that panel's second label, the document as the text of the scroll pane.
  One table in the test file holds both, and the tests name a control by
  its Windows id.
- **The document is never clicked.** It is taller than the window (it is
  in a scroll viewer), and a click "on the element" lands at its centre,
  below the window. The keyboard reaches it instead: the driver sets the
  focus on Windows, Tab does on Linux.
- **Nothing is read after a typing before the box holds the text.**
  Typing answers when the driver has injected the keys, not when the
  window has made them into text. On the hosted Windows runner of CI a
  test read the count of a search while the search box still held its
  first letter (`32 match(es)`, for a search whose count is 13); on three
  faster machines the same test had never shown it. So the test waits
  (`Wait-BsnAppiumText`) until the box holds exactly what was typed, and
  reads the count only then. The box is what is watched, not the count:
  the window counts in the very handler of the text change, so once the
  box holds the text, the count is its count.
