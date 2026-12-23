<#
.SYNOPSIS
    Releases what the help windows of this module leave behind once they are closed.

.DESCRIPTION
    Every window Get-BsnHelp opens for help that reads right to left
    (Show-BsnHelpWindow) has a runspace and a pipeline of its own. They
    live until the window is closed; this releases those of the windows
    that are closed, and keeps the ones that are open.

    It runs when the next window is opened and when the module is
    removed. A window that is open when the module is removed stays
    open: its script depends on nothing of the module.

.EXAMPLE
    Remove-BsnClosedHelpWindows

.NOTES
    Part of Bsn.Core.
#>
function Remove-BsnClosedHelpWindows {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Releases the runspace and the pipeline of help windows that were closed; nothing outside the process changes that -WhatIf could preview.')]
    [CmdletBinding()]
    [OutputType([void])]
    param()

    # The array is rebuilt rather than changed while it is walked.
    $open = @()
    foreach ($helpWindow in $script:HelpWindows) {
        if ($helpWindow.Task.IsCompleted) {
            $helpWindow.PowerShell.Dispose()
            $helpWindow.Runspace.Dispose()
        }
        else {
            $open += $helpWindow
        }
    }
    $script:HelpWindows = $open
}
