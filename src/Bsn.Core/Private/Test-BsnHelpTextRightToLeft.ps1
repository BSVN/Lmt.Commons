<#
.SYNOPSIS
    Tells whether a text reads right to left, from the script it is written in.

.DESCRIPTION
    Help in Arabic script - Persian, Arabic, Urdu - or in Hebrew reads right
    to left, and Get-BsnHelp shows such help in the window of this module,
    which lays such lines out that way (Show-BsnHelpWindow). This says
    whether a help does: it is asked of the prose of the help
    (Get-BsnHelpProseText), and the question is whether the help is written
    in a right-to-left language or fell back to English.

    A text reads right to left when it holds more words of a right-to-left
    script than Latin words. Words are counted rather than letters, for a
    reason measured on the Persian help of the Bsn.* modules: Persian prose
    about commands names many identifiers, and one identifier carries many
    letters. The prose of Suspend-Computer in fa-IR holds 315 Persian
    letters against 268 Latin ones, but 81 Persian words against 37.

    The count is made by the assembly of the window (HelpWindowHost), which
    makes the same decision for every line it lays out: one definition, in
    one place. So it is asked there where the assembly is loaded, and
    answers $false everywhere else: there no window depends on the answer.

    The assembly is loaded when the state of the window is looked for
    (Get-BsnHelpWindowState) and the session gets that far. That includes
    a Linux session without a display: the window cannot open there, but
    the question has its answer. Windows PowerShell 5.1, a restricted
    language mode and macOS do not get that far, and there this answers
    $false.

.PARAMETER Text
    The text to judge.

.EXAMPLE
    Test-BsnHelpTextRightToLeft -Text (Get-BsnHelpProseText -HelpObject $help)

    $true when the help reads right to left.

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
        [string]$Text
    )

    process {
        if ([string]::IsNullOrEmpty($Text) -or $null -eq $script:HelpWindow) {
            return $false
        }

        $type = $script:HelpWindow
        return [bool]$type::ReadsRightToLeft($Text)
    }
}
