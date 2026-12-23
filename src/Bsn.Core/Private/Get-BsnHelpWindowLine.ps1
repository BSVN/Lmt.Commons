<#
.SYNOPSIS
    Cuts the help of a help object into the lines Get-BsnHelp shows in its help window.

.DESCRIPTION
    The window of Get-BsnHelp (Show-BsnHelpWindow) lays help out line by
    line: a line of Persian right to left, a header or a line of English
    left to right. This function turns the help into those lines.

    The text is the complete help as the console shows it (the full
    view), taken as it is: nothing is reworded, so the window shows the
    help a user also sees in the console, in the culture asked for. The
    width given to Out-String keeps the formatter from wrapping a line
    of its own; the window wraps at its own width.

    A line becomes one of three kinds, each told by its shape:

    - Header: a line that is not indented. In the console rendering a
      section title stands alone at the left margin (NAME, SYNOPSIS,
      PARAMETERS ...), and so does a title of an about topic, in its own
      language.
    - Code: the metadata of a parameter (Required? Position? ...) and the
      prompt lines of the examples (PS C:\> ...). They are shown in a
      monospace font, which keeps their columns.
    - Text: everything else.

    A line reads right to left when it holds a word of a right-to-left
    script (Test-BsnHelpTextRightToLeft with -AnyRightToLeftWord).
    Consecutive such lines of kind Text are joined into one line with
    single spaces: the about topics of the repository are wrapped at
    eighty columns in their files, and joined, the window wraps a
    paragraph as a paragraph. A blank line, a header, a code line or a
    line without such a word ends a joined line, and a Latin-only line
    in the middle of Persian prose (a URL, for example) stays a line of
    its own.

.PARAMETER HelpObject
    The help objects of one name, from the pipeline or as a parameter,
    as Get-Help answers them for the full view.

.EXAMPLE
    $lines = Get-BsnHelpWindowLine -HelpObject (Microsoft.PowerShell.Core\Get-Help -Name 'Get-ChildItem' -Full)

.NOTES
    Part of Bsn.Core.

    Each line answers as a string array of three: the kind, '1' for a
    line that reads right to left or '0', and the text. Plain arrays on
    purpose: the lines are handed to the runspace that shows the window,
    and an object of one session state is not an object of another.
#>
function Get-BsnHelpWindowLine {
    [CmdletBinding()]
    [OutputType('System.String[]')]
    param(
        [Parameter(Mandatory = $true, ValueFromPipeline = $true)]
        [AllowEmptyCollection()]
        [object[]]$HelpObject
    )

    begin {
        $help = New-Object System.Collections.Generic.List[object]
    }

    process {
        foreach ($helpObject in $HelpObject) {
            $help.Add($helpObject)
        }
    }

    end {
        if ($help.Count -eq 0) {
            return
        }

        $text = ($help | Out-String -Width 1000)
        $rows = New-Object System.Collections.Generic.List[string[]]
        $paragraph = New-Object System.Text.StringBuilder
        $flush = {
            if ($paragraph.Length -gt 0) {
                $rows.Add([string[]]@('Text', '1', $paragraph.ToString().TrimEnd()))
                $null = $paragraph.Clear()
            }
        }

        foreach ($line in ($text -split '\r?\n')) {
            if ([string]::IsNullOrWhiteSpace($line)) {
                & $flush
                continue
            }

            $kind = 'Text'
            $trimmed = $line.Trim()
            if ($line -notmatch '^\s') {
                $kind = 'Header'
            }
            elseif ($trimmed -match '^(Required|Position|Default value|Accept pipeline input|Aliases|Accept wildcard characters)\?\s' -or $trimmed -match '^PS(\s[^>]*)?>') {
                # The prompt of an example is "PS > command" on PowerShell 7
                # and "PS C:\>command" on Windows PowerShell 5.1: no space
                # may follow the ">" (measured).
                $kind = 'Code'
            }

            $rightToLeft = Test-BsnHelpTextRightToLeft -Text $line -AnyRightToLeftWord
            if ($kind -eq 'Text' -and $rightToLeft) {
                $null = $paragraph.Append($trimmed + ' ')
                continue
            }

            & $flush
            $marker = if ($rightToLeft) { '1' } else { '0' }
            $rows.Add([string[]]@($kind, $marker, $line.TrimEnd()))
        }
        & $flush

        return $rows
    }
}
