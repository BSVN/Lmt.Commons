<#
.SYNOPSIS
    Gets the prose of a help object: its synopsis and its description.

.DESCRIPTION
    Whether help reads right to left is decided on its prose, not on
    everything a help window shows (Test-BsnHelpTextRightToLeft): the
    full help of a command is mostly code - the syntax block, the
    parameter names, the examples - and code is Latin whatever language
    the help is written in. The window of Suspend-Computer in fa-IR
    holds 1193 Persian letters against 1733 Latin ones (measured), while
    its synopsis and its description are Persian.

    Command help carries the synopsis as a string and the description
    as objects with a Text property each; an about topic comes as one
    object for the whole text, with its short description as the
    synopsis. What exists of the two is joined with a space; an object
    with neither answers an empty string.

.PARAMETER HelpObject
    One help object, as Get-Help answers it.

.EXAMPLE
    $prose = Get-BsnHelpProseText -HelpObject (Get-Help -Name 'Get-ChildItem')

.NOTES
    Part of Bsn.Core.
#>
function Get-BsnHelpProseText {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        $HelpObject
    )

    $parts = New-Object System.Collections.Generic.List[string]
    foreach ($propertyName in 'Synopsis', 'Description') {
        $property = $HelpObject.PSObject.Properties[$propertyName]
        if ($null -eq $property -or $null -eq $property.Value) {
            continue
        }
        foreach ($item in @($property.Value)) {
            if ($item -is [string]) {
                $parts.Add($item)
                continue
            }
            $text = $item.PSObject.Properties['Text']
            if ($null -ne $text -and $null -ne $text.Value) {
                $parts.Add([string]$text.Value)
            }
        }
    }
    return ($parts -join ' ')
}
