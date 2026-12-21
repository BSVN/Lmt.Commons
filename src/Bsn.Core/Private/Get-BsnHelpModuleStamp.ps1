<#
.SYNOPSIS
    Gets a stamp of the files of a module folder: when they were last written.

.DESCRIPTION
    A help-only copy of a module (New-BsnHelpXmlCopy) is made from the
    files on disk, once, and shared by the help sessions. The copy has to
    be made again when the module changes on disk: a developer edits a
    help file or a function and imports the module again, or a module is
    updated under the same path. The caller's session has no module
    instance to compare by (the lookup does not load the module there),
    so the files themselves are the clock: the latest write time of any
    file under the module folder, without its tests and build outputs.

.PARAMETER ModuleBase
    The folder of the module.

.EXAMPLE
    Get-BsnHelpModuleStamp -ModuleBase src\Bsn.SystemManagement

    The latest write time of the files of the folder, in ticks, or an
    empty string when the folder does not exist.

.NOTES
    Part of Bsn.Core.
#>
function Get-BsnHelpModuleStamp {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ModuleBase
    )

    if (-not (Test-Path -LiteralPath $ModuleBase -PathType Container)) {
        return ''
    }

    $newest = Get-ChildItem -LiteralPath $ModuleBase -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -notmatch '[\\/](tests|obj)[\\/]' } |
        Sort-Object -Property LastWriteTimeUtc -Descending |
        Select-Object -First 1
    if (-not $newest) {
        return '0'
    }

    return ([string]$newest.LastWriteTimeUtc.Ticks + '|' + $newest.FullName)
}
