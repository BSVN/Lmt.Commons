<#
.SYNOPSIS
    Removes help-only copies of modules from the temp folder.

.DESCRIPTION
    The copies of New-BsnHelpXmlCopy are shared by the help sessions and
    outlive a single one. Three things remove them:

    - a copy of a module whose folder changed (Import-BsnHelpXmlCopy
      makes a new one): -Copy;
    - every copy, when Bsn.Core is removed and with it every help
      session that could use one (Close-BsnHelpSession): -All;
    - copies nobody owns anymore, when a new copy is about to be made
      (the default, run by Import-BsnHelpXmlCopy): a copy of this process
      whose module folder is gone, and every copy of a process that is
      not running anymore. The name of a copy folder carries the id of
      the process that made it (New-BsnHelpXmlCopy). A process that ends
      without removing the module - most do - leaves its copies behind
      otherwise, and PowerShell.Exiting does not fire in a host that
      runs a script or a command (measured: -File and -Command on
      PowerShell 7). A live owner is never touched: its process id
      exists. The id of a process that ended can be used by another
      process, which only keeps a copy around a little longer.

    A copy that cannot be removed is left behind rather than reported:
    the temp folder is the operating system's to clean. A file that was
    just written can be open for a moment (an antivirus scan, the search
    indexer), so a sharing violation on the first attempt is retried a
    few times before the copy counts as left behind.

.PARAMETER Copy
    The copy to remove (an entry of $script:XmlCopies).

.PARAMETER All
    Removes every copy of this process.

.EXAMPLE
    Remove-BsnHelpXmlCopy

    Removes the copies nobody owns anymore.

.NOTES
    Part of Bsn.Core.
#>
function Remove-BsnHelpXmlCopy {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Removes temp copies of modules that this module created, or that no running process can use anymore.')]
    [CmdletBinding()]
    param(
        [Parameter()]
        [pscustomobject]$Copy,

        [switch]$All
    )

    if ($Copy) {
        # By plain reference: .PSObject.BaseObject of a [pscustomobject] is
        # no identity (it answers the same for two different objects, on
        # both editions).
        $held = @($script:XmlCopies | Where-Object -FilterScript { [object]::ReferenceEquals($_, $Copy) })
        if ($held.Count -eq 0) {
            return
        }

        Remove-BsnHelpCopyDirectory -Path $Copy.Root
        $script:XmlCopies = @($script:XmlCopies | Where-Object -FilterScript { -not ([object]::ReferenceEquals($_, $Copy)) })
        return
    }

    if ($All) {
        foreach ($knownCopy in @($script:XmlCopies)) {
            Remove-BsnHelpXmlCopy -Copy $knownCopy
        }
        return
    }

    foreach ($knownCopy in @($script:XmlCopies)) {
        if (-not (Test-Path -LiteralPath $knownCopy.Key -PathType Leaf)) {
            Remove-BsnHelpXmlCopy -Copy $knownCopy
        }
    }

    # Copies of processes that are not running anymore. The folder names
    # carry the id of the process that made them.
    $running = @(Get-Process -ErrorAction SilentlyContinue | ForEach-Object -Process { $_.Id })
    foreach ($stale in @(Get-ChildItem -LiteralPath ([System.IO.Path]::GetTempPath()) -Directory -Filter 'Bsn.Core-HelpCopy-*' -ErrorAction SilentlyContinue)) {
        if ($stale.Name -notmatch '^Bsn\.Core-HelpCopy-(\d+)-') {
            continue
        }
        if ($running -contains [int]$Matches[1]) {
            continue
        }
        Write-Verbose -Message ("Removing the help-only copy of an ended process: {0}" -f $stale.FullName)
        Remove-BsnHelpCopyDirectory -Path $stale.FullName
    }
}
