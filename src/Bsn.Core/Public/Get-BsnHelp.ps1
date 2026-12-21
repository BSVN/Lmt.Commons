<#
.SYNOPSIS
    Shows PowerShell help in a chosen UI culture (language).

.DESCRIPTION
    Get-BsnHelp wraps the native Get-Help cmdlet and adds one parameter:
    -UICulture. Without it, Get-BsnHelp behaves exactly like Get-Help.
    With it, the help content is resolved in that culture instead of the
    UI culture of the current session.

    PowerShell keeps help in culture-named folders (en-US, nl-NL, de-DE,
    ...) and installs it with Update-Help -UICulture. Native Get-Help
    always reads the folder of the session's own UI culture, so help that
    exists in a second language cannot be shown without changing the
    culture of the whole session. Get-BsnHelp closes that gap while the
    -UICulture parameter proposed for Get-Help itself
    (PowerShell/PowerShell#28384) is pending.

    Help has to exist for a culture. At the time of writing, the help
    that Microsoft publishes for the PowerShell modules themselves is
    English only (Update-Help offers en-US for them), on Windows
    PowerShell 5.1 as on PowerShell 7. -UICulture is for the modules and
    scripts that ship their help in more than one culture, for example
    modules written in your organization.

    What -UICulture affects:

    - about_ topics that exist in culture folders.
    - Command help of modules that ship XML (MAML) help files in culture
      folders.
    - XML help of a script that points at its help file with a comment
      directive (see the last example) and has that file in a culture
      folder next to it.

    What it does not change: comment-based help has exactly one language,
    and Get-Help gives it precedence over the XML help of a culture
    folder. A command whose help is written as comments in its script
    file - which is how the Bsn.* modules document their commands -
    therefore shows the same text in every culture when you ask Get-Help.
    Get-BsnHelp gets around that for a command of a module that ships XML
    help next to the comment-based help: the help session gets a copy of
    the module without the comment blocks and resolves the command there,
    so the XML help of the culture is shown. A command documented as
    comments only shows its comment-based help, in every culture.

    The Bsn.* modules themselves ship their help in a second culture,
    Persian (fa-IR): their about topics, and the help of their commands as
    XML (MAML) help files built from the Persian cmdlet pages of the
    online help site. Get-BsnHelp about_Bsn.Core -UICulture fa-IR shows
    the one, Get-BsnHelp Suspend-Computer -UICulture fa-IR -Full the
    other.

    The engine falls back the usual way: the requested culture, then its
    parent, then en-US and en. Asking for nl-BE without Dutch (Belgium)
    help returns the Dutch help if it exists and the English help
    otherwise.

    A culture-specific lookup runs in an isolated help session of its own,
    one per culture, so that the lookup cannot disturb Get-Help in your
    session: once the engine has resolved the help file of a command, it
    keeps using that file, and a culture switch in your own session would
    leave Get-Help serving the wrong language for the rest of the session.
    The sessions are closed when Bsn.Core is removed.

    Modules you imported from the PowerShell module path are found in the
    help session automatically. A module you imported from somewhere else
    (a source checkout, for example) is made available there by its path.
    A name that the help session cannot see at all, such as a function
    that exists only in your session, is looked up in your session.

.PARAMETER Name
    The name of the command or help topic to show. Without it, Get-BsnHelp
    shows the overview of the help system. Accepts pipeline input, by
    value and by property name, like Get-Help. Tab completion offers what
    it offers for Get-Help: commands, script files and about topics.

.PARAMETER UICulture
    The UI culture to show the help in, for example nl-NL, de-DE or en-US.
    Without it, Get-BsnHelp behaves exactly like Get-Help. Asking for the
    UI culture of the current session is the same as not specifying it.
    The alias -Language is available as well.

.PARAMETER Path
    The provider path to show provider-specific help for, as in
    Get-Help Get-Item -Path Cert:. This is the -Path parameter of
    Get-Help.

.PARAMETER Category
    Limits the search to the given help categories, for example Cmdlet,
    Function or HelpFile. This is the -Category parameter of Get-Help:
    Get-Help itself validates the values, so the accepted categories are
    the ones of the PowerShell version in use (run
    Get-Help Get-Help -Parameter Category to see them). Tab completion
    offers those.

.PARAMETER Component
    Shows only help with the given component value. This is the -Component
    parameter of Get-Help.

.PARAMETER Functionality
    Shows only help with the given functionality value. This is the
    -Functionality parameter of Get-Help.

.PARAMETER Role
    Shows only help with the given role value. This is the -Role parameter
    of Get-Help.

.PARAMETER Full
    Shows the complete help article for a command, including parameter
    descriptions and examples.

.PARAMETER Detailed
    Adds parameter descriptions and examples to the basic help display.

.PARAMETER Examples
    Shows only the Name, Synopsis and Examples sections of the help.

.PARAMETER Parameter
    Shows only the detailed help of the given parameters. Wildcards are
    allowed. Several parameters can be given at once on every PowerShell
    version: where the native Get-Help takes one parameter name per call
    (Windows PowerShell 5.1), they are looked up one after the other.

.INPUTS
    System.String
        A command name or help topic, by value or by property name.

.OUTPUTS
    System.Management.Automation.PSObject
        The help objects that Get-Help returns for the same arguments,
        with all their properties.

.EXAMPLE
    Get-BsnHelp Get-ChildItem

    Same as Get-Help Get-ChildItem: the help in the UI culture of the
    session.

.EXAMPLE
    Get-BsnHelp Get-ContosoReport -UICulture nl-NL

    The help of a command in Dutch, without changing the UI culture of the
    session. Contoso stands for any module that ships its help in several
    cultures: this one has the Dutch help in its nl-NL folder. For a
    module without Dutch help, the English help is shown.

.EXAMPLE
    Get-BsnHelp about_ContosoBackup -Language de-DE

    The about_ContosoBackup topic in German, using the -Language alias.

.EXAMPLE
    Update-Help -Module ContosoReporting -UICulture nl-NL
    Get-BsnHelp Get-ContosoReport -UICulture nl-NL

    Installs the Dutch help of a module that publishes it, then shows it.
    Get-Help on its own would keep showing the help in the UI culture of
    the session.

.EXAMPLE
    Get-BsnHelp Get-ContosoReport -UICulture nl-NL -Examples

    Shows only the examples, in Dutch.

.EXAMPLE
    Get-Command -Name '*-BsnTranscript' | Get-BsnHelp

    Shows the help of every command the pipeline delivers, by property
    name.

.EXAMPLE
    Get-BsnHelp .\build.ps1 -UICulture nl-NL -Full

    The full help of a script in Dutch, when the script names its help
    file with an .EXTERNALHELP comment and that file exists in a culture
    folder next to the script (nl-NL\build.ps1-help.xml).

.NOTES
    -Online and -ShowWindow are not forwarded: they open help outside the
    console. Use Get-Help for them.

    In a restricted language mode (ConstrainedLanguage, which a
    system-wide script policy can impose) PowerShell does not let a module
    create the help session. Get-BsnHelp then works like Get-Help without
    -UICulture, and -UICulture for another culture reports that it cannot
    switch.

    $PSDefaultParameterValues entries written for Get-Help do not apply to
    Get-BsnHelp. Keys for Get-BsnHelp do, which is one way to set a
    default language for the session:

        $PSDefaultParameterValues['Get-BsnHelp:UICulture'] = 'nl-NL'

    The request for a -UICulture parameter on Get-Help itself is tracked
    in https://github.com/PowerShell/PowerShell/issues/28384.

.LINK
    https://bsvn.github.io/Lmt.Commons/en-US/Get-BsnHelp.html
#>
function Get-BsnHelp {
    [CmdletBinding(DefaultParameterSetName = 'AllUsersView')]
    [OutputType('System.Management.Automation.PSObject')]
    param(
        # Tab completion offers what it offers for the name of Get-Help:
        # commands, script files and about topics (issue #53). The engine
        # completes that name by COMMAND NAME, for help and Get-Help only,
        # so the word is handed to it as if Get-Help had been typed. The
        # script block runs where the engine completes, not in this module:
        # engine commands only. The engine passes five arguments; the third
        # is the word as typed. It goes into the line as it is, as the
        # parser reads it in argument position (measured: a=b, a@b, a!b,
        # a+b, a#b, ..\x and ~\ arrive as one word). Only a word that could
        # change the parse - whitespace, a quote, a dollar sign, a
        # redirection or an operator, or a leading @, # or [ - goes into
        # single quotes; a word that starts with a quote is a fragment the
        # parser reads as it is. The engine quotes every result it gives
        # for a quoted word, and finds no about topic for one (both
        # measured), so no other word is quoted.
        [Parameter(Position = 0, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateNotNullOrEmpty()]
        [ArgumentCompleter({
                $word = [string]$args[2]
                if (-not ($word.StartsWith("'") -or $word.StartsWith('"')) -and $word -match '[ \t\r\n''"`$|&;(),{}<>]|^[@#\[]') {
                    $word = "'" + $word.Replace("'", "''") + "'"
                }
                $line = 'Get-Help ' + $word
                (TabExpansion2 -inputScript $line -cursorColumn $line.Length).CompletionMatches
            })]
        [string]$Name,

        [Parameter()]
        [Alias('Language')]
        [ValidateScript({
                if ([string]::IsNullOrEmpty($_.Name)) {
                    throw 'The UI culture must name a language, for example en-US or nl-NL. The invariant culture has no language.'
                }
                $true
            })]
        [System.Globalization.CultureInfo]$UICulture,

        [Parameter()]
        [string]$Path,

        # No ValidateSet here on purpose: Get-Help validates the categories
        # against the set of the PowerShell version in use, and completes
        # them the same way (the script block of -Name, for -Category).
        [Parameter()]
        [ArgumentCompleter({
                $word = [string]$args[2]
                if (-not ($word.StartsWith("'") -or $word.StartsWith('"')) -and $word -match '[ \t\r\n''"`$|&;(),{}<>]|^[@#\[]') {
                    $word = "'" + $word.Replace("'", "''") + "'"
                }
                $line = 'Get-Help -Category ' + $word
                (TabExpansion2 -inputScript $line -cursorColumn $line.Length).CompletionMatches
            })]
        [string[]]$Category,

        [Parameter()]
        [string[]]$Component,

        [Parameter()]
        [string[]]$Functionality,

        [Parameter()]
        [string[]]$Role,

        [Parameter(ParameterSetName = 'AllUsersView')]
        [switch]$Full,

        [Parameter(ParameterSetName = 'DetailedView', Mandatory = $true)]
        [switch]$Detailed,

        [Parameter(ParameterSetName = 'Examples', Mandatory = $true)]
        [switch]$Examples,

        [Parameter(ParameterSetName = 'Parameters', Mandatory = $true)]
        [string[]]$Parameter
    )

    begin {
        # Exactly the parameters declared above go to the native Get-Help
        # (all but -UICulture), so nothing has to be kept in step by hand.
        # The AST of a function is a FunctionDefinitionAst: its parameter
        # block sits on its body.
        $declaredParameter = @(
            $PSCmdlet.MyInvocation.MyCommand.ScriptBlock.Ast.Body.ParamBlock.Parameters |
                ForEach-Object -Process { $_.Name.VariablePath.UserPath }
        )

        # Windows PowerShell 5.1: -Parameter of Get-Help takes one parameter
        # name. PowerShell 7: it takes several. Where it takes one, the
        # names are looked up one after the other (see the process block).
        $nativeHelp = Get-Command -Name 'Microsoft.PowerShell.Core\Get-Help'
        $nativeTakesParameterArray = $nativeHelp.Parameters['Parameter'].ParameterType -ne [string]
    }

    process {
        $nativeArguments = Get-BsnHelpNativeParameter -BoundParameters $PSBoundParameters -DeclaredParameter $declaredParameter

        # One request for the native Get-Help. Only where it cannot take
        # several parameter names at once, one request per name.
        # (.Keys -contains rather than ContainsKey(): see
        # Get-BsnHelpNativeParameter.)
        $requests = @(,$nativeArguments)
        if ($PSBoundParameters.Keys -contains 'Parameter' -and -not $nativeTakesParameterArray) {
            $requests = @(
                foreach ($parameterName in $Parameter) {
                    $request = $nativeArguments.Clone()
                    $request['Parameter'] = $parameterName
                    $request
                }
            )
        }

        # A culture other than the one this session already uses needs a
        # help session of its own. (The -eq operator rather than
        # CultureInfo.Equals(): a restricted language mode forbids that
        # method call on Windows PowerShell 5.1.)
        $needsHelpSession = $false
        if ($PSBoundParameters.Keys -contains 'UICulture') {
            $needsHelpSession = [System.Threading.Thread]::CurrentThread.CurrentUICulture -ne $UICulture
        }

        if ($needsHelpSession -and $script:LanguageMode -ne 'FullLanguage') {
            # A restricted language mode (ConstrainedLanguage, for example)
            # does not let this module create a runspace or switch a thread
            # culture. Say so once, here, instead of failing further down
            # with one such error after the other. This branch has to work
            # in exactly that mode: cmdlets only, no .NET constructors.
            Write-Error -Message (
                "Get-BsnHelp cannot show help in UI culture '{0}' in this session. A culture-specific lookup needs a help session of its own, and the language mode of this module ({1}) does not allow creating one. Without -UICulture, Get-BsnHelp works like Get-Help here." -f $UICulture.Name, $script:LanguageMode
            ) -ErrorId 'BsnHelpSessionNotAvailable' -Category 'OperationStopped' -TargetObject $UICulture -ErrorAction 'Stop'
        }

        foreach ($request in $requests) {
            $found = $false
            if ($needsHelpSession) {
                Write-Verbose -Message ("Looking up help for '{0}' in UI culture '{1}'." -f $Name, $UICulture.Name)

                # The objects are collected first and then written one by one:
                # whether there are any decides between this result and the
                # lookup below, and that must not show up in the output.
                # A command documented as comments keeps that help in every
                # culture; when its module ships XML help, the session shows
                # that instead (-PreferXmlHelp: a copy of the module without
                # the comments). Without XML help for the command there, the
                # session says nothing and the lookup below shows the
                # comment-based help.
                $helpObjects = @(Invoke-BsnHelpLookup -Cmdlet $PSCmdlet -UICulture $UICulture -Arguments $request -PreferXmlHelp)
                if ($helpObjects.Count -gt 0) {
                    $found = $true
                    foreach ($helpObject in $helpObjects) {
                        # Into the output as it is. Not through
                        # $PSCmdlet.WriteObject, which would strip a help
                        # object of its members (see Invoke-BsnHelpLookup).
                        $helpObject
                    }
                }
                else {
                    Write-Verbose -Message ("The help session has no result for '{0}'. Looking it up in this session instead." -f $Name)
                }
            }

            if (-not $found) {
                # The session's own culture, or a name only this session
                # knows: plain Get-Help, right here.
                Microsoft.PowerShell.Core\Get-Help @request
            }
        }
    }
}
