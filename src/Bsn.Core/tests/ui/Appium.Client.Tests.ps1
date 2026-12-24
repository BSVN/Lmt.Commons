<#
    The WebDriver client of the UI tests (Appium.Client.ps1), without a
    server: the driver's answers are given by a mock, so this file runs in
    './build.ps1' on every runner - where Get-BsnHelp.Window.Appium.ps1, the
    tests that drive the help window for real, does not: they need an Appium
    server, which is why that file is named without ".Tests".

    What is pinned here is the rule of the client that CI taught. Typing
    into an element answers when the driver has injected the keys, not when
    the application has made them into text. On the hosted Windows runner a
    test read the count of a search while the search box still held its
    first letter (32 match(es), for a search whose count is 13); on three
    faster machines the same test had never shown it. Wait-BsnAppiumText is
    the answer, and these tests give it a window that is behind.
#>
BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath 'Appium.Client.ps1')

    # An element as Find-BsnAppiumElement answers one: the session it belongs
    # to, and its reference. Nothing is ever asked of this one: the driver
    # is a mock.
    $script:Element = [pscustomobject]@{
        Session = [pscustomobject]@{ Server = 'http://127.0.0.1:1'; Id = 'no-session' }
        Id      = 'element-none'
    }

    # What the mock answers, and how often it was asked.
    $script:Answers = @{ Reads = 0; Text = '' }
}

Describe 'Wait-BsnAppiumText' {
    BeforeEach {
        $script:Answers.Reads = 0
    }

    It 'answers only once the element holds the text, whatever it answered before' {
        # A window behind the keys that were typed: the box answers its
        # first letter three times, then the whole text.
        $script:Answers.Text = 'Get-BsnHelp'
        Mock Get-BsnAppiumAttribute -MockWith {
            $script:Answers.Reads++
            if ($script:Answers.Reads -le 3) { return 'G' }
            return $script:Answers.Text
        }

        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        { Wait-BsnAppiumText -Element $script:Element -Attribute 'Value' -Text 'Get-BsnHelp' -PollMilliseconds 40 } | Should -Not -Throw

        Assert-MockCalled -CommandName Get-BsnAppiumAttribute -Times 4 -Exactly -ParameterFilter { $Name -eq 'Value' }
        # Three polls of 40 ms were waited. A sleep is only as precise as the
        # timer of the system, so most of them is what can be asserted.
        $clock.Elapsed.TotalMilliseconds | Should -BeGreaterOrEqual 100
    }

    It 'asks an element that holds the text once, and waits for nothing' {
        # A poll of five seconds: a wait that slept here would show as five
        # seconds, and as more than the one answer.
        $script:Answers.Text = 'Get-BsnHelp'
        Mock Get-BsnAppiumAttribute -MockWith { $script:Answers.Reads++; return $script:Answers.Text }

        { Wait-BsnAppiumText -Element $script:Element -Attribute 'Value' -Text 'Get-BsnHelp' -PollMilliseconds 5000 } | Should -Not -Throw

        $script:Answers.Reads | Should -Be 1 -Because 'the first answer was the text'
    }

    It 'throws after the time given when the element never holds the text, saying what it holds' {
        $script:Answers.Text = 'Get-BsnHelp nothing-of-this-at-all'
        Mock Get-BsnAppiumAttribute -MockWith { $script:Answers.Reads++; return $script:Answers.Text }

        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        { Wait-BsnAppiumText -Element $script:Element -Attribute 'Value' -Text 'Get-BsnHelp' -Milliseconds 300 -PollMilliseconds 50 } |
            Should -Throw -ExpectedMessage '*does not hold *Get-BsnHelp* after*it holds *Get-BsnHelp nothing-of-this-at-all*'

        # It gave up by its clock, without a hang.
        $clock.Elapsed.TotalMilliseconds | Should -BeLessThan 2000
    }

    It 'holds EXACTLY the text: the text in another case is not it, and nothing is the empty text' {
        $script:Answers.Text = 'get-bsnhelp'
        Mock Get-BsnAppiumAttribute -MockWith { $script:Answers.Reads++; return $script:Answers.Text }

        { Wait-BsnAppiumText -Element $script:Element -Attribute 'Value' -Text 'Get-BsnHelp' -Milliseconds 100 -PollMilliseconds 20 } | Should -Throw

        # A driver may say that an element is empty with $null: that is the
        # empty text, answered at once. (The UI tests wait for it after the
        # search box is cleared.)
        $script:Answers.Reads = 0
        Mock Get-BsnAppiumAttribute -MockWith { $script:Answers.Reads++; return $null }

        { Wait-BsnAppiumText -Element $script:Element -Attribute 'text' -Text '' -PollMilliseconds 5000 } | Should -Not -Throw

        $script:Answers.Reads | Should -Be 1
        Assert-MockCalled -CommandName Get-BsnAppiumAttribute -Times 1 -Exactly -ParameterFilter { $Name -eq 'text' }
    }
}
