<#
.SYNOPSIS
    Probes what the console offers the playback player.

.DESCRIPTION
    Console seam (issue #19): reports whether standard input can deliver
    keys (not redirected), whether standard output is a console a status bar
    can be drawn on, and the console's size. Every probe is guarded: without
    a console (redirected standard I/O, a scheduled job, an embedded shell)
    the .NET calls throw or report zeros, and the result simply says so. The
    cmdlet decides from this what is possible - the tests mock this function
    to exercise each shape.
#>
function Test-BsnPlayerConsole {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param()

    $inputInteractive = $false
    try {
        $inputInteractive = -not [Console]::IsInputRedirected
    }
    catch {
        $inputInteractive = $false
    }

    $outputConsole = $false
    $width = 0
    $height = 0
    try {
        if (-not [Console]::IsOutputRedirected) {
            $width = [Console]::WindowWidth
            $height = [Console]::WindowHeight
            $outputConsole = (($width -gt 0) -and ($height -gt 0))
        }
    }
    catch {
        $outputConsole = $false
        $width = 0
        $height = 0
    }

    return @{
        InputInteractive = $inputInteractive
        OutputConsole    = $outputConsole
        Width            = $width
        Height           = $height
    }
}
