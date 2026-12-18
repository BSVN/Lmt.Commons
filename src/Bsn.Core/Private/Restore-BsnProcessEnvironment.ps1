<#
.SYNOPSIS
    Restores the process environment variables to the state of a snapshot.

.DESCRIPTION
    Importing a module can change environment variables, and environment
    variables belong to the process: a change made while a help session
    loads a copy of the caller's modules would also hit the caller.
    Restore-BsnProcessEnvironment puts every variable back to the value it
    had in the snapshot and removes the variables added since.

.PARAMETER Snapshot
    The result of [System.Environment]::GetEnvironmentVariables() taken
    before the change that has to be undone.

.EXAMPLE
    $snapshot = [System.Environment]::GetEnvironmentVariables()
    try { Import-Module $path } finally { Restore-BsnProcessEnvironment -Snapshot $snapshot }

.NOTES
    Part of Bsn.Core.
#>
function Restore-BsnProcessEnvironment {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]$Snapshot
    )

    $current = [System.Environment]::GetEnvironmentVariables()
    foreach ($name in $Snapshot.Keys) {
        if ([string]$current[$name] -ne [string]$Snapshot[$name]) {
            [System.Environment]::SetEnvironmentVariable([string]$name, [string]$Snapshot[$name])
        }
    }

    foreach ($name in @($current.Keys)) {
        if (-not $Snapshot.Contains($name)) {
            [System.Environment]::SetEnvironmentVariable([string]$name, $null)
        }
    }
}
