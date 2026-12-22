BeforeAll {
    $moduleRoot = Split-Path -Parent -Path $PSScriptRoot
    $script:ManifestPath = Join-Path -Path $moduleRoot -ChildPath 'Bsn.Core.psd1'
    # What the session has loaded when this file starts. It is put back
    # at the end (AfterAll): a module left imported here would be the one
    # an Update-Help of another test file updates - an imported instance
    # comes before the module path - instead of that test's module copy.
    $script:ModulesBefore = @(Get-Module | ForEach-Object -Process { $_.Name + '|' + $_.ModuleBase })
    Import-Module -Name $script:ManifestPath -Force -ErrorAction 'Stop'

    # The XML (MAML) command help of the culture folders is built from the
    # cmdlet pages of the online help (tools/Build-BsnCommandHelp.ps1);
    # ./build.ps1 builds it into the working tree before its tasks, and
    # the repository keeps none of it. Get-Help renders it for a command
    # when nothing is in the way, and Get-BsnHelp puts it in front of the
    # comment-based help of a command for a culture
    # (Get-BsnHelp.XmlHelp.Tests.ps1). These tests build it and read what
    # it wrote against the pages it comes from, and the builder against
    # files that must not pass.
    $script:RepositoryRoot = Split-Path -Parent -Path (Split-Path -Parent -Path $moduleRoot)
    $script:SourceDirectory = Join-Path -Path $script:RepositoryRoot -ChildPath 'src'
    $script:DocsDirectory = Join-Path -Path $script:RepositoryRoot -ChildPath 'docs'
    $script:BuildScript = Join-Path -Path $script:RepositoryRoot -ChildPath 'tools/Build-BsnCommandHelp.ps1'
    $script:StringsFile = Join-Path -Path (Split-Path -Parent -Path $script:BuildScript) -ChildPath 'Build-BsnCommandHelp.strings.json'

    # The builder's functions, without building anything: the script runs
    # its build only when it is run, not when it is dot-sourced. Its
    # param() block leaves its typed variables in this scope when it is
    # dot-sourced (a [string[]] $Culture turns a string assigned to
    # $culture into an array): they go out again.
    . $script:BuildScript
    Remove-Variable -Name RepoRoot, Culture, SourceDirectory, OutputDirectory, PassThru -Scope Local -ErrorAction SilentlyContinue

    # The strings of the build, per culture. Read as UTF-8: this file is
    # ASCII-only, as every script of the repository is, and holds no
    # Persian text itself.
    $script:Strings = ConvertFrom-Json -InputObject ([System.IO.File]::ReadAllText($script:StringsFile, [System.Text.Encoding]::UTF8))

    # The cultures of the online help.
    $script:Cultures = @($script:Strings.PSObject.Properties | ForEach-Object -Process { $_.Name } | Sort-Object)
    $script:CommandNamespace = 'http://schemas.microsoft.com/maml/dev/command/2004/10'
    $script:MamlNamespace = 'http://schemas.microsoft.com/maml/2004/10'
    $script:DevNamespace = 'http://schemas.microsoft.com/maml/dev/2004/10'

    function Find-BsnTestNode {
        # The nodes a path of local names points to from a node:
        # 'description/para' is every para under every description child
        # of the node, one level per name. A help file has three
        # namespaces; the local names alone say enough for these tests.
        param($Node, [string]$Path)

        $current = @($Node)
        foreach ($name in ($Path -split '/')) {
            $step = "*[local-name()='{0}']" -f $name
            $current = @($current | ForEach-Object -Process { $_.SelectNodes($step) } | ForEach-Object -Process { $_ })
        }
        return $current
    }

    function Find-BsnTestDescendant {
        # Every descendant of a node with a local name, at any depth.
        param($Node, [string]$Name)

        $step = ".//*[local-name()='{0}']" -f $Name
        return @($Node.SelectNodes($step))
    }

    function Get-BsnTestNodeText {
        # The text of the first node a path points to.
        param($Node, [string]$Path)

        $found = @(Find-BsnTestNode -Node $Node -Path $Path)
        if ($found.Count -eq 0) { return $null }
        return $found[0].InnerText
    }

    function Get-BsnTestPageTitle {
        # The title of a page: the text of its first heading of level 1.
        param([string]$Path)

        foreach ($line in (Get-Content -LiteralPath $Path -Encoding UTF8)) {
            if ($line -match '^#\s+(.+)$') {
                return $Matches[1].Trim()
            }
        }
        return $null
    }

    function Get-BsnTestPageSynopsis {
        # The synopsis a page gives its command: its first paragraph after
        # the title, as plain text (code spans and emphasis lose their
        # markers, a link keeps its text).
        param([string]$Path)

        $afterTitle = $false
        $paragraph = @()
        foreach ($line in (Get-Content -LiteralPath $Path -Encoding UTF8)) {
            if (-not $afterTitle) {
                if ($line -match '^#\s+') { $afterTitle = $true }
                continue
            }
            if ($line.Trim() -eq '') {
                if ($paragraph.Count -gt 0) { break }
                continue
            }
            $paragraph += $line.Trim()
        }
        $text = [regex]::Replace(($paragraph -join ' '), '\[([^\]]+)\]\([^)]+\)', '$1')
        $text = $text -replace '\*\*', ''
        return $text.Replace('`', '').Trim()
    }

    function Get-BsnTestPageSection {
        # The lines of one section of a page: from its heading of level 2
        # to the next one. A section of the build (Examples, Parameters,
        # ...) is given by its key and the culture, so that a Persian
        # title comes from the strings file and not from this file; a
        # prose section by its title as the page has it.
        param([string]$Path, [string]$Title)

        $inside = $false
        $section = @()
        foreach ($line in (Get-Content -LiteralPath $Path -Encoding UTF8)) {
            if ($line -match '^## ') {
                if ($inside) { break }
                $inside = ($line -eq ('## ' + $Title))
                continue
            }
            if ($inside) { $section += $line }
        }
        return $section
    }

    function Get-BsnTestPageParameterText {
        # The description a page gives a parameter: the text of its bullet
        # in the section of the parameters, continuation lines included,
        # as plain text. A bullet may name several parameters, separated
        # by the comma of the page's language (the Arabic comma in the
        # Persian pages: U+060C, as an escape that keeps this file ASCII).
        param([string]$Path, [string]$Culture, [string]$Parameter)

        $title = [string]$script:Strings.$Culture.Sections.Parameters
        $lines = @(Get-BsnTestPageSection -Path $Path -Title $title)
        for ($index = 0; $index -lt $lines.Count; $index++) {
            if ($lines[$index] -notmatch '^- (?<names>(?:\*\*[^*]+\*\*(?:[,\u060C]\s*)?)+)\s+-\s+(?<description>.*)$') { continue }
            $names = @([regex]::Matches($Matches['names'], '\*\*([^*]+)\*\*') | ForEach-Object -Process { $_.Groups[1].Value })
            if ($names -notcontains $Parameter) { continue }
            $text = $Matches['description']
            while (($index + 1) -lt $lines.Count -and $lines[$index + 1] -match '^\s+\S') {
                $index++
                $text += ' ' + $lines[$index].Trim()
            }
            return ($text -replace '\*\*', '').Replace('`', '').Trim()
        }
        return $null
    }

    function Get-BsnTestHelpDocument {
        # A help file as XML document.
        param([string]$Path)

        $document = New-Object System.Xml.XmlDocument
        $document.Load($Path)
        return $document
    }

    function Get-BsnTestCommandNode {
        # The <command:command> element of one command in a help document.
        param($Document, [string]$Command)

        foreach ($node in @(Find-BsnTestNode -Node $Document.DocumentElement -Path 'command')) {
            if ($node.NamespaceURI -ne $script:CommandNamespace) { continue }
            if ((Get-BsnTestNodeText -Node $node -Path 'details/name') -eq $Command) {
                return $node
            }
        }
        return $null
    }

    function Get-BsnTestParameterNode {
        # The element of one parameter in the parameters section of a command.
        param($Node, [string]$Parameter)

        foreach ($candidate in @(Find-BsnTestNode -Node $Node -Path 'parameters/parameter')) {
            if ((Get-BsnTestNodeText -Node $candidate -Path 'name') -eq $Parameter) {
                return $candidate
            }
        }
        return $null
    }

    function Get-BsnTestBrokenHelpFile {
        # A help file with one deliberate defect, written for a test.
        param([string]$Path, [string]$Defect)

        $template = [System.IO.File]::ReadAllText((Get-BsnTestPage -Command 'Suspend-Computer' -Culture 'en-US').HelpFile)
        $text = switch ($Defect) {
            'not-well-formed' { $template.Replace('</command:details>', '</command:detals>') }
            'extra-at-the-top' { $template.Replace('<?xml version="1.0" encoding="utf-8"?>', '<?xml version="1.0" encoding="utf-8"?><!-- a comment -->') }
            'no-help-items' { $template.Replace('<helpItems schema="maml"', '<items schema="maml"').Replace('</helpItems>', '</items>') }
            'foreign-element' { $template -replace '(<helpItems[^>]*>)', '$1<stray:note xmlns:stray="urn:x" />' }
            'paragraph-at-the-top' { $template -replace '(<helpItems[^>]*>)', '$1<maml:para xmlns:maml="http://schemas.microsoft.com/maml/2004/10">text</maml:para>' }
            'details-in-maml-namespace' { $template.Replace('<command:details>', '<maml:details>').Replace('</command:details>', '</maml:details>') }
            'section-missing' { $template -replace '(?s)\s*<command:returnValues\s*/>', '' }
            'section-in-maml-namespace' { $template.Replace('<command:relatedLinks>', '<maml:relatedLinks>').Replace('</command:relatedLinks>', '</maml:relatedLinks>') }
            'no-syntax-item' { $template -replace '(?s)<command:syntax>.*?</command:syntax>', '<command:syntax></command:syntax>' }
            'parameter-attribute-missing' { $template.Replace(' aliases="none"', '') }
            'pipeline-input-vocabulary' { $template.Replace('pipelineInput="True (ByValue, ByPropertyName)"', 'pipelineInput="byValue,byPropertyName"') }
            'no-link-address' { $template -replace '(?s)<maml:uri>.*?</maml:uri>', '' }
            'parameter-undescribed' { $template -replace '(?s)(<maml:name>Force</maml:name>\s*)<maml:description>.*?</maml:description>', '$1<maml:description><maml:para /></maml:description>' }
            default { throw ("No defect named '{0}'." -f $Defect) }
        }
        if ($text -ceq $template) {
            throw ("The defect '{0}' does not change the file; the test would test nothing." -f $Defect)
        }
        [System.IO.File]::WriteAllText($Path, $text, (New-Object System.Text.UTF8Encoding($true)))
        return $Path
    }

    function Copy-BsnTestSourceTree {
        # src/ as a fresh checkout has it, under a folder of the test
        # drive: every file git keeps there, and nothing a build makes
        # (no interop assembly in lib/, no generated help), copied from
        # the working tree.
        param([string]$Destination)

        foreach ($relative in @(git -C $script:RepositoryRoot ls-files -- src)) {
            $target = Join-Path -Path $Destination -ChildPath $relative
            $null = New-Item -ItemType Directory -Path (Split-Path -Parent -Path $target) -Force
            Copy-Item -LiteralPath (Join-Path -Path $script:RepositoryRoot -ChildPath $relative) -Destination $target -Force
        }
    }

    function Test-BsnTestModuleLoadable {
        # Whether a module of the repository loads in this session, and
        # loads it when it can. The engine states a command's parameters
        # only for a module that is loaded. Bsn.Host and
        # Bsn.SystemManagement need their compiled interop assembly,
        # which ./build.ps1 makes: without a build they cannot be loaded,
        # and a test that compares the build against the engine leaves
        # them out (it never does under ./build.ps1, which builds first).
        param([string]$ManifestPath)

        try {
            $null = Import-Module -Name $ManifestPath -Force -ErrorAction Stop
            return $true
        }
        catch {
            Remove-Module -Name (Split-Path -Leaf -Path (Split-Path -Parent -Path $ManifestPath)) -Force -ErrorAction SilentlyContinue
            return $false
        }
    }

    function Get-BsnTestEngineSignature {
        # What the engine states about the parameters of a loaded command,
        # in the shape the build gives the signature it reads from a
        # module's files (Get-BsnCommandSignature): the two are compared
        # fact by fact.
        param([System.Management.Automation.CommandInfo]$Command)

        $parameterSets = @(
            foreach ($parameterSet in $Command.ParameterSets) {
                [pscustomobject]@{
                    Name       = $parameterSet.Name
                    Parameters = @(
                        foreach ($parameterInfo in $parameterSet.Parameters) {
                            $attribute = @($parameterInfo.Attributes | Where-Object -FilterScript { $_ -is [System.Management.Automation.ParameterAttribute] })[0]
                            [pscustomobject]@{
                                Name                            = $parameterInfo.Name
                                IsMandatory                     = $parameterInfo.IsMandatory
                                Position                        = $parameterInfo.Position
                                Aliases                         = @($parameterInfo.Aliases)
                                SupportsWildcards               = $parameterInfo.SupportsWildcards
                                ValueFromPipeline               = [bool]$attribute.ValueFromPipeline
                                ValueFromPipelineByPropertyName = [bool]$attribute.ValueFromPipelineByPropertyName
                                TypeName                        = (Get-BsnHelpTypeName -Type $parameterInfo.ParameterType)
                                IsArray                         = $parameterInfo.ParameterType.IsArray
                            }
                        }
                    )
                }
            }
        )
        return [pscustomobject]@{ Name = $Command.Name; ParameterSets = $parameterSets }
    }

    function Format-BsnTestSignature {
        # The parameters of a signature as lines, to compare two of them.
        param($Signature)

        return @(
            foreach ($parameterSet in $Signature.ParameterSets) {
                '[{0}]' -f $parameterSet.Name
                foreach ($parameter in $parameterSet.Parameters) {
                    '    {0,-16} mandatory={1,-5} position={2,-3} byValue={3,-5} byProperty={4,-5} wildcards={5,-5} array={6,-5} aliases=[{7}] type={8}' -f (
                        $parameter.Name, $parameter.IsMandatory, $parameter.Position, $parameter.ValueFromPipeline, $parameter.ValueFromPipelineByPropertyName, $parameter.SupportsWildcards, $parameter.IsArray, (@($parameter.Aliases) -join ','), $parameter.TypeName
                    )
                }
            }
        )
    }

    # The pages of the commands: one row per culture and command. The
    # help files are build outputs - the repository keeps none - so the
    # build runs once here, into a folder of the test drive, and every
    # row points at what it wrote: the tests below read those files.
    # Nothing is imported for them: which commands a module has is what
    # its manifest says.
    $script:OriginalModulePath = $env:PSModulePath
    $env:PSModulePath = $script:SourceDirectory + [System.IO.Path]::PathSeparator + $env:PSModulePath
    $script:BuiltDirectory = Join-Path -Path $TestDrive -ChildPath 'built'
    $script:Pages = @(
        foreach ($moduleDirectory in (Get-ChildItem -LiteralPath $script:SourceDirectory -Directory | Sort-Object -Property Name)) {
            $manifestPath = Join-Path -Path $moduleDirectory.FullName -ChildPath ($moduleDirectory.Name + '.psd1')
            if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
                continue
            }
            $exported = @((Import-PowerShellDataFile -LiteralPath $manifestPath).FunctionsToExport)
            foreach ($cultureName in $script:Cultures) {
                $cultureDirectory = Join-Path -Path $script:DocsDirectory -ChildPath $cultureName
                if (-not (Test-Path -LiteralPath $cultureDirectory -PathType Container)) {
                    continue
                }
                foreach ($page in (Get-ChildItem -LiteralPath $cultureDirectory -File -Filter '*.md')) {
                    $commandName = Get-BsnTestPageTitle -Path $page.FullName
                    if ($commandName -and ($exported -contains $commandName)) {
                        $relativeFile = Join-Path -Path (Join-Path -Path $moduleDirectory.Name -ChildPath $cultureName) -ChildPath ($moduleDirectory.Name + '-Help.xml')
                        [pscustomobject]@{
                            Module       = $moduleDirectory.Name
                            Culture      = $cultureName
                            Command      = $commandName
                            Page         = $page.FullName
                            RelativeFile = $relativeFile
                            HelpFile     = Join-Path -Path $script:BuiltDirectory -ChildPath $relativeFile
                        }
                    }
                }
            }
        }
    )
    $null = @(& $script:BuildScript -RepoRoot $script:RepositoryRoot -OutputDirectory $script:BuiltDirectory 6>$null)

    function Get-BsnTestPage {
        param([string]$Command, [string]$Culture)

        return @($script:Pages | Where-Object { $_.Command -eq $Command -and $_.Culture -eq $Culture })[0]
    }

    function Invoke-BsnTestModuleCleanup {
        # Removes every module this file loaded (AfterAll): the session is
        # left as this file found it, Bsn.Core excepted.
        foreach ($module in @(Get-Module)) {
            if ($module.Name -eq 'Bsn.Core') {
                continue
            }
            if ($script:ModulesBefore -notcontains ($module.Name + '|' + $module.ModuleBase)) {
                Remove-Module -ModuleInfo $module -Force -ErrorAction 'SilentlyContinue'
            }
        }
    }
}

AfterAll {
    $env:PSModulePath = $script:OriginalModulePath
    Invoke-BsnTestModuleCleanup
}

Describe 'The XML command help of the culture folders' {
    It 'writes a help file for every cmdlet page, into the folder of its module and culture, and nothing else' {
        $script:Pages.Count | Should -BeGreaterThan 0
        $expected = @($script:Pages | ForEach-Object -Process { $_.RelativeFile } | Sort-Object -Unique)
        $actual = @(Get-ChildItem -LiteralPath $script:BuiltDirectory -Recurse -File | ForEach-Object -Process { $_.FullName.Substring($script:BuiltDirectory.Length + 1) } | Sort-Object)
        Compare-Object -ReferenceObject $expected -DifferenceObject $actual | Should -BeNullOrEmpty -Because 'the build writes exactly the help files of the cmdlet pages'

        foreach ($page in $script:Pages) {
            Test-Path -LiteralPath $page.HelpFile -PathType Leaf | Should -BeTrue -Because ("the {0} page of {1} must have its help file in {2}" -f $page.Culture, $page.Command, $page.HelpFile)
            $document = Get-BsnTestHelpDocument -Path $page.HelpFile
            (Get-BsnTestCommandNode -Document $document -Command $page.Command) | Should -Not -BeNullOrEmpty -Because ("{0} must document {1}" -f (Split-Path -Leaf -Path $page.HelpFile), $page.Command)
        }
    }

    It 'writes into the culture folders of the modules when no output folder is given, touches nothing else there, and imports no module' {
        # The way ./build.ps1 runs it: no -OutputDirectory, so the files
        # go where Get-Help looks for them. On src/ as a fresh checkout
        # has it - every file git keeps, none a build makes - so that
        # a checkout without the compiled interop assemblies is shown
        # to be enough (the help site's runner has none), and so that
        # what appears is exactly the help.
        $staged = Join-Path -Path $TestDrive -ChildPath 'fresh-checkout'
        Copy-BsnTestSourceTree -Destination $staged
        $before = @(Get-ChildItem -LiteralPath $staged -Recurse -File | ForEach-Object -Process { $_.FullName.Substring($staged.Length + 1) } | Sort-Object)
        @($before | Where-Object { $_ -match '-Help\.xml$' -and $_ -notmatch '^src[\\/]Bsn\.[^\\/]+[\\/]tests[\\/]' }) | Should -BeNullOrEmpty -Because 'the repository keeps no XML command help: it is a build output'
        $modulesBefore = @(Get-Module | ForEach-Object -Process { $_.Name + '|' + $_.ModuleBase } | Sort-Object)

        $null = @(& $script:BuildScript -RepoRoot $script:RepositoryRoot -SourceDirectory (Join-Path -Path $staged -ChildPath 'src') 6>$null)

        $after = @(Get-ChildItem -LiteralPath $staged -Recurse -File | ForEach-Object -Process { $_.FullName.Substring($staged.Length + 1) } | Sort-Object)
        $added = @(Compare-Object -ReferenceObject $before -DifferenceObject $after | Where-Object -FilterScript { $_.SideIndicator -eq '=>' } | ForEach-Object -Process { $_.InputObject })
        $expected = @($script:Pages | ForEach-Object -Process { 'src' + [System.IO.Path]::DirectorySeparatorChar + $_.RelativeFile } | Sort-Object -Unique)
        Compare-Object -ReferenceObject $expected -DifferenceObject $added | Should -BeNullOrEmpty -Because 'the build adds exactly the help files, next to the about topics of the culture folders'
        foreach ($page in $script:Pages) {
            $inPlace = [System.IO.File]::ReadAllText((Join-Path -Path $staged -ChildPath ('src' + [System.IO.Path]::DirectorySeparatorChar + $page.RelativeFile)))
            $inPlace | Should -Be ([System.IO.File]::ReadAllText($page.HelpFile)) -Because ("{0}: built in place is built into a folder" -f $page.RelativeFile)
        }
        @(Get-Module | ForEach-Object -Process { $_.Name + '|' + $_.ModuleBase } | Sort-Object) | Should -Be $modulesBefore -Because 'the build reads the modules; it imports none'
    }

    It 'carries nothing that changes without its pages, so a release does not make it stale' {
        foreach ($page in $script:Pages) {
            $document = Get-BsnTestHelpDocument -Path $page.HelpFile
            $commands = @(Find-BsnTestNode -Node $document.DocumentElement -Path 'command')
            $commands.Count | Should -BeGreaterThan 0 -Because 'the file holds commands'
            foreach ($command in $commands) {
                @(Find-BsnTestDescendant -Node $command -Name 'version') | Should -BeNullOrEmpty -Because ("{0}: a module version in the file is older than the manifest after the release that bumps it" -f $page.RelativeFile)
            }
        }
    }

    It 'names the section titles of its strings file as the pages do, in every culture' {
        # A section is found by its title. A title that no page has any
        # more (a page was retitled) would silently turn the section into
        # prose, and the help would lose its parameters or examples.
        foreach ($culture in $script:Cultures) {
            $headings = @{}
            Get-ChildItem -LiteralPath (Join-Path -Path $script:DocsDirectory -ChildPath $culture) -File -Filter '*.md' | ForEach-Object -Process {
                Get-Content -LiteralPath $_.FullName -Encoding UTF8 | Where-Object { $_ -match '^## ' } | ForEach-Object -Process { $headings[$_.Substring(3).Trim()] = $true }
            }
            foreach ($section in $script:Strings.$culture.Sections.PSObject.Properties) {
                $headings.ContainsKey([string]$section.Value) | Should -BeTrue -Because ("the {0} title of the section {1} is a heading of no {2} page" -f $culture, $section.Name, $culture)
            }
        }
    }

    It 'is the same file on Windows PowerShell 5.1: the build does not depend on the edition' {
        # The parameter sets of a command differ between the editions in
        # their common parameters (-ProgressAction exists on PowerShell 7
        # only). The build leaves those out, so one file serves both: what
        # Windows PowerShell 5.1 builds is what PowerShell 7 builds, byte
        # for byte. Both are built into the test drive for that (the
        # PowerShell 7 build is the one of BeforeAll).
        if ([System.Environment]::OSVersion.Platform -ne [System.PlatformID]::Win32NT) {
            Set-ItResult -Skipped -Because 'Windows PowerShell 5.1 exists only on Windows.'
        }
        $windowsPowerShell = Get-Command -Name 'powershell.exe' -ErrorAction SilentlyContinue
        if (-not $windowsPowerShell) {
            Set-ItResult -Skipped -Because 'Windows PowerShell 5.1 was not found on PATH.'
        }

        $builtHere = $script:BuiltDirectory
        $built = Join-Path -Path $TestDrive -ChildPath 'built-51'
        $runnerPath = Join-Path -Path $TestDrive -ChildPath 'windows-powershell-help-build-runner.ps1'
        $resultPath = Join-Path -Path $TestDrive -ChildPath 'windows-powershell-help-build-result.json'
        @'
param([string]$SourceDirectory, [string]$BuildScript, [string]$RepositoryRoot, [string]$OutputDirectory, [string]$ResultPath)
$ErrorActionPreference = 'Stop'
# A module path of this edition's own. A child started with Start-Process
# inherits the module path of the PowerShell 7 that starts it, and under
# that one Windows PowerShell does not find the script functions of its
# own Microsoft.PowerShell.Utility (Import-PowerShellDataFile).
$machinePath = [System.Environment]::GetEnvironmentVariable('PSModulePath', 'Machine')
if (-not $machinePath) { $machinePath = Join-Path -Path $PSHOME -ChildPath 'Modules' }
$env:PSModulePath = $machinePath + [System.IO.Path]::PathSeparator + $SourceDirectory
$result = [ordered]@{ Edition = $PSVersionTable.PSEdition; Version = $PSVersionTable.PSVersion.ToString() }
try {
    $null = & $BuildScript -RepoRoot $RepositoryRoot -OutputDirectory $OutputDirectory 6>$null
}
catch {
    $result.Error = ($_ | Out-String)
}
[System.IO.File]::WriteAllText($ResultPath, ($result | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
'@ | Set-Content -LiteralPath $runnerPath -Encoding UTF8

        $process = Start-Process -FilePath $windowsPowerShell.Source -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File',
            ('"{0}"' -f $runnerPath),
            ('"{0}"' -f $script:SourceDirectory),
            ('"{0}"' -f $script:BuildScript),
            ('"{0}"' -f $script:RepositoryRoot),
            ('"{0}"' -f $built),
            ('"{0}"' -f $resultPath)
        ) -WindowStyle 'Hidden' -PassThru
        if (-not $process.WaitForExit(180000)) {
            $process.Kill()
            throw 'Windows PowerShell 5.1 did not finish within 180 seconds.'
        }
        $outcome = Get-Content -LiteralPath $resultPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $outcome.Error | Should -BeNullOrEmpty
        $outcome.Edition | Should -Be 'Desktop'

        foreach ($page in $script:Pages) {
            $builtHereBytes = [System.IO.File]::ReadAllBytes((Join-Path -Path $builtHere -ChildPath $page.RelativeFile))
            $builtBytes = [System.IO.File]::ReadAllBytes((Join-Path -Path $built -ChildPath $page.RelativeFile))
            [System.Linq.Enumerable]::SequenceEqual($builtHereBytes, $builtBytes) | Should -BeTrue -Because ("{0}: Windows PowerShell 5.1 must build what PowerShell 7 builds from the same pages, byte for byte" -f $page.RelativeFile)
        }
    }
}


Describe 'What the build makes of a page' {
    It 'gives each command the synopsis of its page' {
        foreach ($page in $script:Pages) {
            $node = Get-BsnTestCommandNode -Document (Get-BsnTestHelpDocument -Path $page.HelpFile) -Command $page.Command
            (Get-BsnTestNodeText -Node $node -Path 'details/description/para') | Should -Be (Get-BsnTestPageSynopsis -Path $page.Page) -Because ("the synopsis of {0} in {1} is the first paragraph of its page" -f $page.Command, $page.Culture)
        }
    }

    It 'describes the parameters with the placement of the command and the text of the page, as the in-box help writes them' {
        foreach ($culture in $script:Cultures) {
            $page = Get-BsnTestPage -Command 'Suspend-Computer' -Culture $culture
            $node = Get-BsnTestCommandNode -Document (Get-BsnTestHelpDocument -Path $page.HelpFile) -Command 'Suspend-Computer'
            $parameters = @(Find-BsnTestNode -Node $node -Path 'parameters/parameter')
            $names = @($parameters | ForEach-Object -Process { Get-BsnTestNodeText -Node $_ -Path 'name' })
            $names | Should -Be @('After', 'ComputerName', 'Confirm', 'Force', 'Hibernate', 'WhatIf')

            $computerName = Get-BsnTestParameterNode -Node $node -Parameter 'ComputerName'
            $computerName.GetAttribute('required') | Should -Be 'false'
            $computerName.GetAttribute('position') | Should -Be '0'
            $computerName.GetAttribute('pipelineInput') | Should -Be 'True (ByValue, ByPropertyName)'
            (Get-BsnTestNodeText -Node $computerName -Path 'parameterValue') | Should -Be 'System.String[]'

            $after = Get-BsnTestParameterNode -Node $node -Parameter 'After'
            $after.GetAttribute('position') | Should -Be 'named'
            $text = Get-BsnTestPageParameterText -Path $page.Page -Culture $culture -Parameter 'After'
            $description = Get-BsnTestNodeText -Node $after -Path 'description/para'
            $description | Should -BeLike ('*' + $text.Substring(0, 30) + '*') -Because 'the description of the page, its lines joined'
            if ($culture -eq 'en-US') {
                $description | Should -Be ($text.Substring(0, 1).ToUpperInvariant() + $text.Substring(1)) -Because 'it starts with a capital letter in the help: the name of the parameter stands above it'
            }
        }
    }

    It 'keeps the metadata of every parameter in the vocabulary of the engine' {
        $seen = 0
        foreach ($page in $script:Pages) {
            $document = Get-BsnTestHelpDocument -Path $page.HelpFile
            foreach ($command in @(Find-BsnTestNode -Node $document.DocumentElement -Path 'command')) {
                $parameters = @(Find-BsnTestNode -Node $command -Path 'syntax/syntaxItem/parameter') + @(Find-BsnTestNode -Node $command -Path 'parameters/parameter')
                foreach ($parameter in $parameters) {
                    $seen++
                    $name = Get-BsnTestNodeText -Node $parameter -Path 'name'
                    foreach ($attribute in 'required', 'variableLength', 'globbing', 'pipelineInput', 'position', 'aliases') {
                        $parameter.HasAttribute($attribute) | Should -BeTrue -Because ("{0}, parameter {1}: the attribute {2}" -f $page.RelativeFile, $name, $attribute)
                    }
                    $parameter.GetAttribute('pipelineInput') | Should -Match '^(False|True \(ByValue\)|True \(ByPropertyName\)|True \(ByValue, ByPropertyName\))$' -Because ("{0}, parameter {1}: the text the engine prints in the table of the parameters" -f $page.RelativeFile, $name)
                    (Get-BsnTestNodeText -Node $parameter -Path 'parameterValue') | Should -Match '^[A-Za-z][\w.\[\]]*$' -Because ("{0}, parameter {1}: the full name of the type" -f $page.RelativeFile, $name)
                }
            }
        }
        $seen | Should -BeGreaterThan 100 -Because 'the parameters of the syntax items and of the lists, of every file'
    }

    It 'leaves the common parameters to the engine, so one file serves both editions' {
        # -ProgressAction is a common parameter of PowerShell 7 only, and
        # a common parameter the page does not describe is not in the file.
        $seen = 0
        foreach ($page in $script:Pages) {
            $document = Get-BsnTestHelpDocument -Path $page.HelpFile
            foreach ($command in @(Find-BsnTestNode -Node $document.DocumentElement -Path 'command')) {
                $names = @(Find-BsnTestNode -Node $command -Path 'parameters/parameter' | ForEach-Object -Process { Get-BsnTestNodeText -Node $_ -Path 'name' })
                $seen += $names.Count
                @($names | Where-Object { $_ -in @([System.Management.Automation.PSCmdlet]::CommonParameters) }) | Should -BeNullOrEmpty -Because ("{0}: the engine prints [<CommonParameters>]" -f $page.RelativeFile)
            }
        }
        $seen | Should -BeGreaterThan 100 -Because 'the parameters were looked at'
    }

    It 'gives -WhatIf and -Confirm the sentence of the culture where the page has none, and the words of the page where it has' {
        $undocumented = Get-BsnTestPage -Command 'Suspend-Computer' -Culture 'fa-IR'
        $node = Get-BsnTestCommandNode -Document (Get-BsnTestHelpDocument -Path $undocumented.HelpFile) -Command 'Suspend-Computer'
        $whatIf = Get-BsnTestParameterNode -Node $node -Parameter 'WhatIf'
        (Get-BsnTestNodeText -Node $whatIf -Path 'description/para') | Should -Be ([string]$script:Strings.'fa-IR'.ParameterDescriptions.WhatIf)
        (Get-BsnTestPageParameterText -Path $undocumented.Page -Culture 'fa-IR' -Parameter 'WhatIf') | Should -BeNullOrEmpty -Because 'the page does not describe it'

        $documented = Get-BsnTestPage -Command 'Stop-InteractiveTranscript' -Culture 'en-US'
        $node = Get-BsnTestCommandNode -Document (Get-BsnTestHelpDocument -Path $documented.HelpFile) -Command 'Stop-InteractiveTranscript'
        $whatIf = Get-BsnTestParameterNode -Node $node -Parameter 'WhatIf'
        $text = Get-BsnTestPageParameterText -Path $documented.Page -Culture 'en-US' -Parameter 'WhatIf'
        $text | Should -Not -BeNullOrEmpty
        (Get-BsnTestNodeText -Node $whatIf -Path 'description/para') | Should -Be $text
        $text | Should -Not -Be ([string]$script:Strings.'en-US'.ParameterDescriptions.WhatIf) -Because 'the page has its own words for it'
    }

    It 'describes a parameter of the English file with the comment-based help of the function where the page is silent, and never in another culture' {
        # The pages of Bsn.Host describe no parameters. The comment-based
        # help of the functions does: it is English, and the source of
        # truth of the English documentation. A file of another culture
        # carries its own language only.
        $english = Get-BsnTestPage -Command 'ConvertTo-BsnAuditRecord' -Culture 'en-US'
        $node = Get-BsnTestCommandNode -Document (Get-BsnTestHelpDocument -Path $english.HelpFile) -Command 'ConvertTo-BsnAuditRecord'
        $path = Get-BsnTestParameterNode -Node $node -Parameter 'Path'
        $signature = Get-BsnCommandSignature -ModuleBase (Join-Path -Path $script:SourceDirectory -ChildPath 'Bsn.Host') -FunctionName 'ConvertTo-BsnAuditRecord'
        $fromCommentHelp = @(Get-BsnCommentParameterDescription -Definition $signature.Definition -Name 'Path')
        $fromCommentHelp.Count | Should -BeGreaterThan 0
        @(Find-BsnTestNode -Node $path -Path 'description/para' | ForEach-Object -Process { $_.InnerText }) | Should -Be $fromCommentHelp
        if (Test-BsnTestModuleLoadable -ManifestPath (Join-Path -Path $script:SourceDirectory -ChildPath 'Bsn.Host/Bsn.Host.psd1')) {
            # The same text Get-Help shows for the parameter of the function.
            $shown = @((Get-Help -Name 'ConvertTo-BsnAuditRecord' -Parameter 'Path').description.Text | ForEach-Object -Process { ($_ -replace '\s*\r?\n\s*', ' ').Trim() } | Where-Object { $_ })
            ($shown -join ' ') | Should -Be ($fromCommentHelp -join ' ') -Because 'the reader of the English file gets what the reader of the comment-based help gets'
        }

        $persian = Get-BsnTestPage -Command 'ConvertTo-BsnAuditRecord' -Culture 'fa-IR'
        $node = Get-BsnTestCommandNode -Document (Get-BsnTestHelpDocument -Path $persian.HelpFile) -Command 'ConvertTo-BsnAuditRecord'
        $path = Get-BsnTestParameterNode -Node $node -Parameter 'Path'
        @(Find-BsnTestNode -Node $path -Path 'description/para' | Where-Object { $_.InnerText.Trim() }).Count | Should -Be 0 -Because 'no English text in the Persian file'
        (Get-BsnTestNodeText -Node $path -Path 'parameterValue') | Should -Be 'System.String' -Because 'the parameter is still there, with what the command says of it'
    }

    It 'turns a table of the page into a paragraph per row' {
        # A pipe table is wider than a console line and the console draws
        # no lines: every row of the body becomes
        # '- first cell - second column: value; third column: value'.
        $page = Get-BsnTestPage -Command 'Suspend-Computer' -Culture 'en-US'
        $node = Get-BsnTestCommandNode -Document (Get-BsnTestHelpDocument -Path $page.HelpFile) -Command 'Suspend-Computer'
        $paragraphs = @(Find-BsnTestNode -Node $node -Path 'description/para' | ForEach-Object -Process { $_.InnerText })

        # The table stands in the prose section "Platform support" (a
        # title of the English page; the build treats it as prose).
        $section = @(Get-BsnTestPageSection -Path $page.Page -Title 'Platform support')
        $rows = @($section | Where-Object { $_ -match '^\s*\|.*\|\s*$' -and $_ -notmatch '^\s*\|[\s:|-]+\|\s*$' })
        $rows.Count | Should -Be 4 -Because 'a head row and three platforms'
        $platforms = @($paragraphs | Where-Object { $_ -match '^- (Windows|Linux|macOS) - ' })
        $platforms.Count | Should -Be 3
        $platforms[0] | Should -Be '- Windows - Sleep: SetSuspendState (powrprof.dll P/Invoke); Hibernate: SetSuspendState(hibernate: true)'
        @($paragraphs | Where-Object { $_ -match '\|' }) | Should -BeNullOrEmpty -Because 'no pipes of a table reach the console'
    }

    It 'takes the code blocks of the Usage section as the examples of a page without an Examples section' {
        $page = Get-BsnTestPage -Command 'ConvertTo-BsnAuditRecord' -Culture 'fa-IR'
        $node = Get-BsnTestCommandNode -Document (Get-BsnTestHelpDocument -Path $page.HelpFile) -Command 'ConvertTo-BsnAuditRecord'
        $examples = @(Find-BsnTestNode -Node $node -Path 'examples/example')

        $section = @(Get-BsnTestPageSection -Path $page.Page -Title ([string]$script:Strings.'fa-IR'.Sections.Usage))
        $inCode = $false
        $codeBlocks = @()
        $code = @()
        foreach ($line in $section) {
            if ($line -match '^```') {
                if ($inCode) { $codeBlocks += , @($code); $code = @() }
                $inCode = -not $inCode
                continue
            }
            if ($inCode) { $code += $line }
        }
        $codeBlocks.Count | Should -BeGreaterThan 0
        $examples.Count | Should -Be $codeBlocks.Count
        # Line endings aside: a file checked out on Windows carries CRLF.
        ((Get-BsnTestNodeText -Node $examples[0] -Path 'code') -replace "`r`n", "`n") | Should -Be ($codeBlocks[0] -join "`n")
        (Get-BsnTestNodeText -Node $examples[0] -Path 'title') | Should -Be ('{0} 1' -f [string]$script:Strings.'fa-IR'.Example)
        @(Find-BsnTestNode -Node $examples[0] -Path 'remarks/para').Count | Should -BeGreaterThan 0 -Because 'the text after the code block describes the example'
    }

    It 'gives the Outputs section its type, and the section its place' {
        $page = Get-BsnTestPage -Command 'Get-BsnOperatingSystem' -Culture 'en-US'
        $node = Get-BsnTestCommandNode -Document (Get-BsnTestHelpDocument -Path $page.HelpFile) -Command 'Get-BsnOperatingSystem'
        $value = @(Find-BsnTestNode -Node $node -Path 'returnValues/returnValue')[0]
        (Get-BsnTestNodeText -Node $value -Path 'type/name') | Should -Be 'BsnOperatingSystem'
        $paragraphs = @(Find-BsnTestNode -Node $value -Path 'description/para' | ForEach-Object -Process { $_.InnerText })
        $paragraphs[0] | Should -Be 'One of:' -Because 'the text of the page after the type, starting with a capital letter'
        @($paragraphs | Where-Object { $_ -match '^- (Windows|Linux|macOS|Unknown) - ' }).Count | Should -Be 4 -Because 'the table of the values, one paragraph per row'

        # The sections in the order of the in-box help.
        $order = @($node.ChildNodes | Where-Object { $_.NodeType -eq 'Element' } | ForEach-Object -Process { $_.LocalName })
        $order | Should -Be @('details', 'description', 'syntax', 'parameters', 'inputTypes', 'returnValues', 'alertSet', 'examples', 'relatedLinks')
    }

    It 'points at the page of its culture online, as the first link' {
        $page = Get-BsnTestPage -Command 'Suspend-Computer' -Culture 'fa-IR'
        $node = Get-BsnTestCommandNode -Document (Get-BsnTestHelpDocument -Path $page.HelpFile) -Command 'Suspend-Computer'
        $related = @(Find-BsnTestNode -Node $node -Path 'relatedLinks')[0]
        $related.NamespaceURI | Should -Be $script:CommandNamespace -Because 'Get-Help looks for the links there'
        $links = @(Find-BsnTestNode -Node $related -Path 'navigationLink')
        (Get-BsnTestNodeText -Node $links[0] -Path 'uri') | Should -Be 'https://bsvn.github.io/Lmt.Commons/fa-IR/Suspend-Computer.html'
        (Get-BsnTestNodeText -Node $links[0] -Path 'linkText') | Should -Be ([string]$script:Strings.'fa-IR'.Online)
    }

    It 'keeps the Markdown out of the help text' {
        # What must not survive is markup: a link, or a bold pair around
        # words. Asterisks that are text stay text (password=*** is a
        # masked value).
        foreach ($page in $script:Pages) {
            $document = Get-BsnTestHelpDocument -Path $page.HelpFile
            $paragraphs = @(Find-BsnTestDescendant -Node $document.DocumentElement -Name 'para' | ForEach-Object -Process { $_.InnerText })
            $paragraphs.Count | Should -BeGreaterThan 0 -Because ('the paragraphs were looked at: {0}' -f $page.RelativeFile)
            $marked = @($paragraphs | Where-Object { $_ -match '\]\(https?://|(?<![\w*])\*\*(?!\s)[^*\n]+(?<!\s)\*\*(?![\w*])' })
            $marked | Should -BeNullOrEmpty -Because ("a help paragraph carries plain text: the console does not render Markdown ({0})" -f (Split-Path -Leaf -Path $page.HelpFile))
        }
    }

    It 'is ASCII-only as a script, with its Persian text in a file that is read as UTF-8 on every edition' {
        # Windows PowerShell 5.1 reads a script without BOM as ANSI: a
        # Persian literal in the script would arrive as mojibake there.
        @([System.IO.File]::ReadAllBytes($script:BuildScript) | Where-Object { $_ -gt 127 }) | Should -BeNullOrEmpty -Because "$script:BuildScript is a script of the repository"
        @([System.IO.File]::ReadAllBytes($script:StringsFile) | Where-Object { $_ -gt 127 }).Count | Should -BeGreaterThan 0 -Because 'the strings file carries the Persian titles'
    }
}

Describe 'The check every written file has to pass' {
    # Assert-BsnCommandHelpFile runs for every file the build writes: the
    # check of Update-Help (a file it rejects is installed by nobody), and
    # the structure Get-Help reads. A check that cannot fail is none, so
    # each defect is shown to fail it, on this edition and on Windows
    # PowerShell 5.1, and the built files to pass it.
    #
    # One way a help file can be wrong, with the message of the check that
    # rejects it. A plain variable of this block: It -ForEach reads it
    # when the It is defined.
    $defects = @(
        [pscustomobject]@{ Defect = 'not-well-formed'; Message = '*not well-formed XML*' }
        [pscustomobject]@{ Defect = 'extra-at-the-top'; Message = '*an XML declaration and the helpItems element at the top, and nothing else*' }
        [pscustomobject]@{ Defect = 'no-help-items'; Message = '*The root element must be helpItems*' }
        [pscustomobject]@{ Defect = 'foreign-element'; Message = "*element under helpItems in the command namespace only, and 'note' is not*" }
        [pscustomobject]@{ Defect = 'paragraph-at-the-top'; Message = "*element under helpItems in the command namespace only, and 'para' is not*"; AlsoMessage = "*Update-Help rejects 'para': *not declared*" }
        [pscustomobject]@{ Defect = 'section-missing'; Message = '*the element returnValues is missing*' }
        [pscustomobject]@{ Defect = 'details-in-maml-namespace'; Message = '*details belongs in the command namespace*' }
        [pscustomobject]@{ Defect = 'section-in-maml-namespace'; Message = '*relatedLinks belongs in the command namespace*' }
        [pscustomobject]@{ Defect = 'no-syntax-item'; Message = '*no syntax item*' }
        [pscustomobject]@{ Defect = 'parameter-attribute-missing'; Message = '*parameter After: the attribute aliases is missing*' }
        [pscustomobject]@{ Defect = 'pipeline-input-vocabulary'; Message = "*pipelineInput is 'byValue,byPropertyName'*" }
        [pscustomobject]@{ Defect = 'no-link-address'; Message = '*no link with an address*' }
        [pscustomobject]@{ Defect = 'parameter-undescribed'; Message = '*parameter Force: no description*'; OnlyWhenDescribed = $true }
    )

    It -ForEach $defects -Name 'rejects a file that is <Defect>' {
        $defect = $_
        $path = Join-Path -Path $TestDrive -ChildPath ('broken-' + $defect.Defect + '.xml')
        $null = Get-BsnTestBrokenHelpFile -Path $path -Defect $defect.Defect

        if ($defect.OnlyWhenDescribed) {
            { Assert-BsnCommandHelpFile -Path $path } | Should -Not -Throw -Because 'a parameter without a description is a gap of the page, not a defect of the file'
        }
        $caught = { Assert-BsnCommandHelpFile -Path $path -EveryParameterDescribed:([bool]$defect.OnlyWhenDescribed) } | Should -Throw -ExpectedMessage $defect.Message -PassThru
        if ($defect.AlsoMessage) {
            $caught.Exception.Message | Should -BeLike $defect.AlsoMessage -Because 'the schema part of the check of Update-Help saw it too'
        }
    }

    It 'passes every built file, on this edition, with every parameter of the English files described' {
        foreach ($page in $script:Pages) {
            { Assert-BsnCommandHelpFile -Path $page.HelpFile -EveryParameterDescribed:($page.Culture -eq 'en-US') } | Should -Not -Throw -Because $page.RelativeFile
        }
    }

    It 'rejects the same files on Windows PowerShell 5.1, with the same messages' {
        if ([System.Environment]::OSVersion.Platform -ne [System.PlatformID]::Win32NT) {
            Set-ItResult -Skipped -Because 'Windows PowerShell 5.1 exists only on Windows.'
        }
        $windowsPowerShell = Get-Command -Name 'powershell.exe' -ErrorAction SilentlyContinue
        if (-not $windowsPowerShell) {
            Set-ItResult -Skipped -Because 'Windows PowerShell 5.1 was not found on PATH.'
        }

        # The broken files and what each has to be rejected over, for a
        # child process: the lists go through a file, because a command
        # line splits an array.
        $folder = Join-Path -Path $TestDrive -ChildPath 'broken-51'
        $null = New-Item -ItemType Directory -Path $folder -Force
        $requests = @(
            foreach ($defect in $defects) {
                [pscustomobject]@{
                    Path  = Get-BsnTestBrokenHelpFile -Path (Join-Path -Path $folder -ChildPath ($defect.Defect + '.xml')) -Defect $defect.Defect
                    Every = [bool]$defect.OnlyWhenDescribed
                    Message = [string]$defect.Message
                }
            }
        )
        $requestPath = Join-Path -Path $folder -ChildPath 'requests.json'
        $resultPath = Join-Path -Path $folder -ChildPath 'results.json'
        [System.IO.File]::WriteAllText($requestPath, (ConvertTo-Json -InputObject $requests -Depth 3), (New-Object System.Text.UTF8Encoding($false)))
        $runnerPath = Join-Path -Path $folder -ChildPath 'runner.ps1'
        @'
param([string]$BuildScript, [string]$RequestPath, [string]$ResultPath)
$ErrorActionPreference = 'Stop'
# A module path of this edition's own (see the build runner above).
$machinePath = [System.Environment]::GetEnvironmentVariable('PSModulePath', 'Machine')
if (-not $machinePath) { $machinePath = Join-Path -Path $PSHOME -ChildPath 'Modules' }
$env:PSModulePath = $machinePath
. $BuildScript
$results = @(
    foreach ($request in (ConvertFrom-Json -InputObject ([System.IO.File]::ReadAllText($RequestPath, [System.Text.Encoding]::UTF8)))) {
        $rejected = $false
        $message = ''
        try {
            Assert-BsnCommandHelpFile -Path $request.Path -EveryParameterDescribed:([bool]$request.Every)
        }
        catch {
            $rejected = $true
            $message = $_.Exception.Message
        }
        [pscustomobject]@{ Path = $request.Path; Message = $message; Rejected = $rejected }
    }
)
[System.IO.File]::WriteAllText($ResultPath, (ConvertTo-Json -InputObject @($results) -Depth 3), (New-Object System.Text.UTF8Encoding($false)))
'@ | Set-Content -LiteralPath $runnerPath -Encoding UTF8

        $process = Start-Process -FilePath $windowsPowerShell.Source -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File',
            ('"{0}"' -f $runnerPath),
            ('"{0}"' -f $script:BuildScript),
            ('"{0}"' -f $requestPath),
            ('"{0}"' -f $resultPath)
        ) -WindowStyle 'Hidden' -PassThru
        if (-not $process.WaitForExit(180000)) {
            $process.Kill()
            throw 'Windows PowerShell 5.1 did not finish within 180 seconds.'
        }
        if (-not (Test-Path -LiteralPath $resultPath)) {
            throw 'Windows PowerShell 5.1 wrote no result.'
        }
        $results = @(Get-Content -LiteralPath $resultPath -Raw -Encoding UTF8 | ConvertFrom-Json)
        $results.Count | Should -Be $defects.Count
        for ($index = 0; $index -lt $defects.Count; $index++) {
            $results[$index].Path | Should -Be $requests[$index].Path
            $results[$index].Rejected | Should -BeTrue -Because ('{0}, on Windows PowerShell 5.1' -f $defects[$index].Defect)
            $results[$index].Message | Should -BeLike $defects[$index].Message -Because ('{0}: the message of the check is the same on both editions' -f $defects[$index].Defect)
        }
    }

    It 'takes a parameter nothing describes for a defect of the English build, and names it' {
        $moduleFolder = Join-Path -Path $TestDrive -ChildPath 'undocumented'
        $null = New-Item -ItemType Directory -Path $moduleFolder -Force
        [System.IO.File]::WriteAllText((Join-Path -Path $moduleFolder -ChildPath 'Undocumented.psm1'), "function Get-BsnTestUndocumentedParameter { param([string]`$Forgotten) `$Forgotten }`n", (New-Object System.Text.UTF8Encoding($false)))
        $signature = Get-BsnCommandSignature -ModuleBase $moduleFolder -FunctionName 'Get-BsnTestUndocumentedParameter'
        $page = [pscustomobject]@{ Title = 'Get-BsnTestUndocumentedParameter'; Blocks = @() }

        { New-BsnCommandHelp -Page $page -Command $signature -Culture 'en-US' -EveryParameterDescribed } | Should -Throw -ExpectedMessage '*nothing describes the parameter -Forgotten*'
        { New-BsnCommandHelp -Page $page -Command $signature -Culture 'en-US' } | Should -Not -Throw -Because 'a file may be built for a look at it; only the English build has to be complete'
        (New-BsnCommandHelp -Page $page -Command $signature -Culture 'en-US') | Should -BeLike '*<maml:name>Forgotten</maml:name>*' -Because 'the parameter keeps its place in the file'
    }

    It 'fails for a culture whose strings it does not know' {
        { & $script:BuildScript -RepoRoot $script:RepositoryRoot -Culture 'xx-XX' -OutputDirectory (Join-Path -Path $TestDrive -ChildPath 'unknown') 6>$null } |
            Should -Throw -ExpectedMessage '*No strings are known for the culture*'
    }

    It 'documents the pages of a module whose manifest exports its functions with ''*'', and only those of one that names them' {
        # A repository of the test's own - one module, one culture - that
        # the build runs on as on the real one. What a manifest exports
        # decides which pages get a command: '*' is every function of the
        # module, as a manifest that lists none is.
        $mini = Join-Path -Path $TestDrive -ChildPath 'star-repo'
        $module = Join-Path -Path (Join-Path -Path $mini -ChildPath 'src') -ChildPath 'Star'
        $pages = Join-Path -Path (Join-Path -Path $mini -ChildPath 'docs') -ChildPath 'en-US'
        $null = New-Item -ItemType Directory -Path (Join-Path -Path $module -ChildPath 'en-US'), $pages -Force
        $scriptText = @'
function Get-BsnTestStar {
    <#
    .SYNOPSIS
    A star.
    .PARAMETER Name
    The name of the star.
    #>
    param([string]$Name)
}
function Get-BsnTestStarHelper { }
'@
        [System.IO.File]::WriteAllText((Join-Path -Path $module -ChildPath 'Star.psm1'), $scriptText + "`n", (New-Object System.Text.UTF8Encoding($false)))
        foreach ($command in 'Get-BsnTestStar', 'Get-BsnTestStarHelper') {
            [System.IO.File]::WriteAllText((Join-Path -Path $pages -ChildPath ($command + '.md')), ("# {0}`n`nDoes what {0} does.`n" -f $command), (New-Object System.Text.UTF8Encoding($false)))
        }
        $manifestPath = Join-Path -Path $module -ChildPath 'Star.psd1'

        [System.IO.File]::WriteAllText($manifestPath, "@{ ModuleVersion = '1.0.0'; RootModule = 'Star.psm1'; FunctionsToExport = @('*') }`n", (New-Object System.Text.UTF8Encoding($false)))
        $built = Join-Path -Path $TestDrive -ChildPath 'star-built'
        $null = @(& $script:BuildScript -RepoRoot $mini -Culture 'en-US' -OutputDirectory $built 6>$null)
        $file = Join-Path -Path (Join-Path -Path $built -ChildPath 'Star') -ChildPath 'en-US/Star-Help.xml'
        $text = [System.IO.File]::ReadAllText($file)
        $text | Should -BeLike '*<command:name>Get-BsnTestStar</command:name>*'
        $text | Should -BeLike '*<command:name>Get-BsnTestStarHelper</command:name>*' -Because "the manifest exports every function, so every page of one is a command's page"
        $text | Should -BeLike '*<maml:para>The name of the star.</maml:para>*' -Because 'a parameter the page does not describe takes the description of the comment-based help'

        [System.IO.File]::WriteAllText($manifestPath, "@{ ModuleVersion = '1.0.0'; RootModule = 'Star.psm1'; FunctionsToExport = @('Get-BsnTestStar') }`n", (New-Object System.Text.UTF8Encoding($false)))
        $built = Join-Path -Path $TestDrive -ChildPath 'named-built'
        $null = @(& $script:BuildScript -RepoRoot $mini -Culture 'en-US' -OutputDirectory $built 6>$null)
        $text = [System.IO.File]::ReadAllText((Join-Path -Path (Join-Path -Path $built -ChildPath 'Star') -ChildPath 'en-US/Star-Help.xml'))
        $text | Should -BeLike '*<command:name>Get-BsnTestStar</command:name>*'
        $text | Should -Not -BeLike '*Get-BsnTestStarHelper*' -Because 'the manifest names the functions it exports, and the helper is not one of them'
    }
}

Describe 'The signature of a command, read from the module without importing it' {
    # Get-BsnCommandSignature gives New-BsnCommandHelp what the engine
    # says about the parameters of a command. The module is not imported
    # for it: the help is built where a module cannot be loaded (the
    # help site's runner). The engine is asked about a stand-in of each
    # function that carries the binding attributes and nothing else, so
    # what these tests hold is that the engine says the same about the
    # stand-in as about the real function.

    It 'states about the parameters of the repository''s commands what the engine states about the loaded commands' {
        $checked = 0
        $notLoaded = @()
        foreach ($moduleDirectory in (Get-ChildItem -LiteralPath $script:SourceDirectory -Directory | Sort-Object -Property Name)) {
            $manifestPath = Join-Path -Path $moduleDirectory.FullName -ChildPath ($moduleDirectory.Name + '.psd1')
            if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
                continue
            }
            $exported = @((Import-PowerShellDataFile -LiteralPath $manifestPath).FunctionsToExport)
            if ($exported.Count -eq 0) {
                continue
            }

            # Read first, with nothing of the module in the session.
            $signatures = @(Get-BsnCommandSignature -ModuleBase $moduleDirectory.FullName -FunctionName $exported)
            if (-not (Test-BsnTestModuleLoadable -ManifestPath $manifestPath)) {
                $notLoaded += $moduleDirectory.Name
                continue
            }

            foreach ($signature in $signatures) {
                $engine = Get-BsnTestEngineSignature -Command (Get-Command -Name $signature.Name)
                $expected = (Format-BsnTestSignature -Signature $engine) -join "`n"
                $actual = (Format-BsnTestSignature -Signature $signature) -join "`n"
                $actual | Should -Be $expected -Because ("{0}: the build must state about {1} what the engine states" -f $moduleDirectory.Name, $signature.Name)
                $checked++
            }
        }

        $checked | Should -BeGreaterThan 0 -Because 'at least the modules without an interop assembly are compared'
        if ((Test-Path -LiteralPath (Join-Path -Path $script:SourceDirectory -ChildPath 'Bsn.Host/lib')) -or (Test-Path -LiteralPath (Join-Path -Path $script:SourceDirectory -ChildPath 'Bsn.SystemManagement/lib'))) {
            $notLoaded | Should -BeNullOrEmpty -Because 'the interop assemblies are built here (./build.ps1): every module loads, so every command is compared'
        }
    }

    It 'states about a stand-in what the engine states about a function with parameter sets, aliases, a generic type and a type of its own' {
        # Attribute shapes the repository does not use today, so that the
        # stand-in is shown to hold for them before a command needs them.
        $moduleFolder = Join-Path -Path $TestDrive -ChildPath 'probe'
        $null = New-Item -ItemType Directory -Path $moduleFolder -Force
        [System.IO.File]::WriteAllText((Join-Path -Path $moduleFolder -ChildPath 'Probe.psm1'), @'
enum BsnTestProbeMode {
    First
    Second
}
function Get-BsnTestProbe {
    [CmdletBinding(DefaultParameterSetName = 'ByName', SupportsShouldProcess = $true, ConfirmImpact = 'Low')]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [Alias('Name', 'Target')]
        [string[]] $InputObject,

        [Parameter(ParameterSetName = 'ByName', Mandatory)]
        [SupportsWildcards()]
        [string] $Pattern,

        [Parameter(ParameterSetName = 'ById')]
        [int] $Id,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        $ComputerName,

        [Parameter()]
        [Nullable[timeSpan]] $Timeout,

        [Parameter(Position = 3)]
        [switch] $Recurse,

        [BsnTestProbeMode] $Mode
    )
    process { }
}
Export-ModuleMember -Function 'Get-BsnTestProbe'
'@, (New-Object System.Text.UTF8Encoding($false)))

        # Before the import: the type of the module is not in the session,
        # as it is not when the help is built.
        $signature = Get-BsnCommandSignature -ModuleBase $moduleFolder -FunctionName 'Get-BsnTestProbe'
        Import-Module -Name (Join-Path -Path $moduleFolder -ChildPath 'Probe.psm1') -Force -ErrorAction Stop
        $engine = Get-BsnTestEngineSignature -Command (Get-Command -Name 'Get-BsnTestProbe')

        $expected = (Format-BsnTestSignature -Signature $engine) -join "`n"
        $actual = (Format-BsnTestSignature -Signature $signature) -join "`n"
        $actual | Should -Be $expected

        # What was compared is not nothing: both parameter sets, every
        # kind of fact.
        @($signature.ParameterSets.Name) | Should -Be @('ByName', 'ById')
        $byName = @($signature.ParameterSets | Where-Object -FilterScript { $_.Name -eq 'ByName' })[0]
        $pattern = @($byName.Parameters | Where-Object -FilterScript { $_.Name -eq 'Pattern' })[0]
        $pattern.IsMandatory | Should -BeTrue
        $pattern.Position | Should -Be ([int]::MinValue) -Because 'a named parameter: the engine states the smallest number there, which the build prints as "named"'
        # [SupportsWildcards()] is kept on the stand-in, although the
        # engine states nothing for it on either edition (measured:
        # SupportsWildcards is $null with and without the attribute), so
        # the build prints globbing="false" as the in-box rule has it for
        # the commands here.
        $inputObject = @($byName.Parameters | Where-Object -FilterScript { $_.Name -eq 'InputObject' })[0]
        $inputObject.Position | Should -Be 0
        @($inputObject.Aliases) | Should -Be @('Name', 'Target')
        $inputObject.TypeName | Should -Be 'System.String[]'
        $inputObject.IsArray | Should -BeTrue
        $timeout = @($byName.Parameters | Where-Object -FilterScript { $_.Name -eq 'Timeout' })[0]
        $timeout.TypeName | Should -Be 'Nullable[System.TimeSpan]'
        $mode = @($byName.Parameters | Where-Object -FilterScript { $_.Name -eq 'Mode' })[0]
        $mode.TypeName | Should -Be 'BsnTestProbeMode'
        $untyped = @($byName.Parameters | Where-Object -FilterScript { $_.Name -eq 'ComputerName' })[0]
        $untyped.TypeName | Should -Be 'System.Object'
        $untyped.ValueFromPipelineByPropertyName | Should -BeTrue
        @($byName.Parameters | Where-Object -FilterScript { $_.Name -in @('WhatIf', 'Confirm') }).Count | Should -Be 2 -Because 'SupportsShouldProcess gives the command -WhatIf and -Confirm'
        $recursing = @($byName.Parameters | Where-Object -FilterScript { $_.Name -eq 'Recurse' })[0]
        $recursing.Position | Should -Be 3
    }

    It 'fails over a manifest that exports a function no script file of the module defines' {
        $moduleFolder = Join-Path -Path $TestDrive -ChildPath 'half-written'
        $null = New-Item -ItemType Directory -Path $moduleFolder -Force
        [System.IO.File]::WriteAllText((Join-Path -Path $moduleFolder -ChildPath 'HalfWritten.psm1'), "function Get-BsnTestWritten { }`n", (New-Object System.Text.UTF8Encoding($false)))

        { Get-BsnCommandSignature -ModuleBase $moduleFolder -FunctionName 'Get-BsnTestNotWritten' } |
            Should -Throw -ExpectedMessage "*exports the function 'Get-BsnTestNotWritten', which none of its script files defines*"
    }

    It 'fails over a script file of the module that does not parse, and over a function defined twice' {
        $broken = Join-Path -Path $TestDrive -ChildPath 'broken-module'
        $null = New-Item -ItemType Directory -Path $broken -Force
        [System.IO.File]::WriteAllText((Join-Path -Path $broken -ChildPath 'Broken.psm1'), "function Get-BsnTestBroken { param( }`n", (New-Object System.Text.UTF8Encoding($false)))
        { Get-BsnCommandSignature -ModuleBase $broken -FunctionName 'Get-BsnTestBroken' } | Should -Throw -ExpectedMessage '*does not parse*'

        $twice = Join-Path -Path $TestDrive -ChildPath 'twice-module'
        $null = New-Item -ItemType Directory -Path (Join-Path -Path $twice -ChildPath 'Public'), (Join-Path -Path $twice -ChildPath 'Private') -Force
        foreach ($folder in 'Public', 'Private') {
            [System.IO.File]::WriteAllText((Join-Path -Path (Join-Path -Path $twice -ChildPath $folder) -ChildPath 'Twice.ps1'), "function Get-BsnTestTwice { }`n", (New-Object System.Text.UTF8Encoding($false)))
        }
        { Get-BsnCommandSignature -ModuleBase $twice -FunctionName 'Get-BsnTestTwice' } | Should -Throw -ExpectedMessage "*defines 'Get-BsnTestTwice' twice*"
    }

    It 'reads the functions of the test fixtures too, where the help files of the tests come from' {
        $fixture = Join-Path -Path $PSScriptRoot -ChildPath 'Fixture/BsnHelpFixture'
        $signature = Get-BsnCommandSignature -ModuleBase $fixture -FunctionName 'Get-BsnHelpFixturePlain'
        $signature.Name | Should -Be 'Get-BsnHelpFixturePlain'
        @($signature.ParameterSets).Count | Should -Be 1
        @($signature.ParameterSets[0].Parameters | Where-Object -FilterScript { $_.Name -notin @([System.Management.Automation.PSCmdlet]::CommonParameters) }).Count | Should -Be 0 -Because 'the function takes no parameter of its own'
        @($signature.ParameterSets[0].Parameters).Count | Should -Be @([System.Management.Automation.PSCmdlet]::CommonParameters).Count -Because 'it is an advanced function: the engine adds the common parameters, which the build leaves to Get-Help'
    }

    It 'reads the functions of the top level of a module''s files, not a helper that a function defines inside itself' {
        # A function defined inside another function is one for as long as
        # that runs; it is not a command, whatever it is called - not even
        # when it carries the name of a command.
        $moduleFolder = Join-Path -Path $TestDrive -ChildPath 'nested'
        $null = New-Item -ItemType Directory -Path $moduleFolder -Force
        $scriptText = @'
function Get-BsnTestOuter {
    param([string]$Outer)
    function Get-BsnTestTopLevel { param([string]$FromInside) }
    function Get-BsnTestOnlyInside { param([string]$NeverACommand) }
    Get-BsnTestTopLevel
}
function Get-BsnTestTopLevel {
    param([int]$FromTopLevel)
}
'@
        [System.IO.File]::WriteAllText((Join-Path -Path $moduleFolder -ChildPath 'Nested.psm1'), $scriptText + "`n", (New-Object System.Text.UTF8Encoding($false)))

        $signature = Get-BsnCommandSignature -ModuleBase $moduleFolder -FunctionName 'Get-BsnTestTopLevel'
        $own = @($signature.ParameterSets[0].Parameters | Where-Object -FilterScript { $_.Name -notin @([System.Management.Automation.PSCmdlet]::CommonParameters) })
        @($own.Name) | Should -Be @('FromTopLevel') -Because 'the function of the top level, by its own parameter'
        $own[0].TypeName | Should -Be 'System.Int32'
        { Get-BsnCommandSignature -ModuleBase $moduleFolder -FunctionName 'Get-BsnTestOnlyInside' } |
            Should -Throw -ExpectedMessage "*which none of its script files defines*"
    }

    It 'builds every file in a fresh process whose module path holds no copy of the modules' {
        # The parser resolves `using module Bsn.Common` through the module
        # path when a file is PARSED, and Bsn.Host has a file that starts
        # with it (Private/Enter-BsnPlayerChrome.ps1). On a machine whose
        # path holds the gallery copy of Bsn.Common the build passed by
        # accident; on a CI runner and on the help site's build it failed
        # with "does not parse" (measured, on Linux). The reader puts the
        # folder that holds the modules on the path itself, so this runs
        # in a fresh process that has the engine's own modules only.
        $engine = (Get-Process -Id $PID).Path
        $built = Join-Path -Path $TestDrive -ChildPath 'no-modules-on-the-path'
        $originalModulePath = $env:PSModulePath
        try {
            $env:PSModulePath = Join-Path -Path $PSHOME -ChildPath 'Modules'
            $output = @(& $engine -NoProfile -File $script:BuildScript -RepoRoot $script:RepositoryRoot -OutputDirectory $built 2>&1)
            $exitCode = $LASTEXITCODE
        }
        finally {
            $env:PSModulePath = $originalModulePath
        }

        $exitCode | Should -Be 0 -Because ("the build in the fresh process: {0}" -f (@($output | ForEach-Object -Process { "$_" }) -join ' | '))
        foreach ($page in $script:Pages) {
            $path = Join-Path -Path $built -ChildPath $page.RelativeFile
            Test-Path -LiteralPath $path -PathType Leaf | Should -BeTrue -Because ("{0}: built where no module is on the path" -f $page.RelativeFile)
            [System.IO.File]::ReadAllText($path) | Should -Be ([System.IO.File]::ReadAllText($page.HelpFile)) -Because ("{0}: the bytes of the build in this session" -f $page.RelativeFile)
        }
    }
}
