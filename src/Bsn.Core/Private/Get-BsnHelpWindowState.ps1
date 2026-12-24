<#
.SYNOPSIS
    Says whether this session can show the help window of Get-BsnHelp, and why not when it cannot.

.DESCRIPTION
    The window of Get-BsnHelp -ShowWindow (Show-BsnHelpWindow) is a .NET MAUI
    window in the assembly of this module (Bsn.Core.dll). It can be shown in
    a session that has all of this:

    - PowerShell 7.6 or later. The assembly is built for .NET 10, which
      PowerShell 7.6 runs on; Windows PowerShell 5.1 runs on .NET Framework,
      where none of it exists, and leaves -ShowWindow to Get-Help.
    - The full language mode of this module. A restricted language mode
      (ConstrainedLanguage) does not let it load an assembly.
    - Windows or Linux. macOS is left out on purpose. On Linux the system
      has to have GTK 4.12 or newer, and the session a display: over SSH
      without one, there is nothing to show a window on.
    - Bsn.Common 0.1.3 or newer, which says which system this is and loads
      the assembly of the window. Only the window needs it, so Bsn.Core
      does not require it in its manifest: it is looked for when the
      window is asked for (Get-BsnHelpCommonModule), loaded, else next to
      this module, else on the module path.

    The answer is looked for once per instance of the module: the assembly
    is loaded with the first -ShowWindow, not when the module is imported,
    because every other session imports Bsn.Core for its help alone. A
    session that changes afterwards - a display forwarded, an empty
    GDK_BACKEND removed - imports the module again to have it looked at.

    The checks come in an order that keeps this function working in a
    restricted language mode: the mode is compared first, with an operator
    only, and nothing of .NET is touched before that.

    Each state answers as an object of two: Usable, and Reason, which says
    why not when Usable is $false and is empty otherwise.

.EXAMPLE
    Get-BsnHelpWindowState

    An object with Usable set to $true in a session that can show the
    window; with Usable $false and Reason saying why in any other.

.NOTES
    Part of Bsn.Core.
#>
function Get-BsnHelpWindowState {
    [CmdletBinding()]
    [OutputType('System.Management.Automation.PSCustomObject')]
    param()

    if ($null -ne $script:HelpWindowState) {
        return $script:HelpWindowState
    }

    $usable = $false
    $reason = ''

    if ($script:LanguageMode -ne 'FullLanguage') {
        $reason = 'The window of this module needs the full language mode, and this module runs in {0}.' -f $script:LanguageMode
    }
    elseif ($PSVersionTable.PSEdition -ne 'Core') {
        # Windows PowerShell 5.1: its Get-Help opens the window from the ISE
        # only; -ShowWindow is left to it, whatever the help reads like.
        $reason = 'Windows PowerShell 5.1 has no window of this module: there -ShowWindow is Get-Help''s own.'
    }
    elseif ([System.Environment]::Version.Major -lt 10) {
        $reason = 'The window of this module needs PowerShell 7.6 or later, and this session runs on .NET {0}.' -f [System.Environment]::Version.ToString(2)
    }
    elseif ($IsMacOS) {
        # Refused by choice, and needing nothing looked for to say so: not
        # even Bsn.Common, which the window needs for its other answers.
        # (The variable exists on every PowerShell that gets here, Core 6
        # and later: Windows PowerShell 5.1 was answered above.)
        $reason = 'Get-BsnHelp opens no window on macOS.'
    }
    else {
        try {
            # Bsn.Common says which system this is and loads the assembly of
            # the window. The window looks for it first, so that neither
            # question is asked of a session that has none, and so that the
            # copy next to this module is the one at hand rather than
            # whatever auto-loading finds first on the module path.
            $null = Get-BsnHelpCommonModule

            if ([string](Get-BsnOperatingSystem) -eq 'macOS') {
                $reason = 'Get-BsnHelp opens no window on macOS.'
            }
            else {
                $folder = if ([string](Get-BsnOperatingSystem) -eq 'Windows') { 'windows' } else { 'linux' }
                Import-BsnCoreHelpAssembly -Folder $folder
                $type = $script:HelpWindow
                if ($type::IsAvailable) {
                    $usable = $true
                }
                else {
                    $reason = [string]$type::UnavailableReason
                }
            }
        }
        catch {
            $reason = $_.Exception.Message
        }
    }

    $script:HelpWindowState = [pscustomobject]@{
        Usable = $usable
        Reason = $reason
    }
    return $script:HelpWindowState
}
