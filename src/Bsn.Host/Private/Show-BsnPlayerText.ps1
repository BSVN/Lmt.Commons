<#
.SYNOPSIS
    Writes one piece of the playback player's console output.

.DESCRIPTION
    The single seam through which Show-InteractiveTranscript talks to the
    console during a playback (issue #19), so the Pester tests can run the
    player loop without a terminal by mocking this function and reading
    what the player would have written:
    - Output: a replayed 'o' event, exactly as recorded (the default raw
      replay writes nothing else, so its output stays byte for byte the
      recorded output).
    - Chrome: VT sequences of the status bar (Format-BsnPlayerChromeSequence).
    - Line: a plain status or summary line, for consoles where no bar can
      be pinned (redirected output, no VT processing, too narrow).

    [Console]::Write is deliberate: the replay is a byte stream for the
    terminal, not pipeline output, and it has to reach the console the same
    way on Windows PowerShell 5.1 (through the console output codepage,
    which the cmdlet switches to UTF-8) and on PowerShell 7.
#>
function Show-BsnPlayerText {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Text,

        [Parameter(Mandatory = $true)]
        [ValidateSet('Output', 'Chrome', 'Line')]
        [string]$Kind
    )

    if ($Kind -eq 'Line') {
        [Console]::Write($Text + [Environment]::NewLine)
        return
    }

    [Console]::Write($Text)
}
