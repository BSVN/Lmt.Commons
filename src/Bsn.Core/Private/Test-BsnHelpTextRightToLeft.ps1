<#
.SYNOPSIS
    Tells whether a text reads right to left, from the script it is written in.

.DESCRIPTION
    Help in Arabic script - Persian, Arabic, Urdu - or in Hebrew reads right
    to left, and the window Get-BsnHelp opens for it lays such lines out
    that way (Show-BsnHelpWindow). This says which texts those are.

    By default a text reads right to left when it holds more words of a
    right-to-left script than Latin words. That is the question for a
    help as a whole, decided on its prose (Get-BsnHelpProseText): whether
    the help is written in a right-to-left language or fell back to
    English. Words are counted rather than letters, for a reason measured
    on the Persian help of the Bsn.* modules: Persian prose about
    commands names many identifiers, and one identifier carries many
    letters. The prose of Suspend-Computer in fa-IR holds 315 Persian
    letters against 268 Latin ones, but 81 Persian words against 37.

    With -AnyRightToLeftWord a text already reads right to left when it
    holds one word of such a script. That is the question for a single
    line of a help (Get-BsnHelpWindowLine): one Persian word in a line
    makes it a Persian line, and it is laid out right to left - the
    metadata of a parameter under its Persian description, for example,
    is not, and stays left to right.

.PARAMETER Text
    The text to judge.

.PARAMETER AnyRightToLeftWord
    A text with any word of a right-to-left script reads right to left,
    whatever else it holds.

.EXAMPLE
    Test-BsnHelpTextRightToLeft -Text (Get-BsnHelpProseText -HelpObject $help)

    $true when the help reads right to left.

.EXAMPLE
    Test-BsnHelpTextRightToLeft -Text $line -AnyRightToLeftWord

    $true when the line holds a word of a right-to-left script.

.NOTES
    Part of Bsn.Core.
#>
function Test-BsnHelpTextRightToLeft {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(ValueFromPipeline = $true)]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Text,

        [Parameter()]
        [switch]$AnyRightToLeftWord
    )

    process {
        if ([System.String]::IsNullOrEmpty($Text)) {
            return $false
        }

        # The Hebrew and the Arabic block: Arabic, Persian and Urdu
        # letters, with the punctuation and digits that go with them.
        $rightToLeftWords = [regex]::Matches($Text, '[\u0590-\u05FF\u0600-\u06FF]+').Count
        if ($rightToLeftWords -eq 0) {
            return $false
        }
        if ($AnyRightToLeftWord) {
            return $true
        }

        $leftToRightWords = [regex]::Matches($Text, '[A-Za-z]+').Count
        return ($rightToLeftWords -gt $leftToRightWords)
    }
}
