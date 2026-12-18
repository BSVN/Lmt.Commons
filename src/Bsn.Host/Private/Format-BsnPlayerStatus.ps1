<#
.SYNOPSIS
    Builds the text of the playback player's status line.

.DESCRIPTION
    Pure helper (no console interaction): formats the player state into the
    fields of the status chrome - the progress line (state glyph, clock,
    bar, percentage, speed), the key hints of the current state, and the
    title/details rows of the start frame. It returns text only: where the
    lines go (a status bar pinned to the bottom of the console, or plain
    lines when no bar can be drawn) is decided by the caller.

    The layout is width-aware, because a status line must never wrap and
    scroll the replayed stream: the bar takes the columns left over by the
    fixed fields, the hints line lists only the keys that fit and is dropped
    entirely below 60 columns. Inverse video marks the paused state in the
    Unicode glyph set; the ASCII set has no escape sequences.
#>
function Format-BsnPlayerStatus {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$Play,

        [Parameter(Mandatory = $true)]
        [hashtable]$Info,

        [Parameter(Mandatory = $true)]
        [hashtable]$Glyphs,

        [int]$Width = 80,

        [int]$ConsoleHeight = 0,

        [switch]$Interactive
    )

    $invariantCulture = [System.Globalization.CultureInfo]::InvariantCulture
    $usableWidth = $Width - 1   # never write the last console column: it would wrap

    $clock = Format-BsnPlaybackClock -Seconds $Play.Position
    $total = Format-BsnPlaybackClock -Seconds ([double]$Info.Duration)

    $fraction = 1.0
    if ([double]$Info.Duration -gt 0) {
        $fraction = [math]::Min(1.0, ([double]$Play.Position / [double]$Info.Duration))
    }
    if ($fraction -lt 0) { $fraction = 0.0 }

    $percentText = [string]::Format($invariantCulture, '{0:0.0}', ($fraction * 100))
    $speedText = [string]::Format($invariantCulture, '{0:0.0#}', [double]$Play.Speed)

    # The state field: right after a seek it shows the jump for a moment
    # (the clock has already moved, the bar follows), otherwise the state.
    # The paused tag shows in both, so a pause right after a seek is seen.
    $seekActive = ($null -ne $Play.SeekLabel) -and ($Play.Wall -lt $Play.SeekWall)
    if ($seekActive) {
        $seekGlyph = if (([string]$Play.SeekLabel).StartsWith('-')) { $Glyphs.SeekBackward } else { $Glyphs.SeekForward }
        $prefix = '{0} {1} {2} {3} / {4}' -f $seekGlyph, $Play.SeekLabel, $Glyphs.To, $clock, $total
    }
    else {
        $stateGlyph = switch ($Play.Mode) {
            'Paused' { $Glyphs.Pause }
            'Ended' { $Glyphs.End }
            default { $Glyphs.Play }
        }
        $prefix = '{0} {1} / {2}' -f $stateGlyph, $clock, $total
    }
    if ($Play.Mode -eq 'Paused') {
        $prefix += $Glyphs.PausedTag
    }

    $suffix = '  {0}%  {1}{2}' -f $percentText, $Glyphs.Times, $speedText
    $bar = ''
    # The bar takes the columns the fixed fields leave (measured as the
    # console shows them: an inverse-video tag's escape sequences are
    # invisible): two spaces on each side of it, plus its two brackets.
    $barLength = $usableWidth - (Get-BsnConsoleTextWidth -Text $prefix) - $suffix.Length - 6
    if ($barLength -ge 4) {
        $fillLength = [int][math]::Round($barLength * $fraction)
        $bar = '[{0}{1}]  ' -f ($Glyphs.Fill * $fillLength), ($Glyphs.Empty * ($barLength - $fillLength))
    }

    $progress = '{0}  {1}{2}' -f $prefix, $bar, $suffix

    # Key hints: the keys valid in the current state, in display order. They
    # are ADDED by priority (pause, quit, then the rest), so the keys that
    # matter most survive on a narrow console, and written in display order.
    $hints = ''
    if ($Interactive.IsPresent -and ($Width -ge 60)) {
        $pauseText = if ($Play.Mode -eq 'Paused') { 'Space resume' } elseif ($Play.Mode -eq 'Start') { 'Space play' } else { 'Space pause' }
        $seekText = if ($Play.Mode -eq 'Paused') { 'seek' } else { '{0}5s' -f $Glyphs.PlusMinus }
        $jumpText = if ($Play.Mode -eq 'Paused') { 'seek' } else { '{0}30s' -f $Glyphs.PlusMinus }
        $hintTexts = @{
            Pause   = $pauseText
            Quit    = 'q quit'
            Seek    = '{0} {1}' -f $Glyphs.LeftRight, $seekText
            HomeEnd = 'Home/End'
            Replay  = 'r replay'
            Speed   = '+/- speed'
            Jump    = '{0} PgUp/PgDn {1}' -f $Glyphs.UpDown, $jumpText
        }
        $hintPriority = @{ Pause = 1; Quit = 2; Seek = 3; HomeEnd = 4; Replay = 5; Speed = 6; Jump = 7 }
        $hintKeys = switch ($Play.Mode) {
            'Start' { @('Pause', 'Quit') }
            'Ended' { @('Replay', 'Quit') }
            default { @('Pause', 'Seek', 'Jump', 'HomeEnd', 'Replay', 'Speed', 'Quit') }
        }

        $chosen = [System.Collections.Generic.List[string]]::new()
        foreach ($hintKey in ($hintKeys | Sort-Object -Property { $hintPriority[$_] })) {
            $trial = @($chosen) + @($hintKey)
            $ordered = $trial | Sort-Object -Property { [array]::IndexOf($hintKeys, $_) }
            $candidate = ($ordered | ForEach-Object -Process { $hintTexts[$_] }) -join (' {0} ' -f $Glyphs.Pipe)
            if ($candidate.Length -le $usableWidth) {
                $chosen.Add($hintKey)
            }
        }

        $hints = (($chosen | Sort-Object -Property { [array]::IndexOf($hintKeys, $_) }) | ForEach-Object -Process { $hintTexts[$_] }) -join (' {0} ' -f $Glyphs.Pipe)
    }

    # The start frame, shown by the interactive player before the first key.
    $fileSizeText = '{0} B' -f [double]$Info.FileSizeBytes
    if ([double]$Info.FileSizeBytes -ge 1MB) {
        $fileSizeText = [string]::Format($invariantCulture, '{0:0.0} MB', ([double]$Info.FileSizeBytes / 1MB))
    }
    elseif ([double]$Info.FileSizeBytes -ge 1KB) {
        $fileSizeText = [string]::Format($invariantCulture, '{0:0} KB', ([double]$Info.FileSizeBytes / 1KB))
    }
    $castSizeText = ''
    if (($Info.CastWidth -gt 0) -and ($Info.CastHeight -gt 0)) {
        $castSizeText = ' (cast {0}x{1})' -f $Info.CastWidth, $Info.CastHeight
    }
    $title = 'Bsn.Host transcript player  -  {0}' -f $Info.FileName
    $details = ''
    if ($Width -ge 60) {
        $details = '  duration {0} ({1} events, {2})   console {3}x{4}{5}' -f $total, $Info.EventCount, $fileSizeText, $Width, $ConsoleHeight, $castSizeText
    }

    $separator = ''
    if ($usableWidth -gt 0) {
        $separator = [string]$Glyphs.Rule * $usableWidth
    }

    return [pscustomobject]@{
        Progress  = $progress
        Hints     = $hints
        Title     = $title
        Details   = $details
        Separator = $separator
    }
}
