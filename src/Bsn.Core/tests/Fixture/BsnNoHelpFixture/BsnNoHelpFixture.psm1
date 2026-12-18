# Test fixture for Get-BsnHelp (Bsn.Core tests). Never published.
# Deliberately without any help: no comment-based help, no XML help file.

function Get-BsnNoHelpFixtureThing {
    [CmdletBinding()]
    param(
        [string]$Name,

        [int]$Count
    )

    '{0} x {1}' -f $Name, $Count
}

Export-ModuleMember -Function 'Get-BsnNoHelpFixtureThing'
