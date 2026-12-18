# Builds the versioned documentation site for the Bsn.* family.

# Build-DocsSite.ps1: build ONE documentation version (git ref) with DocFX.
# Build-AllDocs.ps1:   orchestrate all versions (main + release tags).

# Called by the Docs workflow and runnable locally; both scripts write the
# final site tree that the workflow uploads to GitHub Pages, where:
#   /              = docs of the latest release tag (stable; the /en-US/
#                    HelpUri targets of released modules resolve here)
#   /main/         = development documentation
#   /vX.Y.Z/       = one documentation set per release tag
# Each version holds its help cultures side by side (en-US, fa-IR, ...) as
# the ref has them. versions.json at the site root feeds the built-in
# version selector of the modern template; public/locales.json inside a
# version feeds its locale selector (enabled by the docs/template layer).

[CmdletBinding()]
param(
    [string]$RepoRoot = (Get-Location).Path,
    [string]$SiteOutputDir = 'site',
    [string]$SiteBasePath = '/Lmt.Commons',
    [switch]$MainOnly
)

$ErrorActionPreference = 'Stop'

$siteRoot = Join-Path -Path $RepoRoot -ChildPath $SiteOutputDir

# Release tags that actually contain docs/en-US content, newest first.
$tagList = @()
if (-not $MainOnly) {
    $tagList = @(
        git -C $RepoRoot tag --list 'v*' --sort=-v:refname | ForEach-Object { $_.Trim() } |
            Where-Object { @(git -C $RepoRoot ls-tree -r --name-only $_ -- docs/en-US).Count -gt 0 }
    )
}

$stableTag = $null
if ($tagList.Count -gt 0) {
    $stableTag = $tagList[0]
}

$buildScript = Join-Path -Path $PSScriptRoot -ChildPath 'Build-DocsSite.ps1'

# The main set is the checked-out tree: main itself on a push or a
# release, and the merge commit of the pull request in the gate, so the
# gate builds the pages the pull request changes. (Built from origin/main,
# it only ever checked the tooling against the base branch's content.)
Write-Host 'Building docs for main -> site/main'
& $buildScript -Ref 'HEAD' -OutputDir (Join-Path $siteRoot 'main') `
    -RepoRoot $RepoRoot -SiteBasePath $SiteBasePath -VersionPath 'main'

if ($MainOnly) {
    return
}

if (-not $stableTag) {
    Write-Warning 'No release tags with docs/en-US content found; built main only.'
    return
}

# Stable: latest release tag at the site root, so the /en-US/<Cmdlet>.html
# HelpUri targets keep serving the latest RELEASED documentation.
Write-Host "Building docs for $stableTag (stable) -> site root"
& $buildScript -Ref $stableTag -OutputDir $siteRoot `
    -RepoRoot $RepoRoot -SiteBasePath $SiteBasePath

foreach ($tag in ($tagList | Where-Object { $_ -ne $stableTag })) {
    Write-Host "Building docs for $tag -> site/$tag"
    & $buildScript -Ref $tag -OutputDir (Join-Path $siteRoot $tag) `
        -RepoRoot $RepoRoot -SiteBasePath $SiteBasePath -VersionPath $tag
}

# Canonical version list consumed by the built-in version selector of the
# modern template (manifest shape from the DocFX versioning docs).
$versionEntries = @(
    [pscustomobject]@{ label = 'main'; url = ($SiteBasePath + '/main/') }
)
if ($stableTag) {
    $versionEntries += [pscustomobject]@{ label = ($stableTag + ' (stable)'); url = ($SiteBasePath + '/') }
    foreach ($tag in ($tagList | Where-Object { $_ -ne $stableTag })) {
        $versionEntries += [pscustomobject]@{ label = $tag; url = ($SiteBasePath + '/' + $tag + '/') }
    }
}

[System.IO.File]::WriteAllText(
    (Join-Path -Path $siteRoot -ChildPath 'versions.json'),
    (ConvertTo-Json -InputObject $versionEntries -Compress))
