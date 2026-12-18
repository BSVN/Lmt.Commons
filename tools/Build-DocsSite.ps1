<#
.SYNOPSIS
    Builds one documentation version (a git ref) into a DocFX output
    directory.

.DESCRIPTION
    Extracts the help cultures (docs/en-US and every further culture
    folder, currently docs/fa-IR) and docs/index.md as they exist at the
    given git ref ('main' or a release tag), builds them with the
    repository's pinned DocFX configuration (docfx.json from the current
    checkout), and writes the result to -OutputDir. Navigation entries
    whose pages do not exist at the ref are pruned, and the custom template
    layer (docs/template) enables DocFX's built-in version selector, which
    reads versions.json at the site root and detects the current version by
    longest URL prefix.

    The build runs with warnings as errors: docfx.json asks for that
    (build.warningsAsErrors), but DocFX 2.82 only honours the setting when
    it is given on the command line, so a broken link fails the build here.
    It does not report a page that is missing from docs/toc.yml at all;
    the Pester tests of Bsn.Core guard the navigation for that.

    A version with more than one help culture gets public/locales.json,
    the list the built-in locale selector of the modern template reads:
    one entry per culture, pointing into this version. A page without a
    counterpart in the other culture falls back to that culture's home
    page (docs/<culture>/index.md).

    Versions without docs/index.md (older than the site) get a home page
    synthesized from the surviving navigation, so every link it emits is
    valid.

    Orchestrated by tools/Build-AllDocs.ps1 (the Docs workflow); can also
    be run manually for a single version.

.PARAMETER Ref
    Git ref to build documentation for ('main' or a release tag like
    v0.2.4).

.PARAMETER OutputDir
    DocFX output directory for this version. The stable build uses the
    site root; versioned builds use site/main or site/<tag>.

.PARAMETER RepoRoot
    Repository root providing docfx.json, docs/toc.yml, the custom
    template layer (docs/template) and the git history for -Ref.

.PARAMETER SiteBasePath
    Path prefix under which the site is served, for the URLs in
    locales.json. Must match the versions URL in docs/template/public/
    main.js.

.PARAMETER VersionPath
    Folder of this version under the site base path: 'main', a release
    tag, or empty for the version served from the site root.

.EXAMPLE
    ./tools/Build-DocsSite.ps1 -Ref v0.2.4 -OutputDir site
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Ref,

    [Parameter(Mandatory = $true)]
    [string]$OutputDir,

    [string]$RepoRoot = (Get-Location).Path,

    [string]$SiteBasePath = '/Lmt.Commons',

    [string]$VersionPath = ''
)

$ErrorActionPreference = 'Stop'

function Get-BsnDocsCulture {
    # The help cultures a git ref ships, from the list of its files under
    # docs/: the folders directly below docs/ that hold Markdown pages,
    # sorted. docs/template is the site's template layer, not a culture.
    param([string[]]$DocsFiles)

    $pagePattern = [regex]'^docs/([^/]+)/[^/]+\.md$'
    return @(
        $DocsFiles |
            ForEach-Object -Process { if ($_ -match $pagePattern) { $Matches[1] } } |
            Where-Object { $_ -ne 'template' } |
            Sort-Object -Unique
    )
}

function ConvertFrom-BsnDocsTocYaml {
    # Parses the fixed-shape navigation template (docs/toc.yml): top-level
    # entries are leaves ('- name:' + '  href:') or groups ('- name:' +
    # '  items:' with '  - name:' + '    href:' children).
    param([string]$Path)

    $entries = @()
    $current = $null
    $inItems = $false
    $child = $null
    # UTF-8 on purpose: the navigation names a culture in its own language.
    foreach ($line in (Get-Content -Path $Path -Encoding UTF8)) {
        if ($line -match '^- name:\s*(.+)$') {
            if ($null -ne $current) {
                $entries += $current
            }

            $current = @{ Name = $Matches[1].Trim(); Href = $null; Items = @() }
            $inItems = $false
            $child = $null
        }
        elseif ($line -match '^  href:\s*(.+)$') {
            $current.Href = $Matches[1].Trim()
        }
        elseif ($line -match '^  items:\s*$') {
            $inItems = $true
        }
        elseif ($inItems -and $line -match '^  - name:\s*(.+)$') {
            $child = @{ Name = $Matches[1].Trim(); Href = $null }
        }
        elseif ($inItems -and $line -match '^    href:\s*(.+)$') {
            $child.Href = $Matches[1].Trim()
            $current.Items += $child
            $child = $null
        }
    }

    if ($null -ne $current) {
        $entries += $current
    }

    return $entries
}

function Remove-BsnMissingTocEntries {
    # Keeps only navigation entries whose target page exists in the
    # version's docs; drops groups that lose all their children.
    param($Entries, [string]$DocsRoot)

    $result = @()
    foreach ($entry in $Entries) {
        if ($entry.Href) {
            if (Test-Path -LiteralPath (Join-Path -Path $DocsRoot -ChildPath $entry.Href)) {
                $result += $entry
            }
        }
        else {
            $keptChildren = @(
                $entry.Items | Where-Object { Test-Path -LiteralPath (Join-Path -Path $DocsRoot -ChildPath $_.Href) }
            )
            if ($keptChildren.Count -gt 0) {
                $result += @{ Name = $entry.Name; Href = $null; Items = $keptChildren }
            }
        }
    }

    return $result
}

function ConvertTo-BsnDocsTocYaml {
    param($Entries)

    $lines = @()
    foreach ($entry in $Entries) {
        $lines += ('- name: ' + $entry.Name)
        if ($entry.Href) {
            $lines += ('  href: ' + $entry.Href)
        }
        else {
            $lines += '  items:'
            foreach ($child in $entry.Items) {
                $lines += ('  - name: ' + $child.Name)
                $lines += ('    href: ' + $child.Href)
            }
        }
    }

    return (($lines -join "`n") + "`n")
}

function New-BsnDocsIndexContent {
    # Home page for versions older than the site, derived from the
    # surviving navigation so every link it emits is valid.
    param([string]$Ref, $Entries)

    $lines = @(
        '# Bsn PowerShell modules',
        '',
        ('Documentation for **' + $Ref + '** of the `Bsn.*` PowerShell module family'),
        'published to the [PowerShell Gallery](https://www.powershellgallery.com/) from',
        'the [BSVN/Lmt.Commons](https://github.com/BSVN/Lmt.Commons) repository.',
        '',
        'Use the version selector in the page header to switch between `main`',
        'and the released versions; this page reflects the version you are reading.',
        '',
        '## Modules',
        '',
        '| Module | Cmdlet reference |',
        '|---|---|'
    )

    foreach ($entry in ($Entries | Where-Object { -not $_.Href })) {
        $links = foreach ($child in $entry.Items) {
            '[' + $child.Name + '](' + $child.Href + ')'
        }

        $lines += ('| ' + $entry.Name + ' | ' + ($links -join ', ') + ' |')
    }

    $installCommand = 'Install-Module -Name <ModuleName> -Scope CurrentUser'
    if ($Ref -match '^v') {
        $installCommand = 'Install-Module -Name <ModuleName> -RequiredVersion ' + $Ref.Substring(1) + ' -Scope CurrentUser'
    }

    $lines += @(
        '',
        '## Install',
        '',
        '```powershell',
        $installCommand,
        '```',
        ''
    )

    return (($lines -join "`n") + "`n")
}

$stagingRoot = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath ('bsn-docs-' + $Ref + '-' + [System.Guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $stagingRoot -Force | Out-Null

try {
    # Extract the help cultures as they exist at the ref (works for tags
    # older than the site tooling: docfx.json and the navigation template
    # always come from the current checkout, only the content is versioned).
    # A culture a ref never had is simply absent there, and its navigation
    # entries are pruned below.
    $docsFiles = @(git -C $RepoRoot ls-tree -r --name-only $Ref -- docs)
    if ($LASTEXITCODE -ne 0) {
        throw "Cannot list docs/ at ref '$Ref' (exit $LASTEXITCODE)."
    }

    $cultures = @(Get-BsnDocsCulture -DocsFiles $docsFiles)
    if ($cultures -notcontains 'en-US') {
        throw "Ref '$Ref' has no docs/en-US content."
    }

    $archivePathspecs = @($cultures | ForEach-Object -Process { 'docs/' + $_ })
    # The hand-written home page, when the ref has one. Older refs do not
    # and get a synthesized one below.
    if ($docsFiles -contains 'docs/index.md') {
        $archivePathspecs += 'docs/index.md'
    }

    $archivePath = Join-Path -Path $stagingRoot -ChildPath 'docs.tar'
    & git -C $RepoRoot archive --format=tar --output=$archivePath $Ref @archivePathspecs
    if ($LASTEXITCODE -ne 0) {
        throw "git archive failed for ref '$Ref' (exit $LASTEXITCODE)."
    }

    & tar -xf $archivePath -C $stagingRoot
    if ($LASTEXITCODE -ne 0) {
        throw "tar extraction failed for ref '$Ref' (exit $LASTEXITCODE)."
    }

    $stagingDocs = Join-Path -Path $stagingRoot -ChildPath 'docs'
    if (-not (Test-Path -LiteralPath $stagingDocs)) {
        throw "Ref '$Ref' has no docs/en-US content."
    }

    # Prune the navigation template to the pages that exist at the ref.
    $tocEntries = ConvertFrom-BsnDocsTocYaml -Path (Join-Path -Path $RepoRoot -ChildPath (Join-Path 'docs' 'toc.yml'))
    $filtered = Remove-BsnMissingTocEntries -Entries $tocEntries -DocsRoot $stagingDocs
    [System.IO.File]::WriteAllText(
        (Join-Path -Path $stagingDocs -ChildPath 'toc.yml'),
        (ConvertTo-BsnDocsTocYaml -Entries $filtered))

    # Versions older than the site have no docs/index.md; synthesize one
    # from the surviving navigation so links stay valid.
    $indexPath = Join-Path -Path $stagingDocs -ChildPath 'index.md'
    if (-not (Test-Path -LiteralPath $indexPath)) {
        [System.IO.File]::WriteAllText(
            $indexPath,
            (New-BsnDocsIndexContent -Ref $Ref -Entries $filtered))
    }

    # Derive the build configuration: the output directory is per-version,
    # and the custom template layer (docs/template/public/main.js) enables
    # the built-in version selector; everything else (search,
    # warningsAsErrors, footer) is inherited from the checked-out
    # docfx.json.
    $outputDirItem = New-Item -ItemType Directory -Path $OutputDir -Force
    $absoluteOutput = $outputDirItem.FullName

    $config = Get-Content -Raw -Path (Join-Path -Path $RepoRoot -ChildPath 'docfx.json') | ConvertFrom-Json
    $config.build.output = $absoluteOutput
    # Template paths resolve relative to the config file, which lives in
    # the staging directory - point the custom layer at the checkout.
    $customTemplate = (Get-Item -Path (Join-Path -Path $RepoRoot -ChildPath (Join-Path 'docs' 'template'))).FullName
    $config.build.template = @($config.build.template) + $customTemplate
    $configJson = ConvertTo-Json -InputObject $config -Depth 32
    [System.IO.File]::WriteAllText(
        (Join-Path -Path $stagingRoot -ChildPath 'docfx.json'),
        $configJson)

    Write-Verbose "Building '$Ref' into '$absoluteOutput'."
    # Run from the repo root so the dotnet local-tool manifest
    # (.config/dotnet-tools.json) is discovered; docfx resolves the
    # content paths relative to the staging config file itself.
    $configPath = Join-Path -Path $stagingRoot -ChildPath 'docfx.json'
    Push-Location -Path $RepoRoot
    try {
        & dotnet docfx $configPath --warningsAsErrors
        if ($LASTEXITCODE -ne 0) {
            throw "docfx build failed for '$Ref' (exit $LASTEXITCODE)."
        }
    }
    finally {
        Pop-Location
    }

    # Source maps are dev-only, roughly double the deployment size, and
    # make the GitHub Pages deployment of the full multi-version site time
    # out. Nothing on a docs site consumes them; drop them.
    Get-ChildItem -Path $absoluteOutput -Recurse -File -Filter '*.map' |
        Remove-Item -Force

    # The locale selector of the modern template reads this list next to
    # main.js and maps the current page into the chosen culture, inside
    # this version. Each culture is named in its own language, as .NET
    # knows the name of its language ("English", "Farsi" in Persian
    # letters); a version with a single culture gets no list, and so no
    # selector, rather than one that leads to pages that do not exist.
    if ($cultures.Count -gt 1) {
        $siteUrlPrefix = $SiteBasePath.TrimEnd('/') + '/'
        if ($VersionPath) {
            $siteUrlPrefix = $siteUrlPrefix + $VersionPath.Trim('/') + '/'
        }

        $localeEntries = @(
            foreach ($culture in $cultures) {
                $language = ($culture -split '-')[0]
                $label = [System.Globalization.CultureInfo]::GetCultureInfo($language).NativeName
                [pscustomobject]@{
                    label = if ($label) { $label } else { $culture }
                    url  = ($siteUrlPrefix + $culture + '/')
                }
            }
        )
        [System.IO.File]::WriteAllText(
            (Join-Path -Path $absoluteOutput -ChildPath (Join-Path 'public' 'locales.json')),
            (ConvertTo-Json -InputObject $localeEntries -Compress))
    }
}
finally {
    Remove-Item -LiteralPath $stagingRoot -Recurse -Force -ErrorAction 'SilentlyContinue'
}
