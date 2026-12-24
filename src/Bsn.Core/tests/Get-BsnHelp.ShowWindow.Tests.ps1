BeforeAll {
    $moduleRoot = Split-Path -Parent -Path $PSScriptRoot
    $script:ManifestPath = Join-Path -Path $moduleRoot -ChildPath 'Bsn.Core.psd1'
    $script:SourceDirectory = Split-Path -Parent -Path $moduleRoot
    $script:RepositoryRoot = Split-Path -Parent -Path $script:SourceDirectory
    Import-Module -Name (Join-Path -Path $script:SourceDirectory -ChildPath 'Bsn.Common/Bsn.Common.psd1') -Force -ErrorAction 'Stop'
    Import-Module -Name $script:ManifestPath -Force -ErrorAction 'Stop'
    $script:BsnWindows = & (Get-Module -Name 'Bsn.Common') { [BsnOperatingSystem]::Windows }
    $script:BsnLinux = & (Get-Module -Name 'Bsn.Common') { [BsnOperatingSystem]::Linux }
    $script:OnWindows = (Get-BsnOperatingSystem) -eq $script:BsnWindows
    $script:OnLinux = (Get-BsnOperatingSystem) -eq $script:BsnLinux
    $script:Core = $PSVersionTable.PSEdition -eq 'Core'

    # The session as this file found it: its culture and its functions go
    # back to that in AfterAll.
    $script:OriginalUICulture = [System.Threading.Thread]::CurrentThread.CurrentUICulture
    $script:English = [System.Globalization.CultureInfo]::GetCultureInfo('en-US')
    [System.Threading.Thread]::CurrentThread.CurrentUICulture = $script:English
    $script:Persian = [System.Globalization.CultureInfo]::GetCultureInfo('fa-IR')
    $script:Dutch = [System.Globalization.CultureInfo]::GetCultureInfo('nl-NL')

    # Persian words, made of the letters of the Arabic block: this file is
    # ASCII-only, like every script of the repository.
    function Get-BsnTestPersian {
        param([int]$Words = 3)
        $word = @(0x0627..0x0632 | ForEach-Object -Process { [string][char]$_ }) -join ''
        return (@(1..$Words | ForEach-Object -Process { $word }) -join ' ')
    }
    function Get-BsnTestHelp {
        # A help object with the prose of its language: all the decisions read.
        param([string]$Synopsis)
        return [pscustomobject]@{ Name = 'Get-BsnTestHelp'; Synopsis = $Synopsis }
    }
    function Get-BsnTestNativeHelpCommand {
        # What Get-Command answers inside the module for the native Get-Help,
        # as on a platform where that has -ShowWindow (Windows), or not.
        param([switch]$WithShowWindow)
        $parameters = @{ Parameter = [pscustomobject]@{ ParameterType = [string[]] } }
        if ($WithShowWindow) { $parameters['ShowWindow'] = [pscustomobject]@{ ParameterType = [System.Management.Automation.SwitchParameter] } }
        return [pscustomobject]@{ Parameters = $parameters }
    }
    function Get-BsnTestPersianHelp {
        return Get-BsnTestHelp -Synopsis (Get-BsnTestPersian -Words 4)
    }

    # The two states a session can be in as far as the window of this
    # module goes (Get-BsnHelpWindowState): the routing tests decide which
    # one a call sees, so that they run the same on every platform and on
    # both editions.
    function Get-BsnTestUsable {
        return [pscustomobject]@{ Usable = $true; Reason = '' }
    }
    function Get-BsnTestUnusable {
        param([string]$Reason = 'TEST: this session cannot show the window.')
        return [pscustomobject]@{ Usable = $false; Reason = $Reason }
    }

    # The scope of the module, and the host of the window in it. Everything
    # goes in through arguments, never through a free variable: a script
    # block invoked in module scope does not see the variables of this file.
    function Get-BsnTestWindowType {
        # The state first: the module holds the type only once something
        # asked whether it can show the window (a test may have imported
        # the module again just before).
        return & (Get-Module -Name 'Bsn.Core') { $null = Get-BsnHelpWindowState; $script:HelpWindow }
    }
    function Write-BsnTestWindowType {
        param($Type)
        & (Get-Module -Name 'Bsn.Core') { param($type) $script:HelpWindow = $type } $Type
    }
    function Get-BsnTestOpenCount {
        $type = Get-BsnTestWindowType
        if ($null -eq $type) { return 0 }
        return [int]$type::OpenCount
    }
    function Get-BsnTestFailure {
        return [string](& (Get-Module -Name 'Bsn.Core') { $script:HelpWindowFailure })
    }
    function Get-BsnTestWindowState {
        return & (Get-Module -Name 'Bsn.Core') { Get-BsnHelpWindowState }
    }
    function Clear-BsnTestWindowState {
        & (Get-Module -Name 'Bsn.Core') { $script:HelpWindowState = $null }
    }
    function Invoke-BsnTestShowWindow {
        # Show-BsnHelpWindow in the scope of the module, with its warnings
        # caught: the answer and the warnings, as the cmdlet gets them.
        param([string]$Text, [string]$Title)
        return & (Get-Module -Name 'Bsn.Core') {
            param($text, $title)
            $warnings = @()
            $result = Show-BsnHelpWindow -Text $text -Title $title -WarningVariable 'warnings' -WarningAction 'SilentlyContinue'
            [pscustomobject]@{
                Result   = $result
                Warnings = @($warnings | ForEach-Object -Process { $_.Message })
            }
        } $Text $Title
    }
    function Close-BsnTestWindows {
        & (Get-Module -Name 'Bsn.Core') { Close-BsnHelpWindows }
    }
    function Test-BsnTestRightToLeft {
        param([string]$Text)
        return [bool](& (Get-Module -Name 'Bsn.Core') { param($text) Set-StrictMode -Version 'Latest'; Test-BsnHelpTextRightToLeft -Text $text } $Text)
    }

    # The variables of the display, saved and given back exactly as they
    # were. [System.Environment]::SetEnvironmentVariable(name, $null) does
    # NOT remove a variable on PowerShell 7: it leaves it set to an empty
    # string, from a literal, a variable or a hashtable value alike
    # (measured on 7.6.5 and 7.7.1; Windows PowerShell 5.1 removes it). What
    # removes it is [NullString]::Value, or Remove-Item on the Env: drive,
    # on both editions. The difference is not nothing: with GDK_BACKEND set
    # to an empty value GTK opens no display and ends the process, which is
    # how the child process of the last Describe once came back with exit
    # code 1 and not a word.
    function Get-BsnTestDisplayEnvironment {
        # The three variables with their values; $null where one is not set.
        $values = @{}
        foreach ($name in 'GDK_BACKEND', 'DISPLAY', 'WAYLAND_DISPLAY') { $values[$name] = [System.Environment]::GetEnvironmentVariable($name) }
        return $values
    }
    function Restore-BsnTestDisplayEnvironment {
        param($Values)
        foreach ($name in 'GDK_BACKEND', 'DISPLAY', 'WAYLAND_DISPLAY') {
            if ($null -eq $Values[$name]) {
                Remove-Item -LiteralPath "Env:$name" -ErrorAction 'SilentlyContinue'
            }
            else {
                [System.Environment]::SetEnvironmentVariable($name, [string]$Values[$name])
            }
        }
    }
    function Copy-BsnTestModule {
        # A copy of this module as a package has it, in a folder of its own:
        # no tests, no sources, no build output. The path of its manifest.
        param([Parameter(Mandatory = $true)][string]$Destination)
        New-Item -ItemType 'Directory' -Path $Destination -Force | Out-Null
        Get-ChildItem -LiteralPath (Split-Path -Parent -Path $script:ManifestPath) -Force |
            Where-Object -FilterScript { $_.Name -notin @('tests', 'src', 'obj', 'lib') } |
            ForEach-Object -Process { Copy-Item -LiteralPath $_.FullName -Destination $Destination -Recurse -Force }
        return (Join-Path -Path $Destination -ChildPath 'Bsn.Core.psd1')
    }
    function Invoke-BsnTestChild {
        # A fresh process of the engine that runs the tests, with the
        # modules given on its module path and the engine's own: it imports
        # the module, asks for the state of the window, and answers what it
        # saw. The output of the child is read, so that nothing waits on a
        # full pipe.
        param(
            [Parameter(Mandatory = $true)][string]$WorkDirectory,
            [Parameter(Mandatory = $true)][string]$RunnerName,
            [Parameter(Mandatory = $true)][string]$ManifestPath,
            [string[]]$ModulesOnPath = @(),
            [string]$LoadFirst = ''
        )
        $runner = Join-Path -Path $WorkDirectory -ChildPath ($RunnerName + '.ps1')
        $resultPath = Join-Path -Path $WorkDirectory -ChildPath ($RunnerName + '.json')
        $source = @'
param([string]$ManifestPath, [string]$ResultPath, [string]$LoadFirst)
$result = [ordered]@{ Loaded = $false }
try {
    if ($LoadFirst) { Import-Module -Name $LoadFirst -ErrorAction Stop }
    Import-Module -Name $ManifestPath -Force -ErrorAction Stop
    $result['Loaded'] = $true
    $state = & (Get-Module -Name 'Bsn.Core') { Get-BsnHelpWindowState }
    $result['Usable'] = $state.Usable
    $result['Reason'] = $state.Reason
    # What the caller has, and what the module sees: a module imported from
    # inside a module is that module's own, and Get-Module in the caller
    # does not list it.
    $inCaller = @(Get-Module -Name 'Bsn.Common')
    $result['CommonInCaller'] = $inCaller.Count
    $result['CallerVersion'] = if ($inCaller.Count) { ($inCaller | Sort-Object -Property Version -Descending | Select-Object -First 1).Version.ToString() } else { $null }
    $common = & (Get-Module -Name 'Bsn.Core') { Get-Module -Name 'Bsn.Common' | Sort-Object -Property Version -Descending | Select-Object -First 1 }
    $result['CommonSeenByModule'] = if ($common) { $common.ModuleBase } else { $null }
    $result['CommonVersion'] = if ($common) { $common.Version.ToString() } else { $null }
}
catch {
    $result['Error'] = $_.Exception.Message
}
[System.IO.File]::WriteAllText($ResultPath, ($result | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
'@
        [System.IO.File]::WriteAllText($runner, $source, (New-Object System.Text.UTF8Encoding($true)))

        $startInfo = [System.Diagnostics.ProcessStartInfo]::new((Get-Process -Id $PID).Path)
        $startInfo.UseShellExecute = $false
        $startInfo.RedirectStandardOutput = $true
        $startInfo.RedirectStandardError = $true
        $startInfo.Environment['PSModulePath'] = (@($ModulesOnPath) + @([System.Environment]::GetEnvironmentVariable('PSModulePath', 'Machine'))) -join [System.IO.Path]::PathSeparator
        foreach ($argument in '-NoProfile', '-File', $runner, $ManifestPath, $resultPath, $LoadFirst) { $startInfo.ArgumentList.Add($argument) }
        $process = [System.Diagnostics.Process]::Start($startInfo)
        try {
            $null = $process.StandardOutput.ReadToEndAsync()
            $null = $process.StandardError.ReadToEndAsync()
            $null = $process.WaitForExit(120000)
        }
        finally {
            if (-not $process.HasExited) { $process.Kill() }
        }
        return (Get-Content -LiteralPath $resultPath -Raw -Encoding UTF8 | ConvertFrom-Json)
    }
    function Get-BsnTestOlderCommon {
        # The installed copies of Bsn.Common older than 0.1.3, newest first:
        # the ones whose loader of the assemblies has no -RelativePath. None
        # where the machine has none.
        return @(Get-Module -ListAvailable -Name 'Bsn.Common' | Where-Object -FilterScript { $_.Path -notlike "$script:SourceDirectory*" -and $_.Version -lt [version]'0.1.3' } | Sort-Object -Property Version -Descending)
    }
    $script:DisplayBefore = Get-BsnTestDisplayEnvironment

    # Whether THIS session can show the window of this module at all: the
    # real state, asked once. Where it cannot, every test that needs a real
    # window is skipped with that reason.
    $script:RealState = Get-BsnTestWindowState
    $script:CanShow = [bool]$script:RealState.Usable
    $script:CannotShow = [string]$script:RealState.Reason

    # A function only this session knows: comment-based help, one language.
    function global:Get-BsnShowWindowTestSessionOnly {
        <# .SYNOPSIS EN-US SESSION-ONLY SYNOPSIS of a function only this session knows. #>
        param($Name)
        $Name
    }

    # Get-Help, as these tests can intercept it. Bsn.Core calls the cmdlet
    # by its module-qualified name, and a Pester mock is a proxy with the
    # parameters of the command it replaces: on Linux and macOS the cmdlet
    # has no -ShowWindow, so a mock of it cannot take that parameter there
    # (measured: the mock itself refused it). A function that carries the
    # full name shadows the qualified call from inside Bsn.Core, on both
    # editions and on Linux (measured), and a mock of that function takes
    # its parameters. Not mocked, it passes the call on to the real cmdlet,
    # invoked through its own CommandInfo. It goes in AfterAll.
    function global:Microsoft.PowerShell.Core\Get-Help {
        # The full name is the point: the verb is that of the cmdlet.
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'The full name of the cmdlet this function shadows on purpose; the verb is that of the cmdlet.')]
        [CmdletBinding()]
        param(
            [Parameter(Position = 0)]
            $Name,

            [switch]$ShowWindow,

            [switch]$Full,

            [Parameter(ValueFromRemainingArguments = $true)]
            $RemainingArguments
        )

        # The cmdlet's own CommandInfo: invoked directly, it is reached
        # without a lookup by name, which this function's name would win.
        $parameters = @{} + $PSBoundParameters
        $parameters.Remove('RemainingArguments')
        $cmdlet = Get-Command -Name 'Get-Help' -CommandType 'Cmdlet'
        & $cmdlet @parameters
    }

    # The windows of this process, through UI Automation: the proof, on
    # Windows, that a real top-level window opened, and the way to close it
    # as a user does. Defined here and called on Windows only: their bodies
    # name types that exist on Windows only.
    function Add-BsnTestWindowAssembly {
        Add-Type -AssemblyName 'UIAutomationTypes', 'UIAutomationClient'
    }
    function Get-BsnTestWindow {
        param([string]$Name)
        $condition = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::ProcessIdProperty, $PID)
        foreach ($element in [System.Windows.Automation.AutomationElement]::RootElement.FindAll([System.Windows.Automation.TreeScope]::Children, $condition)) {
            if (-not $Name -or $element.Current.Name -eq $Name) { $element }
        }
    }
    function Wait-BsnTestWindow {
        param([string]$Name, [int]$Seconds = 15)
        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        while ($clock.Elapsed.TotalSeconds -lt $Seconds) {
            $window = @(Get-BsnTestWindow -Name $Name) | Select-Object -First 1
            if ($window) { return $window }
            Start-Sleep -Milliseconds 100
        }
        return $null
    }
    function Close-BsnTestWindow {
        param($Window)
        $Window.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close()
    }
}

AfterAll {
    [System.Threading.Thread]::CurrentThread.CurrentUICulture = $script:OriginalUICulture
    Remove-Item -Path 'function:Get-BsnShowWindowTestSessionOnly' -ErrorAction 'SilentlyContinue'
    Remove-Item -Path 'function:Microsoft.PowerShell.Core\Get-Help' -ErrorAction 'SilentlyContinue'
    # A window a test left open is closed: the session is as this file found it.
    if ($script:OnWindows -and $script:CanShow) {
        try {
            Add-BsnTestWindowAssembly
            foreach ($window in @(Get-BsnTestWindow | Where-Object -FilterScript { $_.Current.Name -like '* Help' })) {
                Close-BsnTestWindow -Window $window
            }
        }
        catch {
            Write-Warning -Message ("A help window of a test could not be closed: {0}" -f $_.Exception.Message)
        }
    }
    Close-BsnTestWindows

    # And the variables of the display are as this file found them, whatever
    # a test left: the last test of the file says whether one did.
    Restore-BsnTestDisplayEnvironment -Values $script:DisplayBefore
}

Describe 'Get-BsnHelp -ShowWindow as a parameter' {
    It 'is a switch in a parameter set of its own, as in Get-Help' {
        $parameter = (Get-Command -Name 'Get-BsnHelp').Parameters['ShowWindow']
        $parameter | Should -Not -BeNullOrEmpty
        $parameter.ParameterType | Should -Be ([System.Management.Automation.SwitchParameter])
        $command = Get-Command -Name 'Get-BsnHelp'
        @($command.ParameterSets | Where-Object -FilterScript { @($_.Parameters.Name) -contains 'ShowWindow' } | ForEach-Object -Process { $_.Name }) | Should -Be @('ShowWindow')
    }

    It 'cannot be combined with the view switches or with -Parameter, as in Get-Help' {
        foreach ($switch in 'Full', 'Detailed', 'Examples') {
            $bound = @{ Name = 'Get-Command'; ShowWindow = $true; $switch = $true }
            { Get-BsnHelp @bound } | Should -Throw -ErrorId 'AmbiguousParameterSet*'
        }
        { Get-BsnHelp -Name 'Get-Command' -ShowWindow -Parameter 'Name' } | Should -Throw -ErrorId 'AmbiguousParameterSet*'
    }

    It 'is refused, and says why, where neither Get-Help nor this session has a window' {
        # Get-Help has -ShowWindow on Windows only; whether this session can
        # show the window of this module is one answer of one function. On
        # every platform both can be made to say "no".
        Mock -ModuleName 'Bsn.Core' -CommandName Get-Command -ParameterFilter { $Name -eq 'Microsoft.PowerShell.Core\Get-Help' } -MockWith { Get-BsnTestNativeHelpCommand }
        Mock -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -MockWith { }
        Mock -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -MockWith { $true }
        Mock -ModuleName 'Bsn.Core' -CommandName 'Get-BsnHelpWindowState' -MockWith { Get-BsnTestUnusable -Reason 'TEST: no window here.' }

        { Get-BsnHelp -Name 'Get-Command' -ShowWindow } | Should -Throw -ErrorId 'BsnHelpShowWindowNotAvailable*' -ExpectedMessage '*cannot show help in a window in this session*TEST: no window here.*Get-Help has no -ShowWindow here*'
        # Nothing is looked up: no window could show it.
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -Times 0 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -Times 0 -Exactly
    }
}

Describe 'Get-BsnHelp -ShowWindow where Get-Help has a window of its own' {
    # The shape of Windows. Which help gets which window is decided here,
    # the same on every platform: Get-Command is made to answer that the
    # native Get-Help has -ShowWindow, and the state of this session and
    # the question about the text are this file's to answer.
    BeforeEach {
        Mock -ModuleName 'Bsn.Core' -CommandName Get-Command -ParameterFilter { $Name -eq 'Microsoft.PowerShell.Core\Get-Help' } -MockWith { Get-BsnTestNativeHelpCommand -WithShowWindow }
        Mock -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -MockWith { }
        Mock -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -MockWith { $true }
        Mock -ModuleName 'Bsn.Core' -CommandName 'Get-BsnHelpWindowState' -MockWith { Get-BsnTestUsable }
        # What the assembly of the window decides by a count of words is
        # decided here by the script the text is written in.
        Mock -ModuleName 'Bsn.Core' -CommandName 'Test-BsnHelpTextRightToLeft' -MockWith { [bool]($Text -match '[\u0600-\u06FF]') }
    }

    AfterEach {
        # A test may have given the session a right-to-left culture.
        [System.Threading.Thread]::CurrentThread.CurrentUICulture = $script:English
    }

    It 'is forwarded to Get-Help as it was given for help that reads left to right, and no window of this module opens' {
        $null = Get-BsnHelp -Name 'Get-Command' -ShowWindow

        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -ParameterFilter { $ShowWindow -eq $true -and $Name -eq 'Get-Command' } -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -Times 0 -Exactly
        @(Get-BsnHelp -Name 'Get-Command' -ShowWindow).Count | Should -Be 0 -Because 'a window is all that -ShowWindow answers, as for Get-Help'
    }

    It 'opens the window of this module in a session whose culture reads right to left, for help that reads right to left' {
        [System.Threading.Thread]::CurrentThread.CurrentUICulture = $script:Persian
        Mock -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -MockWith { Get-BsnTestPersianHelp }

        $null = Get-BsnHelp -Name 'Get-Command' -ShowWindow

        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -ParameterFilter { $Title -eq 'Get-Command Help' } -Times 1 -Exactly
        # The help is looked up once, quietly and complete, for the text of
        # the window; the window of Get-Help is not asked for.
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -ParameterFilter { $Full -eq $true } -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -ParameterFilter { $ShowWindow -eq $true } -Times 0 -Exactly
    }

    It 'leaves the window to Get-Help in a right-to-left session for help that fell back to English' {
        [System.Threading.Thread]::CurrentThread.CurrentUICulture = $script:Persian
        Mock -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -MockWith { Get-BsnTestHelp -Synopsis 'EN-US SYNOPSIS of help that fell back to English.' }

        $null = Get-BsnHelp -Name 'Get-Command' -ShowWindow

        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -Times 0 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -ParameterFilter { $ShowWindow -eq $true } -Times 1 -Exactly
    }

    It 'is Get-Help''s own there, whatever the help reads like, where this session can show no window of its own' {
        # The rule of Windows PowerShell 5.1, which has no window of this
        # module: -ShowWindow is Get-Help's own, also for help that reads
        # right to left.
        [System.Threading.Thread]::CurrentThread.CurrentUICulture = $script:Persian
        Mock -ModuleName 'Bsn.Core' -CommandName 'Get-BsnHelpWindowState' -MockWith { Get-BsnTestUnusable -Reason 'TEST: Windows PowerShell 5.1 has no window of this module.' }
        Mock -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -MockWith { Get-BsnTestPersianHelp }

        $null = Get-BsnHelp -Name 'Get-Command' -ShowWindow

        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -Times 0 -Exactly
        # No window depends on the answer.
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Test-BsnHelpTextRightToLeft' -Times 0 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -ParameterFilter { $ShowWindow -eq $true } -Times 1 -Exactly
    }

    It 'with -UICulture, asks the help session whether it has the help, with the ordinary lookup and without -ShowWindow' {
        Mock -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -MockWith { Get-BsnTestHelp -Synopsis 'EN-US SYNOPSIS of help that fell back to English.' }

        $null = Get-BsnHelp -Name 'Get-Command' -UICulture $script:Dutch -ShowWindow

        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -ParameterFilter { $UICulture.Name -eq 'nl-NL' -and -not $Arguments.ContainsKey('ShowWindow') } -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -Times 0 -Exactly
        if ($script:Core) {
            # The session has the help: nothing is looked up in the caller.
            Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -Times 0 -Exactly
        }
        else {
            # Windows PowerShell 5.1: the window is Get-Help's own, in the
            # caller's session (see the next tests).
            Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -ParameterFilter { $ShowWindow -eq $true } -Times 1 -Exactly
        }
    }

    It 'with -UICulture, has the help session open the window of Get-Help for help that reads left to right, on PowerShell 7' {
        if (-not $script:Core) { Set-ItResult -Skipped -Because 'on Windows PowerShell 5.1 the engine opens no window from the help session.' }
        Mock -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -MockWith { Get-BsnTestHelp -Synopsis 'EN-US SYNOPSIS of help that fell back to English.' }

        $null = Get-BsnHelp -Name 'Get-Command' -UICulture $script:Dutch -ShowWindow

        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -ParameterFilter { $Arguments['ShowWindow'] -eq $true } -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -ParameterFilter { -not $Arguments.ContainsKey('ShowWindow') } -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -Times 0 -Exactly
    }

    It 'with -UICulture, leaves the window to Get-Help itself, without the culture, for help that reads left to right, on Windows PowerShell 5.1' {
        if ($script:Core) { Set-ItResult -Skipped -Because 'on PowerShell 7 the help session can open the window of Get-Help in the culture asked for.' }
        Mock -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -MockWith { Get-BsnTestHelp -Synopsis 'EN-US SYNOPSIS of help that fell back to English.' }

        $null = Get-BsnHelp -Name 'Get-Command' -UICulture $script:Dutch -ShowWindow

        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -ParameterFilter { $ShowWindow -eq $true } -Times 1 -Exactly
    }

    It 'with -UICulture, opens the window of this module for help that reads right to left' {
        Mock -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -MockWith { Get-BsnTestPersianHelp }

        $null = Get-BsnHelp -Name 'Get-Command' -UICulture $script:Persian -ShowWindow

        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -ParameterFilter { $Title -eq 'Get-Command Help' } -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -ParameterFilter { $Arguments['Full'] -eq $true -and -not $Arguments.ContainsKey('ShowWindow') } -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -Times 0 -Exactly
    }

    It 'with -UICulture, looks a name only this session knows up in this session, and leaves its window to Get-Help' {
        Mock -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -MockWith { }
        Mock -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -MockWith { Get-BsnTestHelp -Synopsis 'EN-US SESSION-ONLY SYNOPSIS of a function only this session knows.' }

        $null = Get-BsnHelp -Name 'Get-BsnShowWindowTestSessionOnly' -UICulture $script:Persian -ShowWindow

        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -ParameterFilter { $ShowWindow -eq $true -and $Name -eq 'Get-BsnShowWindowTestSessionOnly' } -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -Times 0 -Exactly
    }

    It 'with -UICulture, leaves the window to Get-Help when the window of this module could not be shown, and does not try twice' {
        Mock -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -MockWith { Get-BsnTestPersianHelp }
        Mock -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -MockWith { $false }

        $null = Get-BsnHelp -Name 'Get-Command' -UICulture $script:Persian -ShowWindow

        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -Times 1 -Exactly
        if ($script:Core) {
            # From the session, in the culture asked for.
            Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -ParameterFilter { $Arguments['ShowWindow'] -eq $true } -Times 1 -Exactly
            Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -Times 0 -Exactly
        }
        else {
            # Windows PowerShell 5.1: Get-Help's own, in the caller's session.
            Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -ParameterFilter { $ShowWindow -eq $true } -Times 1 -Exactly
        }
    }
}

Describe 'Get-BsnHelp -ShowWindow where Get-Help has no window' {
    # The shape of Linux: Get-Help has no -ShowWindow there (the engine
    # compiles it out), so the window of this module shows every help.
    BeforeEach {
        Mock -ModuleName 'Bsn.Core' -CommandName Get-Command -ParameterFilter { $Name -eq 'Microsoft.PowerShell.Core\Get-Help' } -MockWith { Get-BsnTestNativeHelpCommand }
        Mock -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -MockWith { }
        Mock -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -MockWith { $true }
        Mock -ModuleName 'Bsn.Core' -CommandName 'Get-BsnHelpWindowState' -MockWith { Get-BsnTestUsable }
    }

    It 'shows every help in the window of this module, whatever it reads like' {
        Mock -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -MockWith { Get-BsnTestHelp -Synopsis 'EN-US SYNOPSIS: help that reads left to right gets this window too.' }

        $null = Get-BsnHelp -Name 'Get-Command' -ShowWindow

        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -ParameterFilter { $Title -eq 'Get-Command Help' } -Times 1 -Exactly
        # Once, quietly and complete, for the text of the window; and never
        # with the parameter the native cmdlet has not.
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -ParameterFilter { $Full -eq $true -and -not $ShowWindow } -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -Times 1 -Exactly
    }

    It 'shows the help of the culture asked for, complete, from the help session' {
        Mock -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -MockWith { Get-BsnTestHelp -Synopsis 'EN-US SYNOPSIS from the help session.' }

        $null = Get-BsnHelp -Name 'Get-Command' -UICulture $script:Dutch -ShowWindow

        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -ParameterFilter { $Title -eq 'Get-Command Help' } -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -ParameterFilter { $Arguments['Full'] -eq $true -and -not $Arguments.ContainsKey('ShowWindow') } -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -Times 0 -Exactly
    }

    It 'reports a window that could not be shown once, with the reason, and does not ask Get-Help for the parameter it has not' {
        Mock -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -MockWith { Get-BsnTestHelp -Synopsis 'EN-US SYNOPSIS: there is help to show.' }
        Mock -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -MockWith {
            & (Get-Module -Name 'Bsn.Core') { param($reason) $script:HelpWindowFailure = $reason } 'TEST: no display here.'
            $false
        }

        { Get-BsnHelp -Name 'Get-Command' -ShowWindow } | Should -Throw -ErrorId 'BsnHelpShowWindowFailed*' -ExpectedMessage "*could not show the help of 'Get-Command'*TEST: no display here.*"
        # A window that failed is not tried twice.
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -Times 1 -Exactly
        # Get-Help could only fail on -ShowWindow: it is not asked at all.
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -Times 1 -Exactly -ParameterFilter { $Full -eq $true }
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -Times 0 -Exactly -ParameterFilter { $ShowWindow -eq $true -or -not $Full }
    }

    It 'lets Get-Help report a name it has no help for, without the parameter it has not' {
        # A name that does not exist: there is nothing to show in any
        # window, and Get-Help says so itself, asked as it can be here.
        Mock -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -MockWith { }

        $null = Get-BsnHelp -Name 'Get-BsnNoSuchCommand' -ShowWindow

        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -Times 0 -Exactly
        # Looked up quietly and complete for the window first, then asked
        # for the report: both times without the parameter it has not.
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -ParameterFilter { $Name -eq 'Get-BsnNoSuchCommand' -and $Full -eq $true -and -not $ShowWindow } -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -ParameterFilter { $Name -eq 'Get-BsnNoSuchCommand' -and -not $Full -and -not $ShowWindow } -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -Times 2 -Exactly
    }
}

Describe 'Get-BsnHelpWindowState' {
    AfterEach {
        # A test may have answered for the operating system or for the
        # language mode: the state is asked for again from here on.
        Clear-BsnTestWindowState
    }

    It 'answers the same object every time: looked for once per instance of the module' {
        [object]::ReferenceEquals((Get-BsnTestWindowState), (Get-BsnTestWindowState)) | Should -BeTrue
    }

    It 'says yes, and nothing else, in a session that can show the window' {
        if (-not $script:CanShow) { Set-ItResult -Skipped -Because $script:CannotShow }
        $state = Get-BsnTestWindowState
        $state.Usable | Should -BeTrue
        $state.Reason | Should -BeNullOrEmpty
        Get-BsnTestWindowType | Should -Not -BeNullOrEmpty -Because 'the assembly of the window is loaded with the answer'
    }

    It 'says no, and why, when this module runs in a restricted language mode' {
        # The mode is compared first, with an operator only: nothing of .NET
        # is touched before that, so this runs in that mode as well.
        $bsnCoreModule = Get-Module -Name 'Bsn.Core'
        $originalLanguageMode = & $bsnCoreModule { $script:LanguageMode }
        try {
            & $bsnCoreModule { param($mode) $script:LanguageMode = $mode } 'ConstrainedLanguage'
            Clear-BsnTestWindowState

            $state = Get-BsnTestWindowState

            $state.Usable | Should -BeFalse
            $state.Reason | Should -BeLike '*full language mode*ConstrainedLanguage*'
        }
        finally {
            & $bsnCoreModule { param($mode) $script:LanguageMode = $mode } $originalLanguageMode
        }
    }

    It 'says no on Windows PowerShell 5.1, where -ShowWindow is Get-Help''s own' {
        if ($script:Core) { Set-ItResult -Skipped -Because 'this run is not Windows PowerShell 5.1.' }
        $state = Get-BsnTestWindowState
        $state.Usable | Should -BeFalse
        $state.Reason | Should -BeLike '*Windows PowerShell 5.1*Get-Help*'
        Get-BsnTestWindowType | Should -BeNullOrEmpty -Because 'nothing of the assembly is loaded where it cannot be shown'
    }

    It 'says no on macOS, and that no window is opened there' {
        if (-not $script:Core) { Set-ItResult -Skipped -Because 'the edition comes before the system in what is looked at.' }
        Mock -ModuleName 'Bsn.Core' -CommandName 'Get-BsnOperatingSystem' -MockWith { & (Get-Module -Name 'Bsn.Common') { [BsnOperatingSystem]::macOS } }
        Clear-BsnTestWindowState

        $state = Get-BsnTestWindowState

        $state.Usable | Should -BeFalse
        $state.Reason | Should -BeLike '*macOS*'
    }

    It 'says no on Linux, and why, when the session has no display' {
        if (-not ($script:Core -and $script:OnLinux)) { Set-ItResult -Skipped -Because 'GTK ends a process that cannot open a display: this is looked at before anything of GTK starts, on Linux.' }
        $current = Get-BsnTestWindowState
        if ([string]$current.Reason -like '*GTK 4 was not found*') { Set-ItResult -Skipped -Because 'GTK 4 is not installed here.' }

        # What a session over SSH without forwarding looks like: no Wayland
        # socket, no DISPLAY, and the X11 backend asked for.
        $saved = Get-BsnTestDisplayEnvironment
        try {
            Remove-Item -LiteralPath 'Env:DISPLAY', 'Env:WAYLAND_DISPLAY' -ErrorAction 'SilentlyContinue'
            [System.Environment]::SetEnvironmentVariable('GDK_BACKEND', 'x11')
            Clear-BsnTestWindowState

            $state = Get-BsnTestWindowState

            $state.Usable | Should -BeFalse
            $state.Reason | Should -BeLike '*graphical session*DISPLAY*'
        }
        finally {
            Restore-BsnTestDisplayEnvironment -Values $saved
        }
    }

    It 'says no on Linux, and why, when GDK_BACKEND is set to an empty value' {
        if (-not ($script:Core -and $script:OnLinux)) { Set-ItResult -Skipped -Because 'GTK ends a process that cannot open a display: this is looked at before anything of GTK starts, on Linux.' }
        $current = Get-BsnTestWindowState
        if ([string]$current.Reason -like '*GTK 4 was not found*') { Set-ItResult -Skipped -Because 'GTK 4 is not installed here.' }

        # Set, and empty: what [System.Environment]::SetEnvironmentVariable('GDK_BACKEND', $null) leaves behind on PowerShell 7. GTK allows no backend then and ends the process that starts it, a session at hand or not (measured: exit code 1, and not a word written). So the module refuses first.
        $saved = Get-BsnTestDisplayEnvironment
        try {
            [System.Environment]::SetEnvironmentVariable('GDK_BACKEND', '')
            Clear-BsnTestWindowState

            $state = Get-BsnTestWindowState

            $state.Usable | Should -BeFalse
            $state.Reason | Should -BeLike '*GDK_BACKEND is set to an empty value*Remove-Item Env:GDK_BACKEND*import Bsn.Core again*' -Because 'the session may well have a display: the variable is what is wrong, and the reason says what to do about it'
        }
        finally {
            Restore-BsnTestDisplayEnvironment -Values $saved
        }
    }
}

Describe 'Test-BsnHelpTextRightToLeft' {
    It 'answers through the assembly of the window where this session has it, and $false where it has none' {
        # Whether the session has the assembly is not whether it can show a
        # window: on Linux without a display the state loads the assembly
        # and then finds no display (CI runs the suite in that state too,
        # in its install step), and the question has its answer there.
        $persian = Get-BsnTestPersian -Words 4
        $latin = 'EN-US SYNOPSIS of help that reads left to right.'
        if ($null -ne (Get-BsnTestWindowType)) {
            Test-BsnTestRightToLeft -Text $persian | Should -BeTrue -Because $(if ($script:CanShow) { 'the help of the session''s window' } else { 'the assembly is loaded, a display or not: ' + $script:CannotShow })
            Test-BsnTestRightToLeft -Text $latin | Should -BeFalse
            Test-BsnTestRightToLeft -Text '' | Should -BeFalse
        }
        else {
            # Without the assembly the count cannot be made, and nothing
            # depends on it: no window is shown.
            Test-BsnTestRightToLeft -Text $persian | Should -BeFalse -Because $script:CannotShow
        }
    }
}

Describe 'Show-BsnHelpWindow' {
    It 'answers $false, with a warning that says why, and keeps the reason, where this session can show no window' {
        Mock -ModuleName 'Bsn.Core' -CommandName 'Get-BsnHelpWindowState' -MockWith { Get-BsnTestUnusable -Reason 'TEST: no window in this session.' }

        $outcome = Invoke-BsnTestShowWindow -Text 'NAME' -Title 'Test Help'

        $outcome.Result | Should -BeFalse
        @($outcome.Warnings).Count | Should -Be 1
        $outcome.Warnings[0] | Should -BeLike '*could not show the help in a window*TEST: no window in this session.*'
        Get-BsnTestFailure | Should -Be 'TEST: no window in this session.' -Because 'the cmdlet reports the reason of the one window this help could have had'
    }

    It 'answers $true once the window is on the screen, and the window holds the lines of the help' {
        if (-not $script:CanShow) { Set-ItResult -Skipped -Because $script:CannotShow }
        $before = Get-BsnTestOpenCount

        $outcome = Invoke-BsnTestShowWindow -Text ("NAME`n`n    Get-Command`n`n{0}`n" -f (Get-BsnTestPersian -Words 6)) -Title 'Test Help'

        $outcome.Result | Should -BeTrue -Because (Get-BsnTestFailure)
        @($outcome.Warnings).Count | Should -Be 0
        (Get-BsnTestOpenCount) | Should -Be ($before + 1)
        $type = Get-BsnTestWindowType
        $text = [string]$type::GetText()
        @($text -split "`n").Count | Should -Be 3 -Because 'a blank line separates and is not a line of the window'
        $text | Should -BeLike "*NAME*Get-Command*"
        Close-BsnTestWindows
        # Closing goes through the thread of the application: it is done a
        # moment later.
        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        while ($clock.Elapsed.TotalSeconds -lt 10 -and (Get-BsnTestOpenCount) -gt $before) { Start-Sleep -Milliseconds 50 }
        Get-BsnTestOpenCount | Should -Be $before
    }
}

Describe 'The help windows and the module' {
    It 'are closed when the module is removed' {
        if (-not $script:CanShow) { Set-ItResult -Skipped -Because $script:CannotShow }
        $type = Get-BsnTestWindowType
        $manifest = $script:ManifestPath
        $module = Import-Module -Name $manifest -Force -PassThru
        try {
            $null = & $module { Show-BsnHelpWindow -Text 'first window' -Title 'First Help' }
            $null = & $module { Show-BsnHelpWindow -Text 'second window' -Title 'Second Help' }
            [int]$type::OpenCount | Should -Be 2
        }
        finally {
            Remove-Module -Name $module.Name -Force
            # The session as this file found it: the module is back for the
            # tests after this one.
            $null = Import-Module -Name $manifest -Force
        }

        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        while ($clock.Elapsed.TotalSeconds -lt 10 -and [int]$type::OpenCount -gt 0) { Start-Sleep -Milliseconds 50 }
        [int]$type::OpenCount | Should -Be 0 -Because 'the OnRemove handler of the module closes them'
    }

    It 'are nothing to close where the assembly was never loaded, and that fails nothing' {
        $type = Get-BsnTestWindowType
        try {
            Write-BsnTestWindowType -Type $null
            { Close-BsnTestWindows } | Should -Not -Throw
        }
        finally {
            Write-BsnTestWindowType -Type $type
        }
    }
}

Describe 'The assembly of the window and the module' {
    It 'declares no RequiredModules: Bsn.Common is the window''s need alone, and the module has to import without it' {
        # A requirement in the manifest is a condition of importing at all,
        # and PowerShell does not find a required module that merely sits
        # next to the importing one: with one, Bsn.Core no longer imported
        # in a session that has no Bsn.Common 0.1.3 on its module path, a
        # restricted session importing a trusted copy included (measured,
        # on Windows PowerShell 5.1: "The required module 'Bsn.Common' is
        # not loaded"). Get-BsnHelpCommonModule looks for it instead.
        $manifest = Import-PowerShellDataFile -Path $script:ManifestPath
        $manifest.ContainsKey('RequiredModules') | Should -BeFalse -Because 'Get-BsnHelp alone needs no Bsn.Common, and the module must import wherever it did'
    }

    It 'loads the Bsn.Common next to the module, as the module''s own, where none is loaded' {
        if (-not $script:Core) { Set-ItResult -Skipped -Because 'Windows PowerShell 5.1 has no window of this module: the question is not asked there.' }
        if ($IsMacOS) { Set-ItResult -Skipped -Because 'macOS opens no window, and that answer comes before anything is looked for: no Bsn.Common is loaded there. The test after this one is that answer.' }

        # A fresh session with no Bsn.Common loaded, importing this module by
        # the path of its manifest, as a development checkout or a trusted
        # folder has it: Bsn.Common is the folder next to it. (The per-user
        # module folder of PowerShell is on the module path of every
        # session, so a machine with a gallery copy has that one at hand
        # too: hence "the copy next to the module", not "none on the path".)
        $outcome = Invoke-BsnTestChild -WorkDirectory $TestDrive -RunnerName 'sibling-common' -ManifestPath $script:ManifestPath

        $outcome.Error | Should -BeNullOrEmpty -Because $(if ($outcome.Loaded) { $outcome.Reason } else { $outcome.Error })
        $outcome.Loaded | Should -BeTrue
        $outcome.CommonSeenByModule | Should -Be (Join-Path -Path $script:SourceDirectory -ChildPath 'Bsn.Common') -Because 'the copy next to the module is the one at hand, not whatever a module path has'
        $outcome.CommonVersion | Should -Be (Get-Module -Name 'Bsn.Common').Version.ToString()
        $outcome.CommonInCaller | Should -Be 0 -Because 'a module imported from inside a module is that module''s own: the session of the caller is not given it'
        $outcome.Reason | Should -Not -BeLike '*Bsn.Common*' -Because 'nothing of Bsn.Common is what is wrong, whatever else the session lacks'
    }

    It 'looks for no Bsn.Common on macOS, where no window opens' {
        if (-not $script:Core) { Set-ItResult -Skipped -Because 'Windows PowerShell 5.1 has no window of this module: the question is not asked there.' }
        if (-not $IsMacOS) { Set-ItResult -Skipped -Because 'this is the answer of macOS alone; the tests around it are the answer of every other system.' }

        # Refused by choice, and needing nothing looked for to say so: not
        # even Bsn.Common, which the window needs for its other answers. A
        # user there is never sent to install a module no window can use.
        $outcome = Invoke-BsnTestChild -WorkDirectory $TestDrive -RunnerName 'macos-common' -ManifestPath $script:ManifestPath

        $outcome.Error | Should -BeNullOrEmpty -Because $(if ($outcome.Loaded) { $outcome.Reason } else { $outcome.Error })
        $outcome.Loaded | Should -BeTrue
        $outcome.Reason | Should -BeLike '*macOS*' -Because 'that is the one answer there, and it comes first'
        $outcome.CommonSeenByModule | Should -BeNullOrEmpty -Because 'nothing was looked for'
        $outcome.CommonInCaller | Should -Be 0
    }

    It 'uses the copy next to the module where the Bsn.Common of the session is older, and leaves that one alone' {
        if (-not $script:Core) { Set-ItResult -Skipped -Because 'Windows PowerShell 5.1 has no window of this module: the question is not asked there.' }
        if ($IsMacOS) { Set-ItResult -Skipped -Because 'macOS opens no window, and looks for no Bsn.Common.' }
        # An installed Bsn.Common older than 0.1.3. A machine without one skips.
        $older = @(Get-BsnTestOlderCommon)
        if ($older.Count -eq 0) { Set-ItResult -Skipped -Because 'no installed Bsn.Common older than 0.1.3 on this machine: the case needs one.' }

        # A session that has an older Bsn.Common loaded, as one gets from a
        # gallery module that needs it, and this module by the path of its
        # manifest: the newer copy is the folder next to it.
        $outcome = Invoke-BsnTestChild -WorkDirectory $TestDrive -RunnerName 'older-loaded' -ManifestPath $script:ManifestPath -LoadFirst $older[0].Path

        $outcome.Error | Should -BeNullOrEmpty -Because $(if ($outcome.Loaded) { $outcome.Reason } else { $outcome.Error })
        $outcome.Loaded | Should -BeTrue
        $outcome.CommonVersion | Should -Be (Get-Module -Name 'Bsn.Common').Version.ToString() -Because 'the newer copy next to the module is the one the window loads through'
        $outcome.CommonInCaller | Should -Be 1 -Because 'the copy the session loaded is the one the caller still has, and nothing was added to it'
        $outcome.CallerVersion | Should -Be $older[0].Version.ToString()
        $outcome.Reason | Should -Not -BeLike '*Bsn.Common*' -Because 'a Bsn.Common that is new enough is at hand, whatever else the session lacks'
    }

    It 'imports where only an older Bsn.Common is at hand, and the window says that it needs a newer one' {
        if (-not $script:Core) { Set-ItResult -Skipped -Because 'Windows PowerShell 5.1 has no window of this module: the question is not asked there.' }
        if ($IsMacOS) { Set-ItResult -Skipped -Because 'macOS opens no window, and looks for no Bsn.Common.' }
        # An installed Bsn.Common older than 0.1.3, whose loader of the
        # assemblies has no -RelativePath. A machine without one skips.
        $older = @(Get-BsnTestOlderCommon)
        if ($older.Count -eq 0) { Set-ItResult -Skipped -Because 'no installed Bsn.Common older than 0.1.3 on this machine: the case needs one.' }

        # A copy of this module with no Bsn.Common next to it, as the
        # gallery installs it, and a fresh session in which only that older
        # copy is to be found.
        $work = Join-Path -Path $TestDrive -ChildPath 'older'
        $manifestPath = Copy-BsnTestModule -Destination (Join-Path -Path $work -ChildPath 'alone/Bsn.Core')
        $outcome = Invoke-BsnTestChild -WorkDirectory $work -RunnerName 'older-common' -ManifestPath $manifestPath -ModulesOnPath @($older | ForEach-Object -Process { Split-Path -Parent -Path $_.Path })

        # The module imports - Get-BsnHelp alone does not need Bsn.Common -
        # and the window says what it needs, naming the copy at hand: the
        # session never gets as far as failing on a parameter of a loader.
        $outcome.Error | Should -BeNullOrEmpty -Because 'the module imports without a Bsn.Common that is new enough'
        $outcome.Loaded | Should -BeTrue
        $outcome.CommonInCaller | Should -Be 0 -Because 'nothing was added to the session of the caller'
        $outcome.CommonSeenByModule | Should -Be $older[0].ModuleBase -Because 'the older copy of the module path is what the module loaded, as its own'
        $outcome.Usable | Should -BeFalse
        $outcome.Reason | Should -BeLike '*needs Bsn.Common 0.1.3 or newer*is version 0.1.*Update-Module Bsn.Common*import Bsn.Core again*' -Because $(if ($outcome.Loaded) { $outcome.Reason } else { $outcome.Error })
    }
}

Describe 'The help window of Get-BsnHelp, end to end' {
    It 'opens for Persian help, shows it, searches in it, and goes when it is closed' {
        if (-not ($script:CanShow -and $script:OnWindows)) { Set-ItResult -Skipped -Because $(if (-not $script:OnWindows) { 'the real window is looked at through UI Automation, which exists on Windows only.' } else { $script:CannotShow }) }
        Add-BsnTestWindowAssembly
        $before = Get-BsnTestOpenCount
        $type = Get-BsnTestWindowType

        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        $null = Get-BsnHelp -Name 'about_Bsn.Core' -UICulture $script:Persian -ShowWindow
        $clock.Elapsed.TotalSeconds | Should -BeLessThan 20 -Because 'the command returns once the window is up'

        # A real top-level window of this process, with the title of the help.
        $window = Wait-BsnTestWindow -Name 'about_Bsn.Core Help'
        $window | Should -Not -BeNullOrEmpty -Because 'a window of this process opened on the screen'
        try {
            [int]$type::OpenCount | Should -Be ($before + 1)
            [bool]$type::IsOnScreen() | Should -BeTrue
            $text = [string]$type::GetText()
            [regex]::Matches($text, '[\u0600-\u06FF]').Count | Should -BeGreaterThan 100 -Because 'the window shows the Persian topic'
            $text | Should -BeLike '*about_Bsn.Core*' -Because 'and the name of the topic, which is English'

            # The document is selectable text: UI Automation reads it as a
            # document, and everything selected at once is the help.
            $document = $window.FindFirst([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::AutomationIdProperty, 'HelpDocument'))
            $document | Should -Not -BeNullOrEmpty -Because 'the document of the window is a flow document, which can be selected from'
            $automationText = [string]$document.GetCurrentPattern([System.Windows.Automation.TextPattern]::Pattern).DocumentRange.GetText(-1)
            [regex]::Matches($automationText, '[\u0600-\u06FF]').Count | Should -BeGreaterThan 100 -Because 'the text is there to be selected'
            ([string]$type::SelectAllText() -replace "`r`n", "`n").TrimEnd("`n") | Should -Be ([string]$type::GetText() -replace "`r`n", "`n") -Because 'everything selected at once is the text of the help, line for line'

            $count = [string]$type::Search('Get-BsnHelp')
            $count | Should -Match '^\d+ match\(es\)$' -Because 'the window says how many matches a search has'
            [int]([regex]::Match($count, '^\d+').Value) | Should -BeGreaterThan 0
            # And marks exactly them: every mark is the search, as it is written.
            @($type::GetMarks()).Count | Should -Be ([int]([regex]::Match($count, '^\d+').Value))
            @($type::GetMarks() | Where-Object -FilterScript { $_ -ine 'Get-BsnHelp' }).Count | Should -Be 0
            [string]$type::Search('nothing-of-this-at-all') | Should -Be '0 match(es)'
            @($type::GetMarks()).Count | Should -Be 0
        }
        finally {
            Close-BsnTestWindow -Window $window
        }

        $clock.Restart()
        while ($clock.Elapsed.TotalSeconds -lt 15 -and [int]$type::OpenCount -gt $before) { Start-Sleep -Milliseconds 50 }
        [int]$type::OpenCount | Should -Be $before -Because 'closing the window ends it'
    }

    It 'shows help that reads left to right in the window of this module too, where Get-Help has none' {
        if (-not ($script:CanShow -and $script:OnLinux)) { Set-ItResult -Skipped -Because $(if (-not $script:OnLinux) { 'Get-Help has a window of its own for such help on Windows.' } else { $script:CannotShow }) }
        $before = Get-BsnTestOpenCount
        $type = Get-BsnTestWindowType

        $null = Get-BsnHelp -Name 'about_Bsn.Core' -UICulture $script:English -ShowWindow

        [int]$type::OpenCount | Should -Be ($before + 1)
        $text = [string]$type::GetText()
        $text | Should -BeLike '*about_Bsn.Core*'
        [regex]::Matches($text, '[\u0600-\u06FF]').Count | Should -Be 0 -Because 'this is the English topic'
        Close-BsnTestWindows
        Get-BsnTestOpenCount | Should -Be $before
    }

    It 'closes with the console that ends with it open, and keeps the exit code' {
        if (-not $script:CanShow) { Set-ItResult -Skipped -Because $script:CannotShow }
        if (-not $script:Core) { Set-ItResult -Skipped -Because 'Windows PowerShell 5.1 has no window of this module.' }

        # The child opens the window and ends with it open, as a console does
        # that is closed: the window must not keep the process alive, and
        # nothing may end the process with an exception.
        $runner = Join-Path -Path $TestDrive -ChildPath 'ends-with-the-window.ps1'
        $source = @'
param([string]$ManifestPath)
$ErrorActionPreference = 'Stop'
$env:PSModulePath = (Split-Path -Parent -Path (Split-Path -Parent -Path $ManifestPath)) + [System.IO.Path]::PathSeparator + $env:PSModulePath
Import-Module -Name $ManifestPath -Force
$null = Get-BsnHelp -Name 'about_Bsn.Core' -UICulture 'fa-IR' -ShowWindow
Start-Sleep -Milliseconds 1500
exit 7
'@
        [System.IO.File]::WriteAllText($runner, $source, (New-Object System.Text.UTF8Encoding($true)))

        $startInfo = [System.Diagnostics.ProcessStartInfo]::new((Get-Process -Id $PID).Path)
        $startInfo.UseShellExecute = $false
        $startInfo.RedirectStandardOutput = $true
        $startInfo.RedirectStandardError = $true
        foreach ($argument in '-NoProfile', '-File', $runner, $script:ManifestPath) { $startInfo.ArgumentList.Add($argument) }
        $process = [System.Diagnostics.Process]::Start($startInfo)
        try {
            $output = $process.StandardOutput.ReadToEndAsync()
            $errors = $process.StandardError.ReadToEndAsync()
            $null = $process.WaitForExit(60000)
            $process.HasExited | Should -BeTrue -Because 'a console that ends closes the window with it: the process does not stay for the window'
            $process.ExitCode | Should -Be 7 -Because "the child's stderr: [$($errors.Result)] stdout: [$($output.Result)]"
        }
        finally {
            if (-not $process.HasExited) { $process.Kill() }
        }

        # A window is all that -ShowWindow answers, and the window is no
        # output: the child wrote nothing on either stream.
        $output.Result | Should -BeNullOrEmpty
        $errors.Result | Should -Not -Match 'Unhandled exception|not been properly handled|PipelineStoppedException'
        # On Linux, GTK would speak here (its layout warnings, or Mesa's)
        # if anything of the window talked on the console: it must not.
        $errors.Result | Should -Not -Match 'Gtk-|MESA|GLib-'
    }

    It 'is Get-Help''s own in Windows PowerShell 5.1, which has no window of this module' {
        if (-not $script:OnWindows) { Set-ItResult -Skipped -Because 'Windows PowerShell 5.1 exists only on Windows.' }
        if (-not $script:Core) { Set-ItResult -Skipped -Because 'this run is Windows PowerShell 5.1 itself: the state is tested above.' }
        $windowsPowerShell = Get-Command -Name 'powershell.exe' -CommandType 'Application' -ErrorAction 'SilentlyContinue'
        if (-not $windowsPowerShell) { Set-ItResult -Skipped -Because 'Windows PowerShell 5.1 was not found on PATH.' }

        # In that edition: the state of the window says no, names the
        # edition, and nothing of the assembly is loaded.
        $runner = Join-Path -Path $TestDrive -ChildPath 'windows-powershell-state.ps1'
        $resultPath = Join-Path -Path $TestDrive -ChildPath 'windows-powershell-state.json'
        $source = @'
param([string]$ManifestPath, [string]$ResultPath)
$ErrorActionPreference = 'Stop'
$result = [ordered]@{ Edition = $PSVersionTable.PSEdition; Version = $PSVersionTable.PSVersion.ToString() }
try {
    Import-Module -Name $ManifestPath -Force
    $module = Get-Module -Name 'Bsn.Core'
    $state = & $module { Get-BsnHelpWindowState }
    $result['Usable'] = $state.Usable
    $result['Reason'] = $state.Reason
    $result['AssemblyLoaded'] = ($null -ne (& $module { $script:HelpWindow }))
}
catch {
    $result['Error'] = ($_ | Out-String)
}
[System.IO.File]::WriteAllText($ResultPath, ($result | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
if ($result.Contains('Error')) { exit 1 }
exit 0
'@
        [System.IO.File]::WriteAllText($runner, $source, (New-Object System.Text.UTF8Encoding($true)))

        # A module path of this edition's own for the child: one started
        # from PowerShell 7 inherits the path of PowerShell 7, under which
        # Windows PowerShell does not find the functions of its own
        # Microsoft.PowerShell.Utility (see Get-BsnHelp.WindowsPowerShell.Tests.ps1).
        $originalModulePath = $env:PSModulePath
        try {
            $env:PSModulePath = $script:SourceDirectory + [System.IO.Path]::PathSeparator + [System.Environment]::GetEnvironmentVariable('PSModulePath', 'Machine')
            $startInfo = [System.Diagnostics.ProcessStartInfo]::new($windowsPowerShell.Source)
            $startInfo.UseShellExecute = $false
            $startInfo.RedirectStandardOutput = $true
            $startInfo.RedirectStandardError = $true
            foreach ($argument in '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $runner, $script:ManifestPath, $resultPath) { $startInfo.ArgumentList.Add($argument) }
            $process = [System.Diagnostics.Process]::Start($startInfo)
            $null = $process.StandardOutput.ReadToEndAsync()
            $null = $process.StandardError.ReadToEndAsync()
            $null = $process.WaitForExit(120000)
            if (-not $process.HasExited) { $process.Kill() }
        }
        finally {
            $env:PSModulePath = $originalModulePath
        }

        Test-Path -LiteralPath $resultPath -PathType Leaf | Should -BeTrue -Because 'Windows PowerShell 5.1 wrote a result'
        $outcome = Get-Content -LiteralPath $resultPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $outcome.Error | Should -BeNullOrEmpty
        $outcome.Edition | Should -Be 'Desktop'
        $outcome.Usable | Should -BeFalse
        $outcome.Reason | Should -BeLike '*Windows PowerShell 5.1*'
        $outcome.AssemblyLoaded | Should -BeFalse -Because 'the assembly needs .NET 10, and is not even tried there'
    }
}

Describe 'The session after this file' {
    It 'has the variables of the display as this file found them: set where they were set, and not set where they were not' {
        $after = Get-BsnTestDisplayEnvironment
        foreach ($name in 'GDK_BACKEND', 'DISPLAY', 'WAYLAND_DISPLAY') {
            $before = $script:DisplayBefore[$name]
            $now = $after[$name]
            $same = if ($null -eq $before) { $null -eq $now } else { [string]$now -ceq [string]$before }
            $same | Should -BeTrue -Because ('{0} was [{1}] and is [{2}]: a variable set to an empty value is not one that is not set. With GDK_BACKEND set to an empty value, every process that starts GTK ends with exit code 1, the child processes of these tests included.' -f $name, $before, $now)
        }
    }
}
