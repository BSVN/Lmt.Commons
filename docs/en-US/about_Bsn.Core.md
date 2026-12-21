# about_Bsn.Core

## Short description

Get-Help in a chosen UI culture: wraps the native Get-Help cmdlet and adds
`-UICulture` to show the help a module or script ships for another language.

## Long description

The `Bsn.Core` module provides `Get-BsnHelp`, a wrapper around the native
`Get-Help` cmdlet that adds one parameter: `-UICulture` (alias
`-Language`).

PowerShell keeps help in culture-named folders (`en-US`, `nl-NL`, `de-DE`)
and installs it with `Update-Help -UICulture`. Native `Get-Help` reads the
folder of the UI culture of the session, so help that exists in a second
language cannot be shown without changing the culture of the whole session.
`Get-BsnHelp` closes that gap while the same parameter for `Get-Help`
itself is pending upstream
([PowerShell/PowerShell#28384](https://github.com/PowerShell/PowerShell/issues/28384)).

```powershell
Install-Module -Name Bsn.Core
Get-BsnHelp Get-ContosoReport -UICulture nl-NL
```

`Bsn.Core` is self-contained: it requires nothing but PowerShell itself,
no other `Bsn.*` module.

## Help has to exist for a culture

At the time of writing, the help that Microsoft publishes for the
PowerShell modules themselves is English only (`Update-Help` offers
`en-US` for them), on Windows PowerShell 5.1 as on PowerShell 7.

`-UICulture` is for the modules and scripts that ship their help in more
than one culture, for example modules written in your organization. In
the example above, *Contoso* stands for any such module.

The `Bsn.*` modules themselves ship their help in a second culture,
Persian (`fa-IR`): their about topics, and the help of their commands as
XML (MAML) help files built from the Persian cmdlet pages of this site.
`Get-BsnHelp about_Bsn.Core -UICulture fa-IR` shows the one,
`Get-BsnHelp Suspend-Computer -UICulture fa-IR -Full` the other.

## What -UICulture affects

Without `-UICulture`, `Get-BsnHelp` behaves exactly like `Get-Help`. With
it, the help content is resolved in that culture. The engine falls back to
the parent culture and finally to `en-US` and `en`, so asking for a
culture without help returns the English content.

- `about_` topics that exist in culture folders.
- The command help of modules that ship XML (MAML) help files in culture
  folders.
- The XML help of a script, when the script names its help file with an
  `.EXTERNALHELP` comment and that file exists in a culture folder next to
  the script.

Comment-based help has one language, and `Get-Help` gives it precedence
over the XML help of a culture folder. A command whose help is written as
comments in its script file, as it is in the `Bsn.*` modules, therefore
shows the same text in every culture when you ask `Get-Help`. `Get-BsnHelp`
gets around that for a command of a module that ships XML help next to the
comment-based help: the help session gets a copy of the module without the
comment blocks and resolves the command there, so the XML help of the
culture is shown. A command documented as comments only shows its
comment-based help, in every culture.

## How it works

The help engine records the help file it resolved for a command on the
command object and reuses that file on later lookups, whatever the culture
is at that time. A culture-specific lookup therefore does not run in your
session. It runs in an isolated help session, a runspace of its own in the
same process, one per culture, so `Get-Help` in your session keeps serving
the language of your session. The help sessions are closed when
`Bsn.Core` is removed.

- Modules you imported from the PowerShell module path are found in the
  help session automatically.
- A module you imported from somewhere else, a source checkout for
  example, is made available there by its path. The help session is
  rebuilt when you import such a module again, so edited help files are
  picked up after an `Import-Module -Force`.
- A name the help session cannot see at all, such as a function that
  exists only in your session, is looked up in your session.
- A command of a module that ships its help as XML (MAML) files in culture
  folders next to its comment-based help, as the `Bsn.*` modules do, is
  resolved in the help session against a copy of the module without the
  comment blocks: `Get-Help` gives comment-based help precedence, and only
  the copy lets the XML help of the culture through. The copy is made in
  the temp folder, one per module for every culture, and goes when
  `Bsn.Core` is removed.

`$PSDefaultParameterValues` can give `Get-BsnHelp` a default language:

```powershell
$PSDefaultParameterValues['Get-BsnHelp:UICulture'] = 'nl-NL'
```

## Tab completion

`Get-BsnHelp` completes its name argument like `Get-Help` does: commands,
script files and about topics. `-Category` completes to the help
categories of the PowerShell version in use.

## Restricted language modes

In a restricted language mode (`ConstrainedLanguage`, which a system-wide
script policy can impose) PowerShell does not let a module create the help
session. `Get-BsnHelp` then works like `Get-Help` without `-UICulture`, and
`-UICulture` for another culture reports that it cannot switch.

## See also

- [Get-BsnHelp](Get-BsnHelp.md)
- [about_Bsn.Common](about_Bsn.Common.md)
