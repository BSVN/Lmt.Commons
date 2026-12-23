<#
    The window Get-BsnHelp opens for help that reads right to left, as a
    script block: the text Show-BsnHelpWindow (Show-BsnHelpWindow.ps1) runs
    in a runspace of its own, on a thread of its own. Its rules, each
    measured, are written down there.

    This file holds the script block and nothing else. It is its own file
    because Pester's coverage cannot observe it - the script runs in
    another runspace - and codecov.yml ignores it by name, with the
    reason; the window is verified end to end by the tests of
    Get-BsnHelp.ShowWindow.Tests.ps1 instead.

    ASCII only, like every script of the repository: it holds no Persian
    text, the lines it shows come in as a parameter.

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
