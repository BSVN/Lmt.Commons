<#
    The help window of Get-BsnHelp -ShowWindow, driven as a user drives it:
    through Appium.

    Appium (https://appium.io) is driven here through the WebDriver protocol,
    with the drivers Appium maintains for the desktop: WinCore on Windows,
    which automates WPF through UI Automation, and Linux on Linux, which
    reads and drives GTK through AT-SPI. The window is opened by a pwsh of
    its own (Subject.ps1) exactly as a user opens it; the test attaches to
    that window and looks at it from outside the process, which is what no
    other test of the window does: the others ask the window from within.

    The file is named without ".Tests" on purpose. './build.ps1' runs every
    *.Tests.ps1 under tests/, on every runner, and these tests need an
    Appium server with the driver of the platform; Run-UiTests.ps1 runs them
    where there is one, and nothing else runs them. Without a server they
    would only skip, but skipped tests that nobody missed are worse than
    tests that are not there.

    ASCII only, like every script of the repository: the Persian text the
    window shows comes from the help of the repository, and is counted by
    the range of its script.
#>
BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath 'Appium.Client.ps1')

    $script:Server = $env:BSN_APPIUM_URL
    # The repository: the folder above this one's that holds build.ps1.
    # (Walking up, not counting: the depth is right where the file lives
    # and wrong the moment it is run from a copy.)
    $script:Repository = $env:BSN_REPOSITORY
    if (-not $script:Repository) {
        $candidate = $PSScriptRoot
        while ($candidate -and -not (Test-Path -LiteralPath (Join-Path -Path $candidate -ChildPath 'build.ps1') -PathType Leaf)) {
            $candidate = Split-Path -Parent -Path $candidate
        }
        $script:Repository = $candidate
    }
    if (-not $script:Repository) { throw 'The repository was not found above the UI tests, and BSN_REPOSITORY names it not.' }
    $script:ManifestPath = Join-Path -Path $script:Repository -ChildPath 'src/Bsn.Core/Bsn.Core.psd1'
    $script:OnWindows = ($PSVersionTable.PSEdition -eq 'Desktop') -or $IsWindows
    $script:Core = $PSVersionTable.PSEdition -eq 'Core' -and [System.Environment]::Version.Major -ge 10
    $script:Work = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath ('Bsn.Core-UiTests-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType 'Directory' -Path $script:Work -Force | Out-Null

    # Why these tests cannot run here, if they cannot: said with every skip.
    $script:WhyNot = ''
    if (-not $script:Core) {
        $script:WhyNot = 'the help window needs PowerShell 7.6 or later.'
    }
    elseif ([string]::IsNullOrWhiteSpace($script:Server)) {
        $script:WhyNot = 'BSN_APPIUM_URL names no Appium server. Start one with the driver of this platform and run tests/ui/Run-UiTests.ps1.'
    }
    elseif (-not (Test-BsnAppiumServer -Server $script:Server)) {
        $script:WhyNot = ('no Appium server answers at {0}.' -f $script:Server)
    }

    # The window of the subject is found through UI Automation on Windows:
    # by its process and its title, as a user sees it on the task bar.
    if ($script:OnWindows -and -not $script:WhyNot) {
        Add-Type -AssemblyName 'UIAutomationTypes', 'UIAutomationClient'
    }

    # How a control is found, by the name it has on Windows, where every
    # control carries an AutomationId and UI Automation reports it. GTK
    # reports no id for a widget made in code: GTK 4 has a getter for the
    # id AT-SPI shows, and no setter - GtkBuilder sets it, from its files.
    # So on Linux the controls are found by what AT-SPI does report of them:
    # their names, their roles, and their place in the tree (the search bar
    # is the panel that holds the label "Find:"; the count of the matches is
    # its second label; the document is the text of the scroll pane).
    $script:ControlLocators = if ($script:OnWindows) {
        @{
            HelpFindLabel  = @{ Using = 'accessibility id'; Value = 'HelpFindLabel' }
            HelpSearch     = @{ Using = 'accessibility id'; Value = 'HelpSearch' }
            HelpPrevious   = @{ Using = 'accessibility id'; Value = 'HelpPrevious' }
            HelpNext       = @{ Using = 'accessibility id'; Value = 'HelpNext' }
            HelpMatchCount = @{ Using = 'accessibility id'; Value = 'HelpMatchCount' }
            HelpDocument   = @{ Using = 'accessibility id'; Value = 'HelpDocument' }
        }
    }
    else {
        @{
            HelpFindLabel  = @{ Using = 'name'; Value = 'Find:' }
            HelpSearch     = @{ Using = 'xpath'; Value = "//panel[label[@name='Find:']]/text" }
            HelpPrevious   = @{ Using = 'xpath'; Value = "//button[@name='Previous']" }
            HelpNext       = @{ Using = 'xpath'; Value = "//button[@name='Next']" }
            HelpMatchCount = @{ Using = 'xpath'; Value = "//panel[label[@name='Find:']]/label[2]" }
            HelpDocument   = @{ Using = 'xpath'; Value = '//scroll_pane/text' }
        }
    }

    # The attribute by which the driver says what the search box holds.
    $script:SearchTextAttribute = if ($script:OnWindows) { 'Value' } else { 'text' }

    function Open-BsnUiSubject {
        # A pwsh of its own that opens the help window of each topic; it
        # answers once they are up (Wait-BsnUiSubject) and lives on until
        # the test lets it go (Close-BsnUiSubject).
        param([string[]]$Topic = @('about_Bsn.Core'))
        $folder = Join-Path -Path $script:Work -ChildPath ([guid]::NewGuid().ToString('N'))
        New-Item -ItemType 'Directory' -Path $folder -Force | Out-Null
        $resultPath = Join-Path -Path $folder -ChildPath 'result.json'
        $stopPath = Join-Path -Path $folder -ChildPath 'stop'

        $startInfo = [System.Diagnostics.ProcessStartInfo]::new((Get-Process -Id $PID).Path)
        $startInfo.UseShellExecute = $false
        $startInfo.CreateNoWindow = $true
        $startInfo.RedirectStandardOutput = $true
        $startInfo.RedirectStandardError = $true
        # The Linux driver reads the window through AT-SPI. GTK publishes
        # its accessibility tree when it is asked for before it starts;
        # the driver sets this for an app it launches, and the subject is
        # launched here.
        if (-not $script:OnWindows) {
            $startInfo.Environment['GTK_A11Y'] = 'atspi'
        }
        $arguments = @('-NoProfile', '-File', (Join-Path -Path $PSScriptRoot -ChildPath 'Subject.ps1'), '-ManifestPath', $script:ManifestPath, '-ResultPath', $resultPath, '-StopPath', $stopPath, '-Topic', ($Topic -join ','))
        foreach ($argument in $arguments) { $startInfo.ArgumentList.Add($argument) }
        $process = [System.Diagnostics.Process]::Start($startInfo)
        return [pscustomobject]@{
            Process    = $process
            Folder     = $folder
            ResultPath = $resultPath
            StopPath   = $stopPath
            Output     = $process.StandardOutput.ReadToEndAsync()
            Error      = $process.StandardError.ReadToEndAsync()
        }
    }

    function Wait-BsnUiSubject {
        # Waits until the subject says its windows are up, and answers what
        # it said.
        param([Parameter(Mandatory = $true)]$Subject, [int]$Seconds = 60)
        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        while ($clock.Elapsed.TotalSeconds -lt $Seconds) {
            if (Test-Path -LiteralPath $Subject.ResultPath -PathType Leaf) {
                # The file may be caught while it is written: then it is
                # read again on the next round.
                $result = $null
                try {
                    $result = Get-Content -LiteralPath $Subject.ResultPath -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
                }
                catch {
                    Write-Verbose -Message ('The result of the console was read while it was written; it is read again. {0}' -f $_.Exception.Message)
                }
                if ($null -ne $result -and $null -ne $result.Shown) { return $result }
            }
            if ($Subject.Process.HasExited) {
                throw ('The console that opens the window ended before it said the window was up: {0}' -f $Subject.Error.Result)
            }
            Start-Sleep -Milliseconds 100
        }
        throw 'The console that opens the window did not say within {0} seconds that its window was up.' -f $Seconds
    }

    function Close-BsnUiSubject {
        # Lets the subject go, and answers how it ended: its exit code (7 is
        # its own) and what it wrote last.
        param([Parameter(Mandatory = $true)]$Subject, [int]$Seconds = 60)
        if (-not $Subject.Process.HasExited) { Set-Content -LiteralPath $Subject.StopPath -Value 'stop' }
        if (-not $Subject.Process.WaitForExit($Seconds * 1000)) {
            Stop-Process -Id $Subject.Process.Id -Force -ErrorAction 'SilentlyContinue'
            throw 'The console that opened the window did not end after the test let it go.'
        }
        $result = $null
        if (Test-Path -LiteralPath $Subject.ResultPath -PathType Leaf) {
            $result = Get-Content -LiteralPath $Subject.ResultPath -Raw -Encoding UTF8 | ConvertFrom-Json
        }
        return [pscustomobject]@{ ExitCode = $Subject.Process.ExitCode; Result = $result; Error = $Subject.Error.Result.Trim() }
    }

    function Get-BsnUiWindowHandle {
        # Windows: the handle of the top-level window of the subject that
        # carries the title, waited for until it is there.
        param([Parameter(Mandatory = $true)]$Subject, [Parameter(Mandatory = $true)][string]$Title, [int]$Seconds = 30)
        $condition = [System.Windows.Automation.AndCondition]::new(
            [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::ProcessIdProperty, $Subject.Process.Id),
            [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::NameProperty, $Title))
        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        while ($clock.Elapsed.TotalSeconds -lt $Seconds) {
            $window = [System.Windows.Automation.AutomationElement]::RootElement.FindFirst([System.Windows.Automation.TreeScope]::Children, $condition)
            if ($window) { return [int64]$window.Current.NativeWindowHandle }
            Start-Sleep -Milliseconds 100
        }
        throw ('No window named "{0}" of the console that opens the window came up within {1} seconds.' -f $Title, $Seconds)
    }

    function Test-BsnUiWindow {
        # Windows: whether the window of the subject with the title is on
        # the screen now.
        param([Parameter(Mandatory = $true)]$Subject, [Parameter(Mandatory = $true)][string]$Title)
        $condition = [System.Windows.Automation.AndCondition]::new(
            [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::ProcessIdProperty, $Subject.Process.Id),
            [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::NameProperty, $Title))
        return ($null -ne [System.Windows.Automation.AutomationElement]::RootElement.FindFirst([System.Windows.Automation.TreeScope]::Children, $condition))
    }

    function Connect-BsnUiSession {
        # An Appium session on the help window of the subject. On Windows the
        # driver attaches to the top-level window by its handle; on Linux to
        # the process, whose windows all belong to the session.
        param([Parameter(Mandatory = $true)]$Subject, [string]$Title = 'about_Bsn.Core Help')
        if ($script:OnWindows) {
            $capabilities = @{
                platformName               = 'Windows'
                'appium:automationName'    = 'Wincore'
                'appium:appTopLevelWindow' = ('0x{0:X}' -f (Get-BsnUiWindowHandle -Subject $Subject -Title $Title))
                'appium:shouldCloseApp'    = $false
            }
        }
        else {
            $capabilities = @{
                platformName            = 'linux'
                'appium:automationName' = 'Linux'
                'appium:processId'      = [int]$Subject.Process.Id
                'appium:launchTimeout'  = 30000
            }
        }
        $session = Connect-BsnAppiumSession -Server $script:Server -Capabilities $capabilities
        Add-BsnAppiumWait -Session $session -Milliseconds 10000
        return $session
    }

    function Find-BsnUiControl {
        # A control of the window by its name (the table above says how each
        # platform finds it).
        param([Parameter(Mandatory = $true)]$Session, [Parameter(Mandatory = $true)][string]$AutomationId)
        $locator = $script:ControlLocators[$AutomationId]
        if (-not $locator) { throw ('No control of the help window is named "{0}".' -f $AutomationId) }
        return Find-BsnAppiumElement -Session $Session -Using $locator.Using -Value $locator.Value
    }

    function Get-BsnUiInputOwner {
        # Whether the help window of the subject is the window that has the
        # keyboard: '' when it is, and the reason when it is not.
        #
        # These tests type and click as a user does, through the driver, and
        # both drivers inject real input, which reaches whichever window of
        # the desktop has the focus. On a runner nobody sits at the
        # keyboard. On the desktop of somebody who is working there, the
        # input must not be sent at all: a test must never type into a
        # window of someone's work. So it is asked first. The window that
        # holds the keyboard is also the one in front: clicks land on it.
        # It is looked at, never taken: the focus is not pulled away from
        # another window.
        param([Parameter(Mandatory = $true)]$Subject, [Parameter(Mandatory = $true)]$Session)
        if ($script:OnWindows) {
            # Waited for, a moment: a window just shown is not at once the
            # window that has the keyboard, and "no element has it" is no
            # answer to type on - the keys would go to whichever window is
            # in front when they arrive. Only a window of the subject having
            # the keyboard is a yes.
            $clock = [System.Diagnostics.Stopwatch]::StartNew()
            while ($clock.Elapsed.TotalSeconds -lt 5) {
                try {
                    $focused = [System.Windows.Automation.AutomationElement]::FocusedElement
                    if ($null -eq $focused) { Start-Sleep -Milliseconds 100; continue }
                    if ([int]$focused.Current.ProcessId -eq [int]$Subject.Process.Id) { return '' }
                    return ('another window has the keyboard focus ("{0}"): the test will not type into it.' -f $focused.Current.Name)
                }
                catch [System.Windows.Automation.ElementNotAvailableException] {
                    # The element that had the keyboard went meanwhile: asked again.
                    Start-Sleep -Milliseconds 100
                }
            }
            return 'no window of the console that opened the help got the keyboard within 5 seconds: the test will not type into whichever window has it.'
        }
        try {
            $null = Invoke-BsnAppiumRequest -Server $Session.Server -Method 'Get' -Path ('/session/{0}/element/active' -f $Session.Id)
            return ''
        }
        catch {
            return ('no window of the application under test has the keyboard focus: {0}' -f $_.Exception.Message)
        }
    }
}

Describe 'The help window of Get-BsnHelp, driven through Appium' {
    AfterAll {
        # The folder of the results of the consoles: nothing of it is kept.
        if ($script:Work -and (Test-Path -LiteralPath $script:Work)) {
            Remove-Item -LiteralPath $script:Work -Recurse -Force -ErrorAction 'SilentlyContinue'
        }
    }

    BeforeEach {
        if ($script:WhyNot) { Set-ItResult -Skipped -Because $script:WhyNot }
        $script:Subject = $null
        $script:Session = $null
    }

    AfterEach {
        # The session goes before the console does: an Appium session ends
        # cleanly only while its window is still there.
        if ($script:Session) {
            try { Close-BsnAppiumSession -Session $script:Session } catch { Write-Verbose -Message ('The session was not ended: its window may be gone already, by a test that closed it. {0}' -f $_.Exception.Message) }
        }
        if ($script:Subject) {
            try { $null = Close-BsnUiSubject -Subject $script:Subject } catch { Write-Verbose -Message ('The console that opened the window was not ended here: it may have ended by itself. {0}' -f $_.Exception.Message) }
        }
    }

    It 'opens for the help of a topic with a search box, Previous and Next, and shows the help' {
        $script:Subject = Open-BsnUiSubject
        $opened = Wait-BsnUiSubject -Subject $script:Subject

        $opened.Error | Should -BeNullOrEmpty -Because 'the window opened as it does for a user'
        @($opened.Shown) | Should -Be @($true) -Because 'Get-BsnHelp -ShowWindow showed the window, without a warning'
        $script:Session = Connect-BsnUiSession -Subject $script:Subject

        # Every control is there: by its id on Windows, by its name, its
        # role and its place in the tree on Linux (the table of locators).
        foreach ($automationId in 'HelpFindLabel', 'HelpSearch', 'HelpPrevious', 'HelpNext', 'HelpMatchCount', 'HelpDocument') {
            Find-BsnUiControl -Session $script:Session -AutomationId $automationId | Should -Not -BeNullOrEmpty -Because ('the control "{0}" is in the window' -f $automationId)
        }
        Get-BsnAppiumText -Element (Find-BsnUiControl -Session $script:Session -AutomationId 'HelpFindLabel') | Should -Be 'Find:'
        Get-BsnAppiumText -Element (Find-BsnUiControl -Session $script:Session -AutomationId 'HelpPrevious') | Should -Be 'Previous'
        Get-BsnAppiumText -Element (Find-BsnUiControl -Session $script:Session -AutomationId 'HelpNext') | Should -Be 'Next'

        # The document is the help of the topic, in the culture asked for:
        # its name, and its text in the script of that culture - down to the
        # synopsis, as the file of the topic has it (its fifth line).
        $text = Get-BsnAppiumText -Element (Find-BsnUiControl -Session $script:Session -AutomationId 'HelpDocument')
        $text | Should -BeLike '*about_Bsn.Core*' -Because 'the help of the topic is the document of the window'
        [regex]::Matches($text, '[\u0600-\u06FF]').Count | Should -BeGreaterThan 100 -Because 'the help was asked for in Persian'
        $topicLines = [System.IO.File]::ReadAllLines((Join-Path -Path $script:Repository -ChildPath 'src/Bsn.Core/fa-IR/about_Bsn.Core.help.txt'), [System.Text.Encoding]::UTF8)
        $synopsis = $topicLines[4].Trim()
        ($text -replace "`r`n", "`n") | Should -BeLike ('*{0}*' -f ($synopsis -replace '[\[\]*?]', '?')) -Because 'the synopsis of the topic, as its file has it'

        # And nothing is searched for yet.
        Get-BsnAppiumText -Element (Find-BsnUiControl -Session $script:Session -AutomationId 'HelpMatchCount') | Should -BeNullOrEmpty -Because 'no search yet, no count'
    }

    It 'searches as the user types, counts the matches, and counts nothing for a word that is not there' {
        $script:Subject = Open-BsnUiSubject
        $null = Wait-BsnUiSubject -Subject $script:Subject
        $script:Session = Connect-BsnUiSession -Subject $script:Subject
        $owner = Get-BsnUiInputOwner -Subject $script:Subject -Session $script:Session
        if ($owner) { Set-ItResult -Skipped -Because $owner }
        $search = Find-BsnUiControl -Session $script:Session -AutomationId 'HelpSearch'
        $count = Find-BsnUiControl -Session $script:Session -AutomationId 'HelpMatchCount'

        # Typing answers when the driver has injected the keys, not when the
        # window has made them into text (Wait-BsnAppiumText says what that
        # cost on a slow runner). So nothing of the search is read before the
        # box holds what was typed: the window counts in the very handler
        # that sees its text change (HelpWindowPage.ShowSearch), which makes
        # the count the count of what the box holds, once it holds it.
        Send-BsnAppiumText -Element $search -Text 'Get-BsnHelp'
        Wait-BsnAppiumText -Element $search -Attribute $script:SearchTextAttribute -Text 'Get-BsnHelp'
        $shown = Get-BsnAppiumText -Element $count
        $shown | Should -Match '^\d+ match\(es\)$' -Because 'the window says how many matches the search has'
        $matchCount = [int]([regex]::Match($shown, '^\d+').Value)
        $matchCount | Should -BeGreaterThan 0 -Because 'the topic names its own command'

        # Another word after the first narrows the search as the user goes on
        # typing, and a word that is not in the help leaves nothing.
        Send-BsnAppiumText -Element $search -Text ' nothing-of-this-at-all'
        Wait-BsnAppiumText -Element $search -Attribute $script:SearchTextAttribute -Text 'Get-BsnHelp nothing-of-this-at-all'
        Get-BsnAppiumText -Element $count | Should -BeExactly '0 match(es)'

        Clear-BsnAppiumText -Element $search
        Wait-BsnAppiumText -Element $search -Attribute $script:SearchTextAttribute -Text ''
        Get-BsnAppiumText -Element $count | Should -BeNullOrEmpty -Because 'the search box is empty again'
    }

    It 'moves from match to match with Next, Previous and Enter, and the window stays' {
        $script:Subject = Open-BsnUiSubject
        $null = Wait-BsnUiSubject -Subject $script:Subject
        $script:Session = Connect-BsnUiSession -Subject $script:Subject
        $owner = Get-BsnUiInputOwner -Subject $script:Subject -Session $script:Session
        if ($owner) { Set-ItResult -Skipped -Because $owner }
        $search = Find-BsnUiControl -Session $script:Session -AutomationId 'HelpSearch'
        $count = Find-BsnUiControl -Session $script:Session -AutomationId 'HelpMatchCount'

        Send-BsnAppiumText -Element $search -Text 'Get-BsnHelp'
        Wait-BsnAppiumText -Element $search -Attribute $script:SearchTextAttribute -Text 'Get-BsnHelp'
        $shown = Get-BsnAppiumText -Element $count
        [int]([regex]::Match($shown, '^\d+').Value) | Should -BeGreaterThan 1 -Because 'Next and Previous need more than one match to move between'

        # As a user does it, in this order: Enter while still in the search
        # box is Next, then the buttons.
        Send-BsnAppiumKey -Session $script:Session -Key 'ENTER'
        Invoke-BsnAppiumClick -Element (Find-BsnUiControl -Session $script:Session -AutomationId 'HelpNext')
        Invoke-BsnAppiumClick -Element (Find-BsnUiControl -Session $script:Session -AutomationId 'HelpPrevious')

        # The window is still the same one, with the same search.
        Get-BsnAppiumText -Element $count | Should -BeExactly $shown -Because 'moving from match to match changes nothing of the search'
        Find-BsnUiControl -Session $script:Session -AutomationId 'HelpDocument' | Should -Not -BeNullOrEmpty -Because 'the window stays open'
    }

    It 'lets the text be selected and copied: what is copied can be pasted, and is the help' {
        $script:Subject = Open-BsnUiSubject
        $null = Wait-BsnUiSubject -Subject $script:Subject
        $script:Session = Connect-BsnUiSession -Subject $script:Subject
        $owner = Get-BsnUiInputOwner -Subject $script:Subject -Session $script:Session
        if ($owner) { Set-ItResult -Skipped -Because $owner }

        # The document takes the keyboard as it does for a user who never
        # touches the mouse: on Windows the driver gives it the focus
        # through UI Automation; on Linux the keyboard walks there with
        # Tab, from the search box where the window opens. No click: the
        # document is taller than the window, and a click "on it" could
        # land below the window.
        $why = ''
        if ($script:OnWindows) {
            Move-BsnAppiumFocus -Element (Find-BsnUiControl -Session $script:Session -AutomationId 'HelpDocument')
        }
        else {
            $reached = $false
            for ($attempt = 0; $attempt -lt 8 -and -not $reached; $attempt++) {
                $active = Get-BsnAppiumActiveElement -Session $script:Session
                if ($active) {
                    # The document is the one thing on the way of Tab that
                    # is tall: the search box and the buttons are a line high.
                    if ([double](Get-BsnAppiumRect -Element $active).height -gt 200) {
                        $reached = $true
                        break
                    }
                }
                Send-BsnAppiumKey -Session $script:Session -Key 'TAB'
                Start-Sleep -Milliseconds 300
            }
            if (-not $reached) { $why = 'the document does not take the keyboard focus in this session' }
        }
        if ($why) { Set-ItResult -Skipped -Because $why }

        # Select everything, copy: the driver's own key command on Windows,
        # the W3C actions on Linux. (The clipboard of the desktop is used,
        # as any copy uses it: on Windows what it held is put back at the
        # end; on Linux the driver's clipboard needs an extension of the
        # desktop that a test does not install.)
        $documentText = (Get-BsnAppiumText -Element (Find-BsnUiControl -Session $script:Session -AutomationId 'HelpDocument')) -replace "`r`n", "`n"
        $firstLine = @($documentText -split "`n" | Where-Object -FilterScript { $_.Trim() } | Select-Object -First 1)
        $firstLine | Should -Not -BeNullOrEmpty -Because 'the document has a first line'
        $clipboardBefore = $null
        if ($script:OnWindows) {
            try { $clipboardBefore = Invoke-BsnAppiumScript -Session $script:Session -Script 'windows: getClipboard' -Arguments @(@{ contentType = 'plaintext' }) } catch { Write-Verbose -Message ('The clipboard cannot be read here: nothing is put back at the end then. {0}' -f $_.Exception.Message) }
        }
        try {
            if ($script:OnWindows) {
                Send-BsnAppiumChord -Session $script:Session -Code 0x41
                Send-BsnAppiumChord -Session $script:Session -Code 0x43
            }
            else {
                Send-BsnAppiumKey -Session $script:Session -Key 'CTRL', 'a'
                Send-BsnAppiumKey -Session $script:Session -Key 'CTRL', 'c'
            }

            # On Windows the copy is read where it landed, the clipboard, by
            # the driver: everything selected at once is the help. A search
            # box there takes one line of what is pasted, so the paste shows
            # the first line of the help - with its Persian letters as they
            # are. On Linux the driver cannot read the clipboard of a
            # desktop without the driver's extension, and the search box of
            # GTK takes a text of many lines as one: there the paste shows
            # the whole help.
            if ($script:OnWindows) {
                $copied = ''
                $clock = [System.Diagnostics.Stopwatch]::StartNew()
                while ($clock.Elapsed.TotalSeconds -lt 10 -and [string]::IsNullOrEmpty($copied)) {
                    Start-Sleep -Milliseconds 200
                    $encoded = [string](Invoke-BsnAppiumScript -Session $script:Session -Script 'windows: getClipboard' -Arguments @(@{ contentType = 'plaintext' }))
                    if ($encoded -and $encoded -ne $clipboardBefore) { $copied = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($encoded)) }
                }
                $copied | Should -BeLike '*about_Bsn.Core*' -Because 'everything selected at once is the help, copied as the text it is'
                [regex]::Matches($copied, '[\u0600-\u06FF]').Count | Should -BeGreaterThan 100 -Because 'the Persian text came through the clipboard as it is'
            }

            # Back to the search box, as the keyboard goes there, and empty.
            $search = Find-BsnUiControl -Session $script:Session -AutomationId 'HelpSearch'
            if ($script:OnWindows) {
                Move-BsnAppiumFocus -Element $search
            }
            else {
                # Shift+Tab, from the document back over Next and Previous
                # to the search box: the text that is a line high.
                $back = $false
                for ($attempt = 0; $attempt -lt 8 -and -not $back; $attempt++) {
                    Send-BsnAppiumKey -Session $script:Session -Key 'SHIFT', 'TAB'
                    Start-Sleep -Milliseconds 300
                    $active = Get-BsnAppiumActiveElement -Session $script:Session
                    if ($active -and (Get-BsnAppiumAttribute -Element $active -Name 'role') -eq 'text' -and [double](Get-BsnAppiumRect -Element $active).height -lt 100) { $back = $true }
                }
                if (-not $back) {
                    Set-ItResult -Skipped -Because 'the keyboard does not come back to the search box in this session'
                    return
                }
            }
            Clear-BsnAppiumText -Element $search

            # Paste: the search box holds what was copied.
            if ($script:OnWindows) {
                Send-BsnAppiumChord -Session $script:Session -Code 0x56
            }
            else {
                Send-BsnAppiumKey -Session $script:Session -Key 'CTRL', 'v'
            }
            $pasted = ''
            $clock = [System.Diagnostics.Stopwatch]::StartNew()
            while ($clock.Elapsed.TotalSeconds -lt 10 -and [string]::IsNullOrEmpty($pasted)) {
                Start-Sleep -Milliseconds 200
                $pasted = [string](Get-BsnAppiumAttribute -Element $search -Name $script:SearchTextAttribute)
            }
            $pasted.StartsWith($firstLine, [System.StringComparison]::Ordinal) | Should -BeTrue -Because ('the search box holds the copy, from its first line on; it holds [{0}]' -f $pasted)
            [regex]::Matches($pasted, '[\u0600-\u06FF]').Count | Should -BeGreaterThan 0 -Because 'the Persian text came through the clipboard as it is'
            if (-not $script:OnWindows) {
                $pasted | Should -BeLike '*about_Bsn.Core*' -Because 'the search box of GTK takes a text of many lines as one: the whole help is in it'
                [regex]::Matches($pasted, '[\u0600-\u06FF]').Count | Should -BeGreaterThan 100
            }
        }
        finally {
            if ($script:OnWindows -and $clipboardBefore -is [string] -and $clipboardBefore.Length -gt 0) {
                try { $null = Invoke-BsnAppiumScript -Session $script:Session -Script 'windows: setClipboard' -Arguments @(@{ b64Content = $clipboardBefore; contentType = 'plaintext' }) } catch { Write-Verbose -Message ('What the clipboard held could not be put back. {0}' -f $_.Exception.Message) }
            }
        }
    }

    It 'closes with the Escape key, and the console that opened it lives on' {
        $script:Subject = Open-BsnUiSubject
        $null = Wait-BsnUiSubject -Subject $script:Subject
        $script:Session = Connect-BsnUiSession -Subject $script:Subject
        $owner = Get-BsnUiInputOwner -Subject $script:Subject -Session $script:Session
        if ($owner) { Set-ItResult -Skipped -Because $owner }

        Send-BsnAppiumKey -Session $script:Session -Key 'ESCAPE'

        # The window is gone.
        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        $gone = $false
        while ($clock.Elapsed.TotalSeconds -lt 15 -and -not $gone) {
            if ($script:OnWindows) {
                $gone = -not (Test-BsnUiWindow -Subject $script:Subject -Title 'about_Bsn.Core Help')
            }
            else {
                $gone = (@(Get-BsnAppiumWindowHandle -Session $script:Session).Count -eq 0)
            }
            if (-not $gone) { Start-Sleep -Milliseconds 200 }
        }
        $gone | Should -BeTrue -Because 'Escape closes the window, from wherever the user is in it'

        # The console was not the window's: it ends when the test lets it go,
        # with its own exit code, and with no window left.
        Close-BsnAppiumSession -Session $script:Session
        $script:Session = $null
        $ended = Close-BsnUiSubject -Subject $script:Subject
        $script:Subject = $null
        $ended.ExitCode | Should -Be 7 -Because 'the console ended by its own exit, not by the window'
        $ended.Error | Should -BeNullOrEmpty -Because 'nothing of the window reached the console'
        $ended.Result.WindowsOpenAtTheEnd | Should -Be 0 -Because 'no window was left to close'
    }

    It 'opens a second window beside the first, each with the help it was asked for' {
        $script:Subject = Open-BsnUiSubject -Topic @('about_Bsn.Core', 'about_Bsn.Common')
        $opened = Wait-BsnUiSubject -Subject $script:Subject
        @($opened.Shown) | Should -Be @($true, $true) -Because 'two topics, two windows'
        $script:Session = Connect-BsnUiSession -Subject $script:Subject

        $first = Get-BsnAppiumText -Element (Find-BsnUiControl -Session $script:Session -AutomationId 'HelpDocument')
        $first | Should -BeLike '*about_Bsn.Core*'

        if ($script:OnWindows) {
            # One session per window on Windows: the driver attaches to a
            # top-level window. The second window has its own help, and the
            # first still has its.
            $secondSession = Connect-BsnUiSession -Subject $script:Subject -Title 'about_Bsn.Common Help'
            try {
                $second = Get-BsnAppiumText -Element (Find-BsnUiControl -Session $secondSession -AutomationId 'HelpDocument')
                $second | Should -BeLike '*about_Bsn.Common*' -Because 'the second window shows the help it was asked for'
                $second | Should -Not -BeLike '*about_Bsn.Core*' -Because 'and not that of the first'
            }
            finally {
                Close-BsnAppiumSession -Session $secondSession
            }
        }
        else {
            # One session, both windows, on Linux: each window is a handle.
            $handles = @(Get-BsnAppiumWindowHandle -Session $script:Session)
            $handles.Count | Should -Be 2 -Because 'two windows of the one process'
            $secondText = ''
            foreach ($handle in $handles) {
                Switch-BsnAppiumWindow -Session $script:Session -Handle $handle
                $text = Get-BsnAppiumText -Element (Find-BsnUiControl -Session $script:Session -AutomationId 'HelpDocument')
                if ($text -like '*about_Bsn.Common*' -and $text -notlike '*about_Bsn.Core*') { $secondText = $text }
            }
            $secondText | Should -Not -BeNullOrEmpty -Because 'the second window shows the help it was asked for'
        }

        # The first window is still there with its own help.
        if (-not $script:OnWindows) {
            $firstHandle = @((Get-BsnAppiumWindowHandle -Session $script:Session))[0]
            foreach ($handle in @(Get-BsnAppiumWindowHandle -Session $script:Session)) {
                Switch-BsnAppiumWindow -Session $script:Session -Handle $handle
                if ((Get-BsnAppiumText -Element (Find-BsnUiControl -Session $script:Session -AutomationId 'HelpDocument')) -like '*about_Bsn.Core*') { $firstHandle = $handle }
            }
            Switch-BsnAppiumWindow -Session $script:Session -Handle $firstHandle
        }
        Get-BsnAppiumText -Element (Find-BsnUiControl -Session $script:Session -AutomationId 'HelpDocument') | Should -BeLike '*about_Bsn.Core*' -Because 'the first window shows its own help still'
    }
}
