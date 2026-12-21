# Bsn PowerShell modules

**ITNOA**

Online help for the **Bsn.\*** PowerShell module family published to the
[PowerShell Gallery](https://www.powershellgallery.com/) from the
[BSVN/Lmt.Commons](https://github.com/BSVN/Lmt.Commons) repository - one
repo, many independently-versioned modules, azure-powershell style.

The pages here are the same Markdown artifacts that ship inside each
module as PowerShell help: running `Get-Help <cmdlet>` locally shows the
same content. This site just makes it browsable without installing
anything. The site hosts one documentation set per release tag plus
`main` - use the version selector in the page header to switch. Docs on
`main` can describe changes that are not yet on the gallery; the site
root always serves the latest release.

## Modules

| Module | Description | Cmdlet reference |
|---|---|---|
| [Bsn.Common](en-US/about_Bsn.Common.md) | Shared helpers for the family | [Get-BsnOperatingSystem](en-US/Get-BsnOperatingSystem.md) |
| [Bsn.Core](en-US/about_Bsn.Core.md) | `Get-Help` in a chosen UI culture (language): `Get-BsnHelp` adds `-UICulture` to `Get-Help` | [Get-BsnHelp](en-US/Get-BsnHelp.md) |
| [Bsn.Host](en-US/about_Bsn.Host.md) | Terminal session recording, including full-screen TUI apps (asciicast v2/v3, optional GIF/WebM/MP4 render) | [Start-InteractiveTranscript](en-US/Start-InteractiveTranscript.md), [Stop-InteractiveTranscript](en-US/Stop-InteractiveTranscript.md), [Show-InteractiveTranscript](en-US/Show-InteractiveTranscript.md) |
| [Bsn.SystemManagement](en-US/about_Bsn.SystemManagement.md) | Basic system management that PowerShell ships without | [Suspend-Computer](en-US/Suspend-Computer.md) |

## Install

```powershell
Install-Module -Name Bsn.SystemManagement -Scope CurrentUser
Install-Module -Name Bsn.Host -Scope CurrentUser
Install-Module -Name Bsn.Core -Scope CurrentUser
```

`Bsn.Common` installs automatically as a dependency of `Bsn.Host` and
`Bsn.SystemManagement`. `Bsn.Core` has no dependency at all.

## Quick start

```powershell
# Sleep or hibernate a machine - locally or over PowerShell remoting
Suspend-Computer -WhatIf
Suspend-Computer -Hibernate -Force
'PC-07', 'PC-12' | Suspend-Computer -Confirm:$false

# Record an interactive session - including TUI apps like vim or htop
Start-InteractiveTranscript          # enter the recorded session, 'exit' to stop
Start-InteractiveTranscript -Command 'nmtui' -Path .\demo.cast

# Play a recording back in the console (or: asciinema play .\demo.cast)
Show-InteractiveTranscript .\demo.cast -Speed 4 -IdleTimeLimit 2

# Or review it in the interactive player: pause, seek, speed, replay
Show-InteractiveTranscript .\demo.cast -Player
Show-InteractiveTranscript .\audit\session01.cast -Start 00:10:00 -End 00:12:30

# Read help in another language, without changing the culture of the session
# (for modules and scripts that ship their help in several cultures)
Get-BsnHelp Get-ContosoReport -UICulture nl-NL
```

## Languages

The online help is available in English (these pages) and in Persian
([فارسی](fa-IR/index.md), `fa-IR`). The about topics of every module also
ship inside the modules in both cultures, so they can be read in the console
without this site: `Get-BsnHelp about_Bsn.Host -UICulture fa-IR`. The cmdlet
pages ship inside the modules as well, as XML (MAML) help files:
`Get-BsnHelp Suspend-Computer -UICulture fa-IR -Full` shows the Persian page
in the console (in English, `Get-Help Suspend-Computer` shows the
comment-based help of the command).

## Contribute

- Source and issue tracker: [BSVN/Lmt.Commons](https://github.com/BSVN/Lmt.Commons)
- Contributing guide: [CONTRIBUTING.md](https://github.com/BSVN/Lmt.Commons/blob/main/CONTRIBUTING.md)
- License: [GPL-3.0](https://github.com/BSVN/Lmt.Commons/blob/main/LICENSE)
