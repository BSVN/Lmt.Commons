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

.PARAMETER PreferXmlHelp
    Prefers the XML help of a culture folder over the comment-based help
    of the command, for a command of a module that ships both: the
    session then gets the help-only copy of that module, in front of its
    comment-based help (Import-BsnHelpXmlCopy), for the instance of the
    module the caller resolves the command to. What the session returns
    for the command is then kept only when it is XML help: the session
    has no comment-based help of the command left to fall back on, and
    bare syntax is not what the lookup was for, so nothing is output for
    it and the caller's session shows its comment-based help.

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
        [string]$CommandName,

        [Parameter()]
        [switch]$PreferXmlHelp
    )

    # -Session and -CommandName exist for the tests (they hand in a session
    # they control); production code passes neither and gets the real help
    # session and the real worker command of the module.
    if (-not $Session) {
        $Session = Get-BsnHelpSession -UICulture $UICulture
    }
    $workerCommand = if ($CommandName) { $CommandName } else { $script:HelpWorkerCommand }

    $powerShell = $Session.PowerShell
    $copy = $null
    $commandName = [string]$Arguments['Name']
    if ($PreferXmlHelp -and $commandName -and $commandName -notmatch '[\*\?\[\]]') {
        # The instance of the command that the caller's own Get-Help uses:
        # what command resolution answers in the caller, here and now.
        # With two instances of a module loaded (Import-Module of a second
        # folder of a module adds one and replaces none) that is the one
        # loaded last. Get-Module does not tell: it lists modules in the
        # order of their paths, not of their loading (measured on both
        # editions and on Linux).
        # Command discovery is asked only while a loaded module exports
        # the name. For a name that nothing loaded exports, it loads the
        # module of a module path into the caller - with -ListImported
        # too (measured on both editions and on Linux) - and Get-BsnHelp
        # never imports a module into the caller's session. Then there is
        # no instance of the caller's, and the one the session loads from
        # the module path is what the caller's Get-Help would load.
        $callerWinnerPath = ''
        $exporters = @(Get-Module | Where-Object -FilterScript { $_.ExportedCommands.ContainsKey($commandName) })
        if ($exporters.Count -gt 0) {
            $callerCommand = Get-Command -Name $commandName -ListImported -ErrorAction SilentlyContinue | Select-Object -First 1
            $moduleProperty = if ($callerCommand) { $callerCommand.PSObject.Properties['Module'] } else { $null }
            if ($moduleProperty -and $moduleProperty.Value -and $moduleProperty.Value.Path) {
                $callerWinnerPath = [string]$moduleProperty.Value.Path
            }
        }

        # The session loads the module of a name that is on the module
        # path (Get-Command in the session's global scope: from inside the
        # worker's module scope, command discovery answers a name that two
        # modules export with one command only), and then resolves the
        # name as the caller does: when another instance answers there,
        # the caller's instance is imported again, which makes it answer
        # (the import that comes last wins). The import runs in a snapshot
        # of the process environment, as the mirror imports do.
        $resolveScript = @'
$command = Get-Command -Name '__NAME__' -ErrorAction SilentlyContinue | Select-Object -First 1
$winner = ''
if ($command -and $command.Module) { $winner = [string]$command.Module.Path }
if ('__CALLER__' -and $winner -ne '__CALLER__') {
    try {
        Import-Module -Name '__CALLER__' -Force -ErrorAction Stop -WarningAction SilentlyContinue | Out-Null
        $winner = '__CALLER__'
    }
    catch { }
}
$winner
'@
        $resolveScript = $resolveScript.Replace('__NAME__', $commandName.Replace("'", "''")).Replace('__CALLER__', $callerWinnerPath.Replace("'", "''"))
        $environmentBefore = [System.Environment]::GetEnvironmentVariables()
        $powerShell.Commands.Clear()
        $powerShell.Streams.ClearStreams()
        $null = $powerShell.AddScript($resolveScript)
        try {
            $sessionWinnerPath = [string](@($powerShell.Invoke()) | Select-Object -First 1)
        }
        catch {
            Close-BsnHelpSession -Session $Session
            $exception = [System.Management.Automation.RuntimeException]::new(
                ("The help session for UI culture '{0}' failed while looking for the module of '{1}': {2}" -f $UICulture.Name, $commandName, $_.Exception.Message)
            )
            $errorRecord = [System.Management.Automation.ErrorRecord]::new($exception, 'BsnHelpSessionFailed', 'OperationStopped', $UICulture)
            $Cmdlet.ThrowTerminatingError($errorRecord)
        }
        finally {
            Restore-BsnProcessEnvironment -Snapshot $environmentBefore
        }
        $powerShell.Commands.Clear()
        $powerShell.Streams.ClearStreams()

        # What the session knows about the modules that export the name
        # (Get-BsnHelpCommandModule in the worker).
        $commandModules = @()
        $powerShell.Commands.Clear()
        $powerShell.Streams.ClearStreams()
        $null = $powerShell.AddCommand($script:HelpWorkerModuleCommand).AddParameter('Name', $commandName)
        try {
            $commandModules = @($powerShell.Invoke())
        }
        catch {
            Close-BsnHelpSession -Session $Session
            $exception = [System.Management.Automation.RuntimeException]::new(
                ("The help session for UI culture '{0}' failed while looking for the module of '{1}': {2}" -f $UICulture.Name, $commandName, $_.Exception.Message)
            )
            $errorRecord = [System.Management.Automation.ErrorRecord]::new($exception, 'BsnHelpSessionFailed', 'OperationStopped', $UICulture)
            $Cmdlet.ThrowTerminatingError($errorRecord)
        }
        $powerShell.Commands.Clear()
        $powerShell.Streams.ClearStreams()

        if ($commandModules.Count -gt 0) {
            # The instance whose help is shown: the one the caller resolves
            # the command to. A module the caller has not loaded is the one
            # the session loaded from the module path, which is what the
            # caller's Get-Help would load.
            $wantedPath = if ($callerWinnerPath) { $callerWinnerPath } else { $sessionWinnerPath }
            $copy = Import-BsnHelpXmlCopy -Session $Session -CommandModules $commandModules -ModulePath $wantedPath -ResolvesTo $sessionWinnerPath
        }
    }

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
        Close-BsnHelpSession -Session $Session
        $exception = [System.Management.Automation.RuntimeException]::new(
            ("The help session for UI culture '{0}' failed while looking up help for '{1}': {2}" -f $UICulture.Name, $Arguments['Name'], $_.Exception.Message)
        )
        $errorRecord = [System.Management.Automation.ErrorRecord]::new($exception, 'BsnHelpSessionFailed', 'OperationStopped', $UICulture)
        $Cmdlet.ThrowTerminatingError($errorRecord)
    }

    $powerShell.Commands.Clear()

    if ($copy) {
        # Only XML help comes out of a session that holds the help-only
        # copy: bare syntax means the culture chain has no XML help for
        # the command, and the caller's session has its comment-based
        # help (Test-BsnHelpXmlResult).
        $results = @($results | Where-Object -FilterScript { Test-BsnHelpXmlResult -HelpObject $_ })
    }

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
