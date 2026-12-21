BeforeAll {
    $moduleRoot = Split-Path -Parent -Path $PSScriptRoot
    $script:ManifestPath = Join-Path -Path $moduleRoot -ChildPath 'Bsn.Core.psd1'
    Import-Module -Name $script:ManifestPath -Force -ErrorAction 'Stop'

    # Tab completion of a command name (issue #53). The engine completes
    # what a host asks for through TabExpansion2; PSReadLine and the other
    # hosts build on that. Get-Help is the oracle: Get-BsnHelp wraps it and
    # must offer the same completions. The engine finds the commands and
    # the about topics of modules on the module path that it has not
    # imported (Suspend-Computer of the repository's Bsn.SystemManagement,
    # the about_ topics of every module): make the repository discoverable.
    $script:OriginalModulePath = $env:PSModulePath
    $env:PSModulePath = (Split-Path -Parent -Path $moduleRoot) + [System.IO.Path]::PathSeparator + $env:PSModulePath
    $script:RepositoryRoot = Split-Path -Parent -Path (Split-Path -Parent -Path $moduleRoot)

    function Get-BsnTestCompletion {
        # The completion results of the engine for a line, cursor at its end.
        param([string]$Line)

        return @((TabExpansion2 -inputScript $Line -cursorColumn $Line.Length).CompletionMatches)
    }

    function Get-BsnTestCompletionText {
        param([string]$Line)

        return @(Get-BsnTestCompletion -Line $Line | ForEach-Object -Process { $_.CompletionText })
    }

    function Test-BsnTestCompletesLikeGetHelp {
        # Get-BsnHelp must complete the line exactly like Get-Help completes
        # the same line: same texts, quotes included, order aside (the
        # engine lists what it finds first). A function of the same shape
        # without the completer is the control: the engine gives it the
        # default completion of a string.
        param([string]$Line)

        $nativeLine = $Line.Replace('Get-BsnHelp', 'Get-Help')
        $expected = @(Get-BsnTestCompletionText -Line $nativeLine | Sort-Object)
        $actual = @(Get-BsnTestCompletionText -Line $Line | Sort-Object)
        $control = @(Get-BsnTestCompletionText -Line ($Line.Replace('Get-BsnHelp', 'Get-BsnTestPlain')) | Sort-Object)
        return [pscustomobject]@{
            Expected = $expected
            Actual   = $actual
            Control  = $control
            Same     = (($expected -join "`n") -ceq ($actual -join "`n"))
        }
    }

    # A wrapper of the same shape without the completer.
    function Get-BsnTestPlain {
        [CmdletBinding()]
        param(
            [Parameter(Position = 0)]
            [ValidateNotNullOrEmpty()]
            [string]$Name,

            [Parameter()]
            [string[]]$Category
        )

        # The parameters are the point, not the body: the engine completes
        # an argument of this function through its parameter block.
        Write-Output -InputObject (@($Name) + @($Category))
    }
}

AfterAll {
    $env:PSModulePath = $script:OriginalModulePath
    Remove-Item -LiteralPath 'function:Get-BsnTestPlain' -ErrorAction 'SilentlyContinue'
}

Describe 'Get-BsnHelp argument completion' {
    It 'completes the command name for a word like Sus, like Get-Help does (issue #53)' {
        # Measured on both editions: the engine completes the name argument
        # of Get-Help through a table keyed by COMMAND NAME (for help and
        # Get-Help), with every command. Any other command gets the default
        # completion of a string, which offers command names only for a
        # word that contains a dash. So Get-BsnHelp Get-Ch completed, and
        # Get-BsnHelp Sus completed nothing - the report of issue #53.
        $outcome = Test-BsnTestCompletesLikeGetHelp -Line 'Get-BsnHelp Sus'

        $outcome.Same | Should -BeTrue -Because ("Get-BsnHelp must complete the commands of the word: Get-Help offers [{0}], Get-BsnHelp offers [{1}]" -f ($outcome.Expected -join ', '), ($outcome.Actual -join ', '))
        $outcome.Actual | Should -Contain 'Suspend-Computer'
        $outcome.Control.Count | Should -Be 0 -Because 'a wrapper without the completer completes nothing for a word without a dash: the completion is the work of the attribute'
    }

    It 'completes the name exactly like Get-Help, whatever the shape of the word' {
        # Positional and named, unquoted, single- and double-quoted, empty,
        # a wildcard, a command-like word, a module-qualified name, a word
        # nothing starts with. File names depend on the location: both
        # lines are completed in the same one.
        Push-Location -Path $script:RepositoryRoot
        try {
            foreach ($line in @(
                    'Get-BsnHelp about_Bsn', 'Get-BsnHelp about_', 'Get-BsnHelp Get-Ch', 'Get-BsnHelp Ge', 'Get-BsnHelp about_Bsn.C',
                    'Get-BsnHelp Suspend-Computer', 'Get-BsnHelp Microsoft.PowerShell.Core\Get-', 'Get-BsnHelp zzz_no_such_',
                    'Get-BsnHelp ', 'Get-BsnHelp *', 'Get-BsnHelp .', 'Get-BsnHelp .\src', 'Get-BsnHelp .\src\Bsn.C', 'Get-BsnHelp src\',
                    "Get-BsnHelp 'Sus", 'Get-BsnHelp "Sus', "Get-BsnHelp 'Sus'", "Get-BsnHelp 'Get-Ch", "Get-BsnHelp '.\sr", 'Get-BsnHelp -Name ''',
                    'Get-BsnHelp -Name Sus', 'Get-BsnHelp -N Sus', 'Get-BsnHelp -Name about_Bsn', 'Get-BsnHelp about_Bsn.Core -Name about_B'
                )) {
                $outcome = Test-BsnTestCompletesLikeGetHelp -Line $line
                $outcome.Same | Should -BeTrue -Because ("Get-Help completes [{0}] for '{1}', Get-BsnHelp completes [{2}]" -f ($outcome.Expected -join ', '), $line, ($outcome.Actual -join ', '))
            }
        }
        finally {
            Pop-Location
        }
    }

    It 'offers commands, script files, directories and about topics, as Get-Help does' {
        # Paths come back as the platform writes them.
        $separator = [string][System.IO.Path]::DirectorySeparatorChar
        Push-Location -Path $script:RepositoryRoot
        try {
            $commands = @(Get-BsnTestCompletionText -Line 'Get-BsnHelp Sus')
            $commands | Should -Contain 'Suspend-Computer' -Because 'a command of the word'

            # The engine lists an about topic once per place it finds it in.
            $topics = @(Get-BsnTestCompletionText -Line 'Get-BsnHelp about_Bsn' | Sort-Object -Unique)
            foreach ($topic in 'about_Bsn.Common', 'about_Bsn.Core', 'about_Bsn.Host', 'about_Bsn.SystemManagement') {
                $topics | Should -Contain $topic -Because 'every about topic of the repository, through the module path'
            }

            $directories = @(Get-BsnTestCompletionText -Line ('Get-BsnHelp .{0}src{0}Bsn.C' -f $separator))
            $directories | Should -Contain ('.{0}src{0}Bsn.Core' -f $separator) -Because 'a directory of the word, relative to the location'

            $scripts = @(Get-BsnTestCompletionText -Line ('Get-BsnHelp .{0}build' -f $separator))
            $scripts | Should -Contain ('.{0}build.ps1' -f $separator) -Because 'a script file of the word'
        }
        finally {
            Pop-Location
        }
    }

    It 'passes the results on as the engine gives them: text, list text, type and tooltip' {
        # The tooltip is whatever the engine finds in the session (the name
        # of the command, its synopsis, its syntax), so the assertion is
        # the identity with Get-Help, field by field.
        $ours = @(Get-BsnTestCompletion -Line 'Get-BsnHelp Suspend-Comp')
        $native = @(Get-BsnTestCompletion -Line 'Get-Help Suspend-Comp')
        $ours.Count | Should -Be 1
        $native.Count | Should -Be 1
        foreach ($field in 'CompletionText', 'ListItemText', 'ResultType', 'ToolTip') {
            $ours[0].$field | Should -Be $native[0].$field -Because ("{0} comes from the engine as it is" -f $field)
        }
        $ours[0].CompletionText | Should -Be 'Suspend-Computer'
        $ours[0].ResultType | Should -Be ([System.Management.Automation.CompletionResultType]::Command)
    }

    It 'completes a path with a space in it, quoted, as Get-Help does' {
        # A word with a space reaches a completer only when it is typed
        # with a quote in front (measured): unquoted, the parser has
        # already split it. The engine hands that fragment as it is and
        # quotes what it completes for it.
        $separator = [string][System.IO.Path]::DirectorySeparatorChar
        $directory = Join-Path -Path $TestDrive -ChildPath 'Program Files'
        $null = New-Item -ItemType Directory -Path $directory -Force
        foreach ($name in 'build.ps1', 'build.step1.ps1') {
            [System.IO.File]::WriteAllText((Join-Path -Path $directory -ChildPath $name), '')
        }

        Push-Location -Path $TestDrive
        try {
            $line = "Get-BsnHelp '.{0}Program Files{0}build" -f $separator
            $outcome = Test-BsnTestCompletesLikeGetHelp -Line $line
            $outcome.Same | Should -BeTrue -Because ("Get-Help completes [{0}], Get-BsnHelp completes [{1}]" -f ($outcome.Expected -join ', '), ($outcome.Actual -join ', '))
            $outcome.Actual | Should -Contain ("'.{0}Program Files{0}build.ps1'" -f $separator) -Because 'a completion with a space is quoted, or it would be two words on the line'
        }
        finally {
            Pop-Location
        }
    }

    It 'completes a word with a special character in it as Get-Help does, without quoting it' {
        # These reach the completer as one word (measured), and the parser
        # reads them as one word in argument position too: they go into
        # the line unchanged, so the results are the ones of the unquoted
        # word. Quoting them would make the engine quote every result.
        Push-Location -Path $script:RepositoryRoot
        try {
            foreach ($word in 'a=b', 'a@b', 'a!b', 'a+b', 'a#b') {
                $outcome = Test-BsnTestCompletesLikeGetHelp -Line ('Get-BsnHelp ' + $word)
                $outcome.Same | Should -BeTrue -Because ("Get-Help completes [{0}] for '{1}', Get-BsnHelp completes [{2}]" -f ($outcome.Expected -join ', '), $word, ($outcome.Actual -join ', '))
            }
            $separator = [string][System.IO.Path]::DirectorySeparatorChar
            $outcome = Test-BsnTestCompletesLikeGetHelp -Line ('Get-BsnHelp .{0}tools{0}Build-' -f $separator)
            $outcome.Same | Should -BeTrue -Because ("Get-Help completes [{0}], Get-BsnHelp completes [{1}]" -f ($outcome.Expected -join ', '), ($outcome.Actual -join ', '))
            $outcome.Actual | Should -Contain ('.{0}tools{0}Build-DocsSite.ps1' -f $separator) -Because 'a path relative to the location, unquoted as Get-Help gives it'
        }
        finally {
            Pop-Location
        }
    }

    It 'completes the categories like Get-Help, from the PowerShell version in use' {
        # -Category has no ValidateSet on purpose (Get-Help validates the
        # values); its completion goes through Get-Help the same way.
        foreach ($line in 'Get-BsnHelp -Category ', 'Get-BsnHelp -Category C', 'Get-BsnHelp -Cat F', "Get-BsnHelp -Category 'C", 'Get-BsnHelp about_Bsn.Core -Category ') {
            $outcome = Test-BsnTestCompletesLikeGetHelp -Line $line
            $outcome.Same | Should -BeTrue -Because ("Get-Help completes [{0}] for '{1}', Get-BsnHelp completes [{2}]" -f ($outcome.Expected -join ', '), $line, ($outcome.Actual -join ', '))
        }
        $categories = @(Get-BsnTestCompletionText -Line 'Get-BsnHelp -Category ')
        foreach ($category in 'Cmdlet', 'Function', 'HelpFile') {
            $categories | Should -Contain $category
        }
    }

    It 'keeps the default completion of the parameters Get-Help completes by type' {
        # Nothing was taken away: a parameter without a completer keeps the
        # default completion of its type, as for Get-Help.
        foreach ($line in 'Get-BsnHelp Suspend-Computer -Path ', 'Get-BsnHelp -Component ', 'Get-BsnHelp Suspend-Computer -Parameter ') {
            $outcome = Test-BsnTestCompletesLikeGetHelp -Line $line
            $outcome.Same | Should -BeTrue -Because ("Get-Help completes [{0}] for '{1}', Get-BsnHelp completes [{2}]" -f ($outcome.Expected -join ', '), $line, ($outcome.Actual -join ', '))
        }
    }

    It 'still completes the parameter names, -UICulture among them' {
        $parameters = @(Get-BsnTestCompletionText -Line 'Get-BsnHelp -U')
        $parameters | Should -Contain '-UICulture' -Because 'the parameter Get-BsnHelp adds'
        $all = @(Get-BsnTestCompletionText -Line 'Get-BsnHelp -')
        foreach ($parameter in '-Name', '-Category', '-UICulture', '-Full') {
            $all | Should -Contain $parameter
        }
    }

    It 'declares the completer on -Name and -Category as a script block, and nothing else' {
        # The completer is a script block in the ArgumentCompleter attribute
        # of the parameter: it travels with the function into every session
        # and every host that completes through the engine, and needs no
        # registration. It runs where the engine completes, not in the
        # module (measured): it can use engine commands only.
        $command = Get-Command -Name 'Get-BsnHelp'
        foreach ($parameterName in 'Name', 'Category') {
            $attributes = @($command.Parameters[$parameterName].Attributes | Where-Object { $_ -is [System.Management.Automation.ArgumentCompleterAttribute] })
            $attributes.Count | Should -Be 1 -Because ("{0} must complete like the parameter of Get-Help" -f $parameterName)
            $attributes[0].ScriptBlock | Should -Not -BeNullOrEmpty -Because 'the script block is the completer'
            $attributes[0].Type | Should -BeNullOrEmpty
        }
        foreach ($parameterName in 'UICulture', 'Path', 'Component', 'Functionality', 'Role', 'Parameter') {
            @($command.Parameters[$parameterName].Attributes | Where-Object { $_ -is [System.Management.Automation.ArgumentCompleterAttribute] }).Count |
                Should -Be 0 -Because ("{0} keeps the default completion of its type, like the parameter of Get-Help" -f $parameterName)
        }
    }

    It 'invokes the completer script block safely for any word, under strict mode' {
        # The engine swallows every exception a completer throws and falls
        # back to the default completion, which would look like a missing
        # completion and not like a defect. So the script blocks are
        # invoked here as the engine invokes them, with hostile words, in a
        # scope that has the strictest mode. The canary proves that a script
        # block invoked this way does inherit that mode; a completer that
        # read an unset variable would fail exactly there.
        $command = Get-Command -Name 'Get-BsnHelp'
        & {
            Set-StrictMode -Version Latest
            $canary = [scriptblock]::Create('$neverAssigned')
            { & $canary } | Should -Throw -ErrorId 'VariableIsUndefined' -Because 'the scope must enforce strict mode on an invoked script block'

            $bound = @{ Name = 'Suspend-Computer' }
            foreach ($parameterName in 'Name', 'Category') {
                $completer = @($command.Parameters[$parameterName].Attributes | Where-Object { $_ -is [System.Management.Automation.ArgumentCompleterAttribute] })[0].ScriptBlock
                foreach ($word in '', 'Sus', "a'b", 'a b', '$x', '"q', 'about_', '[x]', 'a&b', 'a;b', '#c', '{}', '`$') {
                    $results = @(& $completer 'Get-BsnHelp' $parameterName $word $null $bound)
                    foreach ($result in $results) {
                        $result | Should -BeOfType ([System.Management.Automation.CompletionResult]) -Because ("the completer of -{0} must hand the engine completion results for the word '{1}', not throw and not plain text: the engine drops a completer that throws, and uses plain text without quotes" -f $parameterName, $word)
                    }
                }
            }
        }
    }

    It 'completes in Windows PowerShell 5.1 as well' {
        # CI only runs pwsh; Windows PowerShell 5.1 gets the same script
        # block completer and the same engine table, in a child process
        # where it exists. Gated on the operating system, never on
        # powershell.exe being on PATH (see Get-BsnHelp.WindowsPowerShell.Tests.ps1).
        if ([System.Environment]::OSVersion.Platform -ne [System.PlatformID]::Win32NT) {
            Set-ItResult -Skipped -Because 'Windows PowerShell 5.1 exists only on Windows.'
        }
        $windowsPowerShell = Get-Command -Name 'powershell.exe' -ErrorAction 'SilentlyContinue'
        if (-not $windowsPowerShell) {
            Set-ItResult -Skipped -Because 'Windows PowerShell 5.1 was not found on PATH.'
        }

        $runnerPath = Join-Path -Path $TestDrive -ChildPath 'windows-powershell-completion-runner.ps1'
        $resultPath = Join-Path -Path $TestDrive -ChildPath 'windows-powershell-completion-result.json'
        $stderrPath = Join-Path -Path $TestDrive -ChildPath 'windows-powershell-completion-stderr.txt'
        @'
param([string]$SourceDirectory, [string]$ManifestPath, [string]$ResultPath)
$ErrorActionPreference = 'Stop'
$env:PSModulePath = $SourceDirectory + [System.IO.Path]::PathSeparator + $env:PSModulePath
$result = [ordered]@{
    Edition = $PSVersionTable.PSEdition
    Version = $PSVersionTable.PSVersion.ToString()
}
try {
    Import-Module -Name $ManifestPath -Force
    foreach ($line in 'Get-BsnHelp Sus', 'Get-BsnHelp about_Bsn', 'Get-BsnHelp -Category ', 'Get-Help Sus', 'Get-Help about_Bsn', 'Get-Help -Category ') {
        $completion = TabExpansion2 -inputScript $line -cursorColumn $line.Length
        $result[$line] = @($completion.CompletionMatches | ForEach-Object { $_.CompletionText } | Sort-Object -Unique)
    }
}
catch {
    $result.Error = ($_ | Out-String)
}
[System.IO.File]::WriteAllText($ResultPath, ($result | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
'@ | Set-Content -LiteralPath $runnerPath -Encoding UTF8

        $process = Start-Process -FilePath $windowsPowerShell.Source -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File',
            ('"{0}"' -f $runnerPath),
            ('"{0}"' -f (Split-Path -Parent -Path $moduleRoot)),
            ('"{0}"' -f $script:ManifestPath),
            ('"{0}"' -f $resultPath)
        ) -WindowStyle 'Hidden' -RedirectStandardError $stderrPath -PassThru
        if (-not $process.WaitForExit(120000)) {
            $process.Kill()
            throw 'Windows PowerShell 5.1 did not finish within 120 seconds.'
        }
        if (-not (Test-Path -LiteralPath $resultPath)) {
            $stderr = if (Test-Path -LiteralPath $stderrPath) { Get-Content -LiteralPath $stderrPath -Raw } else { '<no stderr>' }
            throw ("Windows PowerShell 5.1 produced no result (exit code {0}). Stderr: {1}" -f $process.ExitCode, $stderr)
        }

        $outcome = Get-Content -LiteralPath $resultPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $outcome.Error | Should -BeNullOrEmpty
        $outcome.Edition | Should -Be 'Desktop'
        $outcome.Version | Should -BeLike '5.1.*'
        # Identity with Get-Help is the assertion. About topics of modules
        # on the module path are among the lines: this edition finds none
        # of them there, for Get-BsnHelp as for Get-Help (measured), which
        # the comparison keeps honest in both directions.
        foreach ($line in 'Sus', 'about_Bsn', '-Category ') {
            $nativeKey = 'Get-Help ' + $line
            $ourKey = 'Get-BsnHelp ' + $line
            $outcome.PSObject.Properties[$nativeKey] | Should -Not -BeNullOrEmpty -Because ("the child process must have completed '{0}'" -f $nativeKey)
            $outcome.PSObject.Properties[$ourKey] | Should -Not -BeNullOrEmpty -Because ("the child process must have completed '{0}'" -f $ourKey)
            $expected = @($outcome.PSObject.Properties[$nativeKey].Value | Where-Object { $null -ne $_ })
            $actual = @($outcome.PSObject.Properties[$ourKey].Value | Where-Object { $null -ne $_ })
            Compare-Object -ReferenceObject $expected -DifferenceObject $actual |
                Should -BeNullOrEmpty -Because ("Windows PowerShell 5.1 must complete '{0}' for Get-BsnHelp as it does for Get-Help" -f $line)
        }
        @($outcome.PSObject.Properties['Get-BsnHelp Sus'].Value) | Should -Contain 'Suspend-Computer' -Because 'the word of issue #53'
    }
}
