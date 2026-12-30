# about_Bsn.SystemManagement

## Short description

Cross-platform system management cmdlets that fill the gaps left by the
built-in PowerShell modules.

## Long description

The `Bsn.SystemManagement` module provides cmdlets for basic system
management tasks that PowerShell ships without. It is part of the BSN
family of modules maintained in the
[BSVN/Lmt.Commons](https://github.com/BSVN/Lmt.Commons) repository.

The first cmdlet, [Suspend-Computer](Suspend-Computer.md), puts a
computer into a low-power state (sleep or hibernate) on Windows, Linux
and macOS. The request was proposed to the PowerShell team in
[PowerShell#28164](https://github.com/PowerShell/PowerShell/issues/28164)
and, following the recommendation of the PowerShell Cmdlets Working
Group, is delivered as a community module instead of a built-in cmdlet:

```powershell
Install-Module -Name Bsn.SystemManagement
```

## Platform support

| Platform | Sleep | Hibernate |
|---|---|---|
| Windows | `SetSuspendState` (powrprof.dll) | `SetSuspendState(hibernate: true)` |
| Linux | `systemctl suspend` (`loginctl` fallback) | `systemctl hibernate` (requires the `disk` state in `/sys/power/state`) |
| macOS | `pmset sleepnow` | Not supported |

## Remote computers

[Suspend-Computer](Suspend-Computer.md) accepts remote computer names and
connects over PowerShell remoting (WinRM or SSH). The target must have
remoting enabled; the module itself does not need to be installed
remotely - the suspend action is shipped to the target as a
self-contained script.

## Updating the help

The help of this module ships in two cultures, `en-US` (English) and
`fa-IR` (Persian), and can be downloaded from the
[online help site](https://bsvn.github.io/Lmt.Commons/):

```powershell
Update-Help -Module Bsn.SystemManagement -UICulture en-US
Update-Help -Module Bsn.SystemManagement -UICulture fa-IR
```

Updatable help starts with Bsn.SystemManagement 0.3.1. `Update-Help`
examines every installed version of a module, and a version from before
that has no help location: while an older one is still installed beside
the newer one, `Update-Help` fails for the whole module, although the
newest version supports it, with the message *"The specified module does
not support updatable help"*. `Update-Module` keeps the older versions,
so remove them first:

```powershell
Get-InstalledModule Bsn.SystemManagement -AllVersions |
    Sort-Object Version -Descending | Select-Object -Skip 1 |
    Uninstall-Module
```

Without `-AllVersions`, `Get-InstalledModule` lists the newest version
only. If `Update-Help` still fails with that message afterwards, an
older copy is on the module path that PowerShellGet did not install:
`Get-Module -ListAvailable Bsn.SystemManagement` shows every copy and
where it is; delete the folder of the older one.

A session keeps the version of a module it has already loaded. After
`Update-Module`, open a new session, or remove the module from the
session (`Remove-Module Bsn.SystemManagement`), before you read its new
help.

## See also

- [Suspend-Computer](Suspend-Computer.md)
- [about_Bsn.Common](about_Bsn.Common.md)
- `Stop-Computer`, `Restart-Computer`
