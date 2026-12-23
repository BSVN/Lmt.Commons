<#
.SYNOPSIS
    The document of the help window of Get-BsnHelp: one paragraph per line, laid out by the text of the line.

.DESCRIPTION
    The lines come from Get-BsnHelpWindowLine, each as a string array of
    three: the kind (Header, Code, Text), '1' when the line reads right
    to left, and the text. This makes a paragraph of each:

    - a line that reads right to left is a right-to-left paragraph: it
      starts at the right and wraps at the window's width;
    - every other line stays left to right: a header (bold), a code line
      (a monospace font) or a line of text.

    A search marks its matches in the text (a colored background behind
    each); the number of matches is the Tag of the document.

    This is a script block on purpose: the window runs it on the thread
    of its own runspace (Show-BsnHelpWindow), and the tests run it where
    they are and read the document it answers.

.PARAMETER Rows
    The lines of the help (Get-BsnHelpWindowLine).

.PARAMETER Search
    The text to mark, or an empty string.

.EXAMPLE
    $document = & $script:BsnHelpWindowDocumentScript $rows ''

.NOTES
    Part of Bsn.Core. It needs WPF, which exists on Windows only.
#>
$script:BsnHelpWindowDocumentScript = {
    param($Rows, [string]$Search)

    $pattern = if ([string]::IsNullOrEmpty($Search)) { '' } else { '(' + [regex]::Escape($Search) + ')' }
    $document = [System.Windows.Documents.FlowDocument]::new()
    $document.PagePadding = [System.Windows.Thickness]::new(20, 12, 20, 12)
    $document.FontFamily = [System.Windows.Media.FontFamily]::new('Segoe UI')
    $document.FontSize = 14
    $count = 0

    foreach ($row in $Rows) {
        $kind = [string]$row[0]
        $rightToLeft = ([string]$row[1] -eq '1')
        $text = [string]$row[2]

        $paragraph = [System.Windows.Documents.Paragraph]::new()
        if ($rightToLeft) {
            $paragraph.FlowDirection = [System.Windows.FlowDirection]::RightToLeft
        }
        else {
            $paragraph.FlowDirection = [System.Windows.FlowDirection]::LeftToRight
        }
        if ($kind -eq 'Header') {
            $paragraph.FontWeight = [System.Windows.FontWeights]::Bold
            $paragraph.Margin = [System.Windows.Thickness]::new(0, 14, 0, 4)
        }
        elseif ($kind -eq 'Code') {
            $paragraph.FontFamily = [System.Windows.Media.FontFamily]::new('Consolas')
            $paragraph.Margin = [System.Windows.Thickness]::new(0, 0, 0, 0)
        }
        else {
            $paragraph.Margin = [System.Windows.Thickness]::new(0, 1, 0, 1)
        }

        if (-not $pattern) {
            # An empty pattern would split the text into single characters.
            $null = $paragraph.Inlines.Add([System.Windows.Documents.Run]::new($text))
        }
        else {
            # With a capturing group, the odd pieces are the matches.
            $pieces = [regex]::Split($text, $pattern, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
            for ($index = 0; $index -lt $pieces.Length; $index++) {
                if ($pieces[$index].Length -eq 0) { continue }
                $run = [System.Windows.Documents.Run]::new($pieces[$index])
                if ($index % 2 -eq 1) {
                    $run.Background = [System.Windows.Media.Brushes]::Khaki
                    $count++
                }
                $null = $paragraph.Inlines.Add($run)
            }
        }
        $null = $document.Blocks.Add($paragraph)
    }

    $document.Tag = $count
    return $document
}

<#
.SYNOPSIS
    Shows help that reads right to left in a help window of this module, laid out line by line.

.DESCRIPTION
    The window of Get-Help -ShowWindow lays everything out left to right:
    it puts the whole help into one paragraph and sets no direction
    anywhere, so Persian help came out in paragraphs that began at the
    left margin (issue #54; the request to change that in the engine is
    PowerShell/PowerShell#28682). This is a window for such help. The
    window stays left to right; a line with Persian text is laid out
    right to left, a header or an English line left to right.

    The lines come from Get-BsnHelpWindowLine; the document is made from
    them by $script:BsnHelpWindowDocumentScript, and the window itself is
    $script:BsnHelpWindowScript below. The script runs in a runspace of
    its own, on a thread of its own, so the command returns once the
    window is up and the console is free while it is open, as it is for
    Get-Help. Measured on both editions:

    - A runspace says it is single-threaded before it is opened
      (ApartmentState), and that it runs its pipelines on the thread that
      asks (ThreadOptions). Without the first, the engine moved the
      pipeline to an MTA thread of its own, and WPF refused the window
      there; without the second, to a single-threaded thread of its own.
    - The work of a Task is the pipeline's Invoke(): PowerShell.Invoke()
      has two parameterless overloads, and the synchronous one answers a
      Collection. RunSynchronously() on a new STA thread runs it there,
      through a delegate made from the method. PowerShell cannot run a
      script block on a thread without a runspace, and a delegate made
      from one is not allowed there either. A task keeps what its work
      throws to itself instead of ending the process with it.
    - The pipeline runs with its runspace as the default runspace of its
      thread, so the event handlers of the window (the search box, the
      Escape key) are script blocks, there.
    - A message loop keeps the process alive as long as it runs, even on
      a thread that does not: the render thread of WPF lives as long as
      the dispatcher runs. (The window of Get-Help does the same to a
      console that ends while it is open.) So the window watches the
      runspace that asked for it, and closes with it.
    - No script block may run when the process ends with the window
      open: by then the engine has stopped the pipeline, and a script
      block it calls then throws an exception nobody catches (measured:
      an unhandled PipelineStoppedException from a handler of the
      Closed event). The loop of an Application ends with its main
      window by itself, so nothing handles that event.

    The runspace and the pipeline stay until the window is closed, and
    are released by the next window or when the module is removed
    (Remove-BsnClosedHelpWindows). A window that is open when the
    module is removed stays open: its script depends on nothing here.

    It answers $true once the window is up, and $false, with a warning,
    when it could not be shown: the caller then leaves the window to
    Get-Help.

.PARAMETER Line
    The lines of the help (Get-BsnHelpWindowLine).

.PARAMETER Title
    The title of the window.

.EXAMPLE
    Show-BsnHelpWindow -Line (Get-BsnHelpWindowLine -HelpObject $help) -Title 'about_Bsn.Core Help'

.NOTES
    Part of Bsn.Core.
#>
function Show-BsnHelpWindow {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$Line,

        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Title
    )

    Remove-BsnClosedHelpWindows

    $powerShell = $null
    $runspace = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace([System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2())
    try {
        $runspace.ApartmentState = [System.Threading.ApartmentState]::STA
        $runspace.ThreadOptions = [System.Management.Automation.Runspaces.PSThreadOptions]::UseCurrentThread
        $runspace.Open()

        $powerShell = [System.Management.Automation.PowerShell]::Create()
        $powerShell.Runspace = $runspace
        $shown = [System.Threading.ManualResetEventSlim]::new($false)
        # The runspace that asks for the window: its end ends the window
        # (the watch in the script).
        $callerRunspace = [System.Management.Automation.Runspaces.Runspace]::DefaultRunspace
        $null = $powerShell.AddScript($script:BsnHelpWindowScript.ToString()).
            AddArgument([object[]]$Line).
            AddArgument($Title).
            AddArgument($shown).
            AddArgument($callerRunspace).
            AddArgument($script:BsnHelpWindowDocumentScript.ToString())

        $collectionType = [System.Collections.ObjectModel.Collection[System.Management.Automation.PSObject]]
        $invokeMethod = @([System.Management.Automation.PowerShell].GetMethods() | Where-Object -FilterScript { $_.Name -eq 'Invoke' -and $_.GetParameters().Count -eq 0 -and $_.ReturnType -eq $collectionType })[0]
        $invoke = [System.Delegate]::CreateDelegate([System.Func[System.Collections.ObjectModel.Collection[System.Management.Automation.PSObject]]], $powerShell, $invokeMethod)
        $task = [System.Threading.Tasks.Task[System.Collections.ObjectModel.Collection[System.Management.Automation.PSObject]]]::new($invoke)
        $start = [System.Delegate]::CreateDelegate([System.Threading.ThreadStart], $task, [System.Threading.Tasks.Task].GetMethod('RunSynchronously', [type[]]@()))

        $thread = [System.Threading.Thread]::new($start)
        $thread.SetApartmentState([System.Threading.ApartmentState]::STA)
        $thread.IsBackground = $true
        $thread.Start()
    }
    catch {
        if ($null -ne $powerShell) { $powerShell.Dispose() }
        $runspace.Dispose()
        throw
    }

    $script:HelpWindows += [pscustomobject]@{
        Thread     = $thread
        Task       = $task
        PowerShell = $powerShell
        Runspace   = $runspace
    }

    # The script answers once the window is up, or when it gave up.
    $null = $shown.Wait(10000)
    if ($task.IsCompleted) {
        # Before the release: the errors are read from the pipeline.
        $message = @($powerShell.Streams.Error | ForEach-Object -Process { $_.Exception.Message }) -join ' '
        Remove-BsnClosedHelpWindows
        Write-Warning -Message ("Get-BsnHelp could not open a window for help that reads right to left{0}." -f $(if ($message) { ": $message" } else { '' }))
        return $false
    }
    return $true
}

<#
    The window, as it runs on the thread of its own runspace. ASCII only,
    like every script of the repository: it holds no Persian text, the
    lines it shows come in as a parameter.

    param($Rows, $Title, $Shown, $CallerRunspace, $DocumentScript)
        $Rows            the lines of the help, as Get-BsnHelpWindowLine answers them
        $Title           the title of the window
        $Shown           set when the window is up, and when the script gave up
        $CallerRunspace  the runspace that asked for the window: when it ends, the window closes
        $DocumentScript  the text of $script:BsnHelpWindowDocumentScript: a script of
                         another session state does not run here as it is, its text does
#>
$script:BsnHelpWindowScript = {
    param($Rows, $Title, $Shown, $CallerRunspace, $DocumentScript)

    $ErrorActionPreference = 'Stop'
    try {
        Add-Type -AssemblyName 'PresentationFramework'

        $xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        Title="Help" Width="820" Height="640" MinWidth="420" MinHeight="240"
        WindowStartupLocation="CenterScreen" SnapsToDevicePixels="True"
        FontFamily="Segoe UI" FontSize="14"
        AutomationProperties.Name="{Binding Title, RelativeSource={RelativeSource Self}}">
    <DockPanel>
        <DockPanel DockPanel.Dock="Top" Margin="10,8,10,6">
            <TextBlock Text="Find:" VerticalAlignment="Center" Margin="0,0,8,0" />
            <TextBox Name="SearchBox" Width="240" VerticalAlignment="Center" HorizontalAlignment="Left" />
            <TextBlock Name="MatchCount" VerticalAlignment="Center" Margin="12,0,0,0" Foreground="#FF595959" />
        </DockPanel>
        <FlowDocumentScrollViewer Name="Viewer" DockPanel.Dock="Bottom" Margin="10,0,10,10"
                                  IsToolBarVisible="False" VerticalScrollBarVisibility="Auto" />
    </DockPanel>
</Window>
'@
        $window = [System.Windows.Markup.XamlReader]::Parse($xaml)
        $window.Title = $Title
        $searchBox = $window.FindName('SearchBox')
        $matchCount = $window.FindName('MatchCount')
        $viewer = $window.FindName('Viewer')

        # The document, once and after every change of the search: made
        # by the script that the module sent along.
        $script:Rows = $Rows
        $script:DocumentScript = [scriptblock]::Create($DocumentScript)
        function Write-BsnWindowDocument {
            $document = & $script:DocumentScript $script:Rows $searchBox.Text
            $viewer.Document = $document
            $matchCount.Text = if ($searchBox.Text) { '{0} match(es)' -f $document.Tag } else { '' }
        }

        $searchBox.Add_TextChanged({ Write-BsnWindowDocument })
        $window.Add_PreviewKeyDown({ if ($args[1].Key -eq [System.Windows.Input.Key]::Escape) { $window.Close() } })

        Write-BsnWindowDocument

        # The message loop is that of an Application: it ends when the
        # window closes, with no handler of the Closed event (see Show-BsnHelpWindow).
        $application = [System.Windows.Application]::Current
        if ($null -eq $application) {
            $application = [System.Windows.Application]::new()
        }
        $window.Add_ContentRendered({ $Shown.Set() })

        # A message loop keeps the process alive (see Show-BsnHelpWindow):
        # so the loop ends when the runspace that asked for the window
        # ends. Its state is read from here, a property of another
        # thread's object, and the application is shut down on this one.
        if ($CallerRunspace) {
            $watch = [System.Windows.Threading.DispatcherTimer]::new()
            $watch.Interval = [TimeSpan]::FromMilliseconds(500)
            $watch.Add_Tick({
                if ([string]$CallerRunspace.RunspaceStateInfo.State -in @('Closing', 'Closed', 'Broken', 'Disconnected')) {
                    $watch.Stop()
                    $application.Shutdown()
                }
            })
            $watch.Start()
        }
        $application.Run($window)
    }
    catch {
        Write-Error -Message ("The window of Get-BsnHelp could not be shown: {0}" -f $_.Exception.Message) -ErrorAction 'Continue'
        $Shown.Set()
    }
}
