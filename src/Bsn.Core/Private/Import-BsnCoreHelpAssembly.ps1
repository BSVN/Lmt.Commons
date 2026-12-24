<#
.SYNOPSIS
    Loads the assembly of the help window of this module, once.

.DESCRIPTION
    Bsn.Core.dll is built for two targets, into lib/windows and lib/linux
    (Bsn.Core.csproj): the folder of the running system is the one to load.
    It goes through the loader of Bsn.Common (Import-BsnInteropAssembly),
    like the interop assembly of every other module: a same-version reimport
    reuses the loaded assembly, and a cross-version reimport fails with
    guidance instead of a raw FileLoadException (issue #15).

    What the cmdlet calls is the type of the host of the window,
    Bsn.Core.Interop.Help.HelpWindowHost; it is kept in $script:HelpWindow,
    so that no type literal of that namespace has to be resolved by name
    before the assembly is there.

.PARAMETER Folder
    The target folder under lib: windows or linux.

.NOTES
    Part of Bsn.Core.
#>
function Import-BsnCoreHelpAssembly {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('windows', 'linux')]
        [string]$Folder
    )

    if ($null -ne $script:HelpWindow) {
        return
    }

    # The Bsn.Common to load through (Get-BsnHelpCommonModule): the newest
    # that is loaded, else the one next to this module, else the one on the
    # module path - 0.1.2 or newer, or it says why.
    $commonModule = Get-BsnHelpCommonModule
    $relativePath = Join-Path -Path 'lib' -ChildPath (Join-Path -Path $Folder -ChildPath 'Bsn.Core.dll')
    & $commonModule {
        param($root, $name, $relative)
        Import-BsnInteropAssembly -ModuleRoot $root -AssemblyName $name -RelativePath $relative
    } $script:ModuleRoot 'Bsn.Core' $relativePath

    $assembly = @([System.AppDomain]::CurrentDomain.GetAssemblies() | Where-Object -FilterScript { $_.GetName().Name -eq 'Bsn.Core' })[0]
    if ($null -eq $assembly) {
        throw 'The assembly of the help window (Bsn.Core.dll) was not loaded.'
    }

    $script:HelpWindow = $assembly.GetType('Bsn.Core.Interop.Help.HelpWindowHost', $true)
}
