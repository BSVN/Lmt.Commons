<#
.SYNOPSIS
    Closes every help window this module opened.

.DESCRIPTION
    The windows Get-BsnHelp opened with -ShowWindow (Show-BsnHelpWindow)
    close when the module is removed, and with Import-Module -Force for the
    previous instance: this is what the OnRemove handler of the module
    calls, next to Close-BsnHelpSession. The application they run on lives
    on, as a background thread, and goes with the process.

    Nothing happens in a session that never loaded the assembly of the
    window, and an answer that does not come is not an error: the module is
    on its way out.

.NOTES
    Part of Bsn.Core.
#>
function Close-BsnHelpWindows {
    [CmdletBinding()]
    param()

    if ($null -eq $script:HelpWindow) {
        return
    }

    try {
        $type = $script:HelpWindow
        $type::CloseAll()
    }
    catch {
        # The windows die with the process (the thread is a background one);
        # a module that is being removed reports nothing more.
        Write-Verbose -Message ('The help windows of this module could not be closed: {0}' -f $_.Exception.Message)
    }
}
