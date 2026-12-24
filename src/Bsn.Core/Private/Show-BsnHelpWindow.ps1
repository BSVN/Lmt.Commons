<#
.SYNOPSIS
    Shows the complete help in the window of this module.

.DESCRIPTION
    The window Get-BsnHelp opens with -ShowWindow where Get-Help has none
    (Linux) or where its window lays the help out wrongly: the window of
    Get-Help puts everything into one paragraph, left to right, so help in
    a right-to-left language came out at the left margin (issue #54). This
    window stays left to right and lays every line out by its own text: a
    line that holds a word of a right-to-left script starts at the right,
    a header or an English line at the left.

    The window is a .NET MAUI window in the assembly of this module
    (Bsn.Core.dll, Bsn.Core.csproj): HelpWindowHost shows it, on the WPF
    backend on Windows and on the GTK4 backend on Linux, both of
    dotnet/maui-labs. The text is the complete help as the console shows it
    (the full view), taken as it is: the assembly cuts it into lines,
    classifies them and decides which of them read right to left, with the
    same rules the window is laid out by.

    The application of the window runs on a thread of its own, started by
    the first window and living as long as the process, so the command
    returns once the window is on the screen and the console is free while
    it is open, as it is for Get-Help. A window closes with the Escape key;
    the windows close when the module is removed (Close-BsnHelpWindows), and
    a process that ends with a window open ends with the exit code it had
    (the thread is a background thread).

    Get-BsnHelpWindowState says once whether this session can show the
    window at all: PowerShell 7.6 or later, the full language mode, Windows
    or Linux, and GTK 4 with a display on Linux.

    It answers $true once the window is on the screen, and $false, with a
    warning that says why, when it could not be shown: the caller then
    leaves the window to Get-Help where Get-Help has one. The reason is also
    kept in $script:HelpWindowFailure, for the caller's error.

.PARAMETER Text
    The complete help, as Out-String answers it for the full view.

.PARAMETER Title
    The title of the window.

.EXAMPLE
    Show-BsnHelpWindow -Text ($help | Out-String -Width 1000) -Title 'about_Bsn.Core Help'

.NOTES
    Part of Bsn.Core.
#>
function Show-BsnHelpWindow {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Text,

        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Title
    )

    $script:HelpWindowFailure = $null
    $state = Get-BsnHelpWindowState
    if (-not $state.Usable) {
        $script:HelpWindowFailure = $state.Reason
        Write-Warning -Message ('Get-BsnHelp could not show the help in a window: {0}' -f $state.Reason)
        return $false
    }

    $type = $script:HelpWindow
    try {
        if ($type::Show($Text, $Title)) {
            return $true
        }

        $script:HelpWindowFailure = [string]$type::Failure
    }
    catch {
        $script:HelpWindowFailure = $_.Exception.Message
    }

    Write-Warning -Message ('Get-BsnHelp could not show the help in a window: {0}' -f $script:HelpWindowFailure)
    return $false
}
