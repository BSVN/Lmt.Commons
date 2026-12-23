BeforeAll {
    $moduleRoot = Split-Path -Parent -Path $PSScriptRoot
    $script:ManifestPath = Join-Path -Path $moduleRoot -ChildPath 'Bsn.Core.psd1'
    $script:SourceDirectory = Split-Path -Parent -Path $moduleRoot
    $script:RepositoryRoot = Split-Path -Parent -Path $script:SourceDirectory
    Import-Module -Name (Join-Path -Path $script:SourceDirectory -ChildPath 'Bsn.Common/Bsn.Common.psd1') -Force -ErrorAction 'Stop'
    Import-Module -Name $script:ManifestPath -Force -ErrorAction 'Stop'
    $script:BsnWindows = & (Get-Module -Name 'Bsn.Common') { [BsnOperatingSystem]::Windows }

    # The session as this file found it: its culture and its functions go
    # back to that in AfterAll.
    $script:OriginalUICulture = [System.Threading.Thread]::CurrentThread.CurrentUICulture
    $script:English = [System.Globalization.CultureInfo]::GetCultureInfo('en-US')
    [System.Threading.Thread]::CurrentThread.CurrentUICulture = $script:English
    $script:Persian = [System.Globalization.CultureInfo]::GetCultureInfo('fa-IR')
    $script:Dutch = [System.Globalization.CultureInfo]::GetCultureInfo('nl-NL')
    $script:Core = $PSVersionTable.PSEdition -eq 'Core'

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

    # Private functions of the module, run in its scope and under its
    # strict mode; everything they need goes in through arguments, and a
    # script block takes them after param(): `$a, $b.IsPresent` after the
    # block would be one array, not two arguments.
    function Get-BsnTestWindowLine {
        param($HelpObject)
        return @(& (Get-Module -Name 'Bsn.Core') { param($help) Set-StrictMode -Version 'Latest'; Get-BsnHelpWindowLine -HelpObject $help } $HelpObject)
    }
    function Test-BsnTestRightToLeft {
        param([string]$Text, [switch]$AnyRightToLeftWord)
        return [bool](& (Get-Module -Name 'Bsn.Core') { param($text, $any) Set-StrictMode -Version 'Latest'; Test-BsnHelpTextRightToLeft -Text $text -AnyRightToLeftWord:$any } $Text $AnyRightToLeftWord.IsPresent)
    }
    function Get-BsnTestProse {
        param($HelpObject)
        return [string](& (Get-Module -Name 'Bsn.Core') { param($help) Set-StrictMode -Version 'Latest'; Get-BsnHelpProseText -HelpObject $help } $HelpObject)
    }
    function Get-BsnTestOpenWindow {
        return @(& (Get-Module -Name 'Bsn.Core') { $script:HelpWindows })
    }
    function Register-BsnTestOpenWindow {
        param($Window)
        & (Get-Module -Name 'Bsn.Core') { param($windows) $script:HelpWindows = $windows } @($Window)
    }
    function Invoke-BsnTestReleaseClosedWindow {
        & (Get-Module -Name 'Bsn.Core') { Remove-BsnClosedHelpWindows }
    }
    function Invoke-BsnTestDocument {
        # The document the window shows, made by the module's own script
        # block: the object, not a copy of its text. Only the object's
        # lines belong to the file they are written in.
        param($Rows, [string]$Search)
        return & (Get-Module -Name 'Bsn.Core') { param($rows, $search) & $script:BsnHelpWindowDocumentScript $rows $search } $Rows $Search
    }
    function Get-BsnTestWindowScript {
        return & (Get-Module -Name 'Bsn.Core') { $script:BsnHelpWindowScript }
    }
    function Write-BsnTestWindowScript {
        param($ScriptBlock)
        & (Get-Module -Name 'Bsn.Core') { param($scriptBlock) $script:BsnHelpWindowScript = $scriptBlock } $ScriptBlock
    }
    function Invoke-BsnTestShowWindow {
        # Show-BsnHelpWindow in the scope of the module, with its warnings
        # caught, and what it left behind: what the cmdlet gets from it.
        param($Line, [string]$Title)
        return & (Get-Module -Name 'Bsn.Core') {
            param($line, $title)
            $warnings = @()
            $result = Show-BsnHelpWindow -Line $line -Title $title -WarningVariable 'warnings' -WarningAction 'SilentlyContinue'
            [pscustomobject]@{
                Result   = $result
                Warnings = @($warnings | ForEach-Object -Process { $_.Message })
                Left     = @($script:HelpWindows).Count
            }
        } $Line $Title
    }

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

    # The windows of this process, through UI Automation. These functions
    # are defined here and called on Windows only: their bodies name types
    # that exist on Windows only, and a test body that named them could
    # not even start elsewhere.
    function Add-BsnTestWindowAssembly {
        Add-Type -AssemblyName 'UIAutomationTypes', 'UIAutomationClient'
    }
    function Get-BsnTestWindow {
        $condition = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::ProcessIdProperty, $PID)
        foreach ($element in [System.Windows.Automation.AutomationElement]::RootElement.FindAll([System.Windows.Automation.TreeScope]::Children, $condition)) {
            $element
        }
    }
    function Get-BsnTestWindowHandle {
        return @(Get-BsnTestWindow | ForEach-Object -Process { $_.Current.NativeWindowHandle })
    }
    function Wait-BsnTestWindow {
        param([int[]]$Before, [int]$Seconds = 15)
        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        while ($clock.Elapsed.TotalSeconds -lt $Seconds) {
            $window = @(Get-BsnTestWindow | Where-Object -FilterScript { $Before -notcontains $_.Current.NativeWindowHandle }) | Select-Object -First 1
            if ($window) { return $window }
            Start-Sleep -Milliseconds 100
        }
        return $null
    }
    function Get-BsnTestWindowElement {
        param($Window, [string]$AutomationId)
        return $Window.FindFirst([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::AutomationIdProperty, $AutomationId))
    }
    function Get-BsnTestWindowText {
        param($Window)
        $document = Get-BsnTestWindowElement -Window $Window -AutomationId 'Viewer'
        if (-not $document) { return [string]::Empty }
        return [string]$document.GetCurrentPattern([System.Windows.Automation.TextPattern]::Pattern).DocumentRange.GetText(-1)
    }
    function Invoke-BsnTestWindowSearch {
        param($Window, [string]$Text)
        (Get-BsnTestWindowElement -Window $Window -AutomationId 'SearchBox').GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($Text)
    }
    function Get-BsnTestWindowMatchCount {
        param($Window)
        return [string](Get-BsnTestWindowElement -Window $Window -AutomationId 'MatchCount').Current.Name
    }
    function Close-BsnTestWindow {
        param($Window)
        $Window.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close()
    }
    function Wait-BsnTestWindowClosed {
        param([int]$Seconds = 20)
        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        while ($clock.Elapsed.TotalSeconds -lt $Seconds) {
            if (@(Get-BsnTestOpenWindow | Where-Object -FilterScript { -not $_.Task.IsCompleted }).Count -eq 0) { return $true }
            Start-Sleep -Milliseconds 100
        }
        return $false
    }
}

AfterAll {
    [System.Threading.Thread]::CurrentThread.CurrentUICulture = $script:OriginalUICulture
    Remove-Item -Path 'function:Get-BsnShowWindowTestSessionOnly' -ErrorAction 'SilentlyContinue'
    Remove-Item -Path 'function:Microsoft.PowerShell.Core\Get-Help' -ErrorAction 'SilentlyContinue'
    # A window a test left open is closed, and what the closed ones left
    # behind is released: the session is as this file found it.
    if ((Get-BsnOperatingSystem) -eq $script:BsnWindows) {
        try {
            Add-BsnTestWindowAssembly
            foreach ($window in @(Get-BsnTestWindow | Where-Object -FilterScript { $_.Current.Name -like '* Help' })) {
                Close-BsnTestWindow -Window $window
            }
            $null = Wait-BsnTestWindowClosed -Seconds 10
        }
        catch {
            Write-Warning -Message ("A help window of a test could not be closed: {0}" -f $_.Exception.Message)
        }
    }
    Invoke-BsnTestReleaseClosedWindow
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

    It 'is refused, and says why, where Get-Help has no -ShowWindow' {
        # Get-Help has -ShowWindow on Windows only. On every platform the
        # native command can be made to answer that it has none.
        Mock -ModuleName 'Bsn.Core' -CommandName Get-Command -ParameterFilter { $Name -eq 'Microsoft.PowerShell.Core\Get-Help' } -MockWith { Get-BsnTestNativeHelpCommand }
        Mock -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -MockWith { }
        Mock -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -MockWith { $true }

        { Get-BsnHelp -Name 'Get-Command' -ShowWindow } | Should -Throw -ErrorId 'BsnHelpShowWindowNotAvailable*' -ExpectedMessage '*Get-Help has no -ShowWindow here*Windows only*'
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -Times 0 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -Times 0 -Exactly
    }
}

Describe 'Get-BsnHelp -ShowWindow without -UICulture' {
    AfterEach {
        # A test may have given the session a right-to-left culture.
        [System.Threading.Thread]::CurrentThread.CurrentUICulture = $script:English
    }

    BeforeEach {
        # Get-Help with -ShowWindow, and the function that opens a window of
        # this module, are replaced inside the module: no window opens in
        # these tests. The native Get-Help is made to have -ShowWindow, as
        # it has on Windows, wherever these tests run.
        Mock -ModuleName 'Bsn.Core' -CommandName Get-Command -ParameterFilter { $Name -eq 'Microsoft.PowerShell.Core\Get-Help' } -MockWith { Get-BsnTestNativeHelpCommand -WithShowWindow }
        Mock -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -MockWith { }
        Mock -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -MockWith { $true }
    }

    It 'is forwarded to Get-Help as it was given, and nothing else happens' {
        $null = Get-BsnHelp -Name 'Get-Command' -ShowWindow

        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -ParameterFilter { $ShowWindow -eq $true -and $Name -eq 'Get-Command' } -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -Times 0 -Exactly
        @(Get-BsnHelp -Name 'Get-Command' -ShowWindow).Count | Should -Be 0 -Because 'a window is all that -ShowWindow answers, as for Get-Help'
    }

    It 'opens the window of this module in a session whose culture reads right to left, for help that reads right to left' {
        [System.Threading.Thread]::CurrentThread.CurrentUICulture = $script:Persian
        Mock -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -MockWith { Get-BsnTestHelp -Synopsis (Get-BsnTestPersian -Words 4) }

        $null = Get-BsnHelp -Name 'Get-Command' -ShowWindow

        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -ParameterFilter { $Title -eq 'Get-Command Help' } -Times 1 -Exactly
        # The help is looked up once, quietly and complete, for the lines of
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

    It 'leaves the window to Get-Help when the module runs in a restricted language mode' {
        # A window of this module needs a runspace and WPF. Get-Help itself
        # opens its window whatever the module may do.
        [System.Threading.Thread]::CurrentThread.CurrentUICulture = $script:Persian
        Mock -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -MockWith { Get-BsnTestHelp -Synopsis (Get-BsnTestPersian -Words 4) }
        $bsnCoreModule = Get-Module -Name 'Bsn.Core'
        $originalLanguageMode = & $bsnCoreModule { $script:LanguageMode }
        try {
            & $bsnCoreModule { param($mode) $script:LanguageMode = $mode } 'ConstrainedLanguage'

            $null = Get-BsnHelp -Name 'Get-Command' -ShowWindow

            Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -Times 0 -Exactly
            Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -ParameterFilter { $ShowWindow -eq $true } -Times 1 -Exactly
        }
        finally {
            & $bsnCoreModule { param($mode) $script:LanguageMode = $mode } $originalLanguageMode
        }
    }
}

Describe 'Get-BsnHelp -ShowWindow with -UICulture' {
    BeforeEach {
        Mock -ModuleName 'Bsn.Core' -CommandName Get-Command -ParameterFilter { $Name -eq 'Microsoft.PowerShell.Core\Get-Help' } -MockWith { Get-BsnTestNativeHelpCommand -WithShowWindow }
        Mock -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -MockWith { }
        Mock -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -MockWith { $true }
        # The help session has the help, and it reads left to right.
        Mock -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -MockWith { Get-BsnTestHelp -Synopsis 'EN-US SYNOPSIS of help that fell back to English.' }
    }

    It 'asks the help session whether it has the help, with the ordinary lookup and without -ShowWindow' {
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

    It 'has the help session open the window of Get-Help for help that reads left to right, on PowerShell 7' {
        if (-not $script:Core) { Set-ItResult -Skipped -Because 'on Windows PowerShell 5.1 the engine opens no window from the help session.' }

        $null = Get-BsnHelp -Name 'Get-Command' -UICulture $script:Dutch -ShowWindow

        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -ParameterFilter { $Arguments['ShowWindow'] -eq $true } -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -ParameterFilter { -not $Arguments.ContainsKey('ShowWindow') } -Times 1 -Exactly
    }

    It 'leaves the window to Get-Help itself, without the culture, for help that reads left to right, on Windows PowerShell 5.1' {
        if ($script:Core) { Set-ItResult -Skipped -Because 'on PowerShell 7 the help session can open the window of Get-Help in the culture asked for.' }

        $null = Get-BsnHelp -Name 'Get-Command' -UICulture $script:Dutch -ShowWindow

        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -ParameterFilter { $ShowWindow -eq $true } -Times 1 -Exactly
    }

    It 'opens the window of this module for help that reads right to left' {
        Mock -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -MockWith { Get-BsnTestHelp -Synopsis (Get-BsnTestPersian -Words 4) }

        $null = Get-BsnHelp -Name 'Get-Command' -UICulture $script:Persian -ShowWindow

        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -ParameterFilter { $Title -eq 'Get-Command Help' } -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -ParameterFilter { $Arguments['Full'] -eq $true -and -not $Arguments.ContainsKey('ShowWindow') } -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -Times 0 -Exactly
    }

    It 'looks a name only this session knows up in this session, and leaves its window to Get-Help' {
        Mock -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -MockWith { }
        Mock -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -MockWith { Get-BsnTestHelp -Synopsis 'EN-US SESSION-ONLY SYNOPSIS of a function only this session knows.' }

        $null = Get-BsnHelp -Name 'Get-BsnShowWindowTestSessionOnly' -UICulture $script:Persian -ShowWindow

        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Microsoft.PowerShell.Core\Get-Help' -ParameterFilter { $ShowWindow -eq $true -and $Name -eq 'Get-BsnShowWindowTestSessionOnly' } -Times 1 -Exactly
        Assert-MockCalled -ModuleName 'Bsn.Core' -CommandName 'Show-BsnHelpWindow' -Times 0 -Exactly
    }

    It 'leaves the window to Get-Help when the window of this module could not be opened, and does not try twice' {
        Mock -ModuleName 'Bsn.Core' -CommandName 'Invoke-BsnHelpLookup' -MockWith { Get-BsnTestHelp -Synopsis (Get-BsnTestPersian -Words 4) }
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

Describe 'What reads right to left' {
    It 'is a text with more words of a right-to-left script than Latin words: by words, not by letters' {
        # One identifier carries many letters: by letters the Latin side
        # would win here, by words the Persian side does.
        $prose = '{0} {1}' -f (Get-BsnTestPersian -Words 3), 'Show-InteractiveTranscript'
        Test-BsnTestRightToLeft -Text $prose | Should -BeTrue
        Test-BsnTestRightToLeft -Text 'EN-US SYNOPSIS of help that fell back to English.' | Should -BeFalse
        Test-BsnTestRightToLeft -Text ('{0} Get-ChildItem Suspend-Computer Restart-Computer' -f (Get-BsnTestPersian -Words 1)) | Should -BeFalse
    }

    It 'is, with any word of such a script, a line: a parameter under its Persian description is one, a Latin-only line is not' {
        Test-BsnTestRightToLeft -Text ('Required? {0}' -f (Get-BsnTestPersian -Words 1)) -AnyRightToLeftWord | Should -BeTrue
        Test-BsnTestRightToLeft -Text '        Required?                    false' -AnyRightToLeftWord | Should -BeFalse
        Test-BsnTestRightToLeft -Text '' -AnyRightToLeftWord | Should -BeFalse
        Test-BsnTestRightToLeft -Text $null | Should -BeFalse
    }

    It 'is decided on the prose of the help: its synopsis, and its description where it has one' {
        $persianTopic = Get-BsnHelp -Name 'about_Bsn.Core' -UICulture $script:Persian | Select-Object -First 1
        Test-BsnTestRightToLeft -Text (Get-BsnTestProse -HelpObject $persianTopic) | Should -BeTrue -Because 'an about topic comes as an object whose synopsis is its short description'

        $englishTopic = Get-BsnHelp -Name 'about_Bsn.Core' -UICulture $script:Dutch | Select-Object -First 1
        Test-BsnTestRightToLeft -Text (Get-BsnTestProse -HelpObject $englishTopic) | Should -BeFalse -Because 'Dutch help does not exist: the topic fell back to English'

        # Command help carries its description as objects with a Text each.
        $commandHelp = Get-BsnHelp -Name 'Get-BsnHelp' | Select-Object -First 1
        $prose = Get-BsnTestProse -HelpObject $commandHelp
        $prose | Should -BeLike ('*{0}*' -f $commandHelp.Synopsis.Trim())
        $firstParagraph = (@($commandHelp.description)[0].Text -split '\r?\n' | Where-Object { $_.Trim() })[0]
        $prose | Should -BeLike ('*{0}*' -f $firstParagraph.Trim())
        (Get-BsnTestProse -HelpObject ([pscustomobject]@{ Name = 'nothing' })) | Should -Be ''
    }
}

Describe 'The lines of the help window' {
    BeforeAll {
        $script:PersianTopic = @(Get-BsnHelp -Name 'about_Bsn.Core' -UICulture $script:Persian -Full)
        $script:PersianLines = @(Get-BsnTestWindowLine -HelpObject $script:PersianTopic)
        $script:TopicFile = @([System.IO.File]::ReadAllLines((Join-Path -Path $script:RepositoryRoot -ChildPath 'src/Bsn.Core/fa-IR/about_Bsn.Core.help.txt'), [System.Text.Encoding]::UTF8))
        $script:EnglishLines = @(Get-BsnTestWindowLine -HelpObject @(Get-BsnHelp -Name 'Get-BsnHelp' -Full))
    }

    It 'answer three strings per line: the kind, whether it reads right to left, and the text, never blank' {
        $script:PersianLines.Count | Should -BeGreaterThan 10
        foreach ($line in $script:PersianLines) {
            @($line).Count | Should -Be 3 -Because 'the kind, the direction and the text'
            @('Header', 'Code', 'Text') | Should -Contain $line[0]
            @('0', '1') | Should -Contain $line[1]
            $line[2].Trim() | Should -Not -BeNullOrEmpty -Because 'a blank line is spacing, not a line'
            # A line reads right to left when it holds a word of a
            # right-to-left script: the rule of the window, line by line.
            $line[1] | Should -Be $(if (Test-BsnTestRightToLeft -Text $line[2] -AnyRightToLeftWord) { '1' } else { '0' }) -Because ('the line {0}' -f ($line[2].Substring(0, [Math]::Min(40, $line[2].Length)) -replace '[\u0600-\u06FF]', 'A'))
        }
    }

    It 'tell a header by its lack of indentation, and lay it out by its own text' {
        # The Persian about topic names its sections in Persian: they are
        # headers, and each reads as its text does.
        $headers = @($script:PersianLines | Where-Object -FilterScript { $_[0] -eq 'Header' })
        $headers.Count | Should -BeGreaterThan 2
        foreach ($header in $headers) {
            ($script:TopicFile | ForEach-Object -Process { $_.TrimEnd() }) | Should -Contain $header[2] -Because 'a header is a line of the file that is not indented'
        }
        @($headers | Where-Object -FilterScript { $_[1] -eq '1' }).Count | Should -Be $headers.Count -Because 'every section of this topic is named in Persian'

        # The name of the topic, under the first header, is English: every
        # row that carries it alone stays left to right. (A session that
        # has a second copy of the module, a gallery copy for example on
        # Windows PowerShell 5.1, gets the topic twice, as Get-Help does.)
        $name = @($script:PersianLines | Where-Object -FilterScript { $_[2].Trim() -eq 'about_Bsn.Core' })
        @($name).Count | Should -BeGreaterOrEqual 1
        foreach ($row in $name) {
            $row[0] | Should -Be 'Text'
            $row[1] | Should -Be '0'
        }
    }

    It 'keep a line of English only to the left, a URL for example' {
        $url = @($script:PersianLines | Where-Object -FilterScript { $_[2].TrimStart() -match '^\(https://github\.com/PowerShell/PowerShell/issues/' })
        @($url).Count | Should -BeGreaterOrEqual 1 -Because 'the topic names the request for -UICulture on GitHub, on a line of its own'
        foreach ($row in $url) {
            $row[0] | Should -Be 'Text'
            $row[1] | Should -Be '0'
        }
    }

    It 'join the lines of one Persian paragraph, so that the window wraps it as one' {
        # The topic is wrapped at eighty columns in its file: a paragraph is
        # several lines there, and one line in the window, its pieces joined
        # with single spaces. A blank line ends a paragraph, and so does a
        # line without a Persian word. The paragraphs are read from the same
        # text the window reads, the console rendering of the help.
        $rendered = @(($script:PersianTopic | Out-String -Width 1000) -split '\r?\n')
        $script:Joined = 0
        $paragraph = New-Object System.Collections.Generic.List[string]
        $flush = {
            if ($paragraph.Count -ge 2) {
                $expected = (@($paragraph | ForEach-Object -Process { $_.Trim() }) -join ' ')
                @($script:PersianLines | Where-Object -FilterScript { $_[2] -ceq $expected }).Count | Should -BeGreaterOrEqual 1 -Because ('the lines of the rendering are one line of the window: {0}' -f ($expected.Substring(0, 40) -replace '[\u0600-\u06FF]', 'A'))
                $script:Joined++
            }
            $paragraph.Clear()
        }
        foreach ($line in $rendered) {
            if ([string]::IsNullOrWhiteSpace($line) -or $line -notmatch '^\s' -or -not (Test-BsnTestRightToLeft -Text $line -AnyRightToLeftWord)) {
                & $flush
                continue
            }
            $paragraph.Add($line.TrimEnd())
        }
        & $flush
        $script:Joined | Should -BeGreaterThan 3 -Because 'the topic has more than one paragraph wrapped in its file'
        # And no line of a joined paragraph is a line of the window by itself.
        $script:PersianLines.Count | Should -BeLessThan @($rendered | Where-Object { $_.Trim() }).Count
    }

    It 'take the prompt lines of examples and the metadata of parameters as code, for a monospace font' {
        # The prompt of an example is "PS > command" on PowerShell 7 and
        # "PS C:\>command" on Windows PowerShell 5.1.
        $code = @($script:EnglishLines | Where-Object -FilterScript { $_[0] -eq 'Code' })
        @($code | Where-Object -FilterScript { $_[2] -match '^\s*Required\?\s+(true|false)$' }).Count | Should -BeGreaterThan 3 -Because 'the metadata of every parameter'
        @($code | Where-Object -FilterScript { $_[2] -match '^\s*(PS >|PS C:\\>)' }).Count | Should -BeGreaterThan 5 -Because 'the examples of the command'
        @($code | Where-Object -FilterScript { $_[1] -eq '1' }).Count | Should -Be 0 -Because 'code is not laid out right to left'
        @($script:EnglishLines | Where-Object -FilterScript { $_[0] -eq 'Header' -and $_[2] -eq 'SYNOPSIS' }).Count | Should -Be 1
        @($script:EnglishLines | Where-Object -FilterScript { $_[2] -match '-ShowWindow\b' }).Count | Should -BeGreaterThan 0 -Because 'the syntax of the command names the parameter'
        @($script:EnglishLines | Where-Object -FilterScript { $_[1] -eq '1' }).Count | Should -Be 0 -Because 'English help has no line that reads right to left'
    }
}

Describe 'The document of the help window' {
    BeforeAll {
        # The script that makes the document needs WPF, which exists on
        # Windows only.
        if ((Get-BsnOperatingSystem) -eq $script:BsnWindows) {
            Add-Type -AssemblyName 'PresentationFramework'
        }
        $script:PersianWords = Get-BsnTestPersian -Words 3
        $script:SkipWithoutWpf = 'WPF exists on Windows only.'
    }

    It 'lays every line out by its own text: right to left, or left to right as a header, as code, or as text' {
        if ((Get-BsnOperatingSystem) -ne $script:BsnWindows) { Set-ItResult -Skipped -Because $script:SkipWithoutWpf }
        $rows = @(
            [string[]]@('Header', '0', 'SYNOPSIS'),
            [string[]]@('Text', '1', $script:PersianWords),
            [string[]]@('Code', '0', '    PS C:\> Get-Command'),
            [string[]]@('Text', '0', 'about_Bsn.Core')
        )

        $document = Invoke-BsnTestDocument -Rows $rows -Search ''
        $paragraphs = @($document.Blocks)

        $paragraphs.Count | Should -Be 4
        @($paragraphs | ForEach-Object -Process { $_.FlowDirection.ToString() }) | Should -Be @('LeftToRight', 'RightToLeft', 'LeftToRight', 'LeftToRight')
        @($paragraphs | ForEach-Object -Process { $_.FontWeight.ToString() }) | Should -Be @('Bold', 'Normal', 'Normal', 'Normal')
        @($paragraphs | ForEach-Object -Process { $_.FontFamily.Source }) | Should -Be @('Segoe UI', 'Segoe UI', 'Consolas', 'Segoe UI')
        @($paragraphs | ForEach-Object -Process { (@($_.Inlines | ForEach-Object -Process { $_.Text }) -join '') }) | Should -Be @('SYNOPSIS', $script:PersianWords, '    PS C:\> Get-Command', 'about_Bsn.Core')
    }

    It 'keeps a line whole without a search, and marks the matches of a search in it' {
        if ((Get-BsnOperatingSystem) -ne $script:BsnWindows) { Set-ItResult -Skipped -Because $script:SkipWithoutWpf }
        $text = 'Get-BsnHelp calls Get-Help; GET-HELP is native.'
        # The unary comma keeps the row one array: @(array) would flatten it.
        $rows = , ([string[]]@('Text', '0', $text))

        $whole = Invoke-BsnTestDocument -Rows $rows -Search ''
        @(@($whole.Blocks)[0].Inlines).Count | Should -Be 1 -Because 'without a search the line is one run, not one run per character'
        $whole.Tag | Should -Be 0

        $marked = Invoke-BsnTestDocument -Rows $rows -Search 'Get-Help'
        $runs = @(@($marked.Blocks)[0].Inlines)
        @($runs | ForEach-Object -Process { $_.Text }) | Should -Be @('Get-BsnHelp calls ', 'Get-Help', '; ', 'GET-HELP', ' is native.') -Because 'the text between and around the matches, case ignored'
        $runs[0].Background | Should -BeNullOrEmpty
        $runs[1].Background | Should -Not -BeNullOrEmpty -Because 'a match is marked'
        $runs[2].Background | Should -BeNullOrEmpty
        $runs[3].Background.ToString() | Should -Be $runs[1].Background.ToString()
        $marked.Tag | Should -Be 2

        # A search that matches nothing changes nothing but the count.
        $none = Invoke-BsnTestDocument -Rows $rows -Search 'nothing-of-this'
        @(@($none.Blocks)[0].Inlines).Count | Should -Be 1
        $none.Tag | Should -Be 0
    }
}

Describe 'What the help windows leave behind' {
    It 'is released for a closed window and kept for an open one' {
        # Real objects of the kinds the module keeps for a window: a task
        # that says whether the window is closed, a pipeline and a runspace.
        $closed = [pscustomobject]@{
            Thread     = $null
            Task       = [System.Threading.Tasks.Task]::FromResult(0)
            PowerShell = [System.Management.Automation.PowerShell]::Create()
            Runspace   = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace()
        }
        $open = [pscustomobject]@{
            Thread     = $null
            Task       = [System.Threading.Tasks.Task]::Delay([TimeSpan]::FromDays(1))
            PowerShell = [System.Management.Automation.PowerShell]::Create()
            Runspace   = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace()
        }
        $closed.Runspace.Open()
        $open.Runspace.Open()
        Register-BsnTestOpenWindow -Window @($closed, $open)
        try {
            Invoke-BsnTestReleaseClosedWindow

            $kept = @(Get-BsnTestOpenWindow)
            $kept.Count | Should -Be 1 -Because 'the open window is still watched'
            [object]::ReferenceEquals($kept[0], $open) | Should -BeTrue
            $closed.Runspace.RunspaceStateInfo.State.ToString() | Should -Be 'Closed' -Because 'the runspace of the closed window is released'
            $open.Runspace.RunspaceStateInfo.State.ToString() | Should -Be 'Opened' -Because 'the runspace of the open window is not'
        }
        finally {
            $open.PowerShell.Dispose()
            $open.Runspace.Dispose()
            Register-BsnTestOpenWindow -Window @()
        }
    }
}

Describe 'The window of this module, when it cannot be shown' {
    # The window's script is replaced in the scope of the module by one
    # that needs no window: these run wherever the module runs. The real
    # script is put back after each test.
    BeforeEach {
        $script:RealWindowScript = Get-BsnTestWindowScript
    }
    AfterEach {
        Write-BsnTestWindowScript -ScriptBlock $script:RealWindowScript
    }

    It 'answers false, with a warning that says why, when the script of the window gives up, and leaves nothing behind' {
        Write-BsnTestWindowScript -ScriptBlock {
            # Only the third argument is needed here: the event the script
            # sets when it gives up ($Shown of the real script).
            Write-Error -Message 'the window is not wanted here' -ErrorAction 'Continue'
            $args[2].Set()
        }

        $outcome = Invoke-BsnTestShowWindow -Line (, ([string[]]@('Text', '0', 'a line'))) -Title 'a line Help'

        $outcome.Result | Should -BeFalse -Because 'the cmdlet leaves the window to Get-Help then'
        @($outcome.Warnings).Count | Should -Be 1
        $outcome.Warnings[0] | Should -BeLike '*could not open a window*the window is not wanted here*' -Because 'the warning carries what the script said'
        $outcome.Left | Should -Be 0 -Because 'the runspace and the pipeline of the failed window are released'
    }

    It 'throws, and registers nothing, when the script of the window is missing' {
        Write-BsnTestWindowScript -ScriptBlock $null

        { Invoke-BsnTestShowWindow -Line (, ([string[]]@('Text', '0', 'a line'))) -Title 'a line Help' } | Should -Throw
        @(Get-BsnTestOpenWindow).Count | Should -Be 0
    }
}

Describe 'The help window of Get-BsnHelp, end to end' {
    It 'opens for Persian help, shows it, searches in it, and goes when it is closed' {
        if ((Get-BsnOperatingSystem) -ne $script:BsnWindows) { Set-ItResult -Skipped -Because 'Get-Help has -ShowWindow on Windows only.' }
        Add-BsnTestWindowAssembly
        $before = Get-BsnTestWindowHandle

        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        $null = Get-BsnHelp -Name 'about_Bsn.Core' -UICulture $script:Persian -ShowWindow
        $clock.Elapsed.TotalSeconds | Should -BeLessThan 15 -Because 'the command returns once the window is up'

        $window = Wait-BsnTestWindow -Before $before
        $window | Should -Not -BeNullOrEmpty -Because 'a window of this process opened'
        try {
            $window.Current.Name | Should -Be 'about_Bsn.Core Help'
            Start-Sleep -Milliseconds 500
            $text = Get-BsnTestWindowText -Window $window
            [regex]::Matches($text, '[\u0600-\u06FF]').Count | Should -BeGreaterThan 100 -Because 'the window shows the Persian topic'
            $text | Should -BeLike '*about_Bsn.Core*' -Because 'and the name of the topic, which is English'

            Invoke-BsnTestWindowSearch -Window $window -Text 'Get-BsnHelp'
            Start-Sleep -Milliseconds 800
            $count = Get-BsnTestWindowMatchCount -Window $window
            $count | Should -Match '^\d+ match\(es\)$' -Because 'the window says how many matches a search has'
            [int]([regex]::Match($count, '^\d+').Value) | Should -BeGreaterThan 0

            @(Get-BsnTestOpenWindow).Count | Should -Be 1 -Because 'the module keeps the thread, the pipeline and the runspace of the window while it is open'
        }
        finally {
            Close-BsnTestWindow -Window $window
        }

        Wait-BsnTestWindowClosed | Should -BeTrue -Because 'closing the window ends the pipeline on its thread'
        Invoke-BsnTestReleaseClosedWindow
        @(Get-BsnTestOpenWindow).Count | Should -Be 0 -Because 'what the closed window left behind is released'
    }

    It 'closes with the console that ends with it open, and keeps the exit code' {
        if ((Get-BsnOperatingSystem) -ne $script:BsnWindows) { Set-ItResult -Skipped -Because 'Get-Help has -ShowWindow on Windows only.' }
        if (-not $script:Core) { Set-ItResult -Skipped -Because 'it is run by the PowerShell 7 test run, for itself.' }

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
        $outFile = Join-Path -Path $TestDrive -ChildPath 'console.out.txt'
        $errFile = Join-Path -Path $TestDrive -ChildPath 'console.err.txt'
        $process = Start-Process -FilePath (Get-Process -Id $PID).Path -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $runner), ('"{0}"' -f $script:ManifestPath)) -WindowStyle 'Hidden' -RedirectStandardOutput $outFile -RedirectStandardError $errFile -PassThru
        try {
            $null = $process.WaitForExit(60000)
            $process.HasExited | Should -BeTrue -Because 'a console that ends closes the window with it: the process does not stay for the window'
            $process.ExitCode | Should -Be 7
        }
        finally {
            if (-not $process.HasExited) { $process.Kill() }
        }
        $errors = [string](Get-Content -LiteralPath $errFile -Raw)
        $errors | Should -Not -Match 'Unhandled exception|not been properly handled|PipelineStoppedException'
    }

    It 'opens for Persian help in Windows PowerShell 5.1 as well' {
        if ((Get-BsnOperatingSystem) -ne $script:BsnWindows) { Set-ItResult -Skipped -Because 'Windows PowerShell 5.1 exists only on Windows.' }
        if (-not $script:Core) { Set-ItResult -Skipped -Because 'this run is Windows PowerShell 5.1 itself: the window was opened in the process above.' }
        $windowsPowerShell = Get-Command -Name 'powershell.exe' -CommandType 'Application' -ErrorAction 'SilentlyContinue'
        if (-not $windowsPowerShell) { Set-ItResult -Skipped -Because 'Windows PowerShell 5.1 was not found on PATH.' }

        $runner = Join-Path -Path $TestDrive -ChildPath 'windows-powershell-window.ps1'
        $resultPath = Join-Path -Path $TestDrive -ChildPath 'windows-powershell-window.json'
        $source = @'
param([string]$ManifestPath, [string]$ResultPath)
$ErrorActionPreference = 'Stop'
$result = [ordered]@{ Edition = $PSVersionTable.PSEdition; Version = $PSVersionTable.PSVersion.ToString() }
try {
    Import-Module -Name $ManifestPath -Force
    Add-Type -AssemblyName 'UIAutomationTypes', 'UIAutomationClient'
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $null = Get-BsnHelp -Name 'about_Bsn.Core' -UICulture 'fa-IR' -ShowWindow
    $result['ReturnedAfterSeconds'] = [math]::Round($clock.Elapsed.TotalSeconds, 2)
    $condition = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::ProcessIdProperty, $PID)
    $window = $null
    while ($clock.Elapsed.TotalSeconds -lt 20 -and -not $window) {
        $window = @([System.Windows.Automation.AutomationElement]::RootElement.FindAll([System.Windows.Automation.TreeScope]::Children, $condition)) | Select-Object -First 1
        if (-not $window) { Start-Sleep -Milliseconds 100 }
    }
    $result['Window'] = ($null -ne $window)
    if ($window) {
        $result['Name'] = $window.Current.Name
        $document = $window.FindFirst([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::AutomationIdProperty, 'Viewer'))
        $text = $document.GetCurrentPattern([System.Windows.Automation.TextPattern]::Pattern).DocumentRange.GetText(-1)
        $result['PersianLetters'] = [regex]::Matches($text, '[\u0600-\u06FF]').Count
        $window.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close()
    }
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
        # with Start-Process inherits the path of PowerShell 7, under which
        # Windows PowerShell does not find the functions of its own
        # Microsoft.PowerShell.Utility (see Get-BsnHelp.WindowsPowerShell.Tests.ps1).
        $originalModulePath = $env:PSModulePath
        try {
            $env:PSModulePath = $script:SourceDirectory + [System.IO.Path]::PathSeparator + [System.Environment]::GetEnvironmentVariable('PSModulePath', 'Machine')
            $process = Start-Process -FilePath $windowsPowerShell.Source -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $runner), ('"{0}"' -f $script:ManifestPath), ('"{0}"' -f $resultPath)) -WindowStyle 'Hidden' -RedirectStandardOutput (Join-Path -Path $TestDrive -ChildPath 'ps51.out.txt') -RedirectStandardError (Join-Path -Path $TestDrive -ChildPath 'ps51.err.txt') -PassThru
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
        $outcome.Window | Should -BeTrue
        $outcome.Name | Should -Be 'about_Bsn.Core Help'
        $outcome.PersianLetters | Should -BeGreaterThan 100
        $process.HasExited | Should -BeTrue -Because 'closing the window ends the pipeline, and the child ends'
    }
}
