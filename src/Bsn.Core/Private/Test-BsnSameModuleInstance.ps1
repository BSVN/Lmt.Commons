<#
.SYNOPSIS
    Tests whether two values are the same module instance.

.DESCRIPTION
    PowerShell hands module objects out wrapped in a PSObject, so a plain
    reference comparison can report two different wrappers for one module.
    This compares the wrapped objects themselves. A re-import of a module
    with Import-Module -Force creates a new instance with the same path,
    which is exactly the case the callers need to tell apart.

.PARAMETER Left
    The first module.

.PARAMETER Right
    The second module.

.EXAMPLE
    Test-BsnSameModuleInstance -Left (Get-Module Bsn.Core) -Right $trackedModule

.NOTES
    Part of Bsn.Core.
#>
function Test-BsnSameModuleInstance {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [object]$Left,

        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [object]$Right
    )

    if ($null -eq $Left -or $null -eq $Right) {
        return $false
    }

    return [object]::ReferenceEquals($Left.PSObject.BaseObject, $Right.PSObject.BaseObject)
}
