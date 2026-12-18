# Deliberately without comment-based help: the help of this command comes
# from <culture>/BsnHelpFixture-Help.xml, so Get-BsnHelp can show it per UI
# culture. It has two parameters so the tests can ask for the help of
# several parameters at once (Get-Help takes one name per call on Windows
# PowerShell 5.1 and several on PowerShell 7).
function Get-BsnHelpFixtureItem {
    [CmdletBinding()]
    param(
        [string]$Name,

        [string]$Value
    )

    '{0}={1}' -f $Name, $Value
}
