<#
.SYNOPSIS
    Removes a folder tree, and retries a few times when a file in it is still open.

.DESCRIPTION
    Used for the help-only copies of modules in the temp folder
    (New-BsnHelpXmlCopy). A file that was just written can be open for a
    moment elsewhere (an antivirus scan, the search indexer): the first
    attempt then fails with a sharing violation, and a later one works.
    What stays after the attempts is left behind rather than reported:
    the temp folder is the operating system's to clean.

.PARAMETER Path
    The folder to remove.

.EXAMPLE
    Remove-BsnHelpCopyDirectory -Path $copy.Root

    Nothing. The folder is gone, or it could not be removed.

.NOTES
    Part of Bsn.Core.
#>
function Remove-BsnHelpCopyDirectory {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Removes temp copies that this module created, or that no running process can use anymore; a failure is not reported on purpose.')]
    [CmdletBinding()]
    [OutputType([void])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    for ($attempt = 1; $attempt -le 5 -and (Test-Path -LiteralPath $Path); $attempt++) {
        if ($attempt -gt 1) {
            Start-Sleep -Milliseconds 100
        }
        Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction SilentlyContinue
    }
}
