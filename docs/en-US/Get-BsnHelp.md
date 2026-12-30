# Get-BsnHelp

Shows PowerShell help in a chosen UI culture (language).

`Get-BsnHelp` wraps the native `Get-Help` cmdlet and adds one parameter:
`-UICulture`. Without it, `Get-BsnHelp` behaves exactly like `Get-Help`.
With it, the help content is resolved in that culture instead of the UI
culture of the current session.

PowerShell keeps help in culture-named folders (`en-US`, `nl-NL`, `de-DE`,
...) and installs it with `Update-Help -UICulture`. Native `Get-Help`
always reads the folder of the session's own UI culture, so help that
exists in a second language cannot be shown without changing the culture
of the whole session. `Get-BsnHelp` closes that gap while the same
parameter for `Get-Help` itself is pending
([PowerShell/PowerShell#28384](https://github.com/PowerShell/PowerShell/issues/28384)).

## Help has to exist for a culture

At the time of writing, the help that Microsoft publishes for the
PowerShell modules themselves is **English only** (`Update-Help` offers
`en-US` for them), on Windows PowerShell 5.1 as on PowerShell 7.

`-UICulture` is for the modules and scripts that ship their help in more
than one culture, for example modules written in your organization. In the
examples below, *Contoso* stands for any such module.

The `Bsn.*` modules themselves ship their help in a second culture,
Persian (`fa-IR`): their about topics, and the help of their commands as
XML (MAML) help files built from the Persian cmdlet pages of this site.
`Get-BsnHelp about_Bsn.Core -UICulture fa-IR` shows the one,
`Get-BsnHelp Suspend-Computer -UICulture fa-IR -Full` the other.

## What -UICulture affects

- `about_` topics that exist in culture folders.
- Command help of modules that ship XML (MAML) help files in culture
  folders.
- XML help of a script, when the script names its help file with an
  `.EXTERNALHELP` comment and that file exists in a culture folder next
  to the script.

What it does not change: comment-based help has exactly one language, and
`Get-Help` gives it precedence over the XML help of a culture folder. A
command whose help is written as comments in its script file - which is
how the `Bsn.*` modules document their commands - therefore shows the same
text in every culture when you ask `Get-Help`. `Get-BsnHelp` gets around
that for a command of a module that ships XML help next to the
comment-based help: the help session gets a copy of the module without the
comment blocks and resolves the command there, so the XML help of the
culture is shown. A command documented as comments only shows its
comment-based help, in every culture.

The engine falls back the usual way: the requested culture, then its
parent, then `en-US` and `en`. Asking for `nl-BE` without Dutch (Belgium)
help returns the Dutch help if it exists and the English help otherwise.

## Syntax

```powershell
Get-BsnHelp [[-Name] <string>] [-UICulture <CultureInfo>] [-Path <string>]
            [-Category <string[]>] [-Component <string[]>] [-Functionality <string[]>]
            [-Role <string[]>] [-Full] [<CommonParameters>]

Get-BsnHelp [[-Name] <string>] [-UICulture <CultureInfo>] [-Path <string>]
            [-Category <string[]>] [-Component <string[]>] [-Functionality <string[]>]
            [-Role <string[]>] -Detailed [<CommonParameters>]

Get-BsnHelp [[-Name] <string>] [-UICulture <CultureInfo>] [-Path <string>]
            [-Category <string[]>] [-Component <string[]>] [-Functionality <string[]>]
            [-Role <string[]>] -Examples [<CommonParameters>]

Get-BsnHelp [[-Name] <string>] [-UICulture <CultureInfo>] [-Path <string>]
            [-Category <string[]>] [-Component <string[]>] [-Functionality <string[]>]
            [-Role <string[]>] -Parameter <string[]> [<CommonParameters>]

Get-BsnHelp [[-Name] <string>] [-UICulture <CultureInfo>] [-Path <string>]
            [-Category <string[]>] [-Component <string[]>] [-Functionality <string[]>]
            [-Role <string[]>] -ShowWindow [<CommonParameters>]
```

`-Online` is not forwarded: it opens the help on the web, outside the
console. Use `Get-Help` for it. `-ShowWindow` is forwarded, and has a
window of its own for help that reads right to left (see below).

## Parameters

- **Name** - the command or help topic to show. Without it, `Get-BsnHelp`
  shows the overview of the help system. Accepts pipeline input, by value
  and by property name. Tab completion offers what it offers for
  `Get-Help`: commands, script files and about topics.
- **UICulture** - the UI culture to show the help in, for example `nl-NL`,
  `de-DE` or `en-US`. `-Language` is an alias. Asking for the UI culture
  of the current session is the same as not specifying it.
- **Path** - the provider path to show provider-specific help for, as in
  `Get-Help Get-Item -Path Cert:`. The `-Path` of `Get-Help`.
- **Category** - limits the search to the given help categories. The
  `-Category` of `Get-Help`; `Get-Help` validates the values, so the
  accepted categories are the ones of the PowerShell version in use, and
  Tab completion offers those.
- **Component**, **Functionality**, **Role** - show only help with the
  given component, functionality or role value. These are the
  `-Component`, `-Functionality` and `-Role` parameters of `Get-Help`.
- **Full** - shows the complete help article, including parameter
  descriptions and examples.
- **Detailed** - adds parameter descriptions and examples to the basic
  help display.
- **Examples** - shows only the Name, Synopsis and Examples sections.
- **Parameter** - shows only the detailed help of the given parameters.
  Wildcards are allowed. Several parameters can be given at once on every
  PowerShell version: where `Get-Help` takes one parameter name per call
  (Windows PowerShell 5.1), they are looked up one after the other.
- **ShowWindow** - shows the help in a window of its own, to read and to
  search in. It is the `-ShowWindow` of `Get-Help`, in a parameter set of
  its own there as well: it cannot be combined with `-Full`, `-Detailed`,
  `-Examples`, `-Parameter` or `-Online`. Which window it is: on Windows,
  for help that reads right to left, a window of `Bsn.Core` (see below), on
  PowerShell 7.6 and later; for other help the window of `Get-Help`, which
  Windows PowerShell 5.1 opens from the ISE only. On Linux the window of
  `Bsn.Core` shows every help: it needs PowerShell 7.6 or later, GTK 4.12
  or newer, and a display. On macOS, and in a session that has none of
  that, `Get-BsnHelp` refuses it and says why.

## A window for help that reads right to left

The window of `Get-Help -ShowWindow` lays everything out left to right: it
puts the whole help into one paragraph, whatever language the help is in.
For help that reads right to left, Persian for example, `Get-BsnHelp`
opens a window of its own instead, laid out line by line:

- a line with Persian text starts at the right and wraps there;
- a section header, the syntax, an example and every line of English only
  start at the left;
- the window itself stays as it is, with a box to search in that marks
  exactly its matches in the text and moves from one to the next. The
  text can be selected and copied.

The help decides, not the culture you asked for: asked for `fa-IR`, a
command without Persian help falls back to English, and English help gets
the window of `Get-Help`.

```powershell
Get-BsnHelp about_Bsn.Core -UICulture fa-IR -ShowWindow
```

The Persian about topic in that window, on PowerShell 7.6 and later, on
Windows and on Linux. Without `-UICulture` it is the culture of the session
that decides: in a session whose UI culture reads right to left, the same
window opens for the Persian help `Get-Help` finds on its own. On Windows
PowerShell 5.1 `-ShowWindow` is `Get-Help`'s own, whatever the help reads
like.

On Linux `Get-Help` has no `-ShowWindow`, so there this window shows every
help, English included. It needs GTK 4.12 or newer and a display: over SSH
without a forwarded one there is nothing to open a window on, and
`Get-BsnHelp` says so instead of failing. On macOS `Get-BsnHelp` opens no
window. The window is a .NET MAUI window, on WPF on Windows and on GTK 4
on Linux. The request to give `Get-Help` a window on Linux and macOS is
tracked in
[PowerShell/PowerShell#28683](https://github.com/PowerShell/PowerShell/issues/28683).

The window closes with the Escape key and with the console that opened it.
The request to lay out the window of `Get-Help` this way in the engine
itself is tracked in
[PowerShell/PowerShell#28682](https://github.com/PowerShell/PowerShell/issues/28682).

## Outputs

`System.Management.Automation.PSObject` - the help objects that `Get-Help`
returns for the same arguments, with all their properties.

## Examples

```powershell
Get-BsnHelp Get-ChildItem
```

Same as `Get-Help Get-ChildItem`: the help in the UI culture of the
session.

```powershell
Get-BsnHelp Get-ContosoReport -UICulture nl-NL
```

The help of a command in Dutch, without changing the UI culture of the
session. The module has the Dutch help in its `nl-NL` folder. For a module
without Dutch help, the English help is shown.

```powershell
Get-BsnHelp about_ContosoBackup -Language de-DE
```

The `about_ContosoBackup` topic in German, using the `-Language` alias.

```powershell
Update-Help -Module ContosoReporting -UICulture nl-NL
Get-BsnHelp Get-ContosoReport -UICulture nl-NL
```

Installs the Dutch help of a module that publishes it, then shows it.
`Get-Help` on its own would keep showing the help in the UI culture of the
session.

```powershell
Get-BsnHelp Get-ContosoReport -UICulture nl-NL -Examples
```

Shows only the examples, in Dutch.

```powershell
Get-Command -Name '*-BsnTranscript' | Get-BsnHelp
```

Shows the help of every command the pipeline delivers, by property name.

```powershell
Get-BsnHelp .\build.ps1 -UICulture nl-NL -Full
```

The full help of a script in Dutch, when the script names its help file
with an `.EXTERNALHELP` comment and that file exists in a culture folder
next to the script (`nl-NL\build.ps1-help.xml`).

## Notes

- `-Online` is not forwarded: it opens the help on the web, outside the
  console. Use `Get-Help` for it.
- `-ShowWindow` is the window of `Get-Help` for help that reads left to
  right, on PowerShell 7 on Windows. Windows PowerShell 5.1 opens that
  window from the ISE only, and has no window of `Bsn.Core`: there
  `-ShowWindow` is exactly the `-ShowWindow` of `Get-Help`. Help that reads
  right to left gets the window of `Bsn.Core` on PowerShell 7.6 and later
  (see above), and on Linux every help does.
- `$PSDefaultParameterValues` entries written for `Get-Help` do not apply
  to `Get-BsnHelp`. Keys for `Get-BsnHelp` do, which sets a default
  language for the session:

  ```powershell
  $PSDefaultParameterValues['Get-BsnHelp:UICulture'] = 'nl-NL'
  ```

## How it works

A culture-specific lookup does not run in your session. The help engine
records the help file it resolved for a command on the command object and
reuses that file on later lookups, whatever the culture is at that time.
Switching the culture of your own session would therefore return stale
help after the first lookup, and would leave `Get-Help` serving the wrong
language for the rest of the session.

`Get-BsnHelp` runs a culture-specific lookup in an isolated **help
session** instead: a runspace of its own in the same process, one per
culture. The sessions are closed when `Bsn.Core` is removed.

- Modules you imported from the PowerShell module path are found in the
  help session automatically.
- A command is resolved to the version of its module that your session
  has loaded. A session that loaded a `Bsn.*` module before it was
  updated keeps the older version, which has no Persian command help,
  and `Get-BsnHelp` shows its English help. After `Update-Module`, open
  a new session, or remove the module with `Remove-Module`, before you
  ask for its help in another culture.
- A module you imported from somewhere else (a source checkout, for
  example) is made available there by its path. The help session is
  rebuilt when you import such a module again, so edited help files are
  picked up after an `Import-Module -Force`.
- A name that the help session cannot see at all, such as a function that
  exists only in your session, is looked up in your session.

## Restricted language modes

In a restricted language mode (`ConstrainedLanguage`, which a system-wide
script policy can impose) PowerShell does not let a module create the help
session. `Get-BsnHelp` then works like `Get-Help` without `-UICulture`, and
`-UICulture` for another culture reports that it cannot switch:

```powershell
Get-BsnHelp : Get-BsnHelp cannot show help in UI culture 'nl-NL' in this
session. A culture-specific lookup needs a help session of its own, and the
language mode of this module (ConstrainedLanguage) does not allow creating
one. Without -UICulture, Get-BsnHelp works like Get-Help here.
```

The window of `Bsn.Core` cannot be loaded in that mode either, so there
`-ShowWindow` is `Get-Help`'s own on Windows, which lays everything out
left to right, and is refused on Linux, where `Get-Help` has none.

## See also

- [about_Bsn.Core](about_Bsn.Core.md)
- [about_Bsn.Common](about_Bsn.Common.md)
- [Get-BsnOperatingSystem](Get-BsnOperatingSystem.md)
