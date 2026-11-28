# yt-dlp.ps1 -- DJ-ready audio downloader for Windows (PowerShell 5.1+ and 7+)
#
# Windows port of yt-dlp.sh / yt-dlp.zsh: same 8 commands, same YTDLP_*
# environment variables, same "Artist - Title" naming and ID3 tags.
# No jq needed: dlmix parses .info.json with ConvertFrom-Json.
#
# LOAD IT (install.ps1 adds this line to your $PROFILE automatically):
#   . "C:\path\to\yt-dlp-scripts\yt-dlp.ps1"
#
# FROM CMD: use the wrappers in .\bin (dlsong.cmd, dlplaylist.cmd, ...),
# which install.ps1 puts on your user PATH.
#
# FUNCTIONS
#   dlsong     <url> [outdir]              - MP3, single track
#   dlflac     <url> [outdir]              - FLAC lossless, single track
#   dlvideo    <url> [outdir]              - MP4 video (music videos, DJ sets)
#   dlplaylist <url> [outdir]              - MP3 playlist with TRCK tags (+ optional archive)
#   dlalbum    <url> <album_name> [outdir] - MP3 playlist with explicit TALB tag
#   dlchannel  <url> [outdir]              - MP3 entire channel (archive always on)
#   dlsearch   <query> [outdir]            - MP3, top search result
#   dlmix      <url> [outdir]              - MP3/FLAC + .cue sheet from chapters/timestamps
#
# ENVIRONMENT VARIABLES
#   PowerShell:  $env:YTDLP_GENRE = 'House'      (this session only)
#   CMD:         set YTDLP_GENRE=House           (this window only)
#   Permanent:   setx YTDLP_GENRE House          (new windows only)
#
#   YTDLP_OUTDIR=D:\Music                  - default output dir (Windows only; default: your Music folder)
#   YTDLP_COOKIES_BROWSER=firefox|chrome   - pass browser cookies (age-restricted / private)
#   YTDLP_COOKIES_FILE=C:\path\cookies.txt - Netscape cookies file (Windows only; reliable alternative)
#   YTDLP_GENRE="House"                    - write TCON (genre) tag
#   YTDLP_SQUARE_THUMB=1                   - crop cover art to 1:1 square
#   YTDLP_ARCHIVE=1                        - enable --download-archive (dlplaylist/dlalbum)
#   YTDLP_ARCHIVE_NAME="name"              - override archive file name
#   YTDLP_DATE_AFTER=YYYYMMDD              - only videos uploaded after date (dlchannel)
#   YTDLP_VIDEO_FORMAT="..."               - yt-dlp format selector (dlvideo)
#   YTDLP_MIX_FORMAT=mp3|flac              - audio format for dlmix (default: mp3)
#   YTDLP_ALBUM_ARTIST="Various Artists"   - write TPE2 (album artist) tag (dlalbum)
#   YTDLP_SEARCH_PREFIX=ytsearch|scsearch  - search engine for dlsearch
#
# Archives live in %LOCALAPPDATA%\yt-dlp\archives\<name>.txt
#
# NOTE: this file is kept pure ASCII on purpose. Windows PowerShell 5.1 reads
# BOM-less files as ANSI, so non-ASCII characters here would break parsing.


# -- Internal helpers ----------------------------------------------------------

function Test-YtdlpInstalled {
  if (Get-Command yt-dlp -ErrorAction SilentlyContinue) { return $true }
  Write-Host '[yt-dlp] yt-dlp.exe was not found on PATH.' -ForegroundColor Red
  Write-Host '         Run install.ps1, or: winget install yt-dlp.yt-dlp' -ForegroundColor Red
  return $false
}

function Write-YtdlpUsage([string]$Usage) {
  Write-Host "Usage: $Usage" -ForegroundColor Yellow
  $global:LASTEXITCODE = 2
}

# Resolve the output directory: explicit arg > $env:YTDLP_OUTDIR > Music folder.
# Always returns an absolute path (relative paths and ~ resolve against the
# current PowerShell location, which is what you expect when typing them).
function Get-YtdlpOutDir([string]$OutDir) {
  if (-not $OutDir) { $OutDir = $env:YTDLP_OUTDIR }
  if (-not $OutDir) { $OutDir = [Environment]::GetFolderPath('MyMusic') }
  return $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutDir)
}

function New-YtdlpArgs {
  return ,(New-Object 'System.Collections.Generic.List[string]')
}

function Add-YtdlpArgs($List, [string[]]$Items) {
  foreach ($i in $Items) { $List.Add($i) }
}

# Extract-audio + best quality + cover art + tags (shared by every audio command).
function Add-YtdlpAudioArgs($List, [string]$Format) {
  Add-YtdlpArgs $List @('-x', '--audio-format', $Format, '--audio-quality', '0',
                        '--embed-thumbnail', '--embed-metadata')
}

# Split "Artist - Title" video titles into separate Artist (TPE1) and Title
# (TIT2) tags. The meta_ prefix writes the tags but leaves the original title
# untouched, so the file name stays "Artist - Title.mp3". Titles without
# " - " are left alone (yt-dlp prints a harmless "Could not interpret" note).
function Add-YtdlpTitleParse($List) {
  Add-YtdlpArgs $List @('--parse-metadata', 'title:(?P<meta_artist>.+?) - (?P<meta_title>.+)')
}

# Write a fixed tag value (genre, album, album_artist) to every downloaded file.
# Done in two steps so ANY text works, including spaces, colons and
# parentheses: copy a field that always exists into meta_<field>, then
# replace its whole content with the desired value.
function Add-YtdlpConstMeta($List, [string]$Field, [string]$Value) {
  if (-not $Value) { return }
  $replacement = $Value.Replace('\', '\\')   # re.sub replacement: escape backslashes
  Add-YtdlpArgs $List @('--parse-metadata', "id:(?P<meta_$Field>.+)",
                        '--replace-in-metadata', "meta_$Field", '^.*$', $replacement)
}

function Add-YtdlpCookieArgs($List) {
  if ($env:YTDLP_COOKIES_BROWSER) { Add-YtdlpArgs $List @('--cookies-from-browser', $env:YTDLP_COOKIES_BROWSER) }
  if ($env:YTDLP_COOKIES_FILE)    { Add-YtdlpArgs $List @('--cookies', $env:YTDLP_COOKIES_FILE) }
}

function Add-YtdlpGenreArgs($List) {
  Add-YtdlpConstMeta $List 'genre' $env:YTDLP_GENRE
}

# YTDLP_SQUARE_THUMB=1: centre-crop the cover to 1:1 before embedding.
# Serato and rekordbox show art in square containers; 16:9 YouTube thumbnails
# get letterboxed or stretched. The crop runs in the thumbnail conversion step
# (the embed step copies streams and cannot apply filters). The \, escapes
# survive yt-dlp's shlex split and reach ffmpeg as escaped commas.
function Add-YtdlpSquareThumbArgs($List) {
  if ($env:YTDLP_SQUARE_THUMB -ne '1') { return }
  Add-YtdlpArgs $List @('--convert-thumbnails', 'jpg', '--ppa',
    "ThumbnailsConvertor+ffmpeg_o:-c:v mjpeg -qmin 1 -qscale:v 1 -vf crop='min(iw\,ih):min(iw\,ih)'")
}

# Turn a URL (or any seed text) into a safe archive file path.
function Get-YtdlpArchivePath([string]$Seed, [switch]$Literal) {
  # -Literal: $Seed is already a name (an album), not a URL to take the last segment of.
  $name = $env:YTDLP_ARCHIVE_NAME
  if (-not $name -and $Literal) { $name = $Seed }
  if (-not $name) {
    # Drop trailing slash and channel tab suffixes so ".../@Artist/videos"
    # and ".../@Artist" share one archive, then keep the last URL segment.
    $trimmed = $Seed.TrimEnd('/') -replace '/(videos|streams|shorts|featured|releases|playlists)$', ''
    $name = $trimmed -replace '.*[/?=]', ''
  }
  $safe = ($name -replace '[ /\\]', '_') -replace '[^A-Za-z0-9_.-]', ''
  if ($safe.Length -gt 128) { $safe = $safe.Substring(0, 128) }
  if (-not $safe) { $safe = 'default' }
  $dir = Join-Path $env:LOCALAPPDATA 'yt-dlp\archives'
  New-Item -ItemType Directory -Force -Path $dir | Out-Null
  return (Join-Path $dir "$safe.txt")
}

function Get-YtdlpLineCount([string]$Path) {
  if ($Path -and (Test-Path -LiteralPath $Path)) { return @(Get-Content -LiteralPath $Path).Count }
  return 0
}

function Write-YtdlpSummary([string]$ArchivePath, [int]$ExitCode, [int]$Before) {
  if ($ArchivePath -and (Test-Path -LiteralPath $ArchivePath)) {
    $new = (Get-YtdlpLineCount $ArchivePath) - $Before
    Write-Host ''
    Write-Host "[yt-dlp] Done: $new new track(s) downloaded." -ForegroundColor Green
  } else {
    Write-Host ''
    Write-Host '[yt-dlp] Done.' -ForegroundColor Green
  }
  if ($ExitCode -ne 0) {
    Write-Host "[yt-dlp] WARNING: yt-dlp exited with code $ExitCode (some tracks may have failed)." -ForegroundColor Yellow
  }
}

# Escape a literal path fragment for use inside a yt-dlp output template.
function ConvertTo-YtdlpTemplateLiteral([string]$Text) {
  return $Text.Replace('%', '%%')
}

# Make text safe as a Windows folder name.
function ConvertTo-YtdlpSafeFolderName([string]$Text) {
  $safe = ($Text -replace '[<>:"/\\|?*\x00-\x1F]', '_').Trim().TrimEnd('.')
  if (-not $safe) { $safe = 'Album' }
  return $safe
}

# Run yt-dlp with the built argument list. Never capture this call's output
# ($x = Invoke-Ytdlp ...): yt-dlp's live progress must go straight to the
# console. Read $LASTEXITCODE afterwards instead.
function Invoke-Ytdlp($List) {
  $argv = $List.ToArray()
  & yt-dlp @argv
}

# Seconds -> cue sheet MM:SS:FF (75 frames per second; minutes may exceed 59).
function Format-YtdlpCueTime([double]$Seconds) {
  if ($Seconds -lt 0) { $Seconds = 0 }
  $whole  = [math]::Floor($Seconds)
  $frames = [math]::Min(74, [int][math]::Floor(($Seconds - $whole) * 75 + 0.0001))
  $min    = [int][math]::Floor($whole / 60)
  $sec    = [int]($whole % 60)
  return ('{0:D2}:{1:D2}:{2:D2}' -f $min, $sec, $frames)
}

function ConvertTo-YtdlpCueText([string]$Text) {
  return $Text.Replace('"', "'").Trim()
}

# Build a .cue sheet next to the audio file.
# Source order: 1) YouTube chapters from .info.json  2) timestamps in the description.
function Write-YtdlpCue([string]$AudioPath, [string]$InfoJsonPath, [string]$DescriptionPath, [string]$CuePath) {
  $tracks = New-Object 'System.Collections.Generic.List[object]'
  $source = ''
  $info = $null

  if ($InfoJsonPath -and (Test-Path -LiteralPath $InfoJsonPath)) {
    try { $info = Get-Content -LiteralPath $InfoJsonPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch { $info = $null }
    if ($info -and $info.chapters) {
      foreach ($ch in $info.chapters) {
        $tracks.Add([pscustomobject]@{ Start = [double]$ch.start_time; Title = [string]$ch.title })
      }
      $source = 'chapters'
    }
  }

  if ($tracks.Count -eq 0) {
    $desc = $null
    if ($DescriptionPath -and (Test-Path -LiteralPath $DescriptionPath)) {
      $desc = Get-Content -LiteralPath $DescriptionPath -Raw -Encoding UTF8
    } elseif ($info -and $info.description) {
      $desc = [string]$info.description
    }
    if ($desc) {
      foreach ($line in ($desc -split "`r?`n")) {
        $m = [regex]::Match($line, '(?<!\d)(?:(\d+):)?(\d{1,3}):(\d{2})(?!\d)')
        if (-not $m.Success) { continue }
        $h = 0
        if ($m.Groups[1].Success) { $h = [int]$m.Groups[1].Value }
        $start = $h * 3600 + [int]$m.Groups[2].Value * 60 + [int]$m.Groups[3].Value
        # Title = line minus the timestamp, track numbering, brackets and separators
        $title = $line.Remove($m.Index, $m.Length)
        $title = $title -replace '^\s*\d+[.)]\s*', ''
        $title = $title -replace '^\s*[\[\(]\s*[\]\)]', ''
        $title = $title -replace '^\s*[-\u2013\u2014|:]\s*', ''
        $tracks.Add([pscustomobject]@{ Start = [double]$start; Title = $title.Trim() })
      }
      if ($tracks.Count -gt 0) { $source = 'description' }
    }
  }

  if ($tracks.Count -eq 0) {
    Write-Host '[yt-dlp] No chapters or description timestamps found - cue sheet not generated.' -ForegroundColor Yellow
    return
  }

  $fileName = Split-Path -Leaf $AudioPath
  $ext = [IO.Path]::GetExtension($AudioPath).TrimStart('.').ToUpperInvariant()
  $fileType = 'WAVE'                       # cue spec: lossless files (FLAC) use WAVE
  if ($ext -eq 'MP3') { $fileType = 'MP3' }

  $lines = New-Object 'System.Collections.Generic.List[string]'
  $lines.Add(('TITLE "{0}"' -f (ConvertTo-YtdlpCueText ([IO.Path]::GetFileNameWithoutExtension($AudioPath)))))
  $lines.Add(('FILE "{0}" {1}' -f $fileName, $fileType))
  $n = 1
  foreach ($t in $tracks) {
    $lines.Add(('  TRACK {0:D2} AUDIO' -f $n))
    $tm = [regex]::Match($t.Title, '^(.+?) - (.+)$')
    if ($tm.Success) {
      $lines.Add(('    PERFORMER "{0}"' -f (ConvertTo-YtdlpCueText $tm.Groups[1].Value)))
      $lines.Add(('    TITLE "{0}"' -f (ConvertTo-YtdlpCueText $tm.Groups[2].Value)))
    } else {
      $lines.Add(('    TITLE "{0}"' -f (ConvertTo-YtdlpCueText $t.Title)))
    }
    $lines.Add(('    INDEX 01 {0}' -f (Format-YtdlpCueTime $t.Start)))
    $n++
  }

  # UTF-8 with BOM: foobar2000 and VLC detect it reliably on Windows.
  [IO.File]::WriteAllLines($CuePath, $lines.ToArray(), (New-Object System.Text.UTF8Encoding $true))
  Write-Host "[yt-dlp] Cue sheet written (from $source): $CuePath" -ForegroundColor Green
}


# -- Public functions -----------------------------------------------------------

<#
.SYNOPSIS
  Download a single track as MP3 with DJ-compatible tags.
.EXAMPLE
  dlsong "https://www.youtube.com/watch?v=XXXXXXXXXXX"
.EXAMPLE
  dlsong "https://soundcloud.com/artist/track" D:\Music\Inbox
#>
function dlsong {
  param([string]$Url, [string]$OutDir)
  if (-not $Url) { Write-YtdlpUsage 'dlsong <url> [outdir]'; return }
  if (-not (Test-YtdlpInstalled)) { return }
  $a = New-YtdlpArgs
  Add-YtdlpAudioArgs $a 'mp3'
  Add-YtdlpTitleParse $a
  Add-YtdlpGenreArgs $a
  Add-YtdlpSquareThumbArgs $a
  Add-YtdlpCookieArgs $a
  Add-YtdlpArgs $a @('--no-playlist', '-P', (Get-YtdlpOutDir $OutDir), '-o', '%(title)s.%(ext)s', $Url)
  Invoke-Ytdlp $a
}

<#
.SYNOPSIS
  Download a single track as lossless FLAC (archiving, Mixxx, foobar2000, VLC).
  rekordbox does not analyse FLAC for BPM/key: use dlsong for CDJ/XDJ export.
#>
function dlflac {
  param([string]$Url, [string]$OutDir)
  if (-not $Url) { Write-YtdlpUsage 'dlflac <url> [outdir]'; return }
  if (-not (Test-YtdlpInstalled)) { return }
  $a = New-YtdlpArgs
  Add-YtdlpAudioArgs $a 'flac'
  Add-YtdlpTitleParse $a
  Add-YtdlpGenreArgs $a
  Add-YtdlpSquareThumbArgs $a
  Add-YtdlpCookieArgs $a
  Add-YtdlpArgs $a @('--no-playlist', '-P', (Get-YtdlpOutDir $OutDir), '-o', '%(title)s.%(ext)s', $Url)
  Invoke-Ytdlp $a
}

<#
.SYNOPSIS
  Download a music video or DJ set as MP4 (merged best video + audio).
.EXAMPLE
  $env:YTDLP_VIDEO_FORMAT = 'bestvideo[height<=1080]+bestaudio/best'; dlvideo "https://..."
#>
function dlvideo {
  param([string]$Url, [string]$OutDir)
  if (-not $Url) { Write-YtdlpUsage 'dlvideo <url> [outdir]'; return }
  if (-not (Test-YtdlpInstalled)) { return }
  $fmt = $env:YTDLP_VIDEO_FORMAT
  if (-not $fmt) { $fmt = 'bestvideo+bestaudio/best' }
  $a = New-YtdlpArgs
  Add-YtdlpArgs $a @('--format', $fmt, '--merge-output-format', 'mp4', '--embed-thumbnail', '--embed-metadata')
  Add-YtdlpTitleParse $a
  Add-YtdlpCookieArgs $a
  Add-YtdlpArgs $a @('--no-playlist', '-P', (Get-YtdlpOutDir $OutDir), '-o', '%(title)s.%(ext)s', $Url)
  Invoke-Ytdlp $a
}

<#
.SYNOPSIS
  Download a full playlist as MP3s: "<Playlist>\01 - Artist - Title.mp3" + TRCK tags.
  Set $env:YTDLP_ARCHIVE = '1' to make interrupted downloads resumable.
#>
function dlplaylist {
  param([string]$Url, [string]$OutDir)
  if (-not $Url) { Write-YtdlpUsage 'dlplaylist <url> [outdir]'; return }
  if (-not (Test-YtdlpInstalled)) { return }
  $a = New-YtdlpArgs
  Add-YtdlpAudioArgs $a 'mp3'
  Add-YtdlpTitleParse $a
  Add-YtdlpArgs $a @('--parse-metadata', '%(playlist_index)s:%(track_number)s')
  Add-YtdlpGenreArgs $a
  Add-YtdlpSquareThumbArgs $a
  Add-YtdlpCookieArgs $a
  $archive = ''
  $before = 0
  if ($env:YTDLP_ARCHIVE -eq '1') {
    $archive = Get-YtdlpArchivePath $Url
    $before = Get-YtdlpLineCount $archive
    Add-YtdlpArgs $a @('--download-archive', $archive)
  }
  Add-YtdlpArgs $a @('--yes-playlist', '-P', (Get-YtdlpOutDir $OutDir),
                     '-o', '%(playlist_title)s/%(playlist_index)02d - %(title)s.%(ext)s', $Url)
  Invoke-Ytdlp $a
  $ec = $LASTEXITCODE
  Write-YtdlpSummary $archive $ec $before
}

<#
.SYNOPSIS
  Download a playlist and tag every track with an album name (TALB).
.EXAMPLE
  $env:YTDLP_ALBUM_ARTIST = 'Bicep'; dlalbum "https://..." "Bicep - Isles"
#>
function dlalbum {
  param([string]$Url, [string]$Album, [string]$OutDir)
  if (-not $Url -or -not $Album) { Write-YtdlpUsage 'dlalbum <url> <album_name> [outdir]'; return }
  if (-not (Test-YtdlpInstalled)) { return }
  $a = New-YtdlpArgs
  Add-YtdlpAudioArgs $a 'mp3'
  Add-YtdlpTitleParse $a
  Add-YtdlpArgs $a @('--parse-metadata', '%(playlist_index)s:%(track_number)s')
  Add-YtdlpConstMeta $a 'album' $Album
  Add-YtdlpConstMeta $a 'album_artist' $env:YTDLP_ALBUM_ARTIST
  Add-YtdlpGenreArgs $a
  Add-YtdlpSquareThumbArgs $a
  Add-YtdlpCookieArgs $a
  $archive = ''
  $before = 0
  if ($env:YTDLP_ARCHIVE -eq '1') {
    $archive = Get-YtdlpArchivePath $Album -Literal
    $before = Get-YtdlpLineCount $archive
    Add-YtdlpArgs $a @('--download-archive', $archive)
  }
  $folder = ConvertTo-YtdlpTemplateLiteral (ConvertTo-YtdlpSafeFolderName $Album)
  Add-YtdlpArgs $a @('--yes-playlist', '-P', (Get-YtdlpOutDir $OutDir),
                     '-o', "$folder/%(playlist_index)02d - %(title)s.%(ext)s", $Url)
  Invoke-Ytdlp $a
  $ec = $LASTEXITCODE
  Write-YtdlpSummary $archive $ec $before
}

<#
.SYNOPSIS
  Download an entire channel / artist page as MP3s: "<Uploader>\YYYYMMDD - Title.mp3".
  The archive is always on, so re-running only fetches new uploads.
.EXAMPLE
  $env:YTDLP_DATE_AFTER = '20240101'; dlchannel "https://www.youtube.com/@ArtistName"
#>
function dlchannel {
  param([string]$Url, [string]$OutDir)
  if (-not $Url) { Write-YtdlpUsage 'dlchannel <url> [outdir]'; return }
  if (-not (Test-YtdlpInstalled)) { return }
  $a = New-YtdlpArgs
  Add-YtdlpAudioArgs $a 'mp3'
  Add-YtdlpTitleParse $a
  Add-YtdlpGenreArgs $a
  Add-YtdlpSquareThumbArgs $a
  Add-YtdlpCookieArgs $a
  if ($env:YTDLP_DATE_AFTER) { Add-YtdlpArgs $a @('--dateafter', $env:YTDLP_DATE_AFTER) }
  $archive = Get-YtdlpArchivePath $Url
  $before = Get-YtdlpLineCount $archive
  Add-YtdlpArgs $a @('--download-archive', $archive, '--yes-playlist', '-P', (Get-YtdlpOutDir $OutDir),
                     '-o', '%(uploader)s/%(upload_date)s - %(title)s.%(ext)s', $Url)
  Invoke-Ytdlp $a
  $ec = $LASTEXITCODE
  Write-YtdlpSummary $archive $ec $before
}

<#
.SYNOPSIS
  Search by name and download the top result as MP3.
.EXAMPLE
  dlsearch "Bicep Glue"
.EXAMPLE
  $env:YTDLP_SEARCH_PREFIX = 'scsearch'; dlsearch "Aphex Twin unreleased"
#>
function dlsearch {
  param([string]$Query, [string]$OutDir)
  if (-not $Query) { Write-YtdlpUsage 'dlsearch <query> [outdir]'; return }
  if (-not (Test-YtdlpInstalled)) { return }
  $prefix = $env:YTDLP_SEARCH_PREFIX
  if (-not $prefix) { $prefix = 'ytsearch' }
  $a = New-YtdlpArgs
  Add-YtdlpAudioArgs $a 'mp3'
  Add-YtdlpTitleParse $a
  Add-YtdlpGenreArgs $a
  Add-YtdlpSquareThumbArgs $a
  Add-YtdlpCookieArgs $a
  Add-YtdlpArgs $a @('-P', (Get-YtdlpOutDir $OutDir), '-o', '%(title)s.%(ext)s', "${prefix}1:$Query")
  Invoke-Ytdlp $a
}

<#
.SYNOPSIS
  Download a DJ mix / live set as one audio file and generate a .cue sheet
  (from YouTube chapters, falling back to description timestamps).
.EXAMPLE
  $env:YTDLP_MIX_FORMAT = 'flac'; dlmix "https://..."
#>
function dlmix {
  param([string]$Url, [string]$OutDir)
  if (-not $Url) { Write-YtdlpUsage 'dlmix <url> [outdir]'; return }
  if (-not (Test-YtdlpInstalled)) { return }
  $fmt = $env:YTDLP_MIX_FORMAT
  if (-not $fmt) { $fmt = 'mp3' }
  # yt-dlp writes the final file path here, so we know exactly which files
  # belong to this download (no guessing from the folder contents).
  $pathFile = [IO.Path]::GetTempFileName()
  try {
    $a = New-YtdlpArgs
    Add-YtdlpAudioArgs $a $fmt
    Add-YtdlpGenreArgs $a
    Add-YtdlpSquareThumbArgs $a
    Add-YtdlpCookieArgs $a
    Add-YtdlpArgs $a @('--write-description', '--write-info-json', '--no-playlist',
                       '--print-to-file', 'after_move:filepath', $pathFile,
                       '-P', (Get-YtdlpOutDir $OutDir), '-o', '%(title)s.%(ext)s', $Url)
    Invoke-Ytdlp $a
    $ec = $LASTEXITCODE

    $audio = @(Get-Content -LiteralPath $pathFile -Encoding UTF8 | Where-Object { $_ }) | Select-Object -Last 1
    if ($audio -and (Test-Path -LiteralPath $audio)) {
      $base = Join-Path (Split-Path -Parent $audio) ([IO.Path]::GetFileNameWithoutExtension($audio))
      Write-YtdlpCue $audio "$base.info.json" "$base.description" "$base.cue"
    } else {
      Write-Host '[yt-dlp] Could not locate the downloaded file - skipping cue sheet generation.' -ForegroundColor Yellow
    }
    if ($ec -ne 0) { Write-Host "[yt-dlp] WARNING: yt-dlp exited with code $ec." -ForegroundColor Yellow }
    $global:LASTEXITCODE = $ec
  } finally {
    Remove-Item -LiteralPath $pathFile -ErrorAction SilentlyContinue
  }
}
