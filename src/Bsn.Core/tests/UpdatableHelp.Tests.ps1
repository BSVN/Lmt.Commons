BeforeAll {
    $moduleRoot = Split-Path -Parent -Path $PSScriptRoot
    $script:ManifestPath = Join-Path -Path $moduleRoot -ChildPath 'Bsn.Core.psd1'
    # What the session has loaded when this file starts. It is put back
    # at the end (AfterAll): Update-Help loads the module it installs help
    # for, and a module left imported here is one a later test file
    # resolves its commands to, instead of the copy that test made.
    $script:ModulesBefore = @(Get-Module | ForEach-Object -Process { $_.Name + '|' + $_.ModuleBase })
    Import-Module -Name $script:ManifestPath -Force -ErrorAction 'Stop'

    # Update-Help and Save-Help download a module's help from the internet
    # (issue #56). Every Bsn.* manifest names the folder of the online help
    # site that holds it (HelpInfoUri), and the Docs workflow packages the
    # culture folders of the latest release into that folder with
    # tools/Build-BsnUpdatableHelp.ps1. These tests read the repository like
    # the other help guards, build the set with the tool, and - because a
    # package the engine cannot read does not look different from a good one
    # - hand it to the real engine through a server on localhost.
    $script:RepositoryRoot = Split-Path -Parent -Path (Split-Path -Parent -Path $moduleRoot)
    $script:SourceDirectory = Join-Path -Path $script:RepositoryRoot -ChildPath 'src'
    $script:BuildScript = Join-Path -Path $script:RepositoryRoot -ChildPath 'tools/Build-BsnUpdatableHelp.ps1'
    $script:HelpUriBase = 'https://bsvn.github.io/Lmt.Commons/help/'
    $script:HelpInfoNamespace = 'http://schemas.microsoft.com/powershell/help/2010/05'
    $script:PersianCulture = 'fa-IR'
    $script:EnglishCulture = 'en-US'
    $script:OnWindows = ([System.Environment]::OSVersion.Platform -eq [System.PlatformID]::Win32NT)
    $script:KnownCultures = @(
        [System.Globalization.CultureInfo]::GetCultures([System.Globalization.CultureTypes]::AllCultures) |
            ForEach-Object -Process { $_.Name }
    )

    # Test-ModuleManifest validates the RequiredModules of the manifests
    # (Bsn.Common for two of them): make the repository's modules resolvable.
    $script:OriginalModulePath = $env:PSModulePath
    $env:PSModulePath = $script:SourceDirectory + [System.IO.Path]::PathSeparator + $env:PSModulePath

    $script:Modules = @(
        Get-ChildItem -LiteralPath $script:SourceDirectory -Directory | Where-Object {
            Test-Path -LiteralPath (Join-Path -Path $_.FullName -ChildPath ($_.Name + '.psd1')) -PathType Leaf
        } | Sort-Object -Property Name
    )

    function Get-BsnTestManifest {
        # The manifest of a module as the engine reads it: a hashtable of
        # its top-level keys.
        param($Module)

        return (Import-PowerShellDataFile -LiteralPath (Join-Path -Path $Module.FullName -ChildPath ($Module.Name + '.psd1')))
    }

    function Get-BsnTestCultureDirectory {
        # The culture folders of a module: its direct subfolders that .NET
        # knows as cultures. The list, not a pattern on the name: current
        # .NET creates a culture for any well-formed tag, so a folder named
        # lib would pass GetCultureInfo.
        param($Module)

        return @(
            Get-ChildItem -LiteralPath $Module.FullName -Directory | Sort-Object -Property Name | Where-Object {
                $script:KnownCultures -contains $_.Name
            }
        )
    }

    function Get-BsnTestHelpVersion {
        # What the tool must declare for a module version: four parts.
        param([string]$ModuleVersion)

        $version = [version]$ModuleVersion
        return ('{0}.{1}.{2}.{3}' -f $version.Major, $version.Minor, ([Math]::Max(0, $version.Build)), ([Math]::Max(0, $version.Revision)))
    }

    function Get-BsnTestHelpContentExtension {
        # The engine downloads a cabinet on Windows and a zip elsewhere.
        if ($script:OnWindows) {
            return 'cab'
        }
        return 'zip'
    }

    function Test-BsnTestSameContent {
        param([byte[]]$First, [byte[]]$Second)

        return ([System.Convert]::ToBase64String($First) -ceq [System.Convert]::ToBase64String($Second))
    }

    function Test-BsnTestSameSequence {
        # Compares two lists element by element through their difference.
        param($Expected, $Actual, [string]$Because)

        Compare-Object -ReferenceObject @($Expected) -DifferenceObject @($Actual) | Should -BeNullOrEmpty -Because $Because
    }

    function Read-BsnTestCabinet {
        # Reads an uncompressed cabinet (MS-CAB) without the cabinet API,
        # for the platforms that have no cabinet extraction: header, folder,
        # file entries and data blocks, with the folder's data reassembled
        # and every block checksum recomputed.
        param([string]$Path)

        $bytes = [System.IO.File]::ReadAllBytes($Path)
        $stream = New-Object System.IO.MemoryStream(, $bytes)
        $reader = New-Object System.IO.BinaryReader($stream)
        $folderData = New-Object System.IO.MemoryStream
        try {
            $signature = [System.Text.Encoding]::ASCII.GetString($reader.ReadBytes(4))
            $null = $reader.ReadUInt32()
            $cabinetLength = $reader.ReadUInt32()
            $null = $reader.ReadUInt32()
            $filesOffset = $reader.ReadUInt32()
            $null = $reader.ReadUInt32()
            $versionMinor = $reader.ReadByte()
            $versionMajor = $reader.ReadByte()
            $folderCount = $reader.ReadUInt16()
            $fileCount = $reader.ReadUInt16()
            $null = $reader.ReadUInt16()
            $null = $reader.ReadUInt16()
            $flags = $reader.ReadUInt16()
            $folderOffset = $reader.ReadUInt32()
            $blockCount = $reader.ReadUInt16()
            $compression = $reader.ReadUInt16()

            $reader.BaseStream.Position = $filesOffset
            $entries = @()
            for ($index = 0; $index -lt $fileCount; $index++) {
                $length = $reader.ReadUInt32()
                $start = $reader.ReadUInt32()
                $null = $reader.ReadUInt16()
                $null = $reader.ReadUInt16()
                $null = $reader.ReadUInt16()
                $attributes = $reader.ReadUInt16()
                $name = New-Object System.Text.StringBuilder
                $character = $reader.ReadByte()
                while ($character -ne 0) {
                    $null = $name.Append([char]$character)
                    $character = $reader.ReadByte()
                }

                $entries += [pscustomobject]@{
                    Name       = $name.ToString()
                    Length     = $length
                    Start      = $start
                    Attributes = $attributes
                }
            }

            $reader.BaseStream.Position = $folderOffset
            $blockLengths = @()
            $checksumsMatch = $true
            for ($index = 0; $index -lt $blockCount; $index++) {
                $checksum = $reader.ReadUInt32()
                $storedLength = $reader.ReadUInt16()
                $expandedLength = $reader.ReadUInt16()
                $block = $reader.ReadBytes($storedLength)
                $blockLengths += $storedLength
                $folderData.Write($block, 0, $block.Length)

                # The checksum of a block: the exclusive or of every
                # little-endian 32-bit word of cbData and cbUncomp (one
                # word) and of the data.
                $sum = [int64]$storedLength -bor ([int64]$expandedLength -shl 16)
                for ($offset = 0; $offset -lt $block.Length; $offset += 4) {
                    $sum = $sum -bxor [int64][System.BitConverter]::ToUInt32($block, $offset)
                }
                if ([uint32]$sum -ne $checksum) {
                    $checksumsMatch = $false
                }
            }

            return [pscustomobject]@{
                Signature      = $signature
                CabinetLength  = $cabinetLength
                ActualLength   = $bytes.Length
                Version        = ('{0}.{1}' -f $versionMajor, $versionMinor)
                FolderCount    = $folderCount
                Flags          = $flags
                Compression    = $compression
                BlockLengths   = $blockLengths
                ChecksumsMatch = $checksumsMatch
                Entries        = $entries
                FolderData     = $folderData.ToArray()
            }
        }
        finally {
            $folderData.Dispose()
            $reader.Dispose()
        }
    }

    function Get-BsnTestCabinetEntryContent {
        param($Cabinet, $Entry)

        if ($Entry.Length -eq 0) {
            return , @()
        }
        return , ([byte[]]$Cabinet.FolderData[$Entry.Start..($Entry.Start + $Entry.Length - 1)])
    }

    function Copy-BsnTestModuleTree {
        # The modules of a source directory without their tests and build
        # outputs, as the module folder on a machine holds them.
        param([string]$Source, [string]$Destination)

        foreach ($module in (Get-ChildItem -LiteralPath $Source -Directory)) {
            if (-not (Test-Path -LiteralPath (Join-Path -Path $module.FullName -ChildPath ($module.Name + '.psd1')) -PathType Leaf)) {
                continue
            }

            $target = Join-Path -Path $Destination -ChildPath $module.Name
            $null = New-Item -ItemType Directory -Path $target -Force
            Get-ChildItem -LiteralPath $module.FullName |
                Where-Object { $_.Name -notin @('tests', 'obj') } |
                Copy-Item -Destination $target -Recurse -Force
        }
    }

    function Initialize-BsnTestHelpFixture {
        # A module as Update-Help sees the real ones, with a culture folder
        # that holds two files: one larger than a cabinet data block (32768
        # bytes) and one byte over a multiple of four, so that a block
        # boundary falling into a file and the padding of the last block are
        # exercised end to end. It is created at test time: checked in, the
        # large file would only bloat the repository.
        param([string]$Path, [string]$HelpUriBase)

        $name = 'BsnHelpUpdateFixture'
        $moduleDirectory = Join-Path -Path $Path -ChildPath $name
        foreach ($culture in $script:EnglishCulture, $script:PersianCulture) {
            $null = New-Item -ItemType Directory -Path (Join-Path -Path $moduleDirectory -ChildPath $culture) -Force
        }

        $manifest = @'
@{
    RootModule = 'BsnHelpUpdateFixture.psm1'
    ModuleVersion = '1.2.3'
    GUID = 'E4B1C7A2-5D3F-4A6B-9C8D-0123456789AB'
    Author = 'BSVN'
    Description = 'Fixture of the updatable help tests.'
    PowerShellVersion = '5.1'
    HelpInfoUri = '__HELP_URI__'
    FunctionsToExport = @('Get-BsnHelpUpdateFixtureItem')
    CmdletsToExport = @()
    VariablesToExport = @()
    AliasesToExport = @()
    PrivateData = @{
        PSData = @{
            # The same key under PSData is what the engine ignores: it
            # reads HelpInfoUri at the top level of the manifest only.
            HelpInfoUri = 'https://example.invalid/ignored/'
            Tags = @('BSVN')
        }
    }
}
'@
        $utf8 = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText((Join-Path -Path $moduleDirectory -ChildPath ($name + '.psd1')), $manifest.Replace('__HELP_URI__', ($HelpUriBase + $name + '/')), $utf8)
        [System.IO.File]::WriteAllText((Join-Path -Path $moduleDirectory -ChildPath ($name + '.psm1')), "function Get-BsnHelpUpdateFixtureItem { }`n", $utf8)

        $ascii = [System.Text.Encoding]::ASCII
        $englishTopic = "TOPIC`r`n    about_$name`r`n`r`nSHORT DESCRIPTION`r`n    EN-US FIXTURE TOPIC.`r`n"
        $persianTopic = "TOPIC`r`n    about_$name`r`n`r`nSHORT DESCRIPTION`r`n    FA-IR FIXTURE TOPIC.`r`n"
        $largeText = ('0123456789' * 4000) + '!'
        $englishDirectory = Join-Path -Path $moduleDirectory -ChildPath $script:EnglishCulture
        [System.IO.File]::WriteAllText((Join-Path -Path $englishDirectory -ChildPath "about_$name.help.txt"), $englishTopic, $ascii)
        [System.IO.File]::WriteAllText((Join-Path -Path $englishDirectory -ChildPath "about_$name.More.help.txt"), $largeText, $ascii)
        [System.IO.File]::WriteAllText((Join-Path -Path (Join-Path -Path $moduleDirectory -ChildPath $script:PersianCulture) -ChildPath "about_$name.help.txt"), $persianTopic, $ascii)

        return [pscustomobject]@{
            Name            = $name
            Path            = $moduleDirectory
            Guid            = ([guid]'E4B1C7A2-5D3F-4A6B-9C8D-0123456789AB').ToString()
            LargeFile       = "about_$name.More.help.txt"
            # The help as it was written, for the tests to compare the
            # installed files with whatever an earlier test left behind.
            EnglishTopic    = $englishTopic
            PersianTopic    = $persianTopic
            LargeFileBytes  = $ascii.GetBytes($largeText)
        }
    }

    function Initialize-BsnTestRefRepository {
        # A git repository of the test's own with one commit, holding the
        # fixture module and a tools/Build-BsnCommandHelp.ps1 that fails:
        # a ref whose command help cannot be built. With
        # -WithCommandHelp the English culture folder of the module holds
        # a command help file at the ref, as the commits did that kept the
        # generated files. Returns the path of the repository; HEAD is
        # the commit.
        param([string]$Path, [string]$HelpUriBase, [switch]$WithCommandHelp)

        $fixture = Initialize-BsnTestHelpFixture -Path (Join-Path -Path $Path -ChildPath 'src') -HelpUriBase $HelpUriBase
        if ($WithCommandHelp) {
            $helpFile = Join-Path -Path (Join-Path -Path $fixture.Path -ChildPath $script:EnglishCulture) -ChildPath ($fixture.Name + '-Help.xml')
            [System.IO.File]::WriteAllText($helpFile, "<?xml version=`"1.0`" encoding=`"utf-8`"?>`n<helpItems schema=`"maml`" />`n", (New-Object System.Text.UTF8Encoding($false)))
        }
        $null = New-Item -ItemType Directory -Path (Join-Path -Path $Path -ChildPath 'tools') -Force
        [System.IO.File]::WriteAllText((Join-Path -Path $Path -ChildPath 'tools/Build-BsnCommandHelp.ps1'), "throw 'the command help of this ref does not build'`n", (New-Object System.Text.UTF8Encoding($false)))

        git -C $Path -c init.defaultBranch=main init -q
        # No line-ending conversion for the add: with autocrlf set
        # machine-wide, git warns on stderr for every file it converts.
        git -C $Path -c core.autocrlf=false add -A
        # Nothing of the machine's git configuration is wanted here: no
        # identity of the user, and no signature, which may be enforced.
        git -C $Path -c user.name=Pester -c user.email=pester@example.invalid -c commit.gpgsign=false commit -q -m 'fixture'
        return $Path
    }

    function Open-BsnTestHelpServer {
        # Serves a directory over HTTP on localhost from a runspace of its
        # own, and records every request. Listening on http://localhost:<port>/
        # needs no elevation on Windows (measured on Windows 11 without
        # administrator rights).
        param([string]$Root)

        $rootPath = [System.IO.Path]::GetFullPath($Root)
        $probe = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, 0)
        $probe.Start()
        $port = ([System.Net.IPEndPoint]$probe.LocalEndpoint).Port
        $probe.Stop()

        $listener = New-Object System.Net.HttpListener
        $prefix = 'http://localhost:{0}/' -f $port
        $listener.Prefixes.Add($prefix)
        $listener.Start()

        $requests = [System.Collections.ArrayList]::Synchronized((New-Object System.Collections.ArrayList))
        $worker = [powershell]::Create()
        $null = $worker.AddScript({
                param($Listener, $RootPath, $Requests)

                $pending = $Listener.GetContextAsync()
                while ($Listener.IsListening) {
                    if (-not $pending.IsCompleted) {
                        Start-Sleep -Milliseconds 10
                        continue
                    }
                    if ($pending.IsCanceled -or $pending.IsFaulted) {
                        break
                    }

                    $context = $pending.Result
                    # Accept the next request before answering this one.
                    $pending = $Listener.GetContextAsync()

                    $null = $Requests.Add($context.Request.RawUrl)
                    $relativePath = [System.Uri]::UnescapeDataString($context.Request.Url.AbsolutePath.TrimStart('/'))
                    $filePath = ''
                    if ($relativePath) {
                        $filePath = Join-Path -Path $RootPath -ChildPath ($relativePath -replace '/', [System.IO.Path]::DirectorySeparatorChar)
                    }
                    if ($filePath -and $filePath.StartsWith($RootPath + [System.IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase) -and (Test-Path -LiteralPath $filePath -PathType Leaf)) {
                        $content = [System.IO.File]::ReadAllBytes($filePath)
                        $context.Response.StatusCode = 200
                        $context.Response.ContentType = 'application/octet-stream'
                        $context.Response.ContentLength64 = $content.Length
                        $context.Response.OutputStream.Write($content, 0, $content.Length)
                    }
                    else {
                        $context.Response.StatusCode = 404
                    }

                    $context.Response.Close()
                }
            }).AddArgument($listener).AddArgument($rootPath).AddArgument($requests)
        $pendingResult = $worker.BeginInvoke()

        return [pscustomobject]@{
            Prefix      = $prefix
            Requests    = $requests
            Listener    = $listener
            Worker      = $worker
            AsyncResult = $pendingResult
        }
    }

    function Close-BsnTestHelpServer {
        param($Server)

        $Server.Listener.Stop()
        $null = $Server.Worker.EndInvoke($Server.AsyncResult)
        $Server.Worker.Dispose()
    }

    function Invoke-BsnTestUpdateHelp {
        # Update-Help on the module copies, with the lab as the only module
        # path, so that installed copies of the same module are not found
        # too. An instance of the module that is imported in this session
        # comes before the module path, though: Update-Help would update
        # that one and leave the lab copy as it is, whatever test file that
        # ran before this one left imported. So the module is unloaded
        # here. Update-Help has no common parameters, and writes its errors
        # when the command ends: only Stop turns them into errors a test can
        # catch, and Pester fails a test over an error that is not caught.
        param([string]$Modules, [string]$Module, [string[]]$UICulture, [string[]]$SourcePath)

        $update = @{ Module = $Module; UICulture = $UICulture; Force = $true }
        # PowerShell 7 writes help to the user's help folder by default;
        # Windows PowerShell 5.1 has no -Scope and always writes into the
        # module folder, which is what the lab needs.
        if ((Get-Command -Name 'Update-Help').Parameters.ContainsKey('Scope')) {
            $update['Scope'] = 'AllUsers'
        }
        if ($SourcePath) {
            $update['SourcePath'] = $SourcePath
        }

        $original = $env:PSModulePath
        $previousPreference = $ErrorActionPreference
        $ErrorActionPreference = 'Stop'
        try {
            $env:PSModulePath = $Modules
            Remove-Module -Name $Module -Force -ErrorAction 'SilentlyContinue'
            Update-Help @update
        }
        finally {
            $ErrorActionPreference = $previousPreference
            $env:PSModulePath = $original
        }
    }

    function Invoke-BsnTestModuleCleanup {
        # Removes every module this file loaded (AfterAll): the session is
        # left as this file found it, Bsn.Core excepted. Defined here, in
        # BeforeAll, like every helper of the file: AfterAll runs in the
        # scope BeforeAll ran in, and finds what BeforeAll defined. A
        # function defined at the top level of the file is found neither
        # there nor in a test (measured on Pester 5.9.1), and from
        # AfterAll that miss fails the container with every test passed.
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

Describe 'The updatable help location of the modules' {
    It 'declares in every manifest the folder of the help site that Update-Help asks for help' {
        # Measured on Windows PowerShell 5.1 and PowerShell 7: the engine
        # reads HelpInfoUri at the TOP LEVEL of the manifest
        # (ModuleCmdletBase.GetScalarFromData on the keys of the manifest).
        # Under PrivateData.PSData the key is ignored, and Update-Help fails
        # with "does not support updatable help" - the report of issue #56.
        # The value is a folder URL that ends in a slash: the engine requests
        # <HelpInfoUri><Module>_<GUID>_HelpInfo.xml there, and refuses a
        # URL that names the file ("does not resolve to a container") or
        # lacks the slash ("cannot contain more than 10 redirections").
        $script:Modules.Count | Should -BeGreaterThan 0
        foreach ($module in $script:Modules) {
            $manifestPath = Join-Path -Path $module.FullName -ChildPath ($module.Name + '.psd1')
            $expected = $script:HelpUriBase + $module.Name + '/'

            (Get-BsnTestManifest -Module $module).HelpInfoUri | Should -Be $expected -Because ("HelpInfoUri must be a top-level key of {0}" -f $manifestPath)
            (Test-ModuleManifest -Path $manifestPath).HelpInfoUri | Should -Be $expected -Because ("the engine must see the key when it lists {0}: a key it does not see is the defect of issue #56" -f $manifestPath)
        }
    }

    It 'ships the same key in the Plaster template, for the modules to come' {
        $template = Get-Content -LiteralPath (Join-Path -Path $script:RepositoryRoot -ChildPath 'templates/BsnModule/module.psd1') -Encoding UTF8 -Raw
        $key = "HelpInfoUri = '{0}<%= `$PLASTER_PARAM_ModuleName %>/'" -f $script:HelpUriBase
        $template | Should -BeLike ('*' + $key + '*') -Because 'a module scaffolded with the template must support Update-Help from its first release'
    }
}

Describe 'The updatable help set built from the working tree' {
    BeforeAll {
        $script:BuiltDirectory = Join-Path -Path $TestDrive -ChildPath 'help'
        $script:BuiltFiles = @(& $script:BuildScript -SourceDirectory $script:SourceDirectory -OutputDir $script:BuiltDirectory 6>$null)
        Add-Type -AssemblyName System.IO.Compression -ErrorAction SilentlyContinue
        Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
    }

    It 'names every file the way the engine requests it' {
        # <Module>_<GUID>_HelpInfo.xml and, per culture,
        # <Module>_<GUID>_<culture>_HelpContent.cab (Windows) and .zip
        # (Linux and macOS): the engine composes these names itself.
        $expected = @()
        foreach ($module in $script:Modules) {
            $guid = ([guid](Get-BsnTestManifest -Module $module).GUID).ToString()
            $expected += '{0}/{1}_{2}_HelpInfo.xml' -f $module.Name, $module.Name, $guid
            foreach ($culture in (Get-BsnTestCultureDirectory -Module $module)) {
                $expected += '{0}/{1}_{2}_{3}_HelpContent.cab' -f $module.Name, $module.Name, $guid, $culture.Name
                $expected += '{0}/{1}_{2}_{3}_HelpContent.zip' -f $module.Name, $module.Name, $guid, $culture.Name
            }
        }

        $actual = @(
            $script:BuiltFiles |
                ForEach-Object -Process { $_.FullName.Substring($script:BuiltDirectory.Length + 1) -replace '\\', '/' } |
                Sort-Object
        )
        Test-BsnTestSameSequence -Expected ($expected | Sort-Object) -Actual $actual -Because 'the engine requests exactly these names, and nothing else is looked for'
    }

    It 'describes every culture folder with the module version in the HelpInfo XML' {
        foreach ($module in $script:Modules) {
            $manifest = Get-BsnTestManifest -Module $module
            $guid = ([guid]$manifest.GUID).ToString()
            $path = Join-Path -Path (Join-Path -Path $script:BuiltDirectory -ChildPath $module.Name) -ChildPath ('{0}_{1}_HelpInfo.xml' -f $module.Name, $guid)

            $document = New-Object System.Xml.XmlDocument
            $document.Load($path)
            $elementNamespaces = @($document.SelectNodes("/*[local-name()='HelpInfo']//*") | ForEach-Object -Process { $_.NamespaceURI } | Sort-Object -Unique)
            Test-BsnTestSameSequence -Expected @($script:HelpInfoNamespace) -Actual $elementNamespaces -Because ("every element of the HelpInfo XML of {0} must carry the HelpInfo namespace: the engine validates the file against a schema that wants them all qualified" -f $module.Name)

            $document.HelpInfo.HelpContentURI | Should -Be ($script:HelpUriBase + $module.Name + '/')
            $expectedCultures = @(Get-BsnTestCultureDirectory -Module $module | ForEach-Object -Process { $_.Name })
            $declared = @($document.HelpInfo.SupportedUICultures.UICulture)
            Test-BsnTestSameSequence -Expected $expectedCultures -Actual @($declared | ForEach-Object -Process { $_.UICultureName }) -Because ("the HelpInfo XML of {0} must list exactly the cultures the module ships" -f $module.Name)
            $expectedVersion = Get-BsnTestHelpVersion -ModuleVersion $manifest.ModuleVersion
            foreach ($culture in $declared) {
                $culture.UICultureVersion | Should -Be $expectedVersion -Because ("the engine compares four version parts, and help changes only with a module release: {0} {1}" -f $module.Name, $culture.UICultureName)
            }
        }
    }

    It 'packs every culture folder into a valid cabinet, byte for byte' {
        foreach ($module in $script:Modules) {
            $guid = ([guid](Get-BsnTestManifest -Module $module).GUID).ToString()
            foreach ($culture in (Get-BsnTestCultureDirectory -Module $module)) {
                $path = Join-Path -Path (Join-Path -Path $script:BuiltDirectory -ChildPath $module.Name) -ChildPath ('{0}_{1}_{2}_HelpContent.cab' -f $module.Name, $guid, $culture.Name)
                $label = '{0} ({1})' -f $module.Name, $culture.Name
                $cabinet = Read-BsnTestCabinet -Path $path

                $cabinet.Signature | Should -Be 'MSCF' -Because ("{0}: the signature of a cabinet" -f $label)
                $cabinet.CabinetLength | Should -Be $cabinet.ActualLength -Because ("{0}: cbCabinet is the size of the file" -f $label)
                $cabinet.Version | Should -Be '1.3' -Because ("{0}: the format version Windows writes" -f $label)
                $cabinet.FolderCount | Should -Be 1 -Because ("{0}: one folder holds the files of a culture" -f $label)
                $cabinet.Compression | Should -Be 0 -Because ("{0}: the files are stored, not compressed" -f $label)
                $cabinet.Flags | Should -Be 0 -Because ("{0}: no reserved areas and no further cabinets" -f $label)
                $cabinet.ChecksumsMatch | Should -BeTrue -Because ("{0}: Windows verifies the checksum of every data block and fails with 'Error extracting Help content' when one is wrong" -f $label)
                @($cabinet.BlockLengths | Where-Object { ($_ % 4) -ne 0 -or $_ -gt 32768 }).Count | Should -Be 0 -Because ("{0}: every data block is at most 32768 bytes and a multiple of four long, which is what the cabinet API requires of a block with a checksum" -f $label)

                $sourceDirectory = Join-Path -Path $module.FullName -ChildPath $culture.Name
                $sourceFiles = @(Get-ChildItem -LiteralPath $sourceDirectory -File | Sort-Object -Property Name)
                Test-BsnTestSameSequence -Expected @($sourceFiles | ForEach-Object -Process { $_.Name }) -Actual @($cabinet.Entries | ForEach-Object -Process { $_.Name }) -Because ("{0}: the cabinet holds the files of the culture folder, in name order" -f $label)
                foreach ($entry in $cabinet.Entries) {
                    ($entry.Attributes -band 0x07) | Should -Be 0 -Because ("{0}: an entry must not be read-only, hidden or system, or the installed help file inherits it" -f $entry.Name)
                    Test-BsnTestSameContent -First (Get-BsnTestCabinetEntryContent -Cabinet $cabinet -Entry $entry) -Second ([System.IO.File]::ReadAllBytes((Join-Path -Path $sourceDirectory -ChildPath $entry.Name))) |
                        Should -BeTrue -Because ("{0}: the installed file is the shipped file" -f $entry.Name)
                }
            }
        }
    }

    It 'packs every culture folder into the zip, byte for byte' {
        foreach ($module in $script:Modules) {
            $guid = ([guid](Get-BsnTestManifest -Module $module).GUID).ToString()
            foreach ($culture in (Get-BsnTestCultureDirectory -Module $module)) {
                $path = Join-Path -Path (Join-Path -Path $script:BuiltDirectory -ChildPath $module.Name) -ChildPath ('{0}_{1}_{2}_HelpContent.zip' -f $module.Name, $guid, $culture.Name)
                $label = '{0} ({1})' -f $module.Name, $culture.Name
                $sourceDirectory = Join-Path -Path $module.FullName -ChildPath $culture.Name
                $sourceFiles = @(Get-ChildItem -LiteralPath $sourceDirectory -File | Sort-Object -Property Name)

                $archive = [System.IO.Compression.ZipFile]::OpenRead($path)
                try {
                    Test-BsnTestSameSequence -Expected @($sourceFiles | ForEach-Object -Process { $_.Name }) -Actual @($archive.Entries | ForEach-Object -Process { $_.FullName }) -Because ("{0}: flat entries named after the files, which is what the engine extracts on Linux and macOS" -f $label)
                    foreach ($entry in $archive.Entries) {
                        $stream = $entry.Open()
                        $memory = New-Object System.IO.MemoryStream
                        try {
                            $stream.CopyTo($memory)
                            Test-BsnTestSameContent -First $memory.ToArray() -Second ([System.IO.File]::ReadAllBytes((Join-Path -Path $sourceDirectory -ChildPath $entry.FullName))) |
                                Should -BeTrue -Because ("{0}: the installed file is the shipped file" -f $entry.FullName)
                        }
                        finally {
                            $memory.Dispose()
                            $stream.Dispose()
                        }
                    }
                }
                finally {
                    $archive.Dispose()
                }
            }
        }
    }

    It 'packs a file that spans data blocks byte for byte' {
        # The large file is 40001 bytes, one more than a multiple of four,
        # and together with the topic of its culture it crosses a block
        # boundary inside the file; the last block needs padding.
        $fixtureRoot = Join-Path -Path $TestDrive -ChildPath 'large'
        $fixture = Initialize-BsnTestHelpFixture -Path $fixtureRoot -HelpUriBase $script:HelpUriBase
        $null = @(& $script:BuildScript -SourceDirectory $fixtureRoot -OutputDir (Join-Path -Path $TestDrive -ChildPath 'large-out') 6>$null)

        $cultureDirectory = Join-Path -Path $fixture.Path -ChildPath $script:EnglishCulture
        $totalLength = 0
        foreach ($file in (Get-ChildItem -LiteralPath $cultureDirectory -File)) {
            $totalLength += $file.Length
        }
        $totalLength | Should -BeGreaterThan 32768 -Because 'the fixture must cross a data block boundary'
        ($totalLength % 4) | Should -Not -Be 0 -Because 'the fixture must need padding bytes in its last block'

        $path = Join-Path -Path (Join-Path -Path $TestDrive -ChildPath ('large-out/' + $fixture.Name)) -ChildPath ('{0}_{1}_{2}_HelpContent.cab' -f $fixture.Name, $fixture.Guid, $script:EnglishCulture)
        $cabinet = Read-BsnTestCabinet -Path $path
        $remainder = $totalLength - 32768
        Test-BsnTestSameSequence -Expected @(32768, ($remainder + ((4 - ($remainder % 4)) % 4))) -Actual $cabinet.BlockLengths -Because 'one full block, then the remainder padded to a multiple of four'
        $cabinet.ChecksumsMatch | Should -BeTrue

        $entry = @($cabinet.Entries | Where-Object { $_.Name -eq $fixture.LargeFile })[0]
        $entry | Should -Not -BeNullOrEmpty
        Test-BsnTestSameContent -First (Get-BsnTestCabinetEntryContent -Cabinet $cabinet -Entry $entry) -Second ([System.IO.File]::ReadAllBytes((Join-Path -Path $cultureDirectory -ChildPath $fixture.LargeFile))) |
            Should -BeTrue -Because 'a file that spans data blocks must come back whole'
    }

    It 'lists the same entries as the cabinet tool of Windows' {
        # Cross-check against an independent reader of the format, the way
        # the recording engines are cross-checked against asciinema:
        # expand.exe is the cabinet API itself.
        if (-not $script:OnWindows) {
            Set-ItResult -Skipped -Because 'expand.exe exists on Windows only.'
        }
        $expand = Get-Command -Name 'expand.exe' -ErrorAction 'SilentlyContinue'
        if (-not $expand) {
            Set-ItResult -Skipped -Because 'expand.exe was not found on PATH.'
        }

        $cabinets = @($script:BuiltFiles | Where-Object { $_.Extension -eq '.cab' })
        $cabinets.Count | Should -BeGreaterThan 0
        foreach ($cabinetFile in $cabinets) {
            $parts = $cabinetFile.Name -split '_'
            $sourceDirectory = Join-Path -Path (Join-Path -Path $script:SourceDirectory -ChildPath $parts[0]) -ChildPath $parts[2]
            $listing = (& $expand.Source -D $cabinetFile.FullName 2>&1) -join "`n"
            foreach ($name in @(Get-ChildItem -LiteralPath $sourceDirectory -File | ForEach-Object -Process { $_.Name })) {
                $listing | Should -BeLike ('*' + $name + '*') -Because ("expand.exe must see {0} in {1}" -f $name, $cabinetFile.Name)
            }
        }
    }

    It 'reads the committed tree from a git ref, as the Docs workflow does for a release tag, and builds the command help of the ref there' {
        $directory = Join-Path -Path $TestDrive -ChildPath 'help-ref'
        $temporaryBefore = @(Get-ChildItem -LiteralPath ([System.IO.Path]::GetTempPath()) -Directory -Filter 'bsn-updatable-help-*' | ForEach-Object -Process { $_.FullName })
        $files = @(& $script:BuildScript -Ref 'HEAD' -RepoRoot $script:RepositoryRoot -OutputDir $directory 6>$null)

        # Nothing of the extracted tree stays in the temp folder: the
        # archive the ref comes in lies next to the tree, and removing
        # the tree alone used to leave it there, one folder per run.
        @(Get-ChildItem -LiteralPath ([System.IO.Path]::GetTempPath()) -Directory -Filter 'bsn-updatable-help-*' | Where-Object -FilterScript { $temporaryBefore -notcontains $_.FullName }) |
            Should -BeNullOrEmpty -Because 'the build removes the whole tree it extracts a ref into'

        $committed = @(git -C $script:RepositoryRoot ls-tree -r --name-only HEAD -- src | Where-Object { $_ -match '^src/[^/]+/[^/]+\.psd1$' })
        @($files | Where-Object { $_.Name -like '*_HelpInfo.xml' }).Count | Should -Be $committed.Count -Because 'one HelpInfo XML per module at the ref'

        # The content comes from the ref: the English about topic of
        # Bsn.SystemManagement as git holds it, not as the working tree may
        # have it meanwhile.
        $manifestPath = Join-Path -Path $TestDrive -ChildPath 'committed-manifest.psd1'
        $committedManifest = git -C $script:RepositoryRoot show 'HEAD:src/Bsn.SystemManagement/Bsn.SystemManagement.psd1'
        Set-Content -LiteralPath $manifestPath -Value $committedManifest -Encoding UTF8
        $guid = ([guid](Import-PowerShellDataFile -LiteralPath $manifestPath).GUID).ToString()
        $cabinet = Read-BsnTestCabinet -Path (Join-Path -Path (Join-Path -Path $directory -ChildPath 'Bsn.SystemManagement') -ChildPath ('Bsn.SystemManagement_{0}_{1}_HelpContent.cab' -f $guid, $script:EnglishCulture))
        $entry = @($cabinet.Entries | Where-Object { $_.Name -eq 'about_Bsn.SystemManagement.help.txt' })[0]
        $entry | Should -Not -BeNullOrEmpty
        $committedTopic = (git -C $script:RepositoryRoot show 'HEAD:src/Bsn.SystemManagement/en-US/about_Bsn.SystemManagement.help.txt') -join "`n"
        $packagedTopic = [System.Text.Encoding]::UTF8.GetString((Get-BsnTestCabinetEntryContent -Cabinet $cabinet -Entry $entry)) -replace "`r`n", "`n"
        $packagedTopic.TrimEnd() | Should -Be $committedTopic.TrimEnd() -Because 'the package of a release must hold the help of that release'

        # The XML command help is a build output the repository does not
        # keep: the ref's own build makes it in the extracted tree, and
        # the package holds it with the about topics - without a compiled
        # interop assembly anywhere, as on the help site's runner.
        @($committed | Where-Object { $_ -match '-Help\.xml$' }).Count | Should -Be 0 -Because 'no XML command help is committed'
        $helpEntry = @($cabinet.Entries | Where-Object { $_.Name -eq 'Bsn.SystemManagement-Help.xml' })[0]
        $helpEntry | Should -Not -BeNullOrEmpty -Because 'the command help of the culture is in the package'
        $packagedHelp = [System.Text.Encoding]::UTF8.GetString((Get-BsnTestCabinetEntryContent -Cabinet $cabinet -Entry $helpEntry))
        $packagedHelp | Should -BeLike '*<command:name>Suspend-Computer</command:name>*'

        # Every module with cmdlet pages, in both cultures.
        $withPages = @(
            foreach ($page in @(git -C $script:RepositoryRoot ls-tree -r --name-only HEAD -- docs/en-US)) {
                if ($page -match '^docs/en-US/([^/]+)\.md$') {
                    $command = $Matches[1]
                    foreach ($manifest in $committed) {
                        $module = ($manifest -split '/')[1]
                        if (@(git -C $script:RepositoryRoot show ('HEAD:' + $manifest)) -match "'$command'") {
                            $module
                        }
                    }
                }
            }
        ) | Sort-Object -Unique
        $withPages.Count | Should -BeGreaterThan 0
        foreach ($module in $withPages) {
            foreach ($culture in $script:EnglishCulture, $script:PersianCulture) {
                $package = @($files | Where-Object { $_.Name -like ('{0}_*_{1}_HelpContent.cab' -f $module, $culture) })[0]
                $package | Should -Not -BeNullOrEmpty -Because ("{0} ships a {1} folder, so it ships a package", $module, $culture)
                $entries = @(Read-BsnTestCabinet -Path $package.FullName).Entries | ForEach-Object -Process { $_.Name } | Sort-Object
                $entries | Should -Contain ($module + '-Help.xml') -Because ("the command help of {0} in {1}" -f $module, $culture)
            }
        }
    }

    It 'fails on a ref whose command help does not build, and leaves nothing of its tree behind' {
        # A release tag cut from a tree whose help cannot be built (the
        # help site's runner has no interop assembly) must stop the Docs
        # build, not publish a set without the command help; and the tree
        # it was extracted into must go like one that was packaged.
        $uriBase = 'https://example.invalid/help/'
        $repository = Initialize-BsnTestRefRepository -Path (Join-Path -Path $TestDrive -ChildPath 'broken-repo') -HelpUriBase $uriBase

        $temporaryBefore = @(Get-ChildItem -LiteralPath ([System.IO.Path]::GetTempPath()) -Directory -Filter 'bsn-updatable-help-*' | ForEach-Object -Process { $_.FullName })
        { & $script:BuildScript -Ref 'HEAD' -RepoRoot $repository -HelpUriBase $uriBase -OutputDir (Join-Path -Path $TestDrive -ChildPath 'broken-out') 6>$null } |
            Should -Throw -ExpectedMessage '*the command help of this ref does not build*'
        Test-Path -LiteralPath (Join-Path -Path $TestDrive -ChildPath 'broken-out') | Should -BeFalse -Because 'nothing is written of a set that cannot be complete'
        @(Get-ChildItem -LiteralPath ([System.IO.Path]::GetTempPath()) -Directory -Filter 'bsn-updatable-help-*' | Where-Object -FilterScript { $temporaryBefore -notcontains $_.FullName }) |
            Should -BeNullOrEmpty -Because 'the tree of the ref is removed when its command help fails'
    }

    It 'packages a ref that keeps its command help in the culture folders as it is, running no generator' {
        # The commits that kept the generated files (#59, until the build
        # made them) also carry a generator that imports the modules. A
        # release tag may be cut there: the help site's runner cannot run
        # that generator, and need not - the files are in the tree.
        $uriBase = 'https://example.invalid/help/'
        $repository = Initialize-BsnTestRefRepository -Path (Join-Path -Path $TestDrive -ChildPath 'keeping-repo') -HelpUriBase $uriBase -WithCommandHelp
        $output = Join-Path -Path $TestDrive -ChildPath 'keeping-out'

        $files = @(& $script:BuildScript -Ref 'HEAD' -RepoRoot $repository -HelpUriBase $uriBase -OutputDir $output 6>$null)
        $package = @($files | Where-Object { $_.Name -like ('*_{0}_HelpContent.cab' -f $script:EnglishCulture) })[0]
        $package | Should -Not -BeNullOrEmpty
        $entries = @(Read-BsnTestCabinet -Path $package.FullName).Entries | ForEach-Object -Process { $_.Name }
        $entries | Should -Contain 'BsnHelpUpdateFixture-Help.xml' -Because 'the command help the ref keeps is what the package holds'
    }

    It 'refuses a file that Update-Help would refuse' {
        # The engine rejects the whole package over one file of another type
        # (HelpContentContainsInvalidFiles): fail at build time instead.
        $fixtureRoot = Join-Path -Path $TestDrive -ChildPath 'invalid'
        $fixture = Initialize-BsnTestHelpFixture -Path $fixtureRoot -HelpUriBase $script:HelpUriBase
        [System.IO.File]::WriteAllText((Join-Path -Path (Join-Path -Path $fixture.Path -ChildPath $script:EnglishCulture) -ChildPath 'notes.md'), 'not help')

        { & $script:BuildScript -SourceDirectory $fixtureRoot -OutputDir (Join-Path -Path $TestDrive -ChildPath 'invalid-out') 6>$null } |
            Should -Throw -ExpectedMessage '*only .txt and .xml files may be shipped there*'
    }

    It 'fails on a manifest that points at a folder this build does not publish to' {
        $fixtureRoot = Join-Path -Path $TestDrive -ChildPath 'misplaced'
        $null = Initialize-BsnTestHelpFixture -Path $fixtureRoot -HelpUriBase 'https://elsewhere.invalid/help/'

        { & $script:BuildScript -SourceDirectory $fixtureRoot -OutputDir (Join-Path -Path $TestDrive -ChildPath 'misplaced-out') 6>$null } |
            Should -Throw -ExpectedMessage '*declares HelpInfoUri*but this build publishes its help at*'
    }
}

Describe 'The updatable help through the real engine' {
    BeforeAll {
        # A module folder as Update-Help finds it, pointing at the local
        # server instead of the help site, and the help set built for it.
        $script:WebRoot = Join-Path -Path $TestDrive -ChildPath 'www'
        $script:LabModules = Join-Path -Path $TestDrive -ChildPath 'modules'
        $null = New-Item -ItemType Directory -Path $script:WebRoot -Force
        $script:Server = Open-BsnTestHelpServer -Root $script:WebRoot

        Copy-BsnTestModuleTree -Source $script:SourceDirectory -Destination $script:LabModules
        $script:Fixture = Initialize-BsnTestHelpFixture -Path $script:LabModules -HelpUriBase ($script:Server.Prefix + 'help/')
        $utf8 = New-Object System.Text.UTF8Encoding($false)
        $labUriBase = $script:Server.Prefix + 'help/'
        foreach ($moduleDirectory in (Get-ChildItem -LiteralPath $script:LabModules -Directory)) {
            $manifestPath = Join-Path -Path $moduleDirectory.FullName -ChildPath ($moduleDirectory.Name + '.psd1')
            [System.IO.File]::WriteAllText($manifestPath, [System.IO.File]::ReadAllText($manifestPath).Replace($script:HelpUriBase, $labUriBase), $utf8)
        }
        $null = @(& $script:BuildScript -SourceDirectory $script:LabModules -OutputDir (Join-Path -Path $script:WebRoot -ChildPath 'help') -HelpUriBase $labUriBase 6>$null)

        $script:SystemManagementGuid = ([guid](Import-PowerShellDataFile -LiteralPath (Join-Path -Path $script:LabModules -ChildPath 'Bsn.SystemManagement/Bsn.SystemManagement.psd1')).GUID).ToString()
    }

    AfterAll {
        Close-BsnTestHelpServer -Server $script:Server
    }

    It 'installs the Persian about topic of Bsn.SystemManagement with Update-Help -UICulture fa-IR (issue #56)' {
        # The command of the issue, against the packaged help. The installed
        # file is compared byte for byte: a package the engine cannot read
        # is not an error of Update-Help - a malformed cabinet made it
        # report success and install nothing (measured on both editions).
        $topic = Join-Path -Path $script:LabModules -ChildPath "Bsn.SystemManagement/$($script:PersianCulture)/about_Bsn.SystemManagement.help.txt"
        $expected = [System.IO.File]::ReadAllBytes((Join-Path -Path $script:SourceDirectory -ChildPath "Bsn.SystemManagement/$($script:PersianCulture)/about_Bsn.SystemManagement.help.txt"))
        $helpInfo = Join-Path -Path $script:LabModules -ChildPath ('Bsn.SystemManagement/Bsn.SystemManagement_{0}_HelpInfo.xml' -f $script:SystemManagementGuid)
        Set-Content -LiteralPath $topic -Value 'damaged' -NoNewline
        Remove-Item -LiteralPath $helpInfo -Force -ErrorAction 'SilentlyContinue'
        $script:Server.Requests.Clear()

        Invoke-BsnTestUpdateHelp -Modules $script:LabModules -Module 'Bsn.SystemManagement' -UICulture $script:PersianCulture

        Test-BsnTestSameContent -First ([System.IO.File]::ReadAllBytes($topic)) -Second $expected | Should -BeTrue -Because 'the damaged topic must come back as the packaged one'
        $document = New-Object System.Xml.XmlDocument
        $document.Load($helpInfo)
        Test-BsnTestSameSequence -Expected @($script:PersianCulture) -Actual @($document.HelpInfo.SupportedUICultures.UICulture | ForEach-Object -Process { $_.UICultureName }) -Because 'the engine records the cultures it installed in the module folder'
        Test-BsnTestSameSequence -Expected @(
            ('/help/Bsn.SystemManagement/Bsn.SystemManagement_{0}_HelpInfo.xml' -f $script:SystemManagementGuid),
            ('/help/Bsn.SystemManagement/Bsn.SystemManagement_{0}_{1}_HelpContent.{2}' -f $script:SystemManagementGuid, $script:PersianCulture, (Get-BsnTestHelpContentExtension))
        ) -Actual @($script:Server.Requests) -Because 'the engine asks for the HelpInfo XML and then for the package of the culture, nothing more'
    }

    It 'installs every file of a culture folder, also one that spans cabinet data blocks' {
        $cultureDirectory = Join-Path -Path $script:Fixture.Path -ChildPath $script:EnglishCulture
        $topic = Join-Path -Path $cultureDirectory -ChildPath ('about_{0}.help.txt' -f $script:Fixture.Name)
        $large = Join-Path -Path $cultureDirectory -ChildPath $script:Fixture.LargeFile
        Set-Content -LiteralPath $topic -Value 'damaged' -NoNewline
        Set-Content -LiteralPath $large -Value 'damaged' -NoNewline

        Invoke-BsnTestUpdateHelp -Modules $script:LabModules -Module $script:Fixture.Name -UICulture $script:EnglishCulture

        Test-BsnTestSameContent -First ([System.IO.File]::ReadAllBytes($large)) -Second $script:Fixture.LargeFileBytes | Should -BeTrue -Because 'a file longer than a data block must arrive whole'
        ([System.IO.File]::ReadAllText($topic)).Trim() | Should -Be $script:Fixture.EnglishTopic.Trim() -Because 'every file of the culture is installed, not only the first'
    }

    It 'saves the package with Save-Help and installs it from the saved folder with Update-Help -SourcePath' {
        # The two steps for machines without internet access.
        $saved = Join-Path -Path $TestDrive -ChildPath 'saved'
        $null = New-Item -ItemType Directory -Path $saved -Force
        $topic = Join-Path -Path $script:Fixture.Path -ChildPath "$($script:PersianCulture)/about_$($script:Fixture.Name).help.txt"
        Set-Content -LiteralPath $topic -Value 'damaged' -NoNewline

        $original = $env:PSModulePath
        $previousPreference = $ErrorActionPreference
        $ErrorActionPreference = 'Stop'
        try {
            $env:PSModulePath = $script:LabModules
            Save-Help -Module $script:Fixture.Name -UICulture $script:PersianCulture -Force -DestinationPath $saved
        }
        finally {
            $ErrorActionPreference = $previousPreference
            $env:PSModulePath = $original
        }
        Invoke-BsnTestUpdateHelp -Modules $script:LabModules -Module $script:Fixture.Name -UICulture $script:PersianCulture -SourcePath $saved

        Test-BsnTestSameSequence -Expected @(
            ('{0}_{1}_HelpInfo.xml' -f $script:Fixture.Name, $script:Fixture.Guid),
            ('{0}_{1}_{2}_HelpContent.{3}' -f $script:Fixture.Name, $script:Fixture.Guid, $script:PersianCulture, (Get-BsnTestHelpContentExtension))
        ) -Actual @(Get-ChildItem -LiteralPath $saved -File | ForEach-Object -Process { $_.Name }) -Because 'Save-Help puts the HelpInfo XML and the package on the share'
        ([System.IO.File]::ReadAllText($topic)).Trim() | Should -Be $script:Fixture.PersianTopic.Trim() -Because 'Update-Help -SourcePath installs from the saved folder'
    }

    It 'refuses a culture the module does not ship' {
        $caught = $null
        $original = $env:PSModulePath
        $previousPreference = $ErrorActionPreference
        $ErrorActionPreference = 'Stop'
        try {
            $env:PSModulePath = $script:LabModules
            $update = @{ Module = 'Bsn.SystemManagement'; UICulture = 'fr-FR'; Force = $true }
            if ((Get-Command -Name 'Update-Help').Parameters.ContainsKey('Scope')) {
                $update['Scope'] = 'AllUsers'
            }
            try {
                Update-Help @update
            }
            catch {
                $caught = $_
            }
        }
        finally {
            $ErrorActionPreference = $previousPreference
            $env:PSModulePath = $original
        }

        # Update-Help has no common parameters: its error is a
        # non-terminating one written when the command ends, which only
        # Stop turns into something a test can catch.
        $caught | Should -Not -BeNullOrEmpty -Because 'Update-Help must fail for a culture that is not in the HelpInfo XML'
        $caught.FullyQualifiedErrorId | Should -BeLike 'HelpCultureNotSupported,*'
        $caught.Exception.Message | Should -BeLike ('*{0} | {1}*' -f $script:EnglishCulture, $script:PersianCulture) -Because 'the error names the cultures the help ships in'
    }

    It 'installs the Persian about topics in Windows PowerShell 5.1 as well' {
        # CI only runs pwsh. Windows PowerShell 5.1 extracts the cabinet
        # through another wrapper around the cabinet API than PowerShell 7,
        # so the second edition is covered in a child process where it
        # exists. Gated on the operating system, never on powershell.exe
        # being on PATH (see Get-BsnHelp.WindowsPowerShell.Tests.ps1).
        if (-not $script:OnWindows) {
            Set-ItResult -Skipped -Because 'Windows PowerShell 5.1 exists only on Windows.'
        }
        $windowsPowerShell = Get-Command -Name 'powershell.exe' -ErrorAction 'SilentlyContinue'
        if (-not $windowsPowerShell) {
            Set-ItResult -Skipped -Because 'Windows PowerShell 5.1 was not found on PATH.'
        }

        $systemManagementTopic = Join-Path -Path $script:LabModules -ChildPath "Bsn.SystemManagement/$($script:PersianCulture)/about_Bsn.SystemManagement.help.txt"
        $fixtureLarge = Join-Path -Path $script:Fixture.Path -ChildPath "$($script:EnglishCulture)/$($script:Fixture.LargeFile)"
        # What must arrive: the topic as the repository ships it, and the
        # large file as the fixture wrote it - not whatever an earlier test
        # left in the lab copies, which are damaged below.
        $expectedSystemManagement = [System.IO.File]::ReadAllBytes((Join-Path -Path $script:SourceDirectory -ChildPath "Bsn.SystemManagement/$($script:PersianCulture)/about_Bsn.SystemManagement.help.txt"))
        $expectedFixtureLarge = $script:Fixture.LargeFileBytes
        Set-Content -LiteralPath $systemManagementTopic -Value 'damaged' -NoNewline
        Set-Content -LiteralPath $fixtureLarge -Value 'damaged' -NoNewline

        $runnerPath = Join-Path -Path $TestDrive -ChildPath 'windows-powershell-update-help-runner.ps1'
        $resultPath = Join-Path -Path $TestDrive -ChildPath 'windows-powershell-update-help-result.json'
        $stderrPath = Join-Path -Path $TestDrive -ChildPath 'windows-powershell-update-help-stderr.txt'
        @'
param([string]$Modules, [string]$ResultPath)
$ErrorActionPreference = 'Stop'
$env:PSModulePath = $Modules
$result = [ordered]@{
    Edition = $PSVersionTable.PSEdition
    Version = $PSVersionTable.PSVersion.ToString()
}
try {
    # This edition has no -Scope: it installs into the module folder.
    Update-Help -Module 'Bsn.SystemManagement', 'BsnHelpUpdateFixture' -UICulture 'fa-IR', 'en-US' -Force
}
catch {
    $result.Error = ($_ | Out-String)
}
foreach ($topic in (Get-ChildItem -LiteralPath $Modules -Recurse -File -Filter '*.help.txt')) {
    $bytes = [System.IO.File]::ReadAllBytes($topic.FullName)
    $result[$topic.Name + ':' + $bytes.Length] = [System.Convert]::ToBase64String($bytes)
}
[System.IO.File]::WriteAllText($ResultPath, ($result | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
if ($result.Contains('Error')) { exit 1 }
'@ | Set-Content -LiteralPath $runnerPath -Encoding UTF8

        $process = Start-Process -FilePath $windowsPowerShell.Source -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File',
            ('"{0}"' -f $runnerPath),
            ('"{0}"' -f $script:LabModules),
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

        # The runner keys the files it read by name and length: a file that
        # stayed damaged has another length, and so no entry.
        $systemManagementKey = 'about_Bsn.SystemManagement.help.txt:' + $expectedSystemManagement.Length
        $fixtureKey = $script:Fixture.LargeFile + ':' + $expectedFixtureLarge.Length
        @($outcome.PSObject.Properties.Name) | Should -Contain $systemManagementKey -Because 'the Persian about topic of Bsn.SystemManagement must arrive whole'
        @($outcome.PSObject.Properties.Name) | Should -Contain $fixtureKey -Because 'a file that spans cabinet data blocks must arrive whole'
        Test-BsnTestSameContent -First ([System.Convert]::FromBase64String($outcome.$systemManagementKey)) -Second $expectedSystemManagement | Should -BeTrue
        Test-BsnTestSameContent -First ([System.Convert]::FromBase64String($outcome.$fixtureKey)) -Second $expectedFixtureLarge | Should -BeTrue
    }
}
