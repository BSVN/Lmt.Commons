<#
.SYNOPSIS
    Creates a help-only copy of a module: the module without the comment-based help of its functions.

.DESCRIPTION
    Get-Help finds the comment-based help of a function through the file
    the function was defined in (measured on Windows PowerShell 5.1 and
    PowerShell 7): a function that is defined again from its definition
    text still shows it. The comment blocks have to be gone from a FILE,
    and the module has to be loaded from that file: this function writes
    such a copy of a module to a folder of its own under the temp folder.

    The copy is the module folder without its tests and build outputs,
    with every comment block that starts with a help keyword (.SYNOPSIS,
    .DESCRIPTION, .PARAMETER, ...) removed from the script files. Only
    those blocks go: everything else in the files stays as it is, the
    other comments, the using statements and the parameter blocks
    included, so the copy imports exactly like the module and has the
    same commands, parameters and culture folders - it just has no
    comment-based help to put in front of the XML help.

    The paths come from the help session (Get-BsnHelpCommandModule in
    the worker), not from the caller's session: the caller does not have
    to have the module loaded. One copy serves every help session: it is
    the same for all cultures.

.PARAMETER ModuleName
    The name of the module.

.PARAMETER ModuleBase
    The folder of the module.

.PARAMETER RootModulePath
    The path of the root module file of the module (the path a module
    object reports as its Path). The copy is imported through the copy
    of that file.

.EXAMPLE
    New-BsnHelpXmlCopy -ModuleName Bsn.SystemManagement -ModuleBase src\Bsn.SystemManagement -RootModulePath src\Bsn.SystemManagement\Bsn.SystemManagement.psm1

    The path of the root module file of the copy, to import it from.

.NOTES
    Part of Bsn.Core.
#>
function New-BsnHelpXmlCopy {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Writes a copy of a module to the temp folder of the process, which the module removes again with its help sessions; nothing outside the process changes that -WhatIf could preview.')]
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ModuleName,

        [Parameter(Mandatory = $true)]
        [string]$ModuleBase,

        [Parameter(Mandatory = $true)]
        [string]$RootModulePath
    )

    $copyRoot = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath ('Bsn.Core-HelpCopy-{0}-{1}' -f $PID, [guid]::NewGuid().ToString('N'))
    $copyDirectory = Join-Path -Path $copyRoot -ChildPath $ModuleName
    try {
        $null = New-Item -ItemType Directory -Path $copyDirectory -Force
        Get-ChildItem -LiteralPath $ModuleBase |
            Where-Object { $_.Name -notin @('tests', 'obj') } |
            Copy-Item -Destination $copyDirectory -Recurse -Force

        foreach ($file in (Get-ChildItem -LiteralPath $copyDirectory -Recurse -File -Include '*.ps1', '*.psm1')) {
            $bytes = [System.IO.File]::ReadAllBytes($file.FullName)
            # ReadAllText detects the encoding from the BOM and drops it.
            $text = [System.IO.File]::ReadAllText($file.FullName)
            $withoutHelp = [regex]::Replace($text, '(?s)<#\s*\.[A-Za-z]+.*?#>[ \t]*\r?\n?', '')
            if ($withoutHelp.Length -eq $text.Length) {
                continue
            }

            $hasBom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
            [System.IO.File]::WriteAllText($file.FullName, $withoutHelp, (New-Object System.Text.UTF8Encoding($hasBom)))
        }
    }
    catch {
        Remove-Item -LiteralPath $copyRoot -Recurse -Force -ErrorAction SilentlyContinue
        throw
    }

    # Imported through the copy of the root module file, not through the
    # manifest: the manifest would make the fresh session resolve the
    # RequiredModules of the module (Bsn.Common) on the module path,
    # which a source checkout is not on. The root module file loads the
    # same functions, and with them the help (the mirror of an
    # off-module-path module is imported the same way).
    return (Join-Path -Path $copyDirectory -ChildPath (Split-Path -Leaf -Path $RootModulePath))
}
