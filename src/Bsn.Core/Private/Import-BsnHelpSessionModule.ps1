<#
.SYNOPSIS
    Makes the caller's off-module-path modules available in a help session.

.DESCRIPTION
    Imports, by path, every module of the caller that the help session has
    not handled yet and that auto-loading cannot find on its own (see
    Get-BsnHelpMirrorModule), and records the module instances on the
    session. Each module is handled once per session: a module that
    cannot be imported is recorded as well, so a broken module does not
    cost an import attempt on every lookup. Its commands are then simply
    not found in the help session, and Get-BsnHelp falls back to looking
    them up in the caller's session.

    The process environment is snapshoted around the imports and restored
    afterwards (see Restore-BsnProcessEnvironment): this loads the
    caller's modules a second time, behind the caller's back, and a module
    that edits an environment variable at import time must not get to do
    that twice.

.PARAMETER Session
    The help session.

.PARAMETER Modules
    The module instances (from Get-BsnHelpMirrorModule) the session may
    have to import.

.EXAMPLE
    Import-BsnHelpSessionModule -Session $session -Modules @(Get-BsnHelpMirrorModule)

.NOTES
    Part of Bsn.Core.
#>
function Import-BsnHelpSessionModule {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Session,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$Modules
    )

    $modulesToImport = [System.Collections.Generic.List[object]]::new()
    foreach ($module in $Modules) {
        $alreadyHandled = $false
        foreach ($handledModule in $Session.Modules) {
            if (Test-BsnSameModuleInstance -Left $module -Right $handledModule) {
                $alreadyHandled = $true
                break
            }
        }

        if (-not $alreadyHandled) {
            $modulesToImport.Add($module)
        }
    }

    if ($modulesToImport.Count -eq 0) {
        return
    }

    $powerShell = $Session.PowerShell
    $environmentBefore = [System.Environment]::GetEnvironmentVariables()
    try {
        foreach ($module in $modulesToImport) {
            $powerShell.Commands.Clear()
            $powerShell.Streams.ClearStreams()
            $null = $powerShell.AddCommand('Import-Module').AddParameter('Name', $module.Path).AddParameter('DisableNameChecking').AddParameter('ErrorAction', 'Stop')
            try {
                $null = $powerShell.Invoke()
                Write-Verbose -Message ("Made the module '{0}' available in the help session for '{1}'." -f $module.Name, $Session.UICulture)
            }
            catch {
                $innerException = $_.Exception.InnerException
                $reason = if ($innerException) { $innerException.Message } else { $_.Exception.Message }
                Write-Verbose -Message ("The module '{0}' could not be loaded in the help session for '{1}': {2}" -f $module.Name, $Session.UICulture, $reason)
            }
            finally {
                $powerShell.Streams.ClearStreams()
            }

            $Session.Modules.Add($module)
        }
    }
    finally {
        $powerShell.Commands.Clear()
        Restore-BsnProcessEnvironment -Snapshot $environmentBefore
    }
}
