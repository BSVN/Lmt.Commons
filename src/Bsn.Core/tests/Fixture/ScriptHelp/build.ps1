# .EXTERNALHELP build.ps1-help.xml
param(
    [string]$Name
)

# Test fixture for Get-BsnHelp (Bsn.Core tests): a script with XML help in two UI
# cultures (nl-NL, de-DE). Never published.
#
# The .EXTERNALHELP line above is what makes Get-Help look for the help file at
# all. Measured on Windows PowerShell 5.1 and PowerShell 7: a
# <culture>\build.ps1-help.xml next to a script is found only when the script
# names its help file this way, as the first line.

"built $Name"
