<#
.SYNOPSIS
    Tests whether a help session was built for module instances that are no longer loaded.

.DESCRIPTION
    A help session imports copies of the modules the caller loaded from
    outside the module path, and help-only copies of the modules whose
    XML help it shows, and it records which module instances those
    copies stand for. When the caller removes such a module, or imports it
    again with Import-Module -Force, the recorded instance is no longer
    loaded, and the session's copy is out of date: it may show help of a
    module the caller no longer has, or of a version the caller has
    replaced. The session is then stale and has to be rebuilt from
    scratch. It cannot be patched, because help once resolved in a session
    stays resolved for that session (the engine records the help file it
    used on the command).

    A help-only copy of a module (Import-BsnHelpXmlCopy) has no module
    instance in the caller to compare by: the lookup does not load the
    module there. The session is stale when the copy it holds was
    replaced, which happens when the folder of the module changed on disk
    (Get-BsnHelpModuleStamp): the session would show the help of files
    that are gone.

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

    # A session is stale without a module of its own to compare by: a
    # help-only copy it holds was replaced when the folder of its module
    # changed (Import-BsnHelpXmlCopy), so the session would show the help
    # of files that are gone. Sessions that tests build by hand may not
    # know of copies.
    #
    # A copy is recognized by reference, plain: [object]::ReferenceEquals
    # on the objects themselves. Not through .PSObject.BaseObject - for a
    # [pscustomobject] that answers the same for two different objects
    # (measured on both editions), which made every copy look like every
    # other one.
    $sessionCopies = $Session.PSObject.Properties['XmlCopies']
    if ($sessionCopies) {
        foreach ($sessionCopy in $sessionCopies.Value) {
            $current = @($script:XmlCopies | Where-Object -FilterScript { [object]::ReferenceEquals($_, $sessionCopy.Copy) })
            if ($current.Count -eq 0) {
                return $true
            }
        }
    }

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
