<#
.SYNOPSIS
    Builds the XML (MAML) command help of a culture folder from the cmdlet pages of the online help.

.DESCRIPTION
    Get-Help renders an XML help file it finds for a command in a culture
    folder of the module (en-US\<Module>-Help.xml, fa-IR\<Module>-Help.xml).
    For the Bsn.* modules that file is built from the cmdlet pages of the
    online help (docs/<culture>/<Cmdlet>.md): the page stays the source, in
    every culture it is written in, and this script derives the file from
    it.

    The files are build outputs and are not kept in the repository, like
    the compiled interop assemblies (lib/). ./build.ps1 runs this script
    into the working tree before any of its tasks, so the modules a
    checkout has after a build are the modules that get tested and
    packaged; the help site build runs it on the tree of a git ref before
    it packages the updatable help (Build-BsnUpdatableHelp.ps1). A checkout
    that was never built has no XML command help, and Get-BsnHelp shows
    the comment-based help of a command there.

    What comes from where:

    - the page: the synopsis (its first paragraph), the description (the
      paragraphs before the first section, then every section in the order
      of the page), the parameter descriptions, the examples (each code
      block of the Examples or the Usage section, with the text that
      follows it), the output types, the notes, and the links;
    - the command itself: which parameters exist, which are required,
      positional, take pipeline input or wildcards, their types, aliases
      and parameter sets. The syntax of the command is generated from
      that, so it cannot drift from the code.

    Which pages are a module's is what its manifest says: a page
    documents the command it is titled after, among the functions the
    manifest exports (FunctionsToExport; '*' or an absent list is every
    function of the module). The functions are read once per module and
    the pages once per culture, whatever their number.

    The command is read from the module's files; the module is not
    imported (Get-BsnCommandSignature). Positions, parameter sets and the
    other binding facts depend on nothing but the CmdletBinding and
    Parameter attributes, so they are had from the engine itself: each
    function is defined once more, from those attributes alone, without
    its body and without its types, and the engine's answer for that
    stand-in is the engine's answer for the command. A module that cannot
    be imported in the build that documents it (its interop assembly not
    compiled, as on the help site's runner) is documented all the same.

    A page is written for the web site, not for a console, so the text is
    adapted where the two differ:

    - a paragraph becomes plain text: a link keeps its text, emphasis and
      code spans lose their markers;
    - a table becomes one paragraph per row, '- first cell - second
      column: value; third column: value': the console draws no lines,
      and a row is wider than its line;
    - the description of a parameter or an output type starts with a
      capital letter (on the page it follows the name after a dash);
    - a parameter the page does not describe keeps its place in the
      syntax and in the list of the parameters. The English file gives
      it the description of the comment-based help of the function, which
      is English too and the source of truth of that documentation, and
      then a sentence every command shares (-WhatIf, -Confirm); the
      English build fails over a parameter that neither describes. A file
      of another culture leaves the parameter without a description: a
      file carries its own language only. (The pages of Bsn.Host
      describe no parameters today, so their Persian file has none.)

    Sections are found by their title, in the language of the page. The
    titles and those two sentences are in Build-BsnCommandHelp.strings.json,
    next to this script, one object per culture. A section of any other
    title is prose and goes into the description, its title leading.

    The file gets the shape of the help PowerShell ships in its own folder
    ($PSHOME\en-US\*.dll-help.xml): the same elements, in the same order
    and namespaces. It carries nothing that changes without the pages (no
    module version), so the file built at a release is the file built
    anywhere else from the same sources.

    Every file written is checked twice before it counts as written
    (Assert-BsnCommandHelpFile), each way measured against PowerShell
    itself:

    - the way Update-Help checks the help it installs
      (UpdatableHelpSystem.ValidateAndCopyHelpContent), step by step:
      well-formed XML, an XML declaration and helpItems and nothing else
      at the top, every element under helpItems in the command namespace,
      and each of them validated on its own against maml.xsd of $PSHOME,
      read as a string. Read that way the schema declares no element (its
      includes have no location to resolve against), so this rejects a
      malformed file and one of the wrong shape, and no content.
    - the structure Get-Help reads, as the in-box help has it: the
      elements of a command in their order with the required ones
      present, a synopsis, a syntax item, complete parameter elements,
      and a link with an address. The schema file developerCommand.xsd
      describes another model, which the in-box help does not satisfy
      either (it puts the description before the verb, and wants sections
      nobody writes), so it is not the measure.

.PARAMETER RepoRoot
    Repository root: holds docs/ and src/. Defaults to the folder above
    this script.

.PARAMETER Culture
    The cultures to build for. Defaults to every culture folder under
    docs/ that has cmdlet pages.

.PARAMETER SourceDirectory
    The folder holding the modules. Defaults to <RepoRoot>\src. Nothing
    is imported from it: it is read.

.PARAMETER OutputDirectory
    Writes the files under this folder instead of into the module folders
    (<Output>\<Module>\<Culture>\<Module>-Help.xml), for tests. Without it
    the files go where Get-Help looks for them, into the culture folders
    of the modules, and a module without a folder of a culture gets a
    warning instead of a file.

.PARAMETER PassThru
    Also returns the files that were written.

.EXAMPLE
    ./tools/Build-BsnCommandHelp.ps1

    Rewrites the XML command help of every culture from the pages.

.EXAMPLE
    ./tools/Build-BsnCommandHelp.ps1 -Culture fa-IR -PassThru

    Rewrites the Persian files only and returns them.

.NOTES
    Dot-source the script to use its functions without building anything
    (. ./tools/Build-BsnCommandHelp.ps1); the tests of Bsn.Core do, to
    check the checker.
#>
[CmdletBinding()]
param(
    [string]$RepoRoot = (Split-Path -Parent -Path $PSScriptRoot),

    [string[]]$Culture,

    [string]$SourceDirectory,

    [string]$OutputDirectory,

    [switch]$PassThru
)

$script:MamlNamespace = 'http://schemas.microsoft.com/maml/2004/10'
$script:CommandNamespace = 'http://schemas.microsoft.com/maml/dev/command/2004/10'
$script:DevNamespace = 'http://schemas.microsoft.com/maml/dev/2004/10'
$script:SiteBaseUri = 'https://bsvn.github.io/Lmt.Commons/'

function Read-BsnHelpPage {
    # One cmdlet page of the online help, as a title and a flat list of
    # blocks: a heading, a paragraph, a fenced code block, a table or a
    # list of bullet items. Continuation lines of a paragraph or an item
    # are joined with a space. The front matter of the site pages is
    # skipped.
    param([string]$Path)

    $lines = [System.IO.File]::ReadAllLines($Path)
    $title = $null
    $blocks = New-Object System.Collections.Generic.List[object]
    $paragraph = New-Object System.Text.StringBuilder
    $items = New-Object System.Collections.Generic.List[string]
    $kind = $null

    $flush = {
        if ($kind -eq 'Paragraph' -and $paragraph.Length -gt 0) {
            $blocks.Add([pscustomobject]@{ Kind = 'Paragraph'; Text = $paragraph.ToString().Trim() })
        }
        elseif ($kind -eq 'Table' -and $items.Count -gt 0) {
            $blocks.Add([pscustomobject]@{ Kind = 'Table'; Lines = $items.ToArray() })
        }
        elseif ($kind -eq 'Bullets' -and $items.Count -gt 0) {
            # ToArray(), not @(): @() around a generic List of objects
            # fails with "Argument types do not match" (PowerShell 7.7).
            $blocks.Add([pscustomobject]@{ Kind = 'Bullets'; Items = $items.ToArray() })
        }
        $null = $paragraph.Clear()
        $items.Clear()
    }

    $inFrontMatter = ($lines.Count -gt 0 -and $lines[0].Trim() -eq '---')
    $frontMatterClosed = -not $inFrontMatter
    $index = 0
    while ($index -lt $lines.Count) {
        $line = $lines[$index]

        if ($inFrontMatter -and -not $frontMatterClosed) {
            if ($index -gt 0 -and $line.Trim() -eq '---') { $frontMatterClosed = $true }
            $index++
            continue
        }

        if ($line -match '^```') {
            & $flush
            $kind = $null
            $code = New-Object System.Collections.Generic.List[string]
            $index++
            while ($index -lt $lines.Count -and $lines[$index] -notmatch '^```') {
                $code.Add($lines[$index])
                $index++
            }
            $blocks.Add([pscustomobject]@{ Kind = 'Code'; Lines = @($code) })
            $index++
            continue
        }

        if ($line -match '^(#{1,6})\s+(.*)$') {
            & $flush
            $kind = $null
            $level = $Matches[1].Length
            $text = $Matches[2].Trim()
            if ($level -eq 1) {
                if (-not $title) { $title = $text }
            }
            else {
                $blocks.Add([pscustomobject]@{ Kind = 'Heading'; Text = $text })
            }
            $index++
            continue
        }

        if ($line.Trim() -eq '') {
            & $flush
            $kind = $null
            $index++
            continue
        }

        if ($line -match '^\s*\|.*\|\s*$') {
            # A Markdown table: the row of dashes between head and body
            # goes, the other rows are kept as they are.
            if ($kind -ne 'Table') { & $flush; $kind = 'Table' }
            if ($line -notmatch '^\s*\|[\s:|-]+\|\s*$') {
                $items.Add($line.Trim())
            }
            $index++
            continue
        }

        if ($line -match '^- ') {
            if ($kind -ne 'Bullets') { & $flush; $kind = 'Bullets' }
            $items.Add($line.Substring(2).Trim())
            $index++
            continue
        }

        if ($kind -eq 'Bullets') {
            # A continuation line of the last bullet item.
            $items[$items.Count - 1] = $items[$items.Count - 1] + ' ' + $line.Trim()
            $index++
            continue
        }

        if ($kind -ne 'Paragraph') { & $flush; $kind = 'Paragraph' }
        $null = $paragraph.Append($line.Trim() + ' ')
        $index++
    }
    & $flush

    return [pscustomobject]@{ Title = $title; Blocks = $blocks.ToArray() }
}

function ConvertTo-BsnHelpText {
    # The text of a Markdown fragment as plain text for a help paragraph:
    # a link keeps its text, code spans and emphasis lose their markers.
    # In the order of Markdown: code spans are not Markdown inside, so
    # emphasis is looked for outside them only (password=*** is a code
    # span, not a broken bold marker), and emphasis counts only at word
    # boundaries: an underscore inside a name (about_Bsn.Core) is part of
    # the name.
    param([string]$Text)

    $text = [regex]::Replace($Text, '\[([^\]]+)\]\([^)]+\)', '$1')

    # Code spans are put aside while the emphasis is resolved (a bold
    # phrase may span a code span), and put back as they are.
    $codeSpans = New-Object System.Collections.Generic.List[string]
    $placeholder = [string][char]1
    $text = [regex]::Replace($text, '(`+)(.+?)\1', [System.Text.RegularExpressions.MatchEvaluator] {
        param($match)
        $codeSpans.Add($match.Groups[2].Value)
        return ($placeholder + ($codeSpans.Count - 1) + $placeholder)
    })

    $text = [regex]::Replace($text, '\*\*(?!\s)(.+?)(?<!\s)\*\*', '$1')
    $text = [regex]::Replace($text, '__(?!\s)(.+?)(?<!\s)__', '$1')
    $text = [regex]::Replace($text, '(?<![\w\\*])\*(?![\s*])(.+?)(?<![\s*])\*(?![\w*])', '$1')
    $text = [regex]::Replace($text, '(?<![\w\\_])_(?![\s_])(.+?)(?<![\s_])_(?![\w_])', '$1')

    for ($index = 0; $index -lt $codeSpans.Count; $index++) {
        $text = $text.Replace(($placeholder + $index + $placeholder), $codeSpans[$index])
    }

    $text = $text -replace '\\([\\`*_{}[\]()#+\-.!|])', '$1'
    return $text.Trim()
}

function ConvertTo-BsnHelpTable {
    # The rows of a Markdown table as help paragraphs, one per row of the
    # body: '- first cell - second column: value; third column: value'.
    # The first row holds the titles of the columns, which name the cells
    # of the rows below them.
    param([string[]]$Lines)

    $rows = New-Object System.Collections.Generic.List[object]
    foreach ($line in $Lines) {
        # A pipe that separates cells is not escaped; \| inside a cell is.
        $cells = @(([regex]::Split($line.Trim().Trim('|'), '(?<!\\)\|')) | ForEach-Object -Process { ConvertTo-BsnHelpText -Text $_ })
        $rows.Add($cells)
    }
    if ($rows.Count -lt 2) {
        # A table without a body is no table: its line goes out as it is.
        return @($Lines | ForEach-Object -Process { ConvertTo-BsnHelpText -Text $_ })
    }

    $titles = $rows[0]
    $paragraphs = New-Object System.Collections.Generic.List[string]
    for ($row = 1; $row -lt $rows.Count; $row++) {
        $cells = New-Object System.Collections.Generic.List[string]
        for ($column = 1; $column -lt $rows[$row].Count; $column++) {
            $label = ''
            if ($column -lt $titles.Count -and $titles[$column]) {
                $label = $titles[$column] + ': '
            }
            $cells.Add($label + $rows[$row][$column])
        }
        $paragraphs.Add(('- {0} - {1}' -f $rows[$row][0], ($cells -join '; ')))
    }
    return $paragraphs.ToArray()
}

function Split-BsnParameterItem {
    # A parameter bullet of a page: '- **Name** - description', where
    # several names may share one description, separated by commas
    # ('- **Component**, **Functionality**, **Role** - ...'). The comma
    # is the one of the language of the page: the Persian pages use the
    # Arabic comma.
    param([string]$Item)

    $match = [regex]::Match($Item, '^(?<names>(?:\*\*[^*]+\*\*(?:\s*[,\u060C\u066C]\s*)?)+)\s+-\s+(?<description>.*)$')
    if (-not $match.Success) { return $null }
    $names = @([regex]::Matches($match.Groups['names'].Value, '\*\*([^*]+)\*\*') | ForEach-Object -Process { $_.Groups[1].Value })
    return [pscustomobject]@{ Names = $names; Description = $match.Groups['description'].Value }
}

function Get-BsnHelpDescription {
    # The description of a parameter or of an output type for the help
    # file: the text of the page as plain text, starting with a capital
    # letter. On the page it follows the name after a dash ('- **Force** -
    # skip the confirmation prompt'); in the help the name stands above
    # it, and a sentence that starts in lowercase reads as a fragment
    # there. Only a Latin small letter is changed: the script of a
    # culture without case, like the Persian one, stays as it is.
    param([string]$Text)

    $text = ConvertTo-BsnHelpText -Text $Text
    if ($text.Length -gt 0) {
        $first = [int]$text[0]
        if ($first -ge 97 -and $first -le 122) {
            $text = [char]::ToUpperInvariant($text[0]) + $text.Substring(1)
        }
    }
    return $text
}

function Get-BsnPipelineInput {
    # The pipelineInput attribute as the in-box help writes it and the
    # engine prints it in the table of the parameters.
    param($Parameter)

    if ($Parameter.ValueFromPipeline -and $Parameter.ValueFromPipelineByPropertyName) { return 'True (ByValue, ByPropertyName)' }
    if ($Parameter.ValueFromPipeline) { return 'True (ByValue)' }
    if ($Parameter.ValueFromPipelineByPropertyName) { return 'True (ByPropertyName)' }
    return 'False'
}

function Resolve-BsnHelpTypeName {
    # The name of a parameter's type as Get-Help states it, from the way
    # the function writes it. The parser resolves the name as it would
    # when the function runs - type accelerators (string, switch, int),
    # generic forms (Nullable[timeSpan]) and full names - and answers
    # nothing for a type that is not loaded here: a type the module
    # defines itself (an enum) or takes from its interop assembly. Those
    # the engine states by their name as written, and so does this
    # (measured on both editions, against the imported module).
    #
    # The argument is a TypeName of the parser, as the syntax tree gives
    # it: an ArrayTypeName for string[], a GenericTypeName for
    # Nullable[int]. It is not typed as TypeName: the derived classes do
    # not all convert to it.
    param($TypeName)

    $type = $TypeName.GetReflectionType()
    if ($type) {
        return (Get-BsnHelpTypeName -Type $type)
    }
    return $TypeName.FullName
}

function Get-BsnModuleFunctionDefinition {
    # The functions a module's script files define at their top level,
    # by name, as their syntax trees: every *.ps1 and *.psm1 under the
    # module folder, the tests and the build outputs left out. A name
    # defined twice fails the build: which definition the module would
    # use depends on the order its loader reads the files in, and help
    # must not guess.
    #
    # A file may start with `using module Bsn.Common`. The parser
    # resolves that name through the module path when the file is
    # parsed, so the folder that holds the module - where its sibling
    # modules are - goes to the front of the path for these parses, as
    # the loaders of the modules put it there when they run; a caller
    # whose path holds no copy of Bsn.Common (a CI runner, the help
    # site's build) would otherwise be told the file does not parse.
    # The path is put back when the last file is read, however that goes.
    param([Parameter(Mandatory = $true)][string]$ModuleBase)

    $definitions = @{}
    $moduleFolder = $ModuleBase.TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
    $prefix = $moduleFolder + [System.IO.Path]::DirectorySeparatorChar
    $originalModulePath = $env:PSModulePath
    $moduleContainer = Split-Path -Parent -Path $moduleFolder
    if ($moduleContainer) {
        $env:PSModulePath = $moduleContainer + [System.IO.Path]::PathSeparator + $env:PSModulePath
    }
    try {
        # The extension is filtered here, not with -Include: on Windows
        # PowerShell 5.1 -Include does not filter with -LiteralPath
        # (measured: it handed back a .help.txt).
        foreach ($file in (Get-ChildItem -LiteralPath $moduleFolder -Recurse -File | Where-Object -FilterScript { $_.Extension -in @('.ps1', '.psm1') })) {
            # The tests and the build outputs of the module, by where they
            # are relative to the module - not by their names in the path:
            # a test fixture is a module of its own, under a tests folder.
            $relative = $file.FullName.Substring($prefix.Length)
            if ($relative -match '^(tests|obj|lib)[\\/]') {
                continue
            }

            $tokens = $null
            $parseErrors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$parseErrors)
            if (@($parseErrors).Count -gt 0) {
                throw ("'{0}' does not parse, so its functions cannot be documented: {1}" -f $file.FullName, $parseErrors[0].Message)
            }
            foreach ($definition in $ast.FindAll({ param($node)
                # Top level of the file: the body block of the script itself,
                # not the body block of another function (a helper defined
                # inside one is not a command, whatever it is called).
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                    $node.Parent -is [System.Management.Automation.Language.NamedBlockAst] -and
                    $node.Parent.Parent -is [System.Management.Automation.Language.ScriptBlockAst] -and
                    $node.Parent.Parent.Parent -isnot [System.Management.Automation.Language.FunctionDefinitionAst]
            }, $true)) {
                if ($definitions.ContainsKey($definition.Name)) {
                    throw ("'{0}' defines '{1}' twice: '{2}' and '{3}'. Take one out, or document neither." -f $ModuleBase, $definition.Name, $definitions[$definition.Name].Extent.File, $file.FullName)
                }
                $definitions[$definition.Name] = $definition
            }
        }
    }
    finally {
        $env:PSModulePath = $originalModulePath
    }
    return $definitions
}

function Get-BsnProbeCommand {
    # A stand-in for a function, for the engine to state the binding
    # facts of its parameters: the same CmdletBinding and Parameter
    # attributes, in the same order, with every other attribute, every
    # type and the whole body left out. What the engine says about a
    # parameter's position, parameter set, requirement and pipeline input
    # comes from those attributes alone, so it is the same for the stand-in
    # as for the function. Defined in a scope of its own that ends with
    # this function; the CommandInfo it leaves behind keeps the answers.
    param([Parameter(Mandatory = $true)][System.Management.Automation.Language.FunctionDefinitionAst]$Definition)

    $bindingAttributes = @()
    $parameterTexts = @()
    $paramBlock = $Definition.Body.ParamBlock
    if ($paramBlock) {
        $bindingAttributes = @($paramBlock.Attributes |
            Where-Object -FilterScript { $_.TypeName.Name -eq 'CmdletBinding' } |
            ForEach-Object -Process { $_.Extent.Text })
        foreach ($parameter in $paramBlock.Parameters) {
            $kept = @($parameter.Attributes |
                Where-Object -FilterScript { -not ($_ -is [System.Management.Automation.Language.TypeConstraintAst]) -and ($_.TypeName.Name -replace 'Attribute$', '') -in @('Parameter', 'Alias', 'SupportsWildcards') } |
                ForEach-Object -Process { $_.Extent.Text })
            # [object] for every parameter: the type is read from the
            # function (Resolve-BsnHelpTypeName) and plays no part in binding.
            $parameterTexts += ((@($kept) + '[object]') -join ' ') + ' $' + $parameter.Name.VariablePath.UserPath
        }
    }

    $text = 'function __BsnCommandSignatureProbe {' + "`n"
    foreach ($attribute in $bindingAttributes) {
        $text += '    ' + $attribute + "`n"
    }
    if ($paramBlock) {
        $text += '    param(' + "`n"
        $text += @($parameterTexts | ForEach-Object -Process { '        ' + $_ }) -join ",`n"
        $text += "`n    )`n"
    }
    $text += '}' + "`n"

    return & {
        # Dot-sourced into this scope: the function is gone when the scope ends.
        . ([scriptblock]::Create($text))
        Get-Command -Name '__BsnCommandSignatureProbe' -CommandType Function
    }
}

function Get-BsnCommandSignature {
    # What the engine states about the parameters of a module's commands,
    # read from the module's files. The module is not imported: the help
    # is built where a module may not be loadable (the help site's runner
    # has no compiled interop assemblies), and importing a module runs its
    # loader, which a documentation build has no business doing.
    #
    # For every name asked for, an object shaped for New-BsnCommandHelp:
    #   Name, Definition (the function's syntax tree, for its
    #   comment-based help), and ParameterSets, each with its Parameters -
    #   Name, IsMandatory, Position, Aliases, SupportsWildcards,
    #   ValueFromPipeline, ValueFromPipelineByPropertyName, TypeName
    #   (as Get-Help states it), IsArray.
    #
    # A name the module's files do not define fails the build: a manifest
    # that exports a function nobody wrote is a defect, not a page to skip.
    param(
        [Parameter(Mandatory = $true)][string]$ModuleBase,
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$FunctionName
    )

    $definitions = Get-BsnModuleFunctionDefinition -ModuleBase $ModuleBase
    foreach ($name in $FunctionName) {
        $definition = $definitions[$name]
        if (-not $definition) {
            throw ("'{0}' exports the function '{1}', which none of its script files defines." -f $ModuleBase, $name)
        }

        # The type of every parameter, by name, as the function writes it.
        $typeNames = @{}
        if ($definition.Body.ParamBlock) {
            foreach ($parameter in $definition.Body.ParamBlock.Parameters) {
                $constraint = @($parameter.Attributes | Where-Object -FilterScript { $_ -is [System.Management.Automation.Language.TypeConstraintAst] })[0]
                $typeNames[$parameter.Name.VariablePath.UserPath] = if ($constraint) { Resolve-BsnHelpTypeName -TypeName $constraint.TypeName } else { 'System.Object' }
            }
        }

        $probe = Get-BsnProbeCommand -Definition $definition
        $parameterSets = @(
            foreach ($parameterSet in $probe.ParameterSets) {
                $parameters = @(
                    foreach ($parameterInfo in $parameterSet.Parameters) {
                        $attribute = @($parameterInfo.Attributes | Where-Object -FilterScript { $_ -is [System.Management.Automation.ParameterAttribute] })[0]
                        $typeName = $typeNames[$parameterInfo.Name]
                        if (-not $typeName) {
                            # Not a parameter of the function: one the engine
                            # adds (a common parameter, -WhatIf, -Confirm).
                            $typeName = Get-BsnHelpTypeName -Type $parameterInfo.ParameterType
                        }
                        [pscustomobject]@{
                            Name                            = $parameterInfo.Name
                            IsMandatory                     = $parameterInfo.IsMandatory
                            Position                        = $parameterInfo.Position
                            Aliases                         = @($parameterInfo.Aliases)
                            SupportsWildcards               = $parameterInfo.SupportsWildcards
                            ValueFromPipeline               = [bool]$attribute.ValueFromPipeline
                            ValueFromPipelineByPropertyName = [bool]$attribute.ValueFromPipelineByPropertyName
                            TypeName                        = $typeName
                            IsArray                         = $typeName.EndsWith('[]')
                        }
                    }
                )
                [pscustomobject]@{
                    Name       = $parameterSet.Name
                    Parameters = $parameters
                }
            }
        )

        [pscustomobject]@{
            Name          = $name
            Definition    = $definition
            ParameterSets = $parameterSets
        }
    }
}

function Get-BsnHelpTypeName {
    # The name of a type as the in-box help writes it: the full name of
    # the type, with one [] per level of array (System.String[]).
    param([type]$Type)

    if ($Type.IsArray) {
        $levels = ''
        $element = $Type
        while ($element.IsArray) {
            $levels += '[]'
            $element = $element.GetElementType()
        }
        return (Get-BsnHelpTypeName -Type $element) + $levels
    }
    if ($Type.IsGenericType) {
        # A closed generic type has no readable full name: List<string>
        # is shown the way PowerShell writes it.
        $arguments = @($Type.GetGenericArguments() | ForEach-Object -Process { Get-BsnHelpTypeName -Type $_ })
        return ($Type.Name.Split('`')[0] + '[' + ($arguments -join ',') + ']')
    }
    if ($Type.FullName) { return $Type.FullName }
    return $Type.Name
}

function New-BsnParameterElement {
    # One <command:parameter> element with the metadata of the parameter
    # and its description, as the in-box help writes it.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Builds a string and returns it; nothing is changed.')]
    param(
        [Parameter(Mandatory = $true)][pscustomobject]$Parameter,
        [string[]]$Description,
        [int]$Indent = 0
    )

    $builder = New-Object System.Text.StringBuilder
    $type = $Parameter.TypeName
    $required = ([bool]$Parameter.IsMandatory).ToString().ToLowerInvariant()
    $variableLength = if ($Parameter.IsArray) { 'true' } else { 'false' }
    $position = if ($Parameter.Position -ge 0) { [string]$Parameter.Position } else { 'named' }
    $aliases = if (@($Parameter.Aliases).Count -gt 0) { (@($Parameter.Aliases) -join ',') } else { 'none' }
    $attributes = 'required="{0}" variableLength="{1}" globbing="{2}" pipelineInput="{3}" position="{4}" aliases="{5}"' -f (
        $required, $variableLength, ([bool]$Parameter.SupportsWildcards).ToString().ToLowerInvariant(), (Get-BsnPipelineInput -Parameter $Parameter), $position, $aliases
    )
    # Not $indent: that is the -Indent parameter itself (names ignore case).
    $padding = ' ' * $Indent
    $null = $builder.Append($padding + '<command:parameter ' + $attributes + ">`n")
    $null = $builder.Append($padding + '  <maml:name>' + [System.Security.SecurityElement]::Escape($Parameter.Name) + '</maml:name>' + "`n")
    $null = $builder.Append($padding + '  <maml:description>' + "`n")
    foreach ($paragraph in @($Description | Where-Object { $_ })) {
        $null = $builder.Append($padding + '    <maml:para>' + [System.Security.SecurityElement]::Escape($paragraph) + '</maml:para>' + "`n")
    }
    $null = $builder.Append($padding + '  </maml:description>' + "`n")
    $null = $builder.Append($padding + ('  <command:parameterValue required="{0}" variableLength="{1}">{2}</command:parameterValue>' -f $required, $variableLength, [System.Security.SecurityElement]::Escape($type)) + "`n")
    $null = $builder.Append($padding + '  <dev:type>' + "`n")
    $null = $builder.Append($padding + ('    <maml:name>{0}</maml:name>' -f [System.Security.SecurityElement]::Escape($type)) + "`n")
    $null = $builder.Append($padding + '    <maml:uri />' + "`n")
    $null = $builder.Append($padding + '  </dev:type>' + "`n")
    $null = $builder.Append($padding + '  <dev:defaultValue>None</dev:defaultValue>' + "`n")
    $null = $builder.Append($padding + '</command:parameter>' + "`n")
    return $builder.ToString()
}

function Get-BsnCommentParameterDescription {
    # The description the comment-based help of a function gives a
    # parameter: the text of its .PARAMETER, as paragraphs, read from the
    # function's syntax tree. The engine keeps the texts in a dictionary
    # whose keys are the names in upper case behind a comparer that minds
    # the case, so the name is found by comparing the keys, not by looking
    # the name up.
    param([System.Management.Automation.Language.FunctionDefinitionAst]$Definition, [string]$Name)

    if (-not $Definition) { return @() }
    $help = $Definition.GetHelpContent()
    if (-not $help) { return @() }
    $text = $null
    foreach ($key in $help.Parameters.Keys) {
        if ($key -eq $Name) {
            $text = [string]$help.Parameters[$key]
            break
        }
    }
    if (-not $text) { return @() }
    $paragraphs = @(($text -split '\r?\n\s*\r?\n' | ForEach-Object -Process { ($_ -replace '\s*\r?\n\s*', ' ').Trim() } | Where-Object { $_ }))
    return $paragraphs
}

function Get-BsnCommandHelpWording {
    # The strings of a culture (Import-BsnCommandHelpWording), loaded
    # from the file next to this script on first use: the functions of
    # this script work when it is dot-sourced, without the build.
    param([string]$Culture)

    if (-not $script:HelpStrings) {
        $script:HelpStringsFile = Join-Path -Path $PSScriptRoot -ChildPath 'Build-BsnCommandHelp.strings.json'
        $script:HelpStrings = Import-BsnCommandHelpWording -Path $script:HelpStringsFile
    }
    if (-not $script:HelpStrings.ContainsKey($Culture)) {
        throw ("No strings are known for the culture '{0}': add an object for it to {1}." -f $Culture, $script:HelpStringsFile)
    }
    return $script:HelpStrings[$Culture]
}

function New-BsnCommandHelp {
    # One <command:command> element: the page of a command, in the
    # culture of the page, with the parameters of the command.
    # -EveryParameterDescribed fails the build over a parameter without
    # a description: the build of the English file passes it, where the
    # comment-based help of the function stands in for a page that
    # describes nothing (the help of a culture carries its own language
    # only, so there is nothing to stand in there).
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Builds a string and returns it; nothing is changed.')]
    param(
        $Page,
        [Parameter(Mandatory = $true)][pscustomobject]$Command,
        [string]$Culture,
        [switch]$EveryParameterDescribed
    )

    $strings = Get-BsnCommandHelpWording -Culture $Culture
    $titles = $strings.Sections
    $name = $Page.Title
    $dash = $name.IndexOf('-')
    $verb = if ($dash -gt 0) { $name.Substring(0, $dash) } else { '' }
    $noun = if ($dash -gt 0) { $name.Substring($dash + 1) } else { $name }

    # Walk the blocks: the preamble before the first section gives the
    # synopsis (its first paragraph) and the start of the description;
    # the sections are sorted into the parts of the help file by title.
    $synopsis = @()
    $description = New-Object System.Collections.Generic.List[string]
    $parameters = @{}
    $examples = New-Object System.Collections.Generic.List[object]
    $outputs = New-Object System.Collections.Generic.List[object]
    $notes = New-Object System.Collections.Generic.List[string]
    $links = New-Object System.Collections.Generic.List[object]
    $section = $null
    foreach ($block in $Page.Blocks) {
        if ($block.Kind -eq 'Heading') {
            $section = $null
            foreach ($key in @($titles.Keys)) {
                if ($block.Text -eq $titles[$key]) { $section = $key }
            }
            if (-not $section) {
                # A prose section: its title leads its paragraphs.
                $description.Add((ConvertTo-BsnHelpText -Text $block.Text))
            }
            continue
        }

        $paragraphs = @()
        switch ($block.Kind) {
            'Paragraph' { $paragraphs = @(ConvertTo-BsnHelpText -Text $block.Text) }
            'Code' { $paragraphs = @(($block.Lines -join "`n")) }
            'Table' { $paragraphs = @(ConvertTo-BsnHelpTable -Lines $block.Lines) }
            'Bullets' { $paragraphs = @(@($block.Items | ForEach-Object -Process { '- ' + (ConvertTo-BsnHelpText -Text $_) })) }
            default { $paragraphs = @() }
        }

        if ($section -eq 'Syntax') {
            # The syntax comes from the command itself.
            continue
        }
        if ($section -eq 'Parameters') {
            if ($block.Kind -eq 'Bullets') {
                foreach ($item in $block.Items) {
                    $split = Split-BsnParameterItem -Item $item
                    if ($split) {
                        foreach ($parameterName in $split.Names) {
                            $parameters[$parameterName] = Get-BsnHelpDescription -Text $split.Description
                        }
                    }
                }
            }
            else {
                # Other content among the parameters: a lead-in or a note,
                # for the reader of the whole help.
                $description.AddRange([string[]]$paragraphs)
            }
            continue
        }
        if ($section -eq 'Examples' -or $section -eq 'Usage') {
            if ($block.Kind -eq 'Code') {
                $examples.Add([pscustomobject]@{ Code = ($block.Lines -join "`n"); Remarks = @() })
            }
            elseif ($paragraphs.Count -gt 0) {
                if ($examples.Count -eq 0) {
                    # Text before the first example belongs to the command.
                    $description.AddRange([string[]]$paragraphs)
                }
                else {
                    $last = $examples[$examples.Count - 1]
                    $examples[$examples.Count - 1] = [pscustomobject]@{ Code = $last.Code; Remarks = @($last.Remarks) + $paragraphs }
                }
            }
            continue
        }
        if ($section -eq 'Notes') {
            $notes.AddRange([string[]]$paragraphs)
            continue
        }
        if ($section -eq 'SeeAlso') {
            if ($block.Kind -eq 'Bullets') {
                foreach ($item in $block.Items) {
                    $match = [regex]::Match($item, '^\[([^\]]+)\]\(([^)]+)\)\s*$')
                    if ($match.Success) {
                        $links.Add([pscustomobject]@{ Text = $match.Groups[1].Value; Target = $match.Groups[2].Value })
                    }
                    elseif ($item) {
                        $links.Add([pscustomobject]@{ Text = (ConvertTo-BsnHelpText -Text $item); Target = '' })
                    }
                }
            }
            continue
        }
        if ($section -eq 'Outputs') {
            if ($block.Kind -eq 'Paragraph' -and $block.Text -match '^`([^`]+)`\s+-\s+(.*)$') {
                # The type of the output and its description
                # ('`BsnOperatingSystem` - one of:').
                $outputs.Add([pscustomobject]@{ Type = $Matches[1]; Description = @(Get-BsnHelpDescription -Text $Matches[2]) })
            }
            elseif ($outputs.Count -gt 0) {
                # The rest of the section says more about the last type:
                # its values, in a list or a table.
                $last = $outputs[$outputs.Count - 1]
                $outputs[$outputs.Count - 1] = [pscustomobject]@{ Type = $last.Type; Description = @($last.Description) + $paragraphs }
            }
            else {
                $description.AddRange([string[]]$paragraphs)
            }
            continue
        }

        $paragraphs = @($paragraphs | Where-Object { $_ })
        if ($paragraphs.Count -eq 0) { continue }
        if ($synopsis.Count -eq 0) {
            $synopsis = @($paragraphs[0])
            $paragraphs = @($paragraphs | Select-Object -Skip 1)
        }
        $description.AddRange([string[]]$paragraphs)
    }

    # The parameters of the command: every one that is not a common
    # parameter, and a common parameter the page documents. The same rule
    # holds for the syntax items: the set of the common parameters differs
    # between the editions (-ProgressAction exists on PowerShell 7 only),
    # so one file serves both only without them. The engine prints
    # [<CommonParameters>] for them. A parameter the page does not
    # describe stays in, with what describes it instead
    # (Get-BsnCommentParameterDescription, the sentences of the culture).
    # The metadata of a parameter (required, position, pipeline input,
    # wildcards) lives on the parameter-set objects; a parameter that
    # belongs to several sets takes the first one it is found in.
    $parametersByName = @{}
    foreach ($parameterSet in $Command.ParameterSets) {
        foreach ($parameterInfo in $parameterSet.Parameters) {
            if (-not $parametersByName.ContainsKey($parameterInfo.Name)) {
                $parametersByName[$parameterInfo.Name] = $parameterInfo
            }
        }
    }
    $commandParameters = @($parametersByName.Values | Sort-Object -Property Name)
    $common = @([System.Management.Automation.PSCmdlet]::CommonParameters)
    $listed = @($commandParameters | Where-Object { ($common -notcontains $_.Name) -or $parameters.ContainsKey($_.Name) })
    $listedNames = @{}
    foreach ($parameter in $listed) {
        $listedNames[$parameter.Name] = $true
    }
    # A parameter of the file the page does not describe, in this order:
    # the comment-based help of the function (English, for the English
    # file: the command's own words), then the sentence of its culture,
    # where there is one (-WhatIf, -Confirm).
    $descriptions = @{}
    foreach ($parameter in $listed) {
        $descriptions[$parameter.Name] = @()
        if ($parameters.ContainsKey($parameter.Name)) {
            $descriptions[$parameter.Name] = @($parameters[$parameter.Name])
        }
        elseif ($Culture -eq 'en-US') {
            $descriptions[$parameter.Name] = @(Get-BsnCommentParameterDescription -Definition $Command.Definition -Name $parameter.Name)
        }
        if ($descriptions[$parameter.Name].Count -eq 0 -and $strings.ParameterDescriptions.ContainsKey($parameter.Name)) {
            $descriptions[$parameter.Name] = @($strings.ParameterDescriptions[$parameter.Name])
        }
        if ($EveryParameterDescribed -and @($descriptions[$parameter.Name] | Where-Object { $_ }).Count -eq 0) {
            throw ("{0}: nothing describes the parameter -{1}. The page of the command does not, nor does its comment-based help." -f $name, $parameter.Name)
        }
    }

    $builder = New-Object System.Text.StringBuilder
    $null = $builder.Append('  <command:command xmlns:maml="' + $script:MamlNamespace + '" xmlns:command="' + $script:CommandNamespace + '" xmlns:dev="' + $script:DevNamespace + '">' + "`n")
    $null = $builder.Append('    <command:details>' + "`n")
    $null = $builder.Append('      <command:name>' + [System.Security.SecurityElement]::Escape($name) + '</command:name>' + "`n")
    if ($verb) {
        $null = $builder.Append('      <command:verb>' + [System.Security.SecurityElement]::Escape($verb) + '</command:verb>' + "`n")
        $null = $builder.Append('      <command:noun>' + [System.Security.SecurityElement]::Escape($noun) + '</command:noun>' + "`n")
    }
    $null = $builder.Append('      <maml:description>' + "`n")
    foreach ($paragraph in $synopsis) {
        $null = $builder.Append('        <maml:para>' + [System.Security.SecurityElement]::Escape($paragraph) + '</maml:para>' + "`n")
    }
    if ($synopsis.Count -eq 0) {
        $null = $builder.Append('        <maml:para />' + "`n")
    }
    $null = $builder.Append('      </maml:description>' + "`n")
    $null = $builder.Append('    </command:details>' + "`n")
    $null = $builder.Append('    <maml:description>' + "`n")
    foreach ($paragraph in $description) {
        $null = $builder.Append('      <maml:para>' + [System.Security.SecurityElement]::Escape($paragraph) + '</maml:para>' + "`n")
    }
    $null = $builder.Append('    </maml:description>' + "`n")

    $null = $builder.Append('    <command:syntax>' + "`n")
    foreach ($parameterSet in $Command.ParameterSets) {
        $null = $builder.Append('      <command:syntaxItem>' + "`n")
        $null = $builder.Append('        <maml:name>' + [System.Security.SecurityElement]::Escape($name) + '</maml:name>' + "`n")
        $ordered = @($parameterSet.Parameters | Where-Object { $listedNames.ContainsKey($_.Name) } | Sort-Object -Property @{ Expression = { if ($_.Position -ge 0) { $_.Position } else { [int]::MaxValue } } }, @{ Expression = { $_.Name } })
        foreach ($parameter in $ordered) {
            $null = $builder.Append((New-BsnParameterElement -Parameter $parameter -Description $descriptions[$parameter.Name] -Indent 8))
        }
        $null = $builder.Append('      </command:syntaxItem>' + "`n")
    }
    $null = $builder.Append('    </command:syntax>' + "`n")

    $null = $builder.Append('    <command:parameters>' + "`n")
    foreach ($parameter in $listed) {
        $null = $builder.Append((New-BsnParameterElement -Parameter $parameter -Description $descriptions[$parameter.Name] -Indent 6))
    }
    $null = $builder.Append('    </command:parameters>' + "`n")

    # Both always, as in the in-box help, empty when the page says
    # nothing: the pages have no section of input types.
    $null = $builder.Append('    <command:inputTypes />' + "`n")
    if ($outputs.Count -eq 0) {
        $null = $builder.Append('    <command:returnValues />' + "`n")
    }
    else {
        $null = $builder.Append('    <command:returnValues>' + "`n")
        foreach ($output in $outputs) {
            $null = $builder.Append('      <command:returnValue>' + "`n")
            $null = $builder.Append('        <dev:type>' + "`n")
            $null = $builder.Append('          <maml:name>' + [System.Security.SecurityElement]::Escape($output.Type) + '</maml:name>' + "`n")
            $null = $builder.Append('          <maml:uri />' + "`n")
            $null = $builder.Append('        </dev:type>' + "`n")
            $null = $builder.Append('        <maml:description>' + "`n")
            foreach ($paragraph in @($output.Description)) {
                $null = $builder.Append('          <maml:para>' + [System.Security.SecurityElement]::Escape($paragraph) + '</maml:para>' + "`n")
            }
            $null = $builder.Append('        </maml:description>' + "`n")
            $null = $builder.Append('      </command:returnValue>' + "`n")
        }
        $null = $builder.Append('    </command:returnValues>' + "`n")
    }

    if ($notes.Count -gt 0) {
        $null = $builder.Append('    <maml:alertSet>' + "`n")
        $null = $builder.Append('      <maml:alert>' + "`n")
        foreach ($paragraph in $notes) {
            $null = $builder.Append('        <maml:para>' + [System.Security.SecurityElement]::Escape($paragraph) + '</maml:para>' + "`n")
        }
        $null = $builder.Append('      </maml:alert>' + "`n")
        $null = $builder.Append('    </maml:alertSet>' + "`n")
    }

    if ($examples.Count -gt 0) {
        $null = $builder.Append('    <command:examples>' + "`n")
        $number = 0
        foreach ($example in $examples) {
            $number++
            $null = $builder.Append('      <command:example>' + "`n")
            $null = $builder.Append('        <maml:title>' + [System.Security.SecurityElement]::Escape(('{0} {1}' -f $strings.Example, $number)) + '</maml:title>' + "`n")
            $null = $builder.Append('        <dev:code>' + [System.Security.SecurityElement]::Escape($example.Code) + '</dev:code>' + "`n")
            $null = $builder.Append('        <dev:remarks>' + "`n")
            foreach ($paragraph in @($example.Remarks)) {
                $null = $builder.Append('          <maml:para>' + [System.Security.SecurityElement]::Escape($paragraph) + '</maml:para>' + "`n")
            }
            if (@($example.Remarks).Count -eq 0) {
                $null = $builder.Append('          <maml:para />' + "`n")
            }
            $null = $builder.Append('        </dev:remarks>' + "`n")
            $null = $builder.Append('      </command:example>' + "`n")
        }
        $null = $builder.Append('    </command:examples>' + "`n")
    }

    # In the command namespace, where Get-Help looks for it.
    $null = $builder.Append('    <command:relatedLinks>' + "`n")
    $null = $builder.Append('      <maml:navigationLink>' + "`n")
    $null = $builder.Append('        <maml:linkText>' + [System.Security.SecurityElement]::Escape($strings.Online) + '</maml:linkText>' + "`n")
    $null = $builder.Append('        <maml:uri>' + ($script:SiteBaseUri + $Culture + '/' + $name + '.html') + '</maml:uri>' + "`n")
    $null = $builder.Append('      </maml:navigationLink>' + "`n")
    foreach ($link in $links) {
        $target = $link.Target
        if ($target -match '^[^/]+\.md$') {
            # A page of the same culture on the site.
            $target = $script:SiteBaseUri + $Culture + '/' + ($target -replace '\.md$', '.html')
        }
        $null = $builder.Append('      <maml:navigationLink>' + "`n")
        $null = $builder.Append('        <maml:linkText>' + [System.Security.SecurityElement]::Escape($link.Text) + '</maml:linkText>' + "`n")
        if ($target) {
            $null = $builder.Append('        <maml:uri>' + [System.Security.SecurityElement]::Escape($target) + '</maml:uri>' + "`n")
        }
        $null = $builder.Append('      </maml:navigationLink>' + "`n")
    }
    $null = $builder.Append('    </command:relatedLinks>' + "`n")
    $null = $builder.Append('  </command:command>' + "`n")
    return $builder.ToString()
}

function Get-BsnHelpSchemaText {
    # maml.xsd as Update-Help reads it: as text. Maml.xsd on Linux and
    # macOS, maml.xsd on Windows: the name differs in case.
    $schemaDirectory = Join-Path -Path (Join-Path -Path $PSHOME -ChildPath 'Schemas') -ChildPath 'PSMaml'
    $schema = @(Get-ChildItem -LiteralPath $schemaDirectory -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -ieq 'maml.xsd' } | Select-Object -First 1)
    if ($schema.Count -eq 0) { return $null }
    return [System.IO.File]::ReadAllText($schema[0].FullName)
}

function Assert-BsnCommandHelpFile {
    # Throws unless a help file is one that Update-Help installs and
    # Get-Help reads. Two checks; what each one is worth is said in the
    # description of this script. The parameters a page leaves without a
    # description are not a defect of the file (New-BsnCommandHelp fails
    # the English build over them), unless -EveryParameterDescribed says
    # so.
    param([string]$Path, [switch]$EveryParameterDescribed)

    $problems = New-Object System.Collections.Generic.List[string]

    # 1. Update-Help (UpdatableHelpSystem.ValidateAndCopyHelpContent).
    $xml = [System.IO.File]::ReadAllText($Path)
    $document = New-Object System.Xml.XmlDocument
    try {
        $document.Load([System.Xml.XmlReader]::Create((New-Object System.IO.StringReader($xml))))
    }
    catch {
        throw ("'{0}' is not well-formed XML, which Update-Help rejects: {1}" -f $Path, $_.Exception.GetBaseException().Message)
    }
    if ($document.ChildNodes.Count -ne 1 -and $document.ChildNodes.Count -ne 2) {
        $problems.Add('Update-Help takes an XML declaration and the helpItems element at the top, and nothing else.')
    }
    $commands = @()
    if (-not $document.DocumentElement -or $document.DocumentElement.LocalName -ne 'helpItems') {
        $problems.Add('The root element must be helpItems.')
    }
    else {
        $commands = @($document.DocumentElement.ChildNodes | Where-Object { $_.NodeType -eq [System.Xml.XmlNodeType]::Element })
        if ($commands.Count -eq 0) {
            $problems.Add('helpItems holds no command.')
        }
        foreach ($command in $commands) {
            if ($command.NamespaceURI -ne $script:CommandNamespace) {
                $problems.Add(("Update-Help takes an element under helpItems in the command namespace only, and '{0}' is not in it." -f $command.LocalName))
            }
        }
    }

    $schemaText = Get-BsnHelpSchemaText
    if (-not $schemaText) {
        Write-Warning -Message 'maml.xsd does not exist in this PowerShell; the check of Update-Help ran without its schema part.'
    }
    elseif ($commands.Count -gt 0) {
        # Each element on its own, with the schema read as a string, as
        # the engine does (CreateValidXmlDocument).
        $settings = New-Object System.Xml.XmlReaderSettings
        $null = $settings.Schemas.Add($script:MamlNamespace, (New-Object System.Xml.XmlTextReader((New-Object System.IO.StringReader($schemaText)))))
        $settings.ValidationType = [System.Xml.ValidationType]::Schema
        foreach ($command in $commands) {
            $schemaErrors = New-Object System.Collections.Generic.List[string]
            # The delegate gets its two arguments in $args (the sender
            # and the event); a param() block would name the automatic
            # variable $sender.
            $handler = [System.Xml.Schema.ValidationEventHandler] {
                if ($args[1].Severity -eq [System.Xml.Schema.XmlSeverityType]::Error) {
                    $schemaErrors.Add($args[1].Message)
                }
            }
            try {
                $fragment = New-Object System.Xml.XmlDocument
                $fragment.Load([System.Xml.XmlReader]::Create((New-Object System.IO.StringReader($command.OuterXml)), $settings))
                $fragment.Validate($handler)
            }
            catch {
                $schemaErrors.Add($_.Exception.GetBaseException().Message)
            }
            foreach ($schemaError in $schemaErrors) {
                $problems.Add(("Update-Help rejects '{0}': {1}" -f $command.LocalName, $schemaError))
            }
        }
    }

    # 2. The structure Get-Help reads, as the in-box help has it.
    if ($commands.Count -gt 0) {
        $namespaces = New-Object System.Xml.XmlNamespaceManager($document.NameTable)
        $namespaces.AddNamespace('command', $script:CommandNamespace)
        $namespaces.AddNamespace('maml', $script:MamlNamespace)
        $namespaces.AddNamespace('dev', $script:DevNamespace)
        $sections = @(
            @{ Name = 'details';      Namespace = $script:CommandNamespace; Always = $true },
            @{ Name = 'description';  Namespace = $script:MamlNamespace;    Always = $true },
            @{ Name = 'syntax';       Namespace = $script:CommandNamespace; Always = $true },
            @{ Name = 'parameters';   Namespace = $script:CommandNamespace; Always = $true },
            @{ Name = 'inputTypes';   Namespace = $script:CommandNamespace; Always = $true },
            @{ Name = 'returnValues'; Namespace = $script:CommandNamespace; Always = $true },
            @{ Name = 'alertSet';     Namespace = $script:MamlNamespace;    Always = $false },
            @{ Name = 'examples';     Namespace = $script:CommandNamespace; Always = $false },
            @{ Name = 'relatedLinks'; Namespace = $script:CommandNamespace; Always = $true }
        )

        foreach ($command in $commands) {
            $nameNode = $command.SelectSingleNode('command:details/command:name', $namespaces)
            $commandName = if ($nameNode) { $nameNode.InnerText } else { '?' }
            $elements = @($command.ChildNodes | Where-Object { $_.NodeType -eq [System.Xml.XmlNodeType]::Element })
            $found = @($elements | ForEach-Object -Process { $_.LocalName })
            $wanted = @($sections | Where-Object { $found -contains $_.Name } | ForEach-Object -Process { $_.Name })
            if (($found -join ', ') -ne ($wanted -join ', ')) {
                $problems.Add(("'{0}': the elements of a command are in the order of the in-box help, {1}; found {2}." -f $commandName, ($wanted -join ', '), ($found -join ', ')))
            }
            foreach ($section in $sections) {
                $element = @($elements | Where-Object { $_.LocalName -eq $section.Name })
                if ($element.Count -eq 0) {
                    if ($section.Always) {
                        $problems.Add(("'{0}': the element {1} is missing." -f $commandName, $section.Name))
                    }
                    continue
                }
                if ($element[0].NamespaceURI -ne $section.Namespace) {
                    $namespacePrefix = if ($section.Namespace -eq $script:CommandNamespace) { 'command' } else { 'maml' }
                    $problems.Add(("'{0}': {1} belongs in the {2} namespace, where Get-Help looks for it." -f $commandName, $section.Name, $namespacePrefix))
                }
            }

            if (-not $command.SelectSingleNode('command:details/maml:description/maml:para[normalize-space()]', $namespaces)) {
                $problems.Add(("'{0}': no synopsis (details without a description)." -f $commandName))
            }
            $syntaxItems = @($command.SelectNodes('command:syntax/command:syntaxItem', $namespaces))
            if ($syntaxItems.Count -eq 0) {
                $problems.Add(("'{0}': no syntax item." -f $commandName))
            }
            foreach ($syntaxItem in $syntaxItems) {
                $syntaxName = $syntaxItem.SelectSingleNode('maml:name', $namespaces)
                if (-not $syntaxName -or $syntaxName.InnerText -ne $commandName) {
                    $problems.Add(("'{0}': a syntax item carries the name of its command." -f $commandName))
                }
            }

            foreach ($parameter in @($command.SelectNodes('.//command:parameter', $namespaces))) {
                $parameterName = $parameter.SelectSingleNode('maml:name', $namespaces)
                $parameterName = if ($parameterName) { $parameterName.InnerText } else { '?' }
                foreach ($attribute in 'required', 'variableLength', 'globbing', 'pipelineInput', 'position', 'aliases') {
                    if (-not $parameter.HasAttribute($attribute)) {
                        $problems.Add(("'{0}', parameter {1}: the attribute {2} is missing." -f $commandName, $parameterName, $attribute))
                    }
                }
                if ($parameter.GetAttribute('pipelineInput') -notmatch '^(False|True \(ByValue\)|True \(ByPropertyName\)|True \(ByValue, ByPropertyName\))$') {
                    $problems.Add(("'{0}', parameter {1}: pipelineInput is '{2}', not the text the engine prints." -f $commandName, $parameterName, $parameter.GetAttribute('pipelineInput')))
                }
                $parameterElements = @($parameter.ChildNodes | Where-Object { $_.NodeType -eq [System.Xml.XmlNodeType]::Element } | ForEach-Object -Process { $_.LocalName })
                if (($parameterElements -join ',') -ne 'name,description,parameterValue,type,defaultValue') {
                    $problems.Add(("'{0}', parameter {1}: the elements of a parameter are name, description, parameterValue, type, defaultValue; found {2}." -f $commandName, $parameterName, ($parameterElements -join ', ')))
                }
                if ($EveryParameterDescribed -and -not $parameter.SelectSingleNode('maml:description/maml:para[normalize-space()]', $namespaces)) {
                    $problems.Add(("'{0}', parameter {1}: no description." -f $commandName, $parameterName))
                }
            }

            if (@($command.SelectNodes('command:relatedLinks/maml:navigationLink[maml:uri]', $namespaces)).Count -eq 0) {
                $problems.Add(("'{0}': no link with an address, so Get-Help has no online address of the command." -f $commandName))
            }
        }
    }

    if ($problems.Count -gt 0) {
        throw ("'{0}' is not command help that Update-Help installs and Get-Help reads:`n{1}" -f $Path, (($problems | Select-Object -First 10) -join "`n"))
    }
}

function Import-BsnCommandHelpWording {
    # What the build needs per culture, as hashtables:
    #   @{ 'fa-IR' = @{
    #          Sections = @{ Syntax = <title>; ... }
    #          Example = <title word>;  Online = <link text>
    #          ParameterDescriptions = @{ WhatIf = <sentence>; ... } } }
    #
    # The strings come from a JSON file and not from this script: this
    # script is ASCII-only like every script of the repository, and
    # Windows PowerShell 5.1 reads a script without BOM as ANSI. The file
    # is read as UTF-8 on every edition instead.
    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw ("The strings of the command help build were not found: {0}" -f $Path)
    }

    $document = ConvertFrom-Json -InputObject ([System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8))
    $strings = @{}
    foreach ($culture in $document.PSObject.Properties) {
        $cultureStrings = @{}
        foreach ($member in $culture.Value.PSObject.Properties) {
            if ($member.Value -is [System.Management.Automation.PSCustomObject]) {
                $table = @{}
                foreach ($entry in $member.Value.PSObject.Properties) {
                    $table[$entry.Name] = [string]$entry.Value
                }
                $cultureStrings[$member.Name] = $table
            }
            else {
                $cultureStrings[$member.Name] = [string]$member.Value
            }
        }
        $strings[$culture.Name] = $cultureStrings
    }
    return $strings
}

if ($MyInvocation.InvocationName -ne '.') {
    # --- main ---

    $ErrorActionPreference = 'Stop'

    $docsDirectory = Join-Path -Path $RepoRoot -ChildPath 'docs'

    if (-not $SourceDirectory) { $SourceDirectory = Join-Path -Path $RepoRoot -ChildPath 'src' }
    if (-not $Culture) {
        $Culture = @(Get-ChildItem -LiteralPath $docsDirectory -Directory | Where-Object { $_.Name -ne 'template' } | ForEach-Object -Process { $_.Name } | Sort-Object)
    }
    # Fails for a culture without strings, before anything is read.
    $script:HelpStringsFile = Join-Path -Path $PSScriptRoot -ChildPath 'Build-BsnCommandHelp.strings.json'
    $script:HelpStrings = Import-BsnCommandHelpWording -Path $script:HelpStringsFile
    foreach ($cultureName in $Culture) {
        $null = Get-BsnCommandHelpWording -Culture $cultureName
    }

    # The modules' commands are read from the modules' files (nothing is
    # imported) and the pages from docs/.
    $written = New-Object System.Collections.Generic.List[object]
    $utf8 = New-Object System.Text.UTF8Encoding($true)
    foreach ($moduleDirectory in (Get-ChildItem -LiteralPath $SourceDirectory -Directory | Sort-Object -Property Name)) {
        $manifestPath = Join-Path -Path $moduleDirectory.FullName -ChildPath ($moduleDirectory.Name + '.psd1')
        if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { continue }

        # What the module exports decides which pages get a command: the
        # manifest says so when it lists functions; a manifest that lists
        # none, or '*', exports every function of the module.
        $exported = @((Import-PowerShellDataFile -LiteralPath $manifestPath).FunctionsToExport)
        if ($exported.Count -eq 0 -or $exported -contains '*') {
            $exported = @((Get-BsnModuleFunctionDefinition -ModuleBase $moduleDirectory.FullName).Keys | Sort-Object)
        }

        # The pages that document a command of this module, by culture,
        # in the order of their files. A page documents the command it is
        # titled after. They are read once here, and the commands they
        # document are read from the module's files once too - not once
        # per page and culture.
        $pages = @{}
        foreach ($cultureName in $Culture) {
            $cultureDirectory = Join-Path -Path $docsDirectory -ChildPath $cultureName
            if (-not (Test-Path -LiteralPath $cultureDirectory)) { continue }

            $pages[$cultureName] = @(
                foreach ($pageFile in (Get-ChildItem -LiteralPath $cultureDirectory -File -Filter '*.md' | Sort-Object -Property Name)) {
                    $page = Read-BsnHelpPage -Path $pageFile.FullName
                    if ($exported -contains $page.Title) { $page }
                }
            )
        }

        $signatures = @{}
        $documented = @($pages.Values | ForEach-Object -Process { $_ } | ForEach-Object -Process { $_.Title } | Sort-Object -Unique)
        if ($documented.Count -gt 0) {
            foreach ($signature in @(Get-BsnCommandSignature -ModuleBase $moduleDirectory.FullName -FunctionName $documented)) {
                $signatures[$signature.Name] = $signature
            }
        }

        foreach ($cultureName in $Culture) {
            if (-not $pages.ContainsKey($cultureName)) { continue }

            $elements = New-Object System.Text.StringBuilder
            foreach ($page in $pages[$cultureName]) {
                $command = $signatures[$page.Title]
                Write-Verbose -Message ("{0} ({1}): {2}" -f $moduleDirectory.Name, $cultureName, $page.Title)
                $null = $elements.Append((New-BsnCommandHelp -Page $page -Command $command -Culture $cultureName -EveryParameterDescribed:($cultureName -eq 'en-US')))
            }

            if ($elements.Length -eq 0) { continue }

            if ($OutputDirectory) {
                $targetDirectory = Join-Path -Path (Join-Path -Path $OutputDirectory -ChildPath $moduleDirectory.Name) -ChildPath $cultureName
            }
            else {
                $targetDirectory = Join-Path -Path $moduleDirectory.FullName -ChildPath $cultureName
                if (-not (Test-Path -LiteralPath $targetDirectory)) {
                    # The module has no folder of this culture: the page
                    # cannot be shipped. A module folder is created only
                    # together with its about topic (see CONTRIBUTING).
                    Write-Warning -Message ("{0} has no {1} folder; its {1} cmdlet pages are not written." -f $moduleDirectory.Name, $cultureName)
                    continue
                }
            }
            $null = New-Item -ItemType Directory -Path $targetDirectory -Force

            $targetPath = Join-Path -Path $targetDirectory -ChildPath ($moduleDirectory.Name + '-Help.xml')
            $text = "<?xml version=`"1.0`" encoding=`"utf-8`"?>`n<helpItems schema=`"maml`" xmlns=`"" + $script:MamlNamespace + "`">`n" + $elements.ToString() + "</helpItems>`n"
            [System.IO.File]::WriteAllText($targetPath, $text, $utf8)
            Assert-BsnCommandHelpFile -Path $targetPath
            $written.Add((Get-Item -LiteralPath $targetPath))
            Write-Host ("==> {0} ({1}): command help -> {2}" -f $moduleDirectory.Name, $cultureName, $targetPath)
        }
    }

    if ($PassThru) {
        return $written
    }
}
