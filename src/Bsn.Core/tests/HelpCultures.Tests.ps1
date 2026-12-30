BeforeAll {
    $moduleRoot = Split-Path -Parent -Path $PSScriptRoot
    $script:ManifestPath = Join-Path -Path $moduleRoot -ChildPath 'Bsn.Core.psd1'
    Import-Module -Name $script:ManifestPath -Force -ErrorAction 'Stop'

    # The repository ships its help in two cultures. en-US is the culture
    # everything is written for first; fa-IR (Persian) mirrors it (issue
    # #48): every about topic inside a module and every page of the online
    # help exists in both, and a page declares its language to DocFX.
    # These tests read the repository, like the docs test of the manifest.
    $script:RepositoryRoot = Split-Path -Parent -Path (Split-Path -Parent -Path $moduleRoot)
    $script:SourceDirectory = Join-Path -Path $script:RepositoryRoot -ChildPath 'src'
    $script:DocsDirectory = Join-Path -Path $script:RepositoryRoot -ChildPath 'docs'
    $script:EnglishCulture = 'en-US'
    $script:PersianCulture = 'fa-IR'
    $script:Modules = @(
        Get-ChildItem -LiteralPath $script:SourceDirectory -Directory | Where-Object {
            Test-Path -LiteralPath (Join-Path -Path $_.FullName -ChildPath ($_.Name + '.psd1'))
        }
    )
    $script:ArabicScript = [regex]'[\u0600-\u06FF]'

    # Get-Help finds the about topics of a module through the module path,
    # imported or not, and the lookups below need a session culture that
    # differs from the one they ask for.
    $script:OriginalModulePath = $env:PSModulePath
    $env:PSModulePath = $script:SourceDirectory + [System.IO.Path]::PathSeparator + $env:PSModulePath
    $script:OriginalUICulture = [System.Threading.Thread]::CurrentThread.CurrentUICulture
    [System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::GetCultureInfo('en-US')

    function Get-BsnCultureFileName {
        # The names of the files a culture folder holds, sorted: the about
        # topics of a module folder, the pages of a docs folder. The comma
        # keeps an empty folder an empty array across the function
        # boundary, where PowerShell would hand the caller $null.
        param([string]$Path, [string]$Filter = '*')

        if (-not (Test-Path -LiteralPath $Path)) { return , @() }
        return , @(Get-ChildItem -LiteralPath $Path -File -Filter $Filter | ForEach-Object { $_.Name } | Sort-Object)
    }

    function Test-BsnRedirectPage {
        # A Markdown page that only carries DocFX's redirect_url header: it
        # sends the reader on and holds no content of its own.
        param([string]$Path)

        $header = (Get-Content -LiteralPath $Path -Encoding UTF8 -TotalCount 4) -join "`n"
        return $header -match '(?m)^redirect_url:\s*\S+'
    }

    function Get-BsnAboutTopicPath {
        param($Module, [string]$Culture)

        return Join-Path -Path (Join-Path -Path $Module.FullName -ChildPath $Culture) -ChildPath ('about_' + $Module.Name + '.help.txt')
    }

    function Get-BsnCultureDifference {
        # The files two culture folders hold on only one side, for messages.
        param([string[]]$First, [string[]]$Second)

        $difference = @(Compare-Object -ReferenceObject $First -DifferenceObject $Second)
        return ($difference | ForEach-Object { '{0} {1}' -f $_.SideIndicator, $_.InputObject }) -join ', '
    }
}

AfterAll {
    $env:PSModulePath = $script:OriginalModulePath
    [System.Threading.Thread]::CurrentThread.CurrentUICulture = $script:OriginalUICulture
}

Describe 'The fa-IR help culture of the repository' {
    It 'ships every module about topic of en-US in fa-IR as well, and nothing else' {
        $script:Modules.Count | Should -BeGreaterThan 0
        foreach ($module in $script:Modules) {
            $english = Get-BsnCultureFileName -Path (Join-Path -Path $module.FullName -ChildPath $script:EnglishCulture)
            $persian = Get-BsnCultureFileName -Path (Join-Path -Path $module.FullName -ChildPath $script:PersianCulture)
            Get-BsnCultureDifference -First $english -Second $persian |
                Should -BeNullOrEmpty -Because ("the {0} folder of {1} must hold the same help files as its {2} folder: a culture resolves only the topics it has (issue #48)" -f $script:PersianCulture, $module.Name, $script:EnglishCulture)
        }
    }

    It 'ships every page of the online help in fa-IR as well, and nothing else' {
        $english = Get-BsnCultureFileName -Path (Join-Path -Path $script:DocsDirectory -ChildPath $script:EnglishCulture) -Filter '*.md'
        $persian = Get-BsnCultureFileName -Path (Join-Path -Path $script:DocsDirectory -ChildPath $script:PersianCulture) -Filter '*.md'
        $english.Count | Should -BeGreaterThan 0
        Get-BsnCultureDifference -First $english -Second $persian |
            Should -BeNullOrEmpty -Because ("docs/{0} must hold the same pages as docs/{1}: the locale selector of the site maps a page to the page of its own name (issue #48)" -f $script:PersianCulture, $script:EnglishCulture)
    }

    It 'writes the short description of every about topic on the one line Get-Help shows' {
        # Measured on Windows PowerShell 5.1 and PowerShell 7: the synopsis
        # of an about topic is line 5 of the file, and line 5 alone. A short
        # description wrapped onto a second line is cut mid-sentence there.
        foreach ($module in $script:Modules) {
            foreach ($culture in $script:EnglishCulture, $script:PersianCulture) {
                $lines = [System.IO.File]::ReadAllLines((Get-BsnAboutTopicPath -Module $module -Culture $culture))
                $lines[0].Trim() | Should -Not -Be '' -Because ("about_{0} ({1}) must begin with its first section heading" -f $module.Name, $culture)
                $lines[1].Trim() | Should -Be ('about_' + $module.Name) -Because ("line 2 of about_{0} ({1}) names the topic" -f $module.Name, $culture)
                $lines[2].Trim() | Should -Be '' -Because ("line 3 of about_{0} ({1}) must be empty" -f $module.Name, $culture)
                $lines[3].Trim() | Should -Not -Be '' -Because ("line 4 of about_{0} ({1}) must carry the heading of the short description" -f $module.Name, $culture)
                $lines[4].Trim() | Should -Not -Be '' -Because ("line 5 of about_{0} ({1}) must carry the short description" -f $module.Name, $culture)
                $lines[5].Trim() | Should -Be '' -Because ("the short description of about_{0} ({1}) must stand on line 5 alone: Get-Help shows nothing of line 6" -f $module.Name, $culture)
            }
        }
    }

    It 'saves the Persian about topics as UTF-8 with a BOM, written in Persian' {
        # Get-Help decodes UTF-8 with and without a BOM, on both editions
        # (measured). The BOM is there for the other readers of a text file
        # on Windows: Windows PowerShell 5.1 reads a BOM-less file as ANSI.
        foreach ($module in $script:Modules) {
            $path = Get-BsnAboutTopicPath -Module $module -Culture $script:PersianCulture
            [System.BitConverter]::ToString([System.IO.File]::ReadAllBytes($path), 0, 3) |
                Should -Be 'EF-BB-BF' -Because ("{0} must be UTF-8 with a BOM" -f (Split-Path -Leaf -Path $path))
            $text = [System.IO.File]::ReadAllLines($path) -join "`n"
            $text | Should -Match $script:ArabicScript -Because ("{0} must be written in Persian" -f (Split-Path -Leaf -Path $path))
            $text | Should -Not -Match 'SHORT DESCRIPTION' -Because ("{0} must translate the section headings" -f (Split-Path -Leaf -Path $path))
            $text.Contains([string][char]0xFFFD) | Should -BeFalse -Because ("{0} must not contain a replacement character" -f (Split-Path -Leaf -Path $path))
        }
    }

    It 'shows the Persian about topic of every module in fa-IR, with its short description as the synopsis' {
        foreach ($module in $script:Modules) {
            $topicName = 'about_' + $module.Name
            $shortDescription = ([System.IO.File]::ReadAllLines((Get-BsnAboutTopicPath -Module $module -Culture $script:PersianCulture)))[4].Trim()

            $persian = Get-BsnHelp -Name $topicName -UICulture $script:PersianCulture
            $english = Get-BsnHelp -Name $topicName

            $persian.Name | Should -Be $topicName
            $persian.Synopsis | Should -Be $shortDescription -Because ("the synopsis of {0} in {1} is the short description of the {1} topic" -f $topicName, $script:PersianCulture)
            $persian.Synopsis | Should -Match $script:ArabicScript -Because ("{0} must be shown in Persian" -f $topicName)
            $persian.Synopsis | Should -Not -Be $english.Synopsis -Because ("{0} must differ from the {1} topic" -f $topicName, $script:EnglishCulture)

            $persianText = $persian | Out-String -Width 300
            $persianText | Should -Match $script:ArabicScript -Because ("the text of {0} in {1} must be Persian" -f $topicName, $script:PersianCulture)
            $persianText.Contains([string][char]0xFFFD) | Should -BeFalse -Because ("the text of {0} must decode without replacement characters" -f $topicName)
            $persianText.Contains([string][char]0xFEFF) | Should -BeFalse -Because ("the byte order mark of the file must not be part of the text of {0}" -f $topicName)
        }
    }

    It 'tells in both cultures how to update the help: the version that first supports it, and the command that removes the older versions' {
        # Update-Help examines every installed version of a module and
        # fails for the whole module while a version from before its
        # updatable help is installed beside the newer one, and
        # Update-Module keeps the older versions. The removal the help
        # documents was run for real before it was written, on a
        # throwaway module in two versions, on both editions: the four
        # stages below, in this order, hand every version but the newest
        # to Uninstall-Module. Without -AllVersions, Get-InstalledModule
        # lists the newest version only, and a stage edited by hand would
        # fail silently. The stages are held as they were measured, and
        # the two cultures must name the same first version, one that the
        # manifest can keep: a module supports Update-Help only when its
        # manifest says where to download the help from.
        $stages = 'Get-InstalledModule', 'Sort-Object', 'Select-Object', 'Uninstall-Module'
        foreach ($module in $script:Modules) {
            $manifest = Import-PowerShellDataFile -LiteralPath (Join-Path -Path $module.FullName -ChildPath ($module.Name + '.psd1'))
            $firstVersion = @{}
            foreach ($culture in $script:EnglishCulture, $script:PersianCulture) {
                $page = Join-Path -Path (Join-Path -Path $script:DocsDirectory -ChildPath $culture) -ChildPath ('about_{0}.md' -f $module.Name)
                foreach ($file in (Get-BsnAboutTopicPath -Module $module -Culture $culture), $page) {
                    $text = [System.IO.File]::ReadAllText($file) -replace '\s+', ' '
                    $where = '{0} ({1})' -f (Split-Path -Leaf -Path $file), $culture

                    $removal = [regex]::Matches($text, ('Get-InstalledModule {0} -AllVersions \| Sort-Object Version -Descending \| Select-Object -Skip 1 \| Uninstall-Module' -f [regex]::Escape($module.Name)))
                    $removal.Count | Should -Be 1 -Because ('{0} must document the removal of the older versions once, as it was measured' -f $where)
                    $tokens = $null
                    $parseErrors = $null
                    $pipeline = [System.Management.Automation.Language.Parser]::ParseInput($removal[0].Value, [ref]$tokens, [ref]$parseErrors)
                    @($parseErrors).Count | Should -Be 0 -Because ('the removal documented in {0} must parse' -f $where)
                    @($pipeline.EndBlock.Statements[0].PipelineElements | ForEach-Object -Process { $_.GetCommandName() }) |
                        Should -Be $stages -Because ('the removal documented in {0} must be the pipeline of four that was run' -f $where)
                    $text.Contains('Update-Help -Module {0} -UICulture fa-IR' -f $module.Name) |
                        Should -BeTrue -Because ('{0} must say how the Persian help is installed' -f $where)

                    $start = [regex]::Match($text, 'Updatable help starts with |\u0631\u0627\u0647\u0646\u0645\u0627\u06cc \u0642\u0627\u0628\u0644\u200c\u0628\u0647\u200c\u0631\u0648\u0632\u0631\u0633\u0627\u0646\u06cc \u0627\u0632 ')
                    $start.Success | Should -BeTrue -Because ('{0} must say which version first supports updatable help' -f $where)
                    $named = [regex]::Match($text.Substring($start.Index + $start.Length), ('{0} (?:\u0646\u0633\u062e\u0647\u200c\u06cc )?(\d+\.\d+\.\d+)' -f [regex]::Escape($module.Name)))
                    $named.Success | Should -BeTrue -Because ('{0} must name the version of {1} that first supports updatable help' -f $where, $module.Name)
                    $firstVersion[$culture] = [version]$named.Groups[1].Value
                }
            }

            $firstVersion[$script:PersianCulture] | Should -Be $firstVersion[$script:EnglishCulture] -Because ('about_{0} and its page must name the same first version with updatable help in both cultures' -f $module.Name)
            $firstVersion[$script:EnglishCulture] | Should -BeLessOrEqual ([version]$manifest.ModuleVersion) -Because ('the first version of {0} with updatable help cannot be newer than its manifest' -f $module.Name)
            $manifest.ContainsKey('HelpInfoUri') | Should -BeTrue -Because ('about_{0} promises updatable help, so the manifest of {0} must say where to download it from' -f $module.Name)
        }
    }

    It 'declares its language in the header of every page of the online help' {
        # DocFX renders a page right-to-left, with lang="fa-IR" on the root
        # element and its right-to-left stylesheet, from the _lang key of
        # the page header. It does not take the key from file metadata.
        $pages = @(Get-ChildItem -LiteralPath (Join-Path -Path $script:DocsDirectory -ChildPath $script:PersianCulture) -File -Filter '*.md')
        $pages.Count | Should -BeGreaterThan 0
        foreach ($page in $pages) {
            $header = (Get-Content -LiteralPath $page.FullName -Encoding UTF8 -TotalCount 3) -join "`n"
            $header | Should -Be ("---`n_lang: {0}`n---" -f $script:PersianCulture) -Because ("{0} must begin with the header that tells DocFX its language" -f $page.Name)
        }
    }

    It 'registers every page of the online help in the navigation of its folder' {
        # DocFX 2.82 does not report a page that its toc leaves out, not
        # even with warnings as errors (measured): the page would just
        # stay unreachable from the site. Each culture folder carries its
        # own toc.yml next to its pages, so a page is registered where it
        # lives and the header navigation of the English pages stays
        # English. A redirect stub is not listed on purpose: it exists for
        # the locale selector.
        $linked = @()
        foreach ($folder in @('.', $script:EnglishCulture, $script:PersianCulture)) {
            $tocPath = Join-Path -Path $script:DocsDirectory -ChildPath (Join-Path -Path $folder -ChildPath 'toc.yml')
            if (-not (Test-Path -LiteralPath $tocPath)) { continue }
            foreach ($line in (Get-Content -LiteralPath $tocPath -Encoding UTF8)) {
                if ($line -match '^\s+href:\s*(\S+)\s*$') {
                    $linked += if ($folder -eq '.') { $Matches[1] } else { $folder + '/' + $Matches[1] }
                }
            }
        }

        $pages = @('index.md') + @(
            foreach ($culture in $script:EnglishCulture, $script:PersianCulture) {
                Get-ChildItem -LiteralPath (Join-Path -Path $script:DocsDirectory -ChildPath $culture) -File -Filter '*.md' |
                    Where-Object { -not (Test-BsnRedirectPage -Path $_.FullName) } |
                    ForEach-Object { $culture + '/' + $_.Name }
            }
        )
        Compare-Object -ReferenceObject ($pages | Sort-Object) -DifferenceObject ($linked | Sort-Object) |
            Should -BeNullOrEmpty -Because 'every content page must be registered in the toc.yml of its own folder, and no page that does not exist'
    }
}
