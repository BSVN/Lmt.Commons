<#
.SYNOPSIS
    Translates the parameters bound to Get-BsnHelp into arguments for the native Get-Help.

.DESCRIPTION
    Every parameter Get-BsnHelp declares is forwarded under the same name,
    except -UICulture, which only Get-BsnHelp understands. The common
    parameters are not forwarded: the native cmdlet takes -ErrorAction,
    -WarningAction and the like from the caller's preference variables
    itself. Switch parameters become Booleans, so the result can be
    splatted onto the native call from inside a help session, where no
    pipeline binds a switch.

.PARAMETER BoundParameters
    The $PSBoundParameters dictionary of a Get-BsnHelp call.

.PARAMETER DeclaredParameter
    The names of the parameters Get-BsnHelp declares, which keeps the
    common parameters out without maintaining a list of them.

.EXAMPLE
    Get-BsnHelpNativeParameter -BoundParameters @{ Name = 'Get-ChildItem'; Full = [switch]$true } -DeclaredParameter 'Name', 'Full'

    Returns @{ Name = 'Get-ChildItem'; Full = $true }.

.NOTES
    Part of Bsn.Core.
#>
function Get-BsnHelpNativeParameter {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]$BoundParameters,

        [Parameter(Mandatory = $true)]
        [string[]]$DeclaredParameter
    )

    # Read through .Keys and the indexer, not through ContainsKey(): a
    # restricted language mode lets this module do the former and forbids
    # method calls on the generic dictionary that $PSBoundParameters is.
    $nativeArguments = @{}
    foreach ($parameterName in $BoundParameters.Keys) {
        if ($parameterName -eq 'UICulture' -or $DeclaredParameter -notcontains $parameterName) {
            continue
        }

        $value = $BoundParameters[$parameterName]
        if ($value -is [System.Management.Automation.SwitchParameter]) {
            $value = $value.IsPresent
        }
        $nativeArguments[$parameterName] = $value
    }

    return $nativeArguments
}
