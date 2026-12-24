# A small client of an Appium server: the WebDriver protocol over HTTP, as
# an Appium client library wraps it, in the few calls the UI tests of the
# help window make. No package is needed for it, and it is the same on
# Windows (the WinCore driver) and on Linux (the Linux driver): the two
# differ in the capabilities of the session, not in the protocol.
#
# Dot-sourced in the BeforeAll of the test file, so that its functions are
# found there as helpers defined in it are.

function Invoke-BsnAppiumRequest {
    # One request to the server; answers the "value" of its JSON. An error of
    # the WebDriver protocol arrives as a failed status with a body that names
    # the error: it is thrown as one line, with that name.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Server,
        [Parameter(Mandatory = $true)][ValidateSet('Get', 'Post', 'Delete')][string]$Method,
        [Parameter(Mandatory = $true)][string]$Path,
        $Body
    )
    $parameters = @{
        Uri               = $Server.TrimEnd('/') + $Path
        Method            = $Method
        ContentType       = 'application/json'
        SkipHttpErrorCheck = $true
        TimeoutSec        = 120
    }
    if ($PSBoundParameters.ContainsKey('Body')) {
        $parameters.Body = ConvertTo-Json -InputObject $Body -Depth 12 -Compress
    }
    elseif ($Method -eq 'Post') {
        # A command without arguments still takes a JSON object as its body.
        $parameters.Body = '{}'
    }
    $answer = Invoke-RestMethod @parameters
    if ($answer -is [string]) { return $answer }
    if ($null -ne $answer.value.error) {
        throw ('Appium {0}: {1}' -f $answer.value.error, (($answer.value.message -replace '\s+', ' ').Trim()))
    }
    return $answer.value
}

function Test-BsnAppiumServer {
    # Whether an Appium server answers at the address.
    [CmdletBinding()]
    param([string]$Server)
    if ([string]::IsNullOrWhiteSpace($Server)) { return $false }
    try {
        $status = Invoke-RestMethod -Uri ($Server.TrimEnd('/') + '/status') -TimeoutSec 5 -SkipHttpErrorCheck
        return ($null -ne $status.value.ready)
    }
    catch { return $false }
}

function Connect-BsnAppiumSession {
    # A session with the capabilities given (the W3C "alwaysMatch" form).
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Server,
        [Parameter(Mandatory = $true)][hashtable]$Capabilities
    )
    $answer = Invoke-BsnAppiumRequest -Server $Server -Method 'Post' -Path '/session' -Body @{ capabilities = @{ alwaysMatch = $Capabilities } }
    if (-not $answer.sessionId) { throw 'The Appium server answered a new session without an id.' }
    return [pscustomobject]@{ Server = $Server.TrimEnd('/'); Id = [string]$answer.sessionId }
}

function Close-BsnAppiumSession {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Session)
    $null = Invoke-BsnAppiumRequest -Server $Session.Server -Method 'Delete' -Path ('/session/{0}' -f $Session.Id)
}

function Add-BsnAppiumWait {
    # The implicit wait of the session, in milliseconds: a lookup waits that
    # long for its element before it says there is none.
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Session, [int]$Milliseconds = 10000)
    $null = Invoke-BsnAppiumRequest -Server $Session.Server -Method 'Post' -Path ('/session/{0}/timeouts' -f $Session.Id) -Body @{ implicit = $Milliseconds }
}

function Find-BsnAppiumElement {
    # An element of the application, by a locator strategy of the WebDriver
    # protocol: "accessibility id" is the AutomationId on Windows and the
    # accessible id on Linux; "name" the name either shows.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]$Session,
        [Parameter(Mandatory = $true)][ValidateSet('accessibility id', 'name', 'class name', 'tag name', 'xpath')][string]$Using,
        [Parameter(Mandatory = $true)][string]$Value
    )
    $answer = Invoke-BsnAppiumRequest -Server $Session.Server -Method 'Post' -Path ('/session/{0}/element' -f $Session.Id) -Body @{ using = $Using; value = $Value }
    $reference = @($answer.PSObject.Properties | Where-Object -FilterScript { $_.Name -like 'element-*' -or $_.Name -eq 'ELEMENT' } | Select-Object -First 1)
    if ($reference.Count -eq 0 -or -not $reference[0].Value) { throw ('The Appium server answered an element without a reference: {0}' -f ($answer | ConvertTo-Json -Compress)) }
    return [pscustomobject]@{ Session = $Session; Id = [string]$reference[0].Value }
}

function Get-BsnAppiumText {
    # What an element shows as its text.
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Element)
    return [string](Invoke-BsnAppiumRequest -Server $Element.Session.Server -Method 'Get' -Path ('/session/{0}/element/{1}/text' -f $Element.Session.Id, $Element.Id))
}

function Get-BsnAppiumAttribute {
    # An attribute of an element; $null where it has none of that name.
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Element, [Parameter(Mandatory = $true)][string]$Name)
    return Invoke-BsnAppiumRequest -Server $Element.Session.Server -Method 'Get' -Path ('/session/{0}/element/{1}/attribute/{2}' -f $Element.Session.Id, $Element.Id, $Name)
}

function Wait-BsnAppiumText {
    # Waits until an element's text is exactly the text given, and throws
    # when it is not after the time given. It only looks: nothing is sent.
    #
    # Typing into an element answers when the driver has INJECTED the keys,
    # not when the application has made them into text - that happens at the
    # application's own pace. Measured: on the hosted Windows runner of CI a
    # test read the count of a search while the search box still held its
    # first letter (32 match(es), for a search whose count is 13), where the
    # same test passed on three faster machines and never showed it. So
    # nothing is read that depends on typed text before this has answered.
    # Appium.Client.Tests.ps1 pins this wait, with the driver mocked.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]$Element,
        [Parameter(Mandatory = $true)][string]$Attribute,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Text,
        [ValidateRange(1, 600000)][int]$Milliseconds = 20000,
        [ValidateRange(1, 10000)][int]$PollMilliseconds = 100
    )
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $held = $null
    while ($true) {
        # [string]: a driver may answer an empty text with $null.
        $held = [string](Get-BsnAppiumAttribute -Element $Element -Name $Attribute)
        if ($held -ceq $Text) { return }
        if ($clock.Elapsed.TotalMilliseconds -ge $Milliseconds) { break }
        Start-Sleep -Milliseconds $PollMilliseconds
    }
    throw ('The element does not hold [{0}] after {1} ms; it holds [{2}].' -f $Text, $Milliseconds, $held)
}

function Send-BsnAppiumText {
    # Types text into an element, as into a field.
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Element, [AllowEmptyString()][string]$Text)
    $null = Invoke-BsnAppiumRequest -Server $Element.Session.Server -Method 'Post' -Path ('/session/{0}/element/{1}/value' -f $Element.Session.Id, $Element.Id) -Body @{ text = $Text }
}

function Clear-BsnAppiumText {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Element)
    $null = Invoke-BsnAppiumRequest -Server $Element.Session.Server -Method 'Post' -Path ('/session/{0}/element/{1}/clear' -f $Element.Session.Id, $Element.Id)
}

function Invoke-BsnAppiumClick {
    # Clicks an element, as its button is clicked.
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Element)
    $null = Invoke-BsnAppiumRequest -Server $Element.Session.Server -Method 'Post' -Path ('/session/{0}/element/{1}/click' -f $Element.Session.Id, $Element.Id)
}

function Send-BsnAppiumKey {
    # Presses keys in the session, as a keyboard does (the W3C actions). A
    # key is named as the protocol names it, in capitals: ENTER, ESCAPE,
    # TAB, END, HOME. A modifier - CTRL, SHIFT, ALT - is held from its key
    # down to a NULL or to the end: CTRL, A is Ctrl+A. Anything else is
    # typed, character by character.
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Session, [Parameter(Mandatory = $true)][string[]]$Key)
    $codes = @{ ENTER = 0xE007; ESCAPE = 0xE00C; TAB = 0xE004; NULL = 0xE000; CTRL = 0xE009; SHIFT = 0xE008; ALT = 0xE00A; END = 0xE010; HOME = 0xE011 }
    $held = [System.Collections.Generic.List[string]]::new()
    $actions = [System.Collections.Generic.List[object]]::new()
    foreach ($token in $Key) {
        $name = $token.ToUpperInvariant()
        if ($codes.ContainsKey($name) -and $token -ceq $name) {
            $code = [string][char]$codes[$name]
            if ($name -eq 'NULL') {
                foreach ($down in $held) { $actions.Add(@{ type = 'keyUp'; value = $down }) }
                $held.Clear()
            }
            elseif ($name -in 'CTRL', 'SHIFT', 'ALT') {
                $held.Add($code)
                $actions.Add(@{ type = 'keyDown'; value = $code })
            }
            else {
                $actions.Add(@{ type = 'keyDown'; value = $code })
                $actions.Add(@{ type = 'keyUp'; value = $code })
            }
        }
        else {
            foreach ($letter in $token.ToCharArray()) {
                $actions.Add(@{ type = 'keyDown'; value = [string]$letter })
                $actions.Add(@{ type = 'keyUp'; value = [string]$letter })
            }
        }
    }
    foreach ($down in $held) { $actions.Add(@{ type = 'keyUp'; value = $down }) }
    $null = Invoke-BsnAppiumRequest -Server $Session.Server -Method 'Post' -Path ('/session/{0}/actions' -f $Session.Id) -Body @{ actions = @(@{ type = 'key'; id = 'keyboard'; actions = @($actions.ToArray()) }) }
}

function Get-BsnAppiumRect {
    # The rectangle of an element as the driver reports it (on Windows in
    # coordinates of the screen, on Linux of the window).
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Element)
    return Invoke-BsnAppiumRequest -Server $Element.Session.Server -Method 'Get' -Path ('/session/{0}/element/{1}/rect' -f $Element.Session.Id, $Element.Id)
}

function Get-BsnAppiumWindowHandle {
    # The handles of the windows of the application under test.
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Session)
    return @((Invoke-BsnAppiumRequest -Server $Session.Server -Method 'Get' -Path ('/session/{0}/window/handles' -f $Session.Id)))
}

function Switch-BsnAppiumWindow {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Session, [Parameter(Mandatory = $true)][string]$Handle)
    $null = Invoke-BsnAppiumRequest -Server $Session.Server -Method 'Post' -Path ('/session/{0}/window' -f $Session.Id) -Body @{ handle = $Handle }
}

function Invoke-BsnAppiumScript {
    # An execute method of a driver, with its arguments as a hashtable or an
    # array (WinCore: "windows: setFocus", "windows: keys", "windows:
    # getClipboard"; Linux: "linux: getClipboard", "linux: queryAppState").
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Session, [Parameter(Mandatory = $true)][string]$Script, $Arguments = @())
    return Invoke-BsnAppiumRequest -Server $Session.Server -Method 'Post' -Path ('/session/{0}/execute/sync' -f $Session.Id) -Body @{ script = $Script; args = @($Arguments) }
}

function Move-BsnAppiumFocus {
    # Windows (WinCore): gives an element the keyboard focus, as
    # "windows: setFocus" does, through UI Automation: no pointer is moved
    # and nothing is clicked.
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Element)
    $null = Invoke-BsnAppiumScript -Session $Element.Session -Script 'windows: setFocus' -Arguments @(@{ 'element-6066-11e4-a52e-4f735466cecf' = $Element.Id })
}

function Send-BsnAppiumChord {
    # Windows (WinCore): Ctrl held while the keys with these virtual-key
    # codes are tapped, one after the other, as "windows: keys" documents
    # it (0x41 is A, 0x43 is C).
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Session, [Parameter(Mandatory = $true)][int[]]$Code)
    $actions = [System.Collections.Generic.List[object]]::new()
    $actions.Add(@{ virtualKeyCode = 0x11; down = $true })
    foreach ($key in $Code) {
        $actions.Add(@{ virtualKeyCode = $key; down = $true })
        $actions.Add(@{ virtualKeyCode = $key; down = $false })
    }
    $actions.Add(@{ virtualKeyCode = 0x11; down = $false })
    $null = Invoke-BsnAppiumScript -Session $Session -Script 'windows: keys' -Arguments @(@{ actions = @($actions.ToArray()) })
}

function Get-BsnAppiumActiveElement {
    # The element that has the keyboard focus, or $null where none has (or
    # where the window of the session has gone).
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Session)
    try {
        $answer = Invoke-BsnAppiumRequest -Server $Session.Server -Method 'Get' -Path ('/session/{0}/element/active' -f $Session.Id)
    }
    catch {
        return $null
    }
    $reference = @($answer.PSObject.Properties | Where-Object -FilterScript { $_.Name -like 'element-*' -or $_.Name -eq 'ELEMENT' } | Select-Object -First 1)
    if ($reference.Count -eq 0 -or -not $reference[0].Value) { return $null }
    return [pscustomobject]@{ Session = $Session; Id = [string]$reference[0].Value }
}
