# Test fixture for Get-BsnHelp (Bsn.Core tests). Never published.
#
# Help in three UI cultures:
#   en-US/, nl-NL/, de-DE/  about_BsnHelpFixture.help.txt   about topics
#                           BsnHelpFixture-Help.xml         XML (MAML) help of Get-BsnHelpFixtureItem
# Every other culture falls back to English, like the engine always does.
# Get-BsnHelpFixtureItem has no comment-based help, so its help comes from
# the culture folders and is the command the culture tests look at.
# Get-BsnHelpFixturePlain has comment-based help only: one language.

# Every import appends to this environment variable. Environment variables
# belong to the process, so a test can tell this way whether an import that
# a help session made behind the caller's back leaked into the caller's
# environment (see Import-BsnHelpSessionModule).
$env:BSNHELP_FIXTURE_IMPORT_LOG = [string]$env:BSNHELP_FIXTURE_IMPORT_LOG + 'x'

Set-StrictMode -Version 'Latest'

$functionFiles = Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Public') -Filter '*.ps1' -File
foreach ($functionFile in $functionFiles) {
    . $functionFile.FullName
}

Export-ModuleMember -Function 'Get-BsnHelpFixtureItem', 'Get-BsnHelpFixturePlain'
