<#
.SYNOPSIS
    Builds the updatable help set of the Bsn.* modules: the HelpInfo XML
    file and the help content packages that Update-Help and Save-Help
    download.

.DESCRIPTION
    Every module under the source directory (a folder <Name> with its
    <Name>.psd1) gets one folder in the output directory, named after the
    module and holding exactly what the PowerShell help engine asks for:

        <Name>_<GUID>_HelpInfo.xml
        <Name>_<GUID>_<culture>_HelpContent.cab   (one per culture folder)
        <Name>_<GUID>_<culture>_HelpContent.zip

    The names are the engine's, not a choice (measured against its source,
    UpdatableHelpModuleInfo and UpdatableHelpSystem): Update-Help reads the
    top-level HelpInfoUri key of the manifest, takes it as a folder URL (it
    must end in a slash), requests <HelpInfoUri><Name>_<GUID>_HelpInfo.xml
    there, and downloads <HelpContentURI><Name>_<GUID>_<culture>_HelpContent.cab
    from there on Windows - a cabinet - or the same name with .zip on Linux
    and macOS. A package holds one culture folder of the module as it is
    shipped (its about topics; .txt and .xml only, the two types the engine
    accepts), so a cross-platform module needs both formats. The version the
    HelpInfo XML declares for every culture is the module version padded to
    the four parts the engine compares with (0.3.0 -> 0.3.0.0): help only
    changes with a module release, so a newer module always means newer
    help.

    The cabinet is written here in PowerShell (an uncompressed MS-CAB: one
    folder, the files stored one after the other, data blocks of at most
    32768 bytes, the last one padded to a multiple of four bytes, each
    block carrying the checksum of its header word and its data words).
    makecab.exe would do as well, but it exists on Windows only, and the
    site that hosts the help is built on Linux. Windows validates the result
    through the real engine on every build
    (src/Bsn.Core/tests/UpdatableHelp.Tests.ps1).

    By default the modules are read from a git ref (a git archive of the
    manifests and culture folders), so a release tag can be packaged from
    any checkout - the Docs workflow builds the published set from the
    latest release tag that way. The XML (MAML) command help is a build
    output the repository does not keep, so it is built in the extracted
    tree first, by the ref's own tools/Build-BsnCommandHelp.ps1
    (Expand-BsnGitRef). A ref that holds the help in its culture folders
    already, or that has no generator, is packaged as it is.
    -SourceDirectory reads a folder as it is on disk instead (the working
    tree during development, a staged tree in tests), command help
    included: run ./build.ps1 first to have it.

.PARAMETER OutputDir
    Folder that receives one subfolder per module. Created when missing.

.PARAMETER RepoRoot
    Repository root the git ref is read from. Defaults to the folder above
    this script.

.PARAMETER Ref
    Git ref whose modules are packaged (a release tag like v0.3.0, or HEAD).

.PARAMETER SourceDirectory
    A folder holding the modules as they are on disk, instead of a git ref.

.PARAMETER HelpUriBase
    URL under which the output directory is published, with its trailing
    slash. The help of a module then lives at <HelpUriBase><Name>/, which
    is what the module manifest must declare as its HelpInfoUri: the build
    fails on a manifest that declares something else, because the engine
    would look where nothing is published. Manifests without the key
    (release tags older than the updatable help) are packaged without that
    check.

.EXAMPLE
    ./tools/Build-BsnUpdatableHelp.ps1 -Ref v0.3.1 -OutputDir site/help

.EXAMPLE
    ./tools/Build-BsnUpdatableHelp.ps1 -SourceDirectory src -OutputDir out/help
#>
[CmdletBinding(DefaultParameterSetName = 'Ref')]
param(
    [Parameter(Mandatory = $true)]
    [string]$OutputDir,

    [string]$RepoRoot = (Split-Path -Parent -Path $PSScriptRoot),

    [Parameter(ParameterSetName = 'Ref')]
    [string]$Ref = 'HEAD',

    [Parameter(ParameterSetName = 'Source', Mandatory = $true)]
    [string]$SourceDirectory,

    [string]$HelpUriBase = 'https://bsvn.github.io/Lmt.Commons/help/'
)

$ErrorActionPreference = 'Stop'

# Both editions: the zip writer lives in System.IO.Compression, ZipFile
# (the git archive extraction) in System.IO.Compression.FileSystem, which
# PowerShell 7 has loaded already.
Add-Type -AssemblyName System.IO.Compression -ErrorAction SilentlyContinue
Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue

$script:HelpInfoNamespace = 'http://schemas.microsoft.com/powershell/help/2010/05'
$script:PermittedHelpExtensions = @('.txt', '.xml')
$script:CabBlockSize = 32768
$script:KnownCultures = $null
$script:MinimumZipDateTime = New-Object System.DateTime 1980, 1, 1, 0, 0, 0
$script:MaximumZipDateTime = New-Object System.DateTime 2107, 12, 31, 23, 59, 58

function Get-BsnUpdatableHelpModule {
    # The modules of a source directory: folders named after the manifest
    # they hold, sorted by name.
    param([string]$Path)

    foreach ($directory in (Get-ChildItem -LiteralPath $Path -Directory | Sort-Object -Property Name)) {
        $manifestPath = Join-Path -Path $directory.FullName -ChildPath ($directory.Name + '.psd1')
        if (Test-Path -LiteralPath $manifestPath -PathType Leaf) {
            [pscustomobject]@{
                Name         = $directory.Name
                Path         = $directory.FullName
                ManifestPath = $manifestPath
            }
        }
    }
}

function Get-BsnCultureName {
    # The name .NET spells for a culture folder, or $null for any other
    # folder. The list of known cultures decides, not a pattern on the
    # name: current .NET creates a culture for any well-formed tag, so a
    # folder named lib (three letters, like a language code) passes
    # GetCultureInfo on PowerShell 7 - the list does not have it. A culture
    # folder spelled differently than .NET spells it (en-us) fails the
    # build: the engine asks for a package named after the .NET spelling,
    # and the package would hold files of a folder Get-Help never looks
    # into on a case-sensitive system.
    param([string]$Name)

    if (-not $script:KnownCultures) {
        $script:KnownCultures = @(
            [System.Globalization.CultureInfo]::GetCultures([System.Globalization.CultureTypes]::AllCultures) |
                ForEach-Object -Process { $_.Name }
        )
    }

    $known = @($script:KnownCultures | Where-Object -FilterScript { $_ -eq $Name })
    if ($known.Count -eq 0) {
        return $null
    }
    if ($known[0] -cne $Name) {
        throw ("A culture folder is named as .NET spells the culture: '{0}' must be '{1}'." -f $Name, $known[0])
    }
    return $known[0]
}

function Get-BsnHelpCulture {
    # The culture folders of a module with the help files they ship, sorted
    # by culture and file name, each with the help version the HelpInfo XML
    # declares for it. A file of another type fails the build: the engine
    # refuses the whole package over it (HelpContentContainsInvalidFiles).
    param($Module, [string]$Version)

    foreach ($directory in (Get-ChildItem -LiteralPath $Module.Path -Directory | Sort-Object -Property Name)) {
        $cultureName = Get-BsnCultureName -Name $directory.Name
        if (-not $cultureName) {
            continue
        }

        $files = @(
            Get-ChildItem -LiteralPath $directory.FullName -File | Sort-Object -Property Name
        )
        if ($files.Count -eq 0) {
            continue
        }

        $content = @(
            foreach ($file in $files) {
                if ($file.Extension.ToLowerInvariant() -notin $script:PermittedHelpExtensions) {
                    throw ("The {0} folder of {1} holds '{2}', which Update-Help does not accept in a help package: only .txt and .xml files may be shipped there." -f $directory.Name, $Module.Name, $file.Name)
                }

                [pscustomobject]@{
                    Name          = $file.Name
                    Bytes         = [System.IO.File]::ReadAllBytes($file.FullName)
                    LastWriteTime = $file.LastWriteTime
                }
            }
        )

        [pscustomobject]@{
            Culture = [System.Globalization.CultureInfo]::GetCultureInfo($cultureName)
            Version = $Version
            Files   = $content
        }
    }
}

function Get-BsnHelpVersion {
    # The HelpInfo XML declares four version parts. The module version is
    # padded with zeros: 0.3.0 becomes 0.3.0.0.
    param([string]$ModuleVersion)

    $version = [version]$ModuleVersion
    $build = if ($version.Build -ge 0) { $version.Build } else { 0 }
    $revision = if ($version.Revision -ge 0) { $version.Revision } else { 0 }
    return ('{0}.{1}.{2}.{3}' -f $version.Major, $version.Minor, $build, $revision)
}

function Write-BsnHelpInfoXml {
    # <HelpInfo xmlns=...><HelpContentURI>...</HelpContentURI>
    # <SupportedUICultures><UICulture><UICultureName>..</UICultureName>
    # <UICultureVersion>..</UICultureVersion></UICulture>...
    param(
        [string]$Path,
        [string]$HelpContentUri,
        $Cultures
    )

    $settings = New-Object System.Xml.XmlWriterSettings
    $settings.Encoding = New-Object System.Text.UTF8Encoding($false)
    $settings.Indent = $true
    $settings.IndentChars = '  '
    # Line feeds on every platform: the file comes out the same wherever
    # the set is built.
    $settings.NewLineChars = "`n"

    $stream = [System.IO.File]::Create($Path)
    try {
        $writer = [System.Xml.XmlWriter]::Create($stream, $settings)
        try {
            $writer.WriteStartDocument()
            $writer.WriteStartElement('HelpInfo', $script:HelpInfoNamespace)
            # Every element carries the namespace: the engine validates the
            # file against a schema that wants them all qualified.
            $writer.WriteElementString('HelpContentURI', $script:HelpInfoNamespace, $HelpContentUri)
            $writer.WriteStartElement('SupportedUICultures', $script:HelpInfoNamespace)
            foreach ($culture in $Cultures) {
                $writer.WriteStartElement('UICulture', $script:HelpInfoNamespace)
                $writer.WriteElementString('UICultureName', $script:HelpInfoNamespace, $culture.Culture.Name)
                $writer.WriteElementString('UICultureVersion', $script:HelpInfoNamespace, $culture.Version)
                $writer.WriteEndElement()
            }
            $writer.WriteEndElement()
            $writer.WriteEndElement()
            $writer.WriteEndDocument()
        }
        finally {
            $writer.Close()
        }
    }
    finally {
        $stream.Dispose()
    }
}

function Write-BsnHelpContentZip {
    # Flat entries named after the files, for the engine on Linux and macOS
    # (it extracts the package with ZipFile.ExtractToDirectory).
    param([string]$Path, $Files)

    $stream = [System.IO.File]::Create($Path)
    try {
        $archive = New-Object System.IO.Compression.ZipArchive($stream, ([System.IO.Compression.ZipArchiveMode]::Create))
        try {
            foreach ($file in $Files) {
                $entry = $archive.CreateEntry($file.Name, ([System.IO.Compression.CompressionLevel]::Optimal))
                $entry.LastWriteTime = [System.DateTime]::SpecifyKind(
                    (Get-BsnClampedDateTime -Value $file.LastWriteTime), [System.DateTimeKind]::Local)
                $entryStream = $entry.Open()
                try {
                    $entryStream.Write($file.Bytes, 0, $file.Bytes.Length)
                }
                finally {
                    $entryStream.Dispose()
                }
            }
        }
        finally {
            $archive.Dispose()
        }
    }
    finally {
        $stream.Dispose()
    }
}

function Get-BsnClampedDateTime {
    # The MS-DOS date and time an archive entry carries cover 1980 to 2107
    # and count seconds in twos: drop the fractions and round the seconds
    # down to an even number, so no archive writer has to.
    param([System.DateTime]$Value)

    if ($Value -lt $script:MinimumZipDateTime) {
        return $script:MinimumZipDateTime
    }
    if ($Value -gt $script:MaximumZipDateTime) {
        return $script:MaximumZipDateTime
    }
    return (New-Object System.DateTime $Value.Year, $Value.Month, $Value.Day, $Value.Hour, $Value.Minute, ($Value.Second - ($Value.Second % 2)))
}

function Get-BsnDosDateTime {
    # The date and time fields of a cabinet file entry: the MS-DOS layout
    # (year since 1980, month, day / hour, minute, second in twos).
    param([System.DateTime]$Value)

    $time = Get-BsnClampedDateTime -Value $Value
    $date = (($time.Year - 1980) -shl 9) -bor ($time.Month -shl 5) -bor $time.Day
    $clock = ($time.Hour -shl 11) -bor ($time.Minute -shl 5) -bor ($time.Second)
    return [uint16[]]@($date, $clock)
}

function Get-BsnCabBlockChecksum {
    # The checksum of a CFDATA block: the exclusive or of every little-endian
    # 32-bit word of its two header fields (cbData, cbUncomp: one word) and
    # of its data. The data length is a multiple of four by construction;
    # the cabinet API of Windows rejects a block with a checksum whose is
    # not (measured: expand.exe reports 0xCA00A009 for a block of 1454
    # bytes, and extracts the same data padded to 1456).
    param([byte[]]$Data, [int]$Offset, [int]$Length)

    # Int64 arithmetic keeps every intermediate value positive, on both
    # editions.
    $sum = [int64]$Length -bor ([int64]$Length -shl 16)
    $end = $Offset + $Length
    for ($index = $Offset; $index -lt $end; $index += 4) {
        $sum = $sum -bxor [int64][System.BitConverter]::ToUInt32($Data, $index)
    }
    return [uint32]$sum
}

function Write-BsnHelpContentCab {
    # An uncompressed cabinet (MS-CAB, one folder): the files of a culture
    # stored one after the other in the folder's data, split into CFDATA
    # blocks of at most 32768 bytes, the last block zero-padded to a
    # multiple of four bytes. No file is compressed (typeCompress 0), so
    # the bytes of every file are in the cabinet as they are. Windows
    # extracts it through the cabinet API (FDI), in Windows PowerShell 5.1
    # as in PowerShell 7.
    param([string]$Path, $Files)

    $totalLength = 0
    foreach ($file in $Files) {
        $totalLength += $file.Bytes.Length
    }

    # Three spare bytes: the last block may need padding to a multiple of
    # four. An empty folder still gets one block (four zero bytes), because
    # a folder without any data block is not a cabinet the engine reads.
    $folderLength = [Math]::Max($totalLength, 4)
    $folderData = New-Object byte[] ($folderLength + 3)
    $offset = 0
    $entries = @(
        foreach ($file in $Files) {
            if ($file.Bytes.Length -gt 0) {
                [System.Array]::Copy($file.Bytes, 0, $folderData, $offset, $file.Bytes.Length)
            }

            $stamp = Get-BsnDosDateTime -Value $file.LastWriteTime
            [pscustomobject]@{
                Name   = $file.Name
                Length = $file.Bytes.Length
                Offset = $offset
                Date   = $stamp[0]
                Time   = $stamp[1]
            }
            $offset += $file.Bytes.Length
        }
    )

    $blockCount = [int][Math]::Ceiling($folderLength / $script:CabBlockSize)
    $lastBlockLength = $folderLength - (($blockCount - 1) * $script:CabBlockSize)
    $paddedLastBlockLength = $lastBlockLength + ((4 - ($lastBlockLength % 4)) % 4)

    $headerLength = 36
    $folderEntryLength = 8
    $fileEntriesLength = 0
    foreach ($entry in $entries) {
        $fileEntriesLength += 16 + $entry.Name.Length + 1
    }
    $dataOffset = $headerLength + $folderEntryLength + $fileEntriesLength
    $dataLength = (($blockCount - 1) * ($script:CabBlockSize + 8)) + $paddedLastBlockLength + 8
    $cabinetLength = $dataOffset + $dataLength

    $memory = New-Object System.IO.MemoryStream
    $writer = New-Object System.IO.BinaryWriter($memory)
    try {
        # CFHEADER (36 bytes: the fixed fields and the flags; the reserved
        # sizes follow only when the reserve flag is set, which it is not).
        $writer.Write([System.Text.Encoding]::ASCII.GetBytes('MSCF'))
        $writer.Write([uint32]0)                                   # reserved1
        $writer.Write([uint32]$cabinetLength)                      # cbCabinet
        $writer.Write([uint32]0)                                   # reserved2
        $writer.Write([uint32]($headerLength + $folderEntryLength)) # coffFiles
        $writer.Write([uint32]0)                                   # reserved3
        $writer.Write([byte]3)                                     # versionMinor
        $writer.Write([byte]1)                                     # versionMajor
        $writer.Write([uint16]1)                                   # cFolders
        $writer.Write([uint16]$entries.Count)                      # cFiles
        $writer.Write([uint16]0)                                   # setID
        $writer.Write([uint16]0)                                   # iCabinet
        $writer.Write([uint16]0)                                   # flags

        # CFFOLDER
        $writer.Write([uint32]$dataOffset)                         # coffCabStart
        $writer.Write([uint16]$blockCount)                         # cCFData
        $writer.Write([uint16]0)                                   # typeCompress: none

        # CFFILE, one per file in folder order
        $ascii = [System.Text.Encoding]::ASCII
        foreach ($entry in $entries) {
            $writer.Write([uint32]$entry.Length)                   # cbFile
            $writer.Write([uint32]$entry.Offset)                   # uoffFolderStart
            $writer.Write([uint16]0)                               # iFolder
            $writer.Write([uint16]$entry.Date)
            $writer.Write([uint16]$entry.Time)
            $writer.Write([uint16]0x20)                            # attribs: archive
            $writer.Write($ascii.GetBytes($entry.Name + [string][char]0))
        }

        # CFDATA blocks over the folder data
        for ($block = 0; $block -lt $blockCount; $block++) {
            $blockOffset = $block * $script:CabBlockSize
            $length = if ($block -eq ($blockCount - 1)) { $paddedLastBlockLength } else { $script:CabBlockSize }
            $checksum = Get-BsnCabBlockChecksum -Data $folderData -Offset $blockOffset -Length $length
            $writer.Write([uint32]$checksum)
            $writer.Write([uint16]$length)
            $writer.Write([uint16]$length)
            $writer.Write($folderData, $blockOffset, $length)
        }

        $writer.Flush()
        [System.IO.File]::WriteAllBytes($Path, $memory.ToArray())
    }
    finally {
        $writer.Dispose()
    }
}

function Expand-BsnGitRef {
    # Extracts the manifests and culture folders a git ref holds into a
    # fresh directory and returns the path of the src folder there.
    #
    # The XML (MAML) command help is a build output, so a ref that does
    # not hold it gets it built in that directory first, by the ref's own
    # tools/Build-BsnCommandHelp.ps1 from the ref's cmdlet pages and
    # module files. The generator imports no module, so this needs
    # neither a build of the C# interop projects nor anything else of a
    # checkout. Two kinds of ref are packaged as they are, nothing built:
    #   - one older than the command help, which has no generator;
    #   - one of the commits that kept the generated files in the
    #     repository (#59, until the build made them). A release tag may
    #     be cut there; its generator imports the modules, which the
    #     help site's runner cannot load, and its culture folders hold
    #     what it would build already.
    param([string]$Ref, [string]$RepositoryRoot)

    $listing = @(git -C $RepositoryRoot ls-tree -r --name-only $Ref -- src)
    if ($LASTEXITCODE -ne 0) {
        throw ("Cannot list src/ at ref '{0}' (exit {1})." -f $Ref, $LASTEXITCODE)
    }
    # A help file a culture folder of a module holds at the ref (the
    # test fixtures keep theirs deeper, under a tests folder).
    $keepsCommandHelp = @($listing | Where-Object -FilterScript { $_ -match '^src/[^/]+/[^/]+/[^/]+-Help\.xml$' }).Count -gt 0

    $pathspecs = @(
        $listing |
            Where-Object -FilterScript { $_ -match '^src/[^/]+/[^/]+\.psd1$' } |
            Sort-Object -Unique
    )
    if ($pathspecs.Count -eq 0) {
        throw ("Ref '{0}' has no module manifest under src/." -f $Ref)
    }

    # The folders directly below a module, once each; the culture folders
    # among them are archived whole.
    $folders = @(
        $listing |
            ForEach-Object -Process { if ($_ -match '^(src/[^/]+/[^/]+)/[^/]+$') { $Matches[1] } } |
            Sort-Object -Unique
    )
    foreach ($folder in $folders) {
        $cultureName = Get-BsnCultureName -Name (Split-Path -Leaf -Path $folder)
        if ($cultureName) {
            $pathspecs += $folder
        }
    }

    $directory = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath ('bsn-updatable-help-' + [guid]::NewGuid().ToString('N'))
    try {
        if (-not $keepsCommandHelp) {
            # What building the command help reads at the ref, next to the
            # manifests and culture folders: the modules' files, the cmdlet
            # pages, and the script with its strings. Only what the ref has:
            # git archive fails on a path it does not hold.
            $pathspecs += @(
                'src', 'docs', 'tools/Build-BsnCommandHelp.ps1', 'tools/Build-BsnCommandHelp.strings.json' |
                    Where-Object -FilterScript { @(git -C $RepositoryRoot ls-tree --name-only $Ref -- $_).Count -gt 0 }
            )
        }

        $null = New-Item -ItemType Directory -Path $directory -Force
        $archivePath = Join-Path -Path $directory -ChildPath 'ref.zip'
        & git -C $RepositoryRoot archive --format=zip ('--output=' + $archivePath) $Ref -- @pathspecs
        if ($LASTEXITCODE -ne 0) {
            throw ("git archive failed for ref '{0}' (exit {1})." -f $Ref, $LASTEXITCODE)
        }

        $extractedPath = Join-Path -Path $directory -ChildPath 'tree'
        [System.IO.Compression.ZipFile]::ExtractToDirectory($archivePath, $extractedPath)

        if (-not $keepsCommandHelp) {
            # The command help of the ref, built by the ref's own script
            # (a ref without it is packaged as it is).
            $commandHelpScript = Join-Path -Path $extractedPath -ChildPath 'tools/Build-BsnCommandHelp.ps1'
            if (Test-Path -LiteralPath $commandHelpScript -PathType Leaf) {
                Write-Host ("Building the XML command help of ref '{0}'" -f $Ref)
                & $commandHelpScript -RepoRoot $extractedPath
            }
        }
    }
    catch {
        # The caller removes the tree when it is done with it; one it
        # never gets must go here - and so must one whose command help
        # failed to build.
        Remove-Item -LiteralPath $directory -Recurse -Force -ErrorAction SilentlyContinue
        throw
    }
    return (Join-Path -Path $extractedPath -ChildPath 'src')
}

if (-not $HelpUriBase.EndsWith('/')) {
    $HelpUriBase += '/'
}

$temporarySource = $null
$writtenFiles = @()
try {
    if ($PSCmdlet.ParameterSetName -eq 'Ref') {
        $temporarySource = Expand-BsnGitRef -Ref $Ref -RepositoryRoot $RepoRoot
        $SourceDirectory = $temporarySource
    }

    $resolvedOutput = New-Item -ItemType Directory -Path $OutputDir -Force
    foreach ($module in (Get-BsnUpdatableHelpModule -Path $SourceDirectory)) {
        $manifest = Import-PowerShellDataFile -LiteralPath $module.ManifestPath
        $guid = ([guid]$manifest.GUID).ToString()
        $moduleHelpUri = $HelpUriBase + $module.Name + '/'
        if ($manifest.ContainsKey('HelpInfoUri') -and $manifest.HelpInfoUri -ne $moduleHelpUri) {
            throw ("The manifest of {0} declares HelpInfoUri '{1}', but this build publishes its help at '{2}': the engine would request the HelpInfo XML where nothing is. Align the manifest or -HelpUriBase." -f $module.Name, $manifest.HelpInfoUri, $moduleHelpUri)
        }

        $helpVersion = Get-BsnHelpVersion -ModuleVersion $manifest.ModuleVersion
        $cultures = @(Get-BsnHelpCulture -Module $module -Version $helpVersion)
        if ($cultures.Count -eq 0) {
            Write-Warning -Message ("{0} ships no culture folder with help files; nothing to package." -f $module.Name)
            continue
        }

        $moduleOutput = New-Item -ItemType Directory -Path (Join-Path -Path $resolvedOutput.FullName -ChildPath $module.Name) -Force
        $helpInfoName = '{0}_{1}_HelpInfo.xml' -f $module.Name, $guid
        Write-BsnHelpInfoXml -Path (Join-Path -Path $moduleOutput.FullName -ChildPath $helpInfoName) -HelpContentUri $moduleHelpUri -Cultures $cultures

        foreach ($culture in $cultures) {
            $baseName = '{0}_{1}_{2}_HelpContent' -f $module.Name, $guid, $culture.Culture.Name
            Write-BsnHelpContentZip -Path (Join-Path -Path $moduleOutput.FullName -ChildPath ($baseName + '.zip')) -Files $culture.Files
            Write-BsnHelpContentCab -Path (Join-Path -Path $moduleOutput.FullName -ChildPath ($baseName + '.cab')) -Files $culture.Files
        }

        $cultureNames = ($cultures | ForEach-Object -Process { $_.Culture.Name }) -join ', '
        Write-Verbose ("{0} {1}: updatable help for {2} (version {3})" -f $module.Name, $manifest.ModuleVersion, $cultureNames, $helpVersion)

        $writtenFiles += @(Get-ChildItem -LiteralPath $moduleOutput.FullName -File | Sort-Object -Property Name)
    }
}
finally {
    if ($temporarySource -and (Test-Path -LiteralPath $temporarySource)) {
        # The whole temporary directory. The git archive lies next to the
        # extracted tree, and removing the tree alone left it behind: one
        # folder with a zip in the temp folder per run.
        Remove-Item -LiteralPath (Split-Path -Parent -Path (Split-Path -Parent -Path $temporarySource)) -Recurse -Force -ErrorAction SilentlyContinue
    }
}

return $writtenFiles
