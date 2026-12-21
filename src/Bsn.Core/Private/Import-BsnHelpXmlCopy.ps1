<#
.SYNOPSIS
    Makes the XML help of a module available in a help session, in front of its comment-based help.

.DESCRIPTION
    The engine gives the comment-based help of a command precedence over
    the XML help of a culture folder, and it finds that comment help
    through the file the command was defined in. So the session gets a
    second copy of the module, loaded from a file without the comment
    blocks (New-BsnHelpXmlCopy): imported after the module itself, its
    commands are the ones the name resolves to, and Get-Help falls through
    to the XML help of the culture folder for them.

    The session has loaded the module itself by now: it mirrors the
    modules the caller loaded (Import-BsnHelpSessionModule). So its
    assemblies are loaded from their own folder, and the copy reuses the
    ones already loaded (the Bsn.* loaders reuse an interop assembly of
    the same version): nothing keeps a file of the copy open, and the copy
    can go when the sessions go. The copy is imported through its root
    module file, not its manifest: the manifest would make the fresh
    session resolve the RequiredModules of the module on the module path,
    which a source checkout is not on.

    Which module: the one -ModulePath names, the instance of the module
    the caller resolves the command to (Invoke-BsnHelpLookup finds it).
    A second folder holding a module of the same name gives a second
    instance of it, and the two may differ in their help files: a copy of
    another instance would show the help of a module the caller's Get-Help
    does not use. A command without comment-based help needs no copy (the
    engine finds the XML help of the module on its own), unless a copy of
    the module exists for another command of it: then that copy is what
    the session must resolve the name to, and it carries the culture
    folders too. A module without an XML help file in any culture folder
    is left alone: a copy of it would have nothing to show but bare
    syntax.

    The session has to resolve the name to the copy, not to the module it
    was made of: the import that comes last wins. So the copy is imported
    again whenever the session resolves the name to anything else
    (-ResolvesTo says what it resolves it to now), which happens after the
    session mirrored another instance of the module behind the copy's
    back.

    A copy is identified by the root module file of the module and by
    the stamp of the module folder (Get-BsnHelpModuleStamp). When the
    folder changes, the copy is replaced, and a session that still holds
    the old one is stale (Test-BsnHelpSessionStale) and is rebuilt.

    When the copy cannot be imported into the session, the lookup goes on
    without it: the session then shows the comment-based help, which is
    what Get-BsnHelp showed before. The session remembers the failure, so
    a broken copy does not cost an import attempt on every lookup.

.PARAMETER Session
    The help session.

.PARAMETER CommandModules
    What the session reported about the modules the name resolves to
    (Get-BsnHelpCommandModule in the worker).

.PARAMETER ModulePath
    The path of the root module file of the instance whose help is shown.

.PARAMETER ResolvesTo
    The path of the root module file of what the session resolves the
    name to now: a module of the caller, or the copy of one.

.EXAMPLE
    Import-BsnHelpXmlCopy -Session $session -CommandModules $commandModules -ModulePath $wantedPath -ResolvesTo $sessionWinnerPath

    The copy of the module, with its path, when the session resolves the
    name to it; nothing when the lookup needs no copy or the copy could
    not be loaded.

.NOTES
    Part of Bsn.Core.
#>
function Import-BsnHelpXmlCopy {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes what a help session of this module resolves a name to; nothing outside the process changes that -WhatIf could preview.')]
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Session,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$CommandModules,

        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$ModulePath,

        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$ResolvesTo
    )

    $target = $CommandModules | Where-Object -FilterScript { $_.RootModulePath -eq $ModulePath } | Select-Object -First 1
    if (-not $target -or -not $target.HasXmlHelp) {
        return $null
    }

    $copy = $null
    $recorded = @()
    foreach ($knownCopy in @($script:XmlCopies)) {
        if ($knownCopy.Key -ne $target.RootModulePath) {
            continue
        }

        $stamp = Get-BsnHelpModuleStamp -ModuleBase $target.ModuleBase
        if ($knownCopy.Stamp -eq $stamp) {
            $copy = $knownCopy
        }
        else {
            Write-Verbose -Message ("The folder of '{0}' changed since its help-only copy was made; making a new copy." -f $target.ModuleName)
            Remove-BsnHelpXmlCopy -Copy $knownCopy
        }
    }

    if ((-not $copy) -and $target.HasCommentHelp) {
        Remove-BsnHelpXmlCopy
        $path = New-BsnHelpXmlCopy -ModuleName $target.ModuleName -ModuleBase $target.ModuleBase -RootModulePath $target.RootModulePath
        $copy = [pscustomobject]@{
            Key   = $target.RootModulePath
            Stamp = Get-BsnHelpModuleStamp -ModuleBase $target.ModuleBase
            Path  = $path
            Root  = Split-Path -Parent -Path (Split-Path -Parent -Path $path)
        }
        # An array, not a list: the loader keeps to what a restricted
        # language mode allows.
        $script:XmlCopies = @($script:XmlCopies) + $copy
    }

    if (-not $copy) {
        return $null
    }

    # Sessions that tests build by hand may not know of copies; one that
    # does remembers the copy by object (by plain reference: see
    # Test-BsnHelpSessionStale), so a replaced copy shows.
    $sessionCopies = $Session.PSObject.Properties['XmlCopies']
    if ($sessionCopies) {
        $recorded = @($sessionCopies.Value | Where-Object -FilterScript { [object]::ReferenceEquals($_.Copy, $copy) })
        if ($recorded.Count -eq 1 -and -not $recorded[0].Imported) {
            # It could not be loaded before: not tried again in this session.
            return $null
        }
    }

    $imported = $true
    if ($ResolvesTo -ne $copy.Path) {
        $imported = $false
        $powerShell = $Session.PowerShell
        $environmentBefore = [System.Environment]::GetEnvironmentVariables()
        try {
            # What the module needs from next to it - Bsn.Common, through a
            # `using module` line of its function files - sits in the folder
            # of the module. The copy is elsewhere, so that folder goes on
            # the module path for the import; the snapshot puts everything
            # back afterwards, as for the mirror imports. -Force, because the
            # copy may be loaded already and has to be the last import.
            $moduleFolder = Split-Path -Parent -Path $copy.Key
            if (Test-Path -LiteralPath $moduleFolder -PathType Container) {
                $env:PSModulePath = $moduleFolder + [System.IO.Path]::PathSeparator + $env:PSModulePath
            }

            $powerShell.Commands.Clear()
            $powerShell.Streams.ClearStreams()
            $null = $powerShell.AddCommand('Import-Module').AddParameter('Name', $copy.Path).AddParameter('Force').AddParameter('DisableNameChecking').AddParameter('ErrorAction', 'Stop')
            try {
                $null = $powerShell.Invoke()
                $imported = $true
                Write-Verbose -Message ("The help session for '{0}' now shows the XML help of '{1}' before its comment-based help." -f $Session.UICulture, $copy.Key)
            }
            catch {
                $innerException = $_.Exception.InnerException
                $reason = if ($innerException) { $innerException.Message } else { $_.Exception.Message }
                Write-Verbose -Message ("The help-only copy of '{0}' could not be loaded in the help session for '{1}': {2}" -f $copy.Path, $Session.UICulture, $reason)
            }
            finally {
                $powerShell.Commands.Clear()
                $powerShell.Streams.ClearStreams()
            }
        }
        finally {
            Restore-BsnProcessEnvironment -Snapshot $environmentBefore
        }

        if ($sessionCopies) {
            if ($recorded.Count -eq 1) {
                $recorded[0].Imported = $imported
            }
            else {
                $sessionCopies.Value.Add([pscustomobject]@{ Copy = $copy; Imported = $imported })
            }
        }
    }
    elseif ($sessionCopies -and $recorded.Count -eq 0) {
        # Resolves to the copy without a record of it: a session built by
        # hand that imported it itself. Recorded now, so a replaced copy
        # shows.
        $sessionCopies.Value.Add([pscustomobject]@{ Copy = $copy; Imported = $true })
    }

    if ($imported) {
        return $copy
    }
    return $null
}
