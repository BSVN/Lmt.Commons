<#
.SYNOPSIS
    Creates an isolated help session for one UI culture.

.DESCRIPTION
    A help session is a runspace of its own in the same process, with only
    the core cmdlets loaded, wrapped in a System.Management.Automation.PowerShell
    instance so commands can be run in it one call at a time. It starts
    empty: no help was looked up in it, and every command in it still
    resolves its help file from scratch.

    The session imports Bsn.Core's worker module (Private/Bsn.Core.HelpWorker.psm1),
    which is the only piece of this module that runs inside it. The file
    is not a nested module of Bsn.Core on purpose: loading it into the
    caller's session would export its function there.

.PARAMETER UICulture
    The UI culture the session serves. Stored on the session for
    diagnostics; the culture itself is applied per lookup, by the worker.

.EXAMPLE
    $session = New-BsnHelpSession -UICulture 'nl-NL'

.NOTES
    Part of Bsn.Core.
#>
function New-BsnHelpSession {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates an in-process help session; nothing outside the process changes that -WhatIf could preview.')]
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [System.Globalization.CultureInfo]$UICulture
    )

    $initialSessionState = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2()
    $runspace = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace($initialSessionState)
    try {
        $runspace.Open()
        $powerShell = [System.Management.Automation.PowerShell]::Create()
        $powerShell.Runspace = $runspace
        try {
            $powerShell.Commands.Clear()
            $null = $powerShell.AddCommand('Import-Module').AddParameter('Name', $script:HelpWorkerPath).AddParameter('ErrorAction', 'Stop')
            $null = $powerShell.Invoke()
        }
        catch {
            $powerShell.Dispose()
            $innerException = $_.Exception.InnerException
            $message = if ($innerException) { $innerException.Message } else { $_.Exception.Message }
            throw ("The help session for UI culture '{0}' could not load its worker module '{1}': {2}" -f $UICulture.Name, $script:HelpWorkerPath, $message)
        }
    }
    catch {
        $runspace.Dispose()
        throw
    }

    $powerShell.Commands.Clear()

    return [pscustomobject]@{
        UICulture  = $UICulture.Name
        Runspace   = $runspace
        PowerShell = $powerShell
        Modules    = [System.Collections.Generic.List[object]]::new()
        # The help-only copies of modules the session imported
        # (Import-BsnHelpXmlCopy).
        XmlCopies  = [System.Collections.Generic.List[object]]::new()
        Location   = $null
    }
}
