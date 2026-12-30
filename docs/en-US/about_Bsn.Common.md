# about_Bsn.Common

## Short description

Shared internal helpers for the `Bsn.*` module family.

## Long description

`Bsn.Common` factors the helpers that every `Bsn.*` module needs so they
are implemented exactly once. It currently provides:

- [Get-BsnOperatingSystem](Get-BsnOperatingSystem.md): returns the
  `BsnOperatingSystem` enum value (`Windows`, `Linux`, `macOS`,
  `Unknown`) using the native .NET platform detection API.

Modules in the [BSVN/Lmt.Commons](https://github.com/BSVN/Lmt.Commons)
repository that need `Bsn.Common` declare it in `RequiredModules` and
import it in their module loader. `Bsn.Core` is the exception: only its
help window (`Get-BsnHelp -ShowWindow`) needs it, so the module does not
require it and imports without it - the window looks for a `Bsn.Common`
0.1.3 or newer when it is asked for, and says so when there is none. It
is published to the PowerShell Gallery so the dependency resolves for
end users:

```powershell
Install-Module -Name Bsn.Common
```

The module is not a user-facing toolbox; it exists so consumer modules
(`Bsn.Host`, `Bsn.SystemManagement`, and future `Bsn.*` modules) share
one tested implementation instead of duplicated copies.

## Updating the help

The help of this module ships in two cultures, `en-US` (English) and
`fa-IR` (Persian), and can be downloaded from the
[online help site](https://bsvn.github.io/Lmt.Commons/):

```powershell
Update-Help -Module Bsn.Common -UICulture en-US
Update-Help -Module Bsn.Common -UICulture fa-IR
```

Updatable help starts with Bsn.Common 0.1.3. `Update-Help` examines
every installed version of a module, and a version from before that has
no help location: while an older one is still installed beside the
newer one, `Update-Help` fails for the whole module, although the newest
version supports it, with the message *"The specified module does not
support updatable help"*. `Update-Module` keeps the older versions, so
remove them first:

```powershell
Get-InstalledModule Bsn.Common -AllVersions |
    Sort-Object Version -Descending | Select-Object -Skip 1 |
    Uninstall-Module
```

Without `-AllVersions`, `Get-InstalledModule` lists the newest version
only. If `Update-Help` still fails with that message afterwards, an
older copy is on the module path that PowerShellGet did not install:
`Get-Module -ListAvailable Bsn.Common` shows every copy and where it is;
delete the folder of the older one.

A session keeps the version of a module it has already loaded. After
`Update-Module`, open a new session, or remove the module from the
session (`Remove-Module Bsn.Common`), before you read its new help.

## Using the BsnOperatingSystem enum

The enum is a native PowerShell enum defined in `Bsn.Common.psm1`. Code
in other modules can use bare `[BsnOperatingSystem]` literals in function
bodies and parameter type constraints once this module is loaded. Never
place the literal inside an attribute - use the string form
`[OutputType('BsnOperatingSystem')]` instead, because attribute binding
happens at compile time and cannot resolve dynamic enums.

## See also

- [Get-BsnOperatingSystem](Get-BsnOperatingSystem.md)
- [about_Bsn.Core](about_Bsn.Core.md)
- [about_Bsn.Host](about_Bsn.Host.md)
- [about_Bsn.SystemManagement](about_Bsn.SystemManagement.md)
