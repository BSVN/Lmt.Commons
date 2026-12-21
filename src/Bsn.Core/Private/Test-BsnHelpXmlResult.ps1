<#
.SYNOPSIS
    Tests whether a help object is the XML help of a culture folder.

.DESCRIPTION
    The engine marks what it found on the help object (measured on
    Windows PowerShell 5.1 and PowerShell 7):

    - XML help of a culture folder: the type names start with
      'MamlCommandHelpInfo#', the file and the command following;
    - comment-based help: 'MamlCommandHelpInfo', without a file;
    - no help at all: 'ExtendedCmdletHelpInfo' - the bare syntax of the
      command.

    A help session that holds the help-only copy of a module
    (Import-BsnHelpXmlCopy) can only come back with the first or the
    last for a command of that module: there is no comment-based help
    left. The last is what Get-Help gives a command without any help,
    which is not what the lookup is for: Get-BsnHelp falls back to the
    caller's session for it, where the comment-based help of the command
    is. So the caller keeps exactly the objects that are XML help.

.PARAMETER HelpObject
    One object a help session returned.

.EXAMPLE
    Test-BsnHelpXmlResult -HelpObject $helpObject

    $true when the object is XML help of a culture folder.

.NOTES
    Part of Bsn.Core.
#>
function Test-BsnHelpXmlResult {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [object]$HelpObject
    )

    if ($null -eq $HelpObject) {
        return $false
    }

    foreach ($typeName in $HelpObject.PSObject.TypeNames) {
        if ($typeName -like 'MamlCommandHelpInfo#*') {
            return $true
        }
    }

    return $false
}
