<#
.SYNOPSIS
    Tests whether a help session was built for module instances that are no longer loaded.

.DESCRIPTION
    A help session imports copies of the modules the caller loaded from
    outside the module path, and it records which module instances those
    copies stand for. When the caller removes such a module, or imports it
    again with Import-Module -Force, the recorded instance is no longer
    loaded, and the session's copy is out of date: it may show help of a
    module the caller no longer has, or of a version the caller has
    replaced. The session is then stale and has to be rebuilt from
    scratch. It cannot be patched, because help once resolved in a session
    stays resolved for that session (the engine records the help file it
    used on the command).

.PARAMETER Session
    The help session to test.

.PARAMETER Modules
    The module instances the session would have to import now.

.EXAMPLE
    Test-BsnHelpSessionStale -Session $session -Modules @(Get-BsnHelpMirrorModule)

.NOTES
    Part of Bsn.Core.
#>
function Test-BsnHelpSessionStale {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Session,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$Modules
    )

    foreach ($mirroredModule in $Session.Modules) {
        $stillLoaded = $false
        foreach ($loadedModule in $Modules) {
            if (Test-BsnSameModuleInstance -Left $mirroredModule -Right $loadedModule) {
                $stillLoaded = $true
                break
            }
        }

        if (-not $stillLoaded) {
            return $true
        }
    }

    return $false
}
