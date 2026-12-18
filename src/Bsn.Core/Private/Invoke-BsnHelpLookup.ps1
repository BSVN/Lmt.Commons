<#
.SYNOPSIS
    Runs one culture-specific help lookup in the isolated help session of a UI culture.

.DESCRIPTION
    Gets the help session for the culture (Get-BsnHelpSession), runs the
    worker of the session (Invoke-BsnHelpQuery) with the arguments of the
    native Get-Help, and hands what the lookup produced back to the
    calling cmdlet:
    - the help objects are output, one by one, and Get-BsnHelp passes
      them on to the caller;
    - errors, warnings, verbose, debug and information records are written
      through the cmdlet, so its -ErrorAction, -WarningAction and -Verbose
      apply to them exactly as they would for a native Get-Help call;
    - an exception that terminated the lookup in the session is raised
      again in the caller's session as a terminating error.

    The function outputs nothing when the help session cannot see the
    name at all: a function that exists only in the caller's session, for
    example, or a module that could not be loaded into the session.
    Get-BsnHelp then looks the name up in the caller's own session, which
    is also the right language for those: help that exists only in a
    session is comment-based help, and comment-based help has one
    language.

    A session that fails with an infrastructure error (a faulted or closed
    runspace) is discarded before the error is raised, so the next lookup
    builds a fresh one instead of failing for the rest of the session.

    The fallback is a second native lookup, so a name that is not found
    anywhere costs twice what Get-Help spends on it (on a system with many
    modules, Get-Help searches them all for an unknown name). It cannot be
    skipped up front: whether only the caller's session knows a name is
    exactly what that lookup finds out.

.PARAMETER Cmdlet
    The $PSCmdlet of the calling Get-BsnHelp, for the streams. The help
    objects do not go through it: see the note at the end of the function.

.PARAMETER UICulture
    The culture to resolve the help content in.

.PARAMETER Arguments
    The arguments for the native Get-Help.

.PARAMETER Session
    A help session to run the lookup in, instead of the one for -UICulture
    (Get-BsnHelpSession). Not used by production code.

.PARAMETER CommandName
    The name of the worker command inside -Session, instead of the module's
    own worker. Not used by production code.

.EXAMPLE
    $helpObjects = @(Invoke-BsnHelpLookup -Cmdlet $PSCmdlet -UICulture 'nl-NL' -Arguments @{ Name = 'Get-ChildItem' })

.NOTES
    Part of Bsn.Core.
#>
function Invoke-BsnHelpLookup {
    [CmdletBinding()]
    [OutputType('System.Management.Automation.PSObject')]
    param(
        [Parameter(Mandatory = $true)]
        [System.Management.Automation.PSCmdlet]$Cmdlet,

        [Parameter(Mandatory = $true)]
        [System.Globalization.CultureInfo]$UICulture,

        [Parameter(Mandatory = $true)]
        [hashtable]$Arguments,

        [Parameter()]
        [pscustomobject]$Session,

        [Parameter()]
        [string]$CommandName
    )

    # -Session and -CommandName exist for the tests (they hand in a session
    # they control); production code passes neither and gets the real help
    # session and the real worker command of the module.
    if (-not $Session) {
        $Session = Get-BsnHelpSession -UICulture $UICulture
    }
    $workerCommand = if ($CommandName) { $CommandName } else { $script:HelpWorkerCommand }

    $powerShell = $Session.PowerShell
    $powerShell.Commands.Clear()
    $powerShell.Streams.ClearStreams()
    $null = $powerShell.AddCommand($workerCommand).AddParameter('UICulture', $UICulture).AddParameter('Arguments', $Arguments)
    if ($VerbosePreference -eq 'Continue') {
        $null = $powerShell.AddParameter('Verbose', $true)
    }

    try {
        $results = @($powerShell.Invoke())
    }
    catch {
        # Not a failed lookup (that comes back as an error record): the
        # session itself is unusable. Throw it away and say what happened.
        Close-BsnHelpSession -Session $session
        $exception = [System.Management.Automation.RuntimeException]::new(
            ("The help session for UI culture '{0}' failed while looking up help for '{1}': {2}" -f $UICulture.Name, $Arguments['Name'], $_.Exception.Message)
        )
        $errorRecord = [System.Management.Automation.ErrorRecord]::new($exception, 'BsnHelpSessionFailed', 'OperationStopped', $UICulture)
        $Cmdlet.ThrowTerminatingError($errorRecord)
    }

    $powerShell.Commands.Clear()

    if ($results.Count -eq 0) {
        # Not found in the session, and not an error to report either: the
        # caller's own lookup reports whatever there is to report. Nothing
        # is output, which is how the caller tells this case apart.
        $powerShell.Streams.ClearStreams()
        return
    }

    foreach ($errorRecord in $powerShell.Streams.Error) {
        $Cmdlet.WriteError($errorRecord)
    }
    foreach ($warningRecord in $powerShell.Streams.Warning) {
        $Cmdlet.WriteWarning($warningRecord.Message)
    }
    foreach ($verboseRecord in $powerShell.Streams.Verbose) {
        $Cmdlet.WriteVerbose($verboseRecord.Message)
    }
    foreach ($debugRecord in $powerShell.Streams.Debug) {
        $Cmdlet.WriteDebug($debugRecord.Message)
    }
    foreach ($informationRecord in $powerShell.Streams.Information) {
        $Cmdlet.WriteInformation($informationRecord)
    }
    $powerShell.Streams.ClearStreams()

    # The help objects go into the output of this function, NOT through
    # $Cmdlet.WriteObject. Measured on both editions: WriteObject strips the
    # instance members from a help object that wraps a string or a string
    # array and comes from another runspace - about topics and the syntax
    # help of a script are such objects - whether or not it is told to
    # enumerate. The natural output keeps them. The text rendered either
    # way; Name, Synopsis and the like were what got lost.
    foreach ($result in $results) {
        $result
    }
}
