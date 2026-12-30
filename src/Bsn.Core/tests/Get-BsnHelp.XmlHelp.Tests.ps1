BeforeAll {
    $moduleRoot = Split-Path -Parent -Path $PSScriptRoot
    $script:ManifestPath = Join-Path -Path $moduleRoot -ChildPath 'Bsn.Core.psd1'
    # What the session has loaded when this file starts. It is put back
    # at the end (AfterAll): a module left imported here would be the one
    # an Update-Help of another test file updates - an imported instance
    # comes before the module path - instead of that test's module copy.
    $script:ModulesBefore = @(Get-Module | ForEach-Object -Process { $_.Name + '|' + $_.ModuleBase })
    Import-Module -Name $script:ManifestPath -Force -ErrorAction 'Stop'

    # A command documented as comments keeps that help in every culture:
    # Get-Help gives comment-based help precedence over the XML help of a
    # culture folder. Get-BsnHelp shows the XML help anyway when the module
    # ships it (issue #55): the help session gets a copy of the module
    # without the comment blocks. These tests drive that with the modules
    # of the repository, which ship their command help in Persian (fa-IR).
    $script:RepositoryRoot = Split-Path -Parent -Path (Split-Path -Parent -Path $moduleRoot)
    $script:SourceDirectory = Join-Path -Path $script:RepositoryRoot -ChildPath 'src'
    $script:Persian = [System.Globalization.CultureInfo]::GetCultureInfo('fa-IR')
    $script:ArabicScript = [regex]'[\u0600-\u06FF]'

    $script:OriginalModulePath = $env:PSModulePath
    $env:PSModulePath = $script:SourceDirectory + [System.IO.Path]::PathSeparator + $env:PSModulePath
    $script:SystemManagement = Import-Module -Name (Join-Path -Path $script:SourceDirectory -ChildPath 'Bsn.SystemManagement/Bsn.SystemManagement.psd1') -Force -PassThru

    # The lookups read the XML command help where Get-Help reads it: in
    # the culture folders of the working tree's modules. It is a build
    # output, which ./build.ps1 builds before its tasks; a tree that was
    # never built has none, and every lookup here would show the
    # comment-based help instead.
    $script:GeneratedHelp = Join-Path -Path $script:SystemManagement.ModuleBase -ChildPath ($script:Persian.Name + '\Bsn.SystemManagement-Help.xml')
    if (-not (Test-Path -LiteralPath $script:GeneratedHelp -PathType Leaf)) {
        throw ("The XML command help is not built in the working tree ('{0}' is missing). It is a build output: run ./build.ps1 first, which builds it before its tasks, or ./tools/Build-BsnCommandHelp.ps1 by hand." -f $script:GeneratedHelp)
    }

    # The lookups need a session culture that differs from the one they ask for.
    $script:OriginalUICulture = [System.Threading.Thread]::CurrentThread.CurrentUICulture
    [System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::GetCultureInfo('en-US')

    function Get-BsnTestPageSynopsis {
        # The synopsis a page gives its command: its first paragraph after
        # the title, as plain text.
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
        $text = ($paragraph -join ' ') -replace '\*\*', ''
        return $text.Replace('`', '').Trim()
    }

    $script:PersianSynopsis = Get-BsnTestPageSynopsis -Path (Join-Path -Path $script:RepositoryRoot -ChildPath 'docs/fa-IR/Suspend-Computer.md')
    $script:EnglishSynopsis = Get-BsnTestPageSynopsis -Path (Join-Path -Path $script:RepositoryRoot -ChildPath 'docs/en-US/Suspend-Computer.md')
    $script:CommentSynopsis = (Get-Help -Name 'Suspend-Computer').Synopsis

    # What the Persian page of the command holds, by the rules of the
    # build (tools/Build-BsnCommandHelp.ps1): its examples are the code
    # blocks of its Examples section, whose Persian title is in the
    # strings file of the build (this file stays ASCII-only).
    $stringsFile = Join-Path -Path $script:RepositoryRoot -ChildPath 'tools/Build-BsnCommandHelp.strings.json'
    $strings = ConvertFrom-Json -InputObject ([System.IO.File]::ReadAllText($stringsFile, [System.Text.Encoding]::UTF8))
    $examplesTitle = '## ' + [string]$strings.'fa-IR'.Sections.Examples
    $script:PersianExampleCount = 0
    $inside = $false
    $inCode = $false
    foreach ($line in (Get-Content -LiteralPath (Join-Path -Path $script:RepositoryRoot -ChildPath 'docs/fa-IR/Suspend-Computer.md') -Encoding UTF8)) {
        if ($line -match '^## ') { $inside = ($line -eq $examplesTitle); continue }
        if ($inside -and $line -match '^```') {
            if ($inCode) { $script:PersianExampleCount++ }
            $inCode = -not $inCode
        }
    }
    $script:PersianOnlineUri = 'https://bsvn.github.io/Lmt.Commons/fa-IR/Suspend-Computer.html'

    function Get-BsnTestTypeName {
        # The type names of a help object, joined: the engine records what
        # it found in them (XML help of a file, comment-based help, bare
        # syntax).
        param($HelpObject)

        return (@($HelpObject.PSObject.TypeNames) -join '|')
    }

    function Register-BsnTestFakeCopy {
        # A module folder and what Bsn.Core keeps about a help-only copy of
        # it (Import-BsnHelpXmlCopy), without making a copy: a folder with a
        # root module file, the fact the worker reports for it, and an
        # entry for $script:XmlCopies whose copy file does not exist. The
        # entry is registered in the module; Unregister-BsnTestFakeCopy
        # takes it out again.
        param([string]$Name)

        $folder = Join-Path -Path (Join-Path -Path $TestDrive -ChildPath 'fake-copies') -ChildPath $Name
        $null = New-Item -ItemType Directory -Path $folder -Force
        $rootModulePath = Join-Path -Path $folder -ChildPath ($Name + '.psm1')
        [System.IO.File]::WriteAllText($rootModulePath, 'function Get-Fake { }', (New-Object System.Text.UTF8Encoding($false)))
        $fact = [pscustomobject]@{
            ModuleName     = $Name
            ModuleBase     = $folder
            RootModulePath = $rootModulePath
            HasCommentHelp = $true
            HasXmlHelp     = $true
        }
        $copy = & (Get-Module -Name 'Bsn.Core') {
            param($Folder, $RootModulePath, $CopyName)
            Set-StrictMode -Version Latest
            $entry = [pscustomobject]@{
                Key   = $RootModulePath
                Stamp = (Get-BsnHelpModuleStamp -ModuleBase $Folder)
                Path  = (Join-Path -Path $Folder -ChildPath ('copy-of-' + $CopyName + '.psm1'))
                Root  = (Join-Path -Path $Folder -ChildPath ('copy-root-of-' + $CopyName))
            }
            $script:XmlCopies = @($script:XmlCopies) + $entry
            $entry
        } $folder $rootModulePath $Name
        return [pscustomobject]@{ Fact = $fact; Copy = $copy }
    }

    function Unregister-BsnTestFakeCopy {
        param($Fake)

        & (Get-Module -Name 'Bsn.Core') {
            param($Copy)
            Set-StrictMode -Version Latest
            $script:XmlCopies = @($script:XmlCopies | Where-Object -FilterScript { -not ([object]::ReferenceEquals($_, $Copy)) })
        } $Fake.Copy
    }

    function Invoke-BsnTestXmlCopy {
        # Import-BsnHelpXmlCopy in the module's scope, with -Verbose: what
        # it returned and what it said about the copy. What it says is the
        # witness of whether it tried to load the copy: a failed load
        # leaves nothing else behind in the session.
        param($Session, $Fact, [string]$ResolvesTo)

        $output = @(& (Get-Module -Name 'Bsn.Core') {
                param($Session, $Fact, $ResolvesTo)
                Set-StrictMode -Version Latest
                Import-BsnHelpXmlCopy -Session $Session -CommandModules @($Fact) -ModulePath $Fact.RootModulePath -ResolvesTo $ResolvesTo -Verbose
            } $Session $Fact $ResolvesTo 4>&1)
        return [pscustomobject]@{
            # "return $null" of the function is one null element in the
            # captured output: nothing returned is an empty list.
            Result   = @($output | Where-Object -FilterScript { $null -ne $_ -and $_ -isnot [System.Management.Automation.VerboseRecord] })
            Messages = @($output | Where-Object -FilterScript { $_ -is [System.Management.Automation.VerboseRecord] } | ForEach-Object -Process { $_.Message })
        }
    }
    function Initialize-BsnTestSessionObject {
        # A help session as New-BsnHelpSession builds it, without its
        # worker: a runspace of its own, for the tests that need a session
        # they control.
        param([string]$CultureName)

        $runspace = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace()
        $runspace.Open()
        $powerShell = [System.Management.Automation.PowerShell]::Create()
        $powerShell.Runspace = $runspace
        return [pscustomobject]@{
            UICulture  = $CultureName
            Runspace   = $runspace
            PowerShell = $powerShell
            Modules    = [System.Collections.Generic.List[object]]::new()
            XmlCopies  = [System.Collections.Generic.List[object]]::new()
            Location   = $null
        }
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
    [System.Threading.Thread]::CurrentThread.CurrentUICulture = $script:OriginalUICulture
    $env:PSModulePath = $script:OriginalModulePath
    Invoke-BsnTestModuleCleanup
}

Describe 'Get-BsnHelp with the XML help of a culture' {
    It 'shows the Persian command help for -UICulture fa-IR, for a command documented as comments (issue #55)' {
        # Measured on both editions: without the help-only copy of the
        # module, the engine answers this lookup with the comment-based
        # help - English - although fa-IR\Suspend-Computer's module ships
        # its XML help.
        $help = Get-BsnHelp -Name 'Suspend-Computer' -UICulture $script:Persian

        $help.Synopsis | Should -Be $script:PersianSynopsis -Because 'the synopsis of the XML help of the culture'
        $help.Synopsis | Should -Match $script:ArabicScript -Because 'written in Persian'
        $help.Synopsis | Should -Not -Be $script:CommentSynopsis -Because 'not the comment-based help of the command'
        Get-BsnTestTypeName -HelpObject $help | Should -BeLike 'MamlCommandHelpInfo#*fa-IR*Bsn.SystemManagement-Help.xml#Suspend-Computer|*' -Because 'XML help of the fa-IR folder of the module'
    }

    It 'gives the whole article in the culture: description, parameters, examples' {
        $full = Get-BsnHelp -Name 'Suspend-Computer' -UICulture $script:Persian -Full | Out-String -Width 300
        $full | Should -Match $script:ArabicScript
        $full | Should -Not -BeLike "*$($script:CommentSynopsis)*"

        $parameter = Get-BsnHelp -Name 'Suspend-Computer' -UICulture $script:Persian -Parameter After | Out-String -Width 300
        $parameter | Should -Match $script:ArabicScript -Because 'the description of the parameter, in Persian'
        $parameter | Should -BeLike '*-After*' -Because 'the parameter with its name, syntax and placement'

        $examples = Get-BsnHelp -Name 'Suspend-Computer' -UICulture $script:Persian -Examples | Out-String -Width 300
        $examples | Should -BeLike '*Suspend-Computer -After 60*' -Because 'the code of the examples is the code of the page'
        $examples | Should -Match $script:ArabicScript -Because 'the remarks of the examples, in Persian'
    }

    It 'hands the help object over with every property Get-Help gives it' {
        $help = Get-BsnHelp -Name 'Suspend-Computer' -UICulture $script:Persian
        $help.Name | Should -Be 'Suspend-Computer'
        @($help.Syntax.syntaxItem).Count | Should -BeGreaterThan 0
        @($help.parameters.parameter | ForEach-Object -Process { $_.name }) | Should -Contain 'After'
        $script:PersianExampleCount | Should -BeGreaterThan 0
        @($help.examples.example).Count | Should -Be $script:PersianExampleCount
        # The engine takes the first link with an address for -Online
        # (the HelpUri of XML help is empty, as for the in-box help).
        @($help.relatedLinks.navigationLink | ForEach-Object -Process { $_.uri })[0] | Should -Be $script:PersianOnlineUri
        (Get-BsnTestTypeName -HelpObject $help) | Should -BeLike '*HelpInfo*' -Because 'a help object, not a stripped view of one'
    }

    It 'falls back to the XML help of en-US for a culture without help, the way the engine always does' {
        $help = Get-BsnHelp -Name 'Suspend-Computer' -UICulture 'de-DE'

        $help.Synopsis | Should -Be $script:EnglishSynopsis -Because 'the culture chain: de-DE, de, en-US, en'
        Get-BsnTestTypeName -HelpObject $help | Should -BeLike 'MamlCommandHelpInfo#*en-US*Bsn.SystemManagement-Help.xml#Suspend-Computer|*'
    }

    It 'leaves the caller''s session alone: native Get-Help still shows the comment-based help, in any culture' {
        $original = [System.Threading.Thread]::CurrentThread.CurrentUICulture
        [System.Threading.Thread]::CurrentThread.CurrentUICulture = $script:Persian
        try {
            $null = Get-BsnHelp -Name 'Suspend-Computer' -UICulture 'de-DE'
            (Get-Help -Name 'Suspend-Computer').Synopsis | Should -Be $script:CommentSynopsis -Because 'Get-Help keeps its precedence: comment-based help first; Get-BsnHelp is the way to the other culture'
        }
        finally {
            [System.Threading.Thread]::CurrentThread.CurrentUICulture = $original
        }
        [System.Threading.Thread]::CurrentThread.CurrentUICulture.Name | Should -Be 'en-US' -Because 'the culture of the session is not switched'
    }

    It 'shows the comment-based help for a command whose module has no XML help for it' {
        # The fixture documents one command in XML and the other as
        # comments: for the second, the session has nothing but bare
        # syntax, which is not an answer, and the caller's session has
        # the comment-based help.
        $fixtureRoot = Join-Path -Path $TestDrive -ChildPath 'BsnHelpFixture'
        Copy-Item -LiteralPath (Join-Path -Path $moduleRoot -ChildPath 'tests/Fixture/BsnHelpFixture') -Destination $fixtureRoot -Recurse
        Import-Module -Name (Join-Path -Path $fixtureRoot -ChildPath 'BsnHelpFixture.psd1') -Force

        $direct = Get-BsnHelp -Name 'Get-BsnHelpFixturePlain' -UICulture 'nl-NL'
        $direct.Synopsis | Should -Be 'FIXTURE-COMMENT SYNOPSIS of Get-BsnHelpFixturePlain.'
        (Get-BsnTestTypeName -HelpObject $direct) | Should -Be 'MamlCommandHelpInfo|HelpInfo' -Because 'comment-based help, from the caller''s session'

        # The second lookup of the name, in a session that holds the copy
        # of the module already: the name resolves to two functions there.
        $again = @(Get-Command -Name 'Get-BsnHelpFixturePlain' | Get-BsnHelp -UICulture 'nl-NL')
        $again.Count | Should -Be 1
        $again[0].Synopsis | Should -Be 'FIXTURE-COMMENT SYNOPSIS of Get-BsnHelpFixturePlain.' -Because 'still the comment-based help, not the bare syntax of the copy'

        $item = Get-BsnHelp -Name 'Get-BsnHelpFixtureItem' -UICulture 'nl-NL'
        $item.Synopsis | Should -Be 'NL-NL FIXTURE SYNOPSIS van Get-BsnHelpFixtureItem.' -Because 'the command without comment-based help: its XML help, in a session that holds the copy of its module'
    }

    It 'outputs help objects only: nothing of its work leaks into the output' {
        $objects = @(Get-BsnHelp -Name 'Suspend-Computer' -UICulture $script:Persian)
        $objects.Count | Should -Be 1
        (@($objects[0].PSObject.TypeNames) -join '|') | Should -BeLike '*HelpInfo*' -Because 'a help object, and nothing else'
    }

    It 'uses one copy of a module for every culture, and removes it with the module' {
        $null = Get-BsnHelp -Name 'Suspend-Computer' -UICulture $script:Persian
        $null = Get-BsnHelp -Name 'Suspend-Computer' -UICulture 'de-DE'
        $null = Get-BsnHelp -Name 'Suspend-Computer' -UICulture 'fr-FR'

        # The copies of this module: another test made a copy of the
        # fixture module, and the module of this test has its own.
        $copies = @(& (Get-Module -Name 'Bsn.Core') { $script:XmlCopies } | Where-Object { $_.Key -eq (Join-Path -Path $script:SystemManagement.ModuleBase -ChildPath 'Bsn.SystemManagement.psm1') })
        $copies.Count | Should -Be 1 -Because 'one copy of the module, shared by the sessions of the cultures'
        Test-Path -LiteralPath $copies[0].Root -PathType Container | Should -BeTrue
        $copies[0].Root | Should -BeLike '*Bsn.Core-HelpCopy-*' -Because 'under the temp folder, named after the module that made it'
        Split-Path -Leaf -Path $copies[0].Root | Should -Match ('^Bsn\.Core-HelpCopy-{0}-' -f $PID) -Because 'the folder name carries the id of the process that made the copy'

        Remove-Module -Name 'Bsn.Core' -Force
        try {
            Test-Path -LiteralPath $copies[0].Root | Should -BeFalse -Because 'the copy goes with the help sessions, on Remove-Module'
        }
        finally {
            Import-Module -Name $script:ManifestPath -Force
        }
    }

    It 'shows the help of the instance the name resolves to, and makes a new copy when the folder of that instance changed' {
        # Import-Module of a second folder holding a module of the same
        # name does not replace the first instance: the caller then has
        # two, and its commands resolve to the one loaded last. That is
        # the instance whose help the lookup shows (measured on both
        # editions). A developer edits help files and imports the module
        # again: the copy on disk is older than the module then, and a
        # session that held it would show help of files that are gone.
        $checkout = Join-Path -Path $TestDrive -ChildPath 'checkout'
        $moduleFolder = Join-Path -Path $checkout -ChildPath 'Bsn.SystemManagement'
        $null = New-Item -ItemType Directory -Path $checkout -Force
        Copy-Item -LiteralPath $script:SystemManagement.ModuleBase -Destination $moduleFolder -Recurse -Force
        $modulePath = Join-Path -Path $moduleFolder -ChildPath 'Bsn.SystemManagement.psd1'
        $helpFile = Join-Path -Path $moduleFolder -ChildPath 'fa-IR/Bsn.SystemManagement-Help.xml'
        $setSynopsis = {
            param([string]$From, [string]$To)
            [System.IO.File]::WriteAllText($helpFile, [System.IO.File]::ReadAllText($helpFile).Replace($From, $To))
        }
        try {
            # The two instances differ in their help, to tell which one is shown.
            & $setSynopsis $script:PersianSynopsis 'THE SECOND INSTANCE'
            Import-Module -Name $modulePath -Force | Out-Null

            (Get-BsnHelp -Name 'Suspend-Computer' -UICulture $script:Persian).Synopsis | Should -Be 'THE SECOND INSTANCE' -Because 'the command of the caller resolves to the instance loaded last'
            $second = @(& (Get-Module -Name 'Bsn.Core') { $script:XmlCopies } | Where-Object -FilterScript { $_.Key -eq (Join-Path -Path $moduleFolder -ChildPath 'Bsn.SystemManagement.psm1') })
            $second.Count | Should -Be 1 -Because 'a copy of that instance'
            Test-Path -LiteralPath $second[0].Root | Should -BeTrue

            & $setSynopsis 'THE SECOND INSTANCE' 'CHANGED ON DISK'
            Import-Module -Name $modulePath -Force | Out-Null

            (Get-BsnHelp -Name 'Suspend-Computer' -UICulture $script:Persian).Synopsis | Should -Be 'CHANGED ON DISK' -Because 'the help of the files as they are now'
            Test-Path -LiteralPath $second[0].Root | Should -BeFalse -Because 'the copy of the files that changed is gone'
        }
        finally {
            # The second instance goes, so that the other tests see the
            # module as their BeforeAll loaded it.
            Get-Module -Name 'Bsn.SystemManagement' | Where-Object -FilterScript { $_.ModuleBase -eq $moduleFolder } | Remove-Module -Force
        }
    }

    It 'removes the copies of ended processes when it makes a new one' {
        # A process that ends without removing the module leaves its
        # copies behind (PowerShell.Exiting does not fire in a host that
        # runs a script or a command): the next copy made by any process
        # removes the copies of processes that are not running anymore.
        $staleId = 2147483000
        $stale = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath ('Bsn.Core-HelpCopy-{0}-{1}' -f $staleId, [guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $stale -Force
        $checkout = Join-Path -Path $TestDrive -ChildPath ('checkout-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        $moduleFolder = Join-Path -Path $checkout -ChildPath 'Bsn.SystemManagement'
        try {
            $null = New-Item -ItemType Directory -Path $checkout -Force
            Copy-Item -LiteralPath $script:SystemManagement.ModuleBase -Destination $moduleFolder -Recurse -Force
            Import-Module -Name (Join-Path -Path $moduleFolder -ChildPath 'Bsn.SystemManagement.psd1') -Force | Out-Null

            # A copy has to be made for this instance: it is the one the
            # name resolves to now, and it has none yet.
            (Get-BsnHelp -Name 'Suspend-Computer' -UICulture $script:Persian).Synopsis | Should -Be $script:PersianSynopsis
            Test-Path -LiteralPath $stale | Should -BeFalse -Because 'a new copy was made, and the copy of a process that does not exist went with it'
        }
        finally {
            Get-Module -Name 'Bsn.SystemManagement' | Where-Object -FilterScript { $_.ModuleBase -eq $moduleFolder } | Remove-Module -Force
            Remove-Item -LiteralPath $stale -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'works in Windows PowerShell 5.1 as well' {
        # CI only runs pwsh. The comment help of a function is found the
        # same way on both editions, and so is its XML help; the second
        # edition runs the lookup in a child process where it exists.
        if ([System.Environment]::OSVersion.Platform -ne [System.PlatformID]::Win32NT) {
            Set-ItResult -Skipped -Because 'Windows PowerShell 5.1 exists only on Windows.'
        }
        $windowsPowerShell = Get-Command -Name 'powershell.exe' -ErrorAction 'SilentlyContinue'
        if (-not $windowsPowerShell) {
            Set-ItResult -Skipped -Because 'Windows PowerShell 5.1 was not found on PATH.'
        }

        $runnerPath = Join-Path -Path $TestDrive -ChildPath 'windows-powershell-xml-help-runner.ps1'
        $resultPath = Join-Path -Path $TestDrive -ChildPath 'windows-powershell-xml-help-result.json'
        $stderrPath = Join-Path -Path $TestDrive -ChildPath 'windows-powershell-xml-help-stderr.txt'
        @'
param([string]$SourceDirectory, [string]$ResultPath)
$ErrorActionPreference = 'Stop'
$env:PSModulePath = $SourceDirectory + [System.IO.Path]::PathSeparator + $env:PSModulePath
$result = [ordered]@{
    Edition = $PSVersionTable.PSEdition
    Version = $PSVersionTable.PSVersion.ToString()
}
try {
    Import-Module (Join-Path $SourceDirectory 'Bsn.SystemManagement/Bsn.SystemManagement.psd1') -Force
    Import-Module (Join-Path $SourceDirectory 'Bsn.Core/Bsn.Core.psd1') -Force
    $persian = Get-BsnHelp -Name 'Suspend-Computer' -UICulture 'fa-IR'
    $result.PersianSynopsis = $persian.Synopsis
    $result.PersianTypes = (@($persian.PSObject.TypeNames) -join '|')
    $result.GermanSynopsis = (Get-BsnHelp -Name 'Suspend-Computer' -UICulture 'de-DE').Synopsis
    $result.NativeSynopsis = (Get-Help -Name 'Suspend-Computer').Synopsis
    $result.CopiesBeforeRemove = @(Get-ChildItem -LiteralPath ([System.IO.Path]::GetTempPath()) -Directory -Filter "Bsn.Core-HelpCopy-$PID-*").Count
    Remove-Module -Name 'Bsn.Core' -Force
    $result.CopiesAfterRemove = @(Get-ChildItem -LiteralPath ([System.IO.Path]::GetTempPath()) -Directory -Filter "Bsn.Core-HelpCopy-$PID-*").Count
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
            ('"{0}"' -f $resultPath)
        ) -WindowStyle 'Hidden' -RedirectStandardError $stderrPath -PassThru
        if (-not $process.WaitForExit(180000)) {
            $process.Kill()
            throw 'Windows PowerShell 5.1 did not finish within 180 seconds.'
        }
        if (-not (Test-Path -LiteralPath $resultPath)) {
            $stderr = if (Test-Path -LiteralPath $stderrPath) { Get-Content -LiteralPath $stderrPath -Raw } else { '<no stderr>' }
            throw ("Windows PowerShell 5.1 produced no result (exit code {0}). Stderr: {1}" -f $process.ExitCode, $stderr)
        }

        $outcome = Get-Content -LiteralPath $resultPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $outcome.Error | Should -BeNullOrEmpty
        $outcome.Edition | Should -Be 'Desktop'
        $outcome.Version | Should -BeLike '5.1.*'
        $outcome.PersianSynopsis | Should -Be $script:PersianSynopsis
        $outcome.PersianTypes | Should -BeLike 'MamlCommandHelpInfo#*fa-IR*Bsn.SystemManagement-Help.xml#Suspend-Computer|*'
        $outcome.GermanSynopsis | Should -Be $script:EnglishSynopsis
        $outcome.NativeSynopsis | Should -Be $script:CommentSynopsis -Because 'native Get-Help is not touched'
        $outcome.CopiesBeforeRemove | Should -BeGreaterThan 0 -Because 'the child process made copies of the modules it looked up'
        $outcome.CopiesAfterRemove | Should -Be 0 -Because 'the child process removed its own copies with the module'
    }
}

Describe 'The XML help lookup behind Get-BsnHelp' {
    It 'tells XML help of a culture folder from comment-based help and from bare syntax' {
        $xml = Get-BsnHelp -Name 'Suspend-Computer' -UICulture $script:Persian
        $comment = Get-Help -Name 'Suspend-Computer'
        function Get-BsnTestBareCommand { param([string]$Value) $Value }
        $bare = Get-Help -Name 'Get-BsnTestBareCommand'

        # The private function, under the strict mode of the module.
        $results = & (Get-Module -Name 'Bsn.Core') {
            param($Xml, $Comment, $Bare)
            Set-StrictMode -Version Latest
            , @(
                (Test-BsnHelpXmlResult -HelpObject $Xml)
                (Test-BsnHelpXmlResult -HelpObject $Comment)
                (Test-BsnHelpXmlResult -HelpObject $Bare)
                (Test-BsnHelpXmlResult -HelpObject $null)
            )
        } $xml $comment $bare
        $results[0] | Should -BeTrue -Because 'the type names of XML help carry the file and the command'
        $results[1] | Should -BeFalse -Because 'comment-based help is not XML help'
        $results[2] | Should -BeFalse -Because 'bare syntax is what Get-Help gives a command without help'
        $results[3] | Should -BeFalse
    }

    It 'copies a module without its comment-based help, and with everything else' {
        $module = Get-Module -Name 'Bsn.Core' | Where-Object -FilterScript { $_.ModuleBase -eq $moduleRoot }
        $rootModulePath = Join-Path -Path $module.ModuleBase -ChildPath 'Bsn.Core.psm1'
        $root = & $module {
            param($Base, $RootModulePath)
            Set-StrictMode -Version Latest
            New-BsnHelpXmlCopy -ModuleName 'Bsn.Core' -ModuleBase $Base -RootModulePath $RootModulePath
        } $module.ModuleBase $rootModulePath
        $copyDirectory = Split-Path -Parent -Path $root
        $copyRoot = Split-Path -Parent -Path $copyDirectory
        try {
            (Split-Path -Leaf -Path $root) | Should -Be 'Bsn.Core.psm1' -Because 'the copy is imported through the copy of the root module file'
            foreach ($file in (Get-ChildItem -LiteralPath $copyDirectory -Recurse -File -Include '*.ps1', '*.psm1')) {
                [System.IO.File]::ReadAllText($file.FullName) | Should -Not -Match '(?s)<#\s*\.[A-Za-z]+.*?#>' -Because ("{0}: no comment-based help left in the copy" -f $file.Name)
            }

            # Everything else is the module: the other comments, the
            # culture folders with the XML help, the about topics. The
            # tests of the module are not shipped, and not copied.
            [System.IO.File]::ReadAllText((Join-Path -Path $copyDirectory -ChildPath 'Bsn.Core.psm1')) | Should -BeLike '*Module loader for Bsn.Core*' -Because 'a comment that is not help stays'
            Test-Path -LiteralPath (Join-Path -Path $copyDirectory -ChildPath 'fa-IR/Bsn.Core-Help.xml') | Should -BeTrue
            Test-Path -LiteralPath (Join-Path -Path $copyDirectory -ChildPath 'en-US/about_Bsn.Core.help.txt') | Should -BeTrue
            Test-Path -LiteralPath (Join-Path -Path $copyDirectory -ChildPath 'tests') | Should -BeFalse
        }
        finally {
            Remove-Item -LiteralPath $copyRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'reports the modules of a name from the session, with what their command documents' {
        # The session answers for the modules it has loaded - both the
        # module and its copy once it holds one - from inside its worker,
        # where command discovery sees one command for a name that two
        # modules export (measured): the worker asks the modules.
        $null = Get-BsnHelp -Name 'Suspend-Computer' -UICulture $script:Persian
        $facts = & (Get-Module -Name 'Bsn.Core') {
            Set-StrictMode -Version Latest
            $session = $script:HelpSessions['fa-IR']
            $powerShell = $session.PowerShell
            $powerShell.Commands.Clear()
            $powerShell.Streams.ClearStreams()
            $null = $powerShell.AddCommand($script:HelpWorkerModuleCommand).AddParameter('Name', 'Suspend-Computer')
            try { , @($powerShell.Invoke()) } finally { $powerShell.Commands.Clear() }
        }

        @($facts).Count | Should -Be 2 -Because 'the module and its help-only copy both export the command in the session'
        foreach ($fact in $facts) {
            $fact.ModuleName | Should -Be 'Bsn.SystemManagement'
            $fact.HasXmlHelp | Should -BeTrue -Because 'the copy carries the culture folders of the module'
        }
        @($facts | Where-Object -FilterScript { $_.HasCommentHelp }).Count | Should -Be 1 -Because 'the module has the comment-based help, the copy has not'
    }
    It 'stamps a module folder by its newest file, and says so when the folder or its content is missing' {
        $empty = Join-Path -Path $TestDrive -ChildPath 'stamp-empty'
        $full = Join-Path -Path $TestDrive -ChildPath 'stamp-full'
        $null = New-Item -ItemType Directory -Path $empty, $full -Force
        [System.IO.File]::WriteAllText((Join-Path -Path $full -ChildPath 'first.txt'), 'first')

        $stamps = & (Get-Module -Name 'Bsn.Core') {
            param($Empty, $Full)
            Set-StrictMode -Version Latest
            $missing = Get-BsnHelpModuleStamp -ModuleBase (Join-Path -Path $Empty -ChildPath 'missing')
            $nothing = Get-BsnHelpModuleStamp -ModuleBase $Empty
            $first = Get-BsnHelpModuleStamp -ModuleBase $Full
            [System.IO.File]::WriteAllText((Join-Path -Path $Full -ChildPath 'later.txt'), 'later')
            [System.IO.File]::SetLastWriteTimeUtc((Join-Path -Path $Full -ChildPath 'later.txt'), [DateTime]::UtcNow.AddMinutes(5))
            $second = Get-BsnHelpModuleStamp -ModuleBase $Full
            , @($missing, $nothing, $first, $second)
        } $empty $full

        $stamps[0] | Should -Be '' -Because 'no folder, no stamp'
        $stamps[1] | Should -Be '0' -Because 'a folder without files'
        $stamps[2] | Should -BeLike ('*|' + (Join-Path -Path $full -ChildPath 'first.txt')) -Because 'the newest file, with its time'
        $stamps[3] | Should -BeLike ('*|' + (Join-Path -Path $full -ChildPath 'later.txt')) -Because 'a newer file gives another stamp'
    }

    It 'counts a session that holds a copy which was replaced as stale' {
        # A session keeps the copy it resolved commands to. When the folder
        # of the module changes, that copy is replaced, and a session still
        # holding the old one would show the help of files that are gone.
        $stale = & (Get-Module -Name 'Bsn.Core') {
            Set-StrictMode -Version Latest
            $session = [pscustomobject]@{
                UICulture = 'cy-GB'
                Modules = [System.Collections.Generic.List[object]]::new()
                XmlCopies = [System.Collections.Generic.List[object]]::new()
            }
            $session.XmlCopies.Add([pscustomobject]@{ Copy = [pscustomobject]@{ Key = 'a copy that was replaced' }; Imported = $true })
            Test-BsnHelpSessionStale -Session $session -Modules @()
        }
        $stale | Should -BeTrue
    }

    It 'does not try a copy again in a session that could not load it' {
        # A broken copy must not cost an import attempt on every lookup in
        # the session that saw it fail. The verbose message of the failed
        # load is the witness: nothing else is left behind by one.
        $fake = Register-BsnTestFakeCopy -Name 'BsnNotRetried'
        $session = Initialize-BsnTestSessionObject -CultureName 'cy-GB'
        try {
            $session.XmlCopies.Add([pscustomobject]@{ Copy = $fake.Copy; Imported = $false })
            $output = Invoke-BsnTestXmlCopy -Session $session -Fact $fake.Fact -ResolvesTo ''

            $output.Result.Count | Should -Be 0
            $output.Messages | Should -BeNullOrEmpty -Because 'no import was attempted: the session remembers that the copy could not be loaded'
        }
        finally {
            $session.PowerShell.Dispose()
            $session.Runspace.Dispose()
            Unregister-BsnTestFakeCopy -Fake $fake
        }
    }

    It 'tries to load a copy in a session that has not seen it, remembers a failure, and answers with nothing' {
        # The copy file of the fake does not exist: the session has to try,
        # and the lookup goes on without the copy.
        $fake = Register-BsnTestFakeCopy -Name 'BsnUnloaded'
        $session = Initialize-BsnTestSessionObject -CultureName 'cy-GB'
        try {
            $first = Invoke-BsnTestXmlCopy -Session $session -Fact $fake.Fact -ResolvesTo 'another module'
            $first.Result.Count | Should -Be 0
            @($first.Messages | Where-Object -FilterScript { $_ -like '*could not be loaded*' }).Count | Should -Be 1
            $session.XmlCopies.Count | Should -Be 1
            $session.XmlCopies[0].Imported | Should -BeFalse -Because 'the failure is what the session remembers'

            $second = Invoke-BsnTestXmlCopy -Session $session -Fact $fake.Fact -ResolvesTo 'another module'
            $second.Result.Count | Should -Be 0
            $second.Messages | Should -BeNullOrEmpty -Because 'not tried again in this session'
            $session.XmlCopies.Count | Should -Be 1 -Because 'one record, not one per lookup'
        }
        finally {
            $session.PowerShell.Dispose()
            $session.Runspace.Dispose()
            Unregister-BsnTestFakeCopy -Fake $fake
        }
    }

    It 'records a copy the session resolves the name to already, without loading it again' {
        $fake = Register-BsnTestFakeCopy -Name 'BsnResolved'
        $session = Initialize-BsnTestSessionObject -CultureName 'cy-GB'
        try {
            $output = Invoke-BsnTestXmlCopy -Session $session -Fact $fake.Fact -ResolvesTo $fake.Copy.Path

            $output.Result.Count | Should -Be 1
            [object]::ReferenceEquals($output.Result[0], $fake.Copy) | Should -BeTrue -Because 'the copy the session uses'
            $output.Messages | Should -BeNullOrEmpty -Because 'nothing to load: the copy is what the name resolves to'
            $session.XmlCopies.Count | Should -Be 1
            $session.XmlCopies[0].Imported | Should -BeTrue
        }
        finally {
            $session.PowerShell.Dispose()
            $session.Runspace.Dispose()
            Unregister-BsnTestFakeCopy -Fake $fake
        }
    }

    It 'keeps the other copies when one copy goes, and forgets that one' {
        # Removing a copy takes that copy out of the module's list - only
        # that one. The copies are told apart by object.
        $kept = Register-BsnTestFakeCopy -Name 'BsnKept'
        $gone = Register-BsnTestFakeCopy -Name 'BsnGone'
        try {
            $after = & (Get-Module -Name 'Bsn.Core') {
                param($Copy, $Kept)
                Set-StrictMode -Version Latest
                Remove-BsnHelpXmlCopy -Copy $Copy
                $held = @($script:XmlCopies)
                # not held anymore: removing it again is nothing
                Remove-BsnHelpXmlCopy -Copy $Copy
                , @(@($held | Where-Object -FilterScript { [object]::ReferenceEquals($_, $Copy) }).Count, @($held | Where-Object -FilterScript { [object]::ReferenceEquals($_, $Kept) }).Count)
            } $gone.Copy $kept.Copy
            $after[0] | Should -Be 0 -Because 'the copy is gone from the list'
            $after[1] | Should -Be 1 -Because 'the other copy stays'
        }
        finally {
            Unregister-BsnTestFakeCopy -Fake $kept
            Unregister-BsnTestFakeCopy -Fake $gone
        }
    }

    It 'leaves nothing behind when the copy of a module fails' {
        # A module folder that cannot be copied makes New-BsnHelpXmlCopy
        # throw; the folder it started in the temp folder goes with that.
        $pattern = 'Bsn.Core-HelpCopy-{0}-*' -f $PID
        $before = @(Get-ChildItem -LiteralPath ([System.IO.Path]::GetTempPath()) -Directory -Filter $pattern).Count

        {
            & (Get-Module -Name 'Bsn.Core') {
                param($Missing)
                Set-StrictMode -Version Latest
                # Errors of the cmdlets are terminating here, as they are
                # for a module that cannot read its own folder.
                $previousPreference = $ErrorActionPreference
                try {
                    $ErrorActionPreference = 'Stop'
                    New-BsnHelpXmlCopy -ModuleName 'BsnMissing' -ModuleBase $Missing -RootModulePath (Join-Path -Path $Missing -ChildPath 'BsnMissing.psm1')
                }
                finally {
                    $ErrorActionPreference = $previousPreference
                }
            } (Join-Path -Path $TestDrive -ChildPath 'no-such-module')
        } | Should -Throw

        $after = @(Get-ChildItem -LiteralPath ([System.IO.Path]::GetTempPath()) -Directory -Filter $pattern).Count
        $after | Should -Be $before -Because 'the folder of the failed copy is removed'
    }

    It 'gives a folder it cannot remove up without reporting it, and removes it on a later call' {
        # A file that was just written can be open for a moment elsewhere
        # (an antivirus scan, the indexer): the removal is retried, and
        # what stays after the attempts is left to the operating system.
        $folder = Join-Path -Path (Join-Path -Path $TestDrive -ChildPath 'copy-root') -ChildPath 'Bsn.Fake'
        $null = New-Item -ItemType Directory -Path $folder -Force
        $held = Join-Path -Path $folder -ChildPath 'held.txt'
        [System.IO.File]::WriteAllText($held, 'held')
        [System.IO.File]::WriteAllText((Join-Path -Path $folder -ChildPath 'free.txt'), 'free')

        # Windows refuses to delete a file that is open without sharing;
        # Linux and macOS delete it anyway.
        $windows = [System.Environment]::OSVersion.Platform -eq [System.PlatformID]::Win32NT
        $handle = $null
        if ($windows) {
            $handle = [System.IO.File]::Open($held, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::None)
        }
        try {
            & (Get-Module -Name 'Bsn.Core') { param($Path) Remove-BsnHelpCopyDirectory -Path $Path } $folder
            if ($windows) {
                Test-Path -LiteralPath $held | Should -BeTrue -Because 'the open file stays, and the folder with it'
                Test-Path -LiteralPath (Join-Path -Path $folder -ChildPath 'free.txt') | Should -BeFalse -Because 'what could be removed was'
            }
        }
        finally {
            if ($handle) { $handle.Dispose() }
        }

        if ($windows) {
            & (Get-Module -Name 'Bsn.Core') { param($Path) Remove-BsnHelpCopyDirectory -Path $Path } $folder
        }
        Test-Path -LiteralPath $folder | Should -BeFalse -Because 'a later call removes what was left'
    }

    It 'throws a broken session away with a terminating error during the XML lookup as well, and works again after that' {
        $culture = [System.Globalization.CultureInfo]::GetCultureInfo('cy-GB')
        $null = Get-BsnHelp -Name 'Suspend-Computer' -UICulture $culture
        (& (Get-Module -Name 'Bsn.Core') { $script:HelpSessions['cy-GB'] }).Runspace.Close()

        # The step that asks the session for the modules of the command is
        # the first call into the session.
        $caught = { Get-BsnHelp -Name 'Suspend-Computer' -UICulture $culture } | Should -Throw -ErrorId 'BsnHelpSessionFailed*' -PassThru
        $caught.Exception.Message | Should -BeLike "*failed while looking for the module of 'Suspend-Computer'*"
        (& (Get-Module -Name 'Bsn.Core') { $script:HelpSessions['cy-GB'] }) | Should -BeNullOrEmpty -Because 'the session is discarded, not kept failing'

        # A name with a wildcard takes no XML lookup: there the help lookup
        # itself is the first call into the session.
        $null = Get-BsnHelp -Name 'Suspend-Computer' -UICulture $culture
        (& (Get-Module -Name 'Bsn.Core') { $script:HelpSessions['cy-GB'] }).Runspace.Close()
        $caught = { Get-BsnHelp -Name 'Suspend-*' -UICulture $culture } | Should -Throw -ErrorId 'BsnHelpSessionFailed*' -PassThru
        $caught.Exception.Message | Should -BeLike "*failed while looking up help for 'Suspend-*'*"
        (& (Get-Module -Name 'Bsn.Core') { $script:HelpSessions['cy-GB'] }) | Should -BeNullOrEmpty

        (Get-BsnHelp -Name 'Suspend-Computer' -UICulture $culture).Synopsis | Should -Be $script:EnglishSynopsis -Because 'cy-GB has no help of its own: the engine falls back to en-US'
    }

    It 'throws a session away whose worker is missing, with a terminating error that names the command' {
        # A session built without the worker module (one a test made, or a
        # session whose worker file disappeared): the first call into it
        # for the modules of the command fails, and the session is closed.
        function Invoke-BsnTestLookup {
            # The private lookup, with the $PSCmdlet of a command that is
            # running - as Get-BsnHelp calls it.
            [CmdletBinding()]
            param($Session, $Culture)

            & (Get-Module -Name 'Bsn.Core') {
                param($Cmdlet, $Session, $Culture)
                # A core cmdlet resolves in the bare runspace without
                # loading a module: the step that fails is the one that
                # asks the worker, which the session does not have.
                Invoke-BsnHelpLookup -Cmdlet $Cmdlet -UICulture $Culture -Arguments @{ Name = 'Get-Date' } -Session $Session -PreferXmlHelp
            } $PSCmdlet $Session $Culture
        }
        $culture = [System.Globalization.CultureInfo]::GetCultureInfo('br-FR')
        $session = Initialize-BsnTestSessionObject -CultureName 'br-FR'

        $caught = { Invoke-BsnTestLookup -Session $session -Culture $culture } | Should -Throw -ErrorId 'BsnHelpSessionFailed*' -PassThru
        $caught.Exception.Message | Should -BeLike "*failed while looking for the module of 'Get-Date'*"
        $session.Runspace.RunspaceStateInfo.State | Should -Be 'Closed' -Because 'the function closed the session it threw away'
        (& (Get-Module -Name 'Bsn.Core') { $script:HelpSessions['br-FR'] }) | Should -BeNullOrEmpty
    }
}
