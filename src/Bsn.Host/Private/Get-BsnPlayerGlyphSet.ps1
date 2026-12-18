<#
.SYNOPSIS
    Returns the glyph set of the playback player's status line.

.DESCRIPTION
    Pure helper (no console interaction). The status line has one layout in
    two spellings: Unicode glyphs on a console that renders UTF-8, and an
    ASCII-safe set everywhere else - a console whose output encoding could
    not be switched to UTF-8 (legacy conhost at an OEM codepage) would turn
    the glyphs into '?' or mojibake. The ASCII fallback is the one the Pester
    tests pin exactly, so it is built from literals; the Unicode glyphs are
    built from their code points to keep this file ASCII-only.
#>
function Get-BsnPlayerGlyphSet {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [switch]$Unicode
    )

    if ($Unicode.IsPresent) {
        $escape = [string][char]27
        $pausedTag = ([string][char]0x27E8) + 'PAUSED' + ([string][char]0x27E9)
        return @{
            Play         = [string][char]0x25B6
            Pause        = ([string][char]0x275A) * 2
            End          = [string][char]0x25A0
            Fill         = [string][char]0x2588
            Empty        = [string][char]0x2591
            Rule         = [string][char]0x2500
            SeekForward  = ([string][char]0x27E9) * 3
            SeekBackward = ([string][char]0x27E8) * 3
            To           = [string][char]0x2192
            LeftRight    = ([string][char]0x2190) + ([string][char]0x2192)
            UpDown       = ([string][char]0x2191) + ([string][char]0x2193)
            Times        = [string][char]0x00D7
            PlusMinus    = [string][char]0x00B1
            Pipe         = [string][char]0x2502
            PausedTag    = ($escape + '[7m ' + $pausedTag + ' ' + $escape + '[27m')
        }
    }

    return @{
        Play         = '>'
        Pause        = '||'
        End          = '='
        Fill         = '#'
        Empty        = '.'
        Rule         = '-'
        SeekForward  = '>>>'
        SeekBackward = '<<<'
        To           = '->'
        LeftRight    = '<-/->'
        UpDown       = 'Up/Down'
        Times        = 'x'
        PlusMinus    = '+-'
        Pipe         = '|'
        PausedTag    = ' <PAUSED>'
    }
}
