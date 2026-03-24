#!/usr/bin/env sh
# yt-dlp helper scripts — DJ-ready audio downloader (POSIX sh compatible)
#
# FUNCTIONS
#   dlsong     <url> [outdir]              — MP3, single track
#   dlflac     <url> [outdir]              — FLAC lossless, single track
#   dlvideo    <url> [outdir]              — MP4 video (music videos, DJ sets)
#   dlplaylist <url> [outdir]              — MP3 playlist with archive + TRCK tags
#   dlalbum    <url> <album_name> [outdir] — MP3 playlist with explicit TALB tag
#   dlchannel  <url> [outdir]              — MP3 entire channel (archive always on)
#   dlsearch   <query> [outdir]            — MP3, top YouTube search result
#   dlmix      <url> [outdir]              — MP3/FLAC + .cue sheet from timestamps
#
# ENVIRONMENT VARIABLES (apply to relevant functions)
#   YTDLP_COOKIES_BROWSER=firefox|chrome   — pass browser cookies (age-restricted / private)
#   YTDLP_GENRE="House"                    — write TCON (genre) ID3 tag
#   YTDLP_SQUARE_THUMB=1                   — crop thumbnail to square via ffmpeg
#   YTDLP_ARCHIVE=1                        — enable --download-archive (dlplaylist/dlalbum)
#   YTDLP_ARCHIVE_NAME="name"              — override archive file name
#   YTDLP_DATE_AFTER=YYYYMMDD              — only download videos after date (dlchannel)
#   YTDLP_VIDEO_FORMAT="bestvideo+bestaudio/best"  — override video format (dlvideo)
#   YTDLP_MIX_FORMAT=mp3|flac             — audio format for dlmix (default: mp3)
#
# SOURCE THIS FILE:
#   . ~/yt-dlp-scripts/yt-dlp.sh
#
# ────────────────────────────────────────────────────────────────────────────
# OUTPUT NAMING CONVENTION
# ────────────────────────
# Files are named using the pattern:  "Artist - Title.mp3"
# This is intentional and critical for DJ software compatibility:
#
#   Mixxx       — reads Artist/Title from ID3 tags; also falls back to
#                 parsing the filename as "Artist - Title" when tags are absent
#   Serato DJ   — imports Artist and Title from ID3v2 tags; the filename
#                 pattern "Artist - Title" matches its auto-tagging heuristic
#   rekordbox   — parses ID3 tags (TIT2, TPE1) for Title and Artist fields;
#                 consistent naming helps manual re-import and collection sync
#   VLC / AIMP  — fall back to filename parsing when tags are missing;
#                 "Artist - Title" is the de-facto standard they expect
#
# METADATA FIELDS WRITTEN (ID3v2 / MP4)
# ──────────────────────────────────────
#   --embed-thumbnail   → APIC (album art) — displayed in all DJ software
#   --add-metadata      → writes available fields: title, artist, album,
#                         upload date, description, webpage URL
#   --metadata-from-title → extracts Artist and Title from the video title
#                           using the regex  "Artist - Title"
#                           and maps them to ID3 TPE1 (Artist) + TIT2 (Title)
#
# PLAYLIST NAMING CONVENTION
# ──────────────────────────
# Playlist files use:  "PlaylistName/01 - Artist - Title.mp3"
#   - The numeric prefix (playlist_index) allows rekordbox and Serato to
#     sort tracks in original playlist order
#   - Zero-padded to 2 digits (%02d) so alphabetic sort stays correct at 10+ tracks
#   - The same index is also written to the TRCK (track number) ID3 frame so
#     DJ software can sort by tag rather than filename
# ────────────────────────────────────────────────────────────────────────────


# ── Internal helpers ──────────────────────────────────────────────────────────

# Resolve output directory: use $1 if provided, otherwise ~/Music
_ytdlp_outdir() {
  if [ -n "${1:-}" ]; then
    printf '%s' "$1"
  else
    printf '%s/Music' "$HOME"
  fi
}

# Derive a safe archive file name from a URL (uses last path segment / query value)
_ytdlp_name_from_url() {
  printf '%s' "$1" | sed 's|.*[/?=]||' | tr -cd 'A-Za-z0-9_.-'
}

# Return the path to the archive file for a given name, creating the dir if needed
_ytdlp_archive_path() {
  _ar_name="${YTDLP_ARCHIVE_NAME:-$(_ytdlp_name_from_url "$1")}"
  # Sanitize: spaces/slashes → underscore, strip special chars, max 128 chars
  _ar_safe=$(printf '%s' "$_ar_name" | tr ' /' '__' | tr -cd 'A-Za-z0-9_.-' | cut -c1-128)
  _ar_dir="${HOME}/.local/share/yt-dlp/archives"
  mkdir -p "$_ar_dir"
  printf '%s/%s.txt' "$_ar_dir" "$_ar_safe"
}

# Print a download summary. $1=archive path, $2=yt-dlp exit code, $3=line count before
_ytdlp_summary() {
  _sm_archive="$1"
  _sm_exit="$2"
  _sm_before="${3:-0}"
  if [ -f "$_sm_archive" ]; then
    _sm_after=$(wc -l < "$_sm_archive" | tr -d ' ')
    _sm_new=$((_sm_after - _sm_before))
    printf '\n[yt-dlp] Done: %d new track(s) downloaded.\n' "$_sm_new"
  else
    printf '\n[yt-dlp] Done.\n'
  fi
  [ "$_sm_exit" -ne 0 ] && printf '[yt-dlp] WARNING: yt-dlp exited with code %d (some tracks may have failed).\n' "$_sm_exit"
}

# Convert HH:MM:SS or MM:SS timestamp to cue sheet MM:SS:00 format
_ytdlp_ts_to_cue() {
  _ts_in="$1"
  # Count colons to determine format
  _colons=$(printf '%s' "$_ts_in" | tr -cd ':' | wc -c | tr -d ' ')
  if [ "$_colons" -eq 2 ]; then
    _h=$(printf '%s' "$_ts_in" | cut -d: -f1)
    _m=$(printf '%s' "$_ts_in" | cut -d: -f2)
    _s=$(printf '%s' "$_ts_in" | cut -d: -f3)
    _total_m=$((_h * 60 + _m))
  else
    _total_m=$(printf '%s' "$_ts_in" | cut -d: -f1)
    _s=$(printf '%s' "$_ts_in" | cut -d: -f2)
  fi
  printf '%02d:%02d:00' "$_total_m" "$_s"
}

# Generate a .cue sheet from a yt-dlp .description or .info.json file
# $1=audio file path  $2=description file  $3=info.json file  $4=cue output path
_ytdlp_gen_cue() {
  _cue_audio="$1"
  _cue_desc="$2"
  _cue_json="$3"
  _cue_out="$4"

  _cue_title=$(basename "$_cue_audio" | sed 's/\.[^.]*$//')
  _cue_basename=$(basename "$_cue_audio")
  _cue_ext=$(printf '%s' "$_cue_audio" | sed 's/.*\.//' | tr 'a-z' 'A-Z')

  printf 'TITLE "%s"\n' "$_cue_title" > "$_cue_out"
  printf 'FILE "%s" %s\n' "$_cue_basename" "$_cue_ext" >> "$_cue_out"

  _cue_track=1

  # Prefer chapters from info.json if jq is available
  if command -v jq > /dev/null 2>&1 && [ -f "$_cue_json" ]; then
    _ch_count=$(jq '.chapters | length // 0' "$_cue_json" 2>/dev/null)
    if [ "${_ch_count:-0}" -gt 0 ]; then
      jq -r '.chapters[] | "\(.start_time)\t\(.title)"' "$_cue_json" | \
      while IFS='	' read -r _start _ctitle; do
        _sec=$(printf '%s' "$_start" | cut -d. -f1)
        _cm=$((_sec / 60))
        _cs=$((_sec % 60))
        printf '  TRACK %02d AUDIO\n' "$_cue_track" >> "$_cue_out"
        printf '    TITLE "%s"\n' "$_ctitle" >> "$_cue_out"
        printf '    INDEX 01 %02d:%02d:00\n' "$_cm" "$_cs" >> "$_cue_out"
        _cue_track=$((_cue_track + 1))
      done
      printf '[yt-dlp] Cue sheet written (from chapters): %s\n' "$_cue_out"
      return 0
    fi
  fi

  # Fall back to parsing timestamps from description file
  if [ ! -f "$_cue_desc" ]; then
    printf '[yt-dlp] No description or chapters found — cue sheet not generated.\n' >&2
    return 1
  fi

  # Match lines containing MM:SS or HH:MM:SS anywhere
  grep -E '([0-9]+:)?[0-9]{1,2}:[0-9]{2}' "$_cue_desc" | \
  while IFS= read -r _line; do
    _ts=$(printf '%s' "$_line" | grep -oE '([0-9]+:)?[0-9]{1,2}:[0-9]{2}' | head -1)
    # Strip timestamp and surrounding punctuation/numbering from line to get title
    _ctitle=$(printf '%s' "$_line" \
      | sed -E 's/^[[:space:]]*[0-9]+\.[[:space:]]*//' \
      | sed -E 's/([0-9]+:)?[0-9]{1,2}:[0-9]{2}//' \
      | sed -E 's/^[[:space:]]*[-–—][[:space:]]*//' \
      | sed 's/^[[:space:]]*//' \
      | sed 's/[[:space:]]*$//')
    [ -z "$_ts" ] && continue
    _cue_ts=$(_ytdlp_ts_to_cue "$_ts")
    printf '  TRACK %02d AUDIO\n' "$_cue_track" >> "$_cue_out"
    printf '    TITLE "%s"\n' "$_ctitle" >> "$_cue_out"
    printf '    INDEX 01 %s\n' "$_cue_ts" >> "$_cue_out"
    _cue_track=$((_cue_track + 1))
  done

  printf '[yt-dlp] Cue sheet written (from description): %s\n' "$_cue_out"
}


# ── Public functions ───────────────────────────────────────────────────────────

# Download a single song as MP3 with full DJ-compatible metadata.
# Usage: dlsong <url> [outdir]
#
# The "Artist - Title" video title format is the de-facto standard on YouTube
# for music uploads. --metadata-from-title splits it into separate TPE1/TIT2
# ID3 fields so Mixxx, Serato, and rekordbox each get discrete Artist + Title
# columns rather than the full string landing in the Title field only.
dlsong() {
  _url="$1"
  _out="$(_ytdlp_outdir "${2:-}")"
  _cookies=""
  [ -n "${YTDLP_COOKIES_BROWSER:-}" ] && _cookies="--cookies-from-browser ${YTDLP_COOKIES_BROWSER}"
  _genre_args=""
  [ -n "${YTDLP_GENRE:-}" ] && _genre_args="--parse-metadata genre:${YTDLP_GENRE}"
  _thumb_args=""
  # YTDLP_SQUARE_THUMB=1 crops the thumbnail to a 1:1 square before embedding.
  # Serato and rekordbox display art in square containers — non-square APIC art
  # gets letterboxed or stretched depending on the software version.
  [ "${YTDLP_SQUARE_THUMB:-0}" = "1" ] && _thumb_args='--ppa EmbedThumbnail:-vf crop=min(iw\,ih):min(iw\,ih)'

  # shellcheck disable=SC2086
  yt-dlp \
    -x \
    --audio-format mp3 \
    --audio-quality 0 \
    --embed-thumbnail \
    --add-metadata \
    --metadata-from-title "(?P<artist>.+?) - (?P<title>.+)" \
    $genre_args \
    $thumb_args \
    $cookies \
    --output "${_out}/%(title)s.%(ext)s" \
    "$_url"
}

# Download a single track as lossless FLAC.
# Usage: dlflac <url> [outdir]
#
# FLAC stores cover art as METADATA_BLOCK_PICTURE — supported natively by
# foobar2000, VLC, and Mixxx. rekordbox does not analyse FLAC for BPM/key;
# use MP3 for CDJ/XDJ export workflows. Best used for archiving or software
# players (Mixxx, VLC, foobar2000) where lossless quality matters.
dlflac() {
  _url="$1"
  _out="$(_ytdlp_outdir "${2:-}")"
  _cookies=""
  [ -n "${YTDLP_COOKIES_BROWSER:-}" ] && _cookies="--cookies-from-browser ${YTDLP_COOKIES_BROWSER}"
  _genre_args=""
  [ -n "${YTDLP_GENRE:-}" ] && _genre_args="--parse-metadata genre:${YTDLP_GENRE}"

  # shellcheck disable=SC2086
  yt-dlp \
    -x \
    --audio-format flac \
    --audio-quality 0 \
    --embed-thumbnail \
    --add-metadata \
    --metadata-from-title "(?P<artist>.+?) - (?P<title>.+)" \
    $genre_args \
    $cookies \
    --output "${_out}/%(title)s.%(ext)s" \
    "$_url"
}

# Download a video (music video, live DJ set, festival recording) as MP4.
# Usage: dlvideo <url> [outdir]
#
# Output is always merged to MP4/H.264 for maximum compatibility:
#   - rekordbox accepts MP4 for video tracks on CDJ-3000 / XDJ-XZ
#   - VirtualDJ and Serato Video both support MP4/H.264
# Override format: YTDLP_VIDEO_FORMAT="bestvideo[height<=1080]+bestaudio/best"
dlvideo() {
  _url="$1"
  _out="$(_ytdlp_outdir "${2:-}")"
  _fmt="${YTDLP_VIDEO_FORMAT:-bestvideo+bestaudio/best}"
  _cookies=""
  [ -n "${YTDLP_COOKIES_BROWSER:-}" ] && _cookies="--cookies-from-browser ${YTDLP_COOKIES_BROWSER}"

  # shellcheck disable=SC2086
  yt-dlp \
    --format "$_fmt" \
    --merge-output-format mp4 \
    --embed-thumbnail \
    --add-metadata \
    --metadata-from-title "(?P<artist>.+?) - (?P<title>.+)" \
    $cookies \
    --output "${_out}/%(title)s.%(ext)s" \
    "$_url"
}

# Download a full playlist as MP3s with track numbers, archive, and progress summary.
# Usage: dlplaylist <url> [outdir]
#
# TRCK tag: --parse-metadata "%(playlist_index)s:%(track_number)s" writes the
# playlist position to the ID3 TRCK frame. This means DJ software can sort by
# track number tag (not just filename), which matters when files are scattered
# across a library rather than sitting in their original folder.
#
# Zero-padded index (%02d) ensures correct alphabetic sort at 10+ tracks in
# rekordbox and Serato, which sort crates/folders by filename when no manual
# order is applied.
#
# Archive: set YTDLP_ARCHIVE=1 to enable --download-archive so interrupted
# downloads resume without re-downloading completed tracks. Archive files live
# in ~/.local/share/yt-dlp/archives/ and are keyed by playlist ID.
dlplaylist() {
  _url="$1"
  _out="$(_ytdlp_outdir "${2:-}")"
  _cookies=""
  [ -n "${YTDLP_COOKIES_BROWSER:-}" ] && _cookies="--cookies-from-browser ${YTDLP_COOKIES_BROWSER}"
  _genre_args=""
  [ -n "${YTDLP_GENRE:-}" ] && _genre_args="--parse-metadata genre:${YTDLP_GENRE}"
  _thumb_args=""
  [ "${YTDLP_SQUARE_THUMB:-0}" = "1" ] && _thumb_args='--ppa EmbedThumbnail:-vf crop=min(iw\,ih):min(iw\,ih)'
  _archive_args=""
  _archive_file=""
  _before=0
  if [ "${YTDLP_ARCHIVE:-0}" = "1" ]; then
    _archive_file="$(_ytdlp_archive_path "$_url")"
    [ -f "$_archive_file" ] && _before=$(wc -l < "$_archive_file" | tr -d ' ')
    _archive_args="--download-archive ${_archive_file}"
  fi

  # shellcheck disable=SC2086
  yt-dlp \
    -x \
    --audio-format mp3 \
    --audio-quality 0 \
    --embed-thumbnail \
    --add-metadata \
    --metadata-from-title "(?P<artist>.+?) - (?P<title>.+)" \
    --parse-metadata "%(playlist_index)s:%(track_number)s" \
    $genre_args \
    $thumb_args \
    $archive_args \
    $cookies \
    --output "${_out}/%(playlist_title)s/%(playlist_index)02d - %(title)s.%(ext)s" \
    --yes-playlist \
    "$_url"

  _ytdlp_summary "$_archive_file" "$?" "$_before"
}

# Download a playlist and tag every track with an explicit album name.
# Usage: dlalbum <url> <album_name> [outdir]
#
# Writes TALB (album) and optionally TPE2 (album artist) ID3 frames.
# This is important for DJ library organization:
#   - rekordbox groups tracks by TALB in the album browser
#   - Mixxx and foobar2000 use TALB + TPE2 for "Album Artist" grouping
#   - iTunes/Music.app uses TPE2 to avoid splitting compilations by track artist
#
# Set YTDLP_ALBUM_ARTIST="Various Artists" to write the TPE2 frame explicitly.
# YTDLP_ARCHIVE=1 enables resume on interrupted downloads.
dlalbum() {
  _url="$1"
  _album="$2"
  _out="$(_ytdlp_outdir "${3:-}")"
  _cookies=""
  [ -n "${YTDLP_COOKIES_BROWSER:-}" ] && _cookies="--cookies-from-browser ${YTDLP_COOKIES_BROWSER}"
  _genre_args=""
  [ -n "${YTDLP_GENRE:-}" ] && _genre_args="--parse-metadata genre:${YTDLP_GENRE}"
  _aalb_args=""
  [ -n "${YTDLP_ALBUM_ARTIST:-}" ] && _aalb_args="--parse-metadata album_artist:${YTDLP_ALBUM_ARTIST}"
  _archive_args=""
  _archive_file=""
  _before=0
  if [ "${YTDLP_ARCHIVE:-0}" = "1" ]; then
    _archive_file="$(_ytdlp_archive_path "${YTDLP_ARCHIVE_NAME:-$_album}")"
    [ -f "$_archive_file" ] && _before=$(wc -l < "$_archive_file" | tr -d ' ')
    _archive_args="--download-archive ${_archive_file}"
  fi

  # shellcheck disable=SC2086
  yt-dlp \
    -x \
    --audio-format mp3 \
    --audio-quality 0 \
    --embed-thumbnail \
    --add-metadata \
    --metadata-from-title "(?P<artist>.+?) - (?P<title>.+)" \
    --parse-metadata "%(playlist_index)s:%(track_number)s" \
    --parse-metadata "album:${_album}" \
    $aalb_args \
    $genre_args \
    $archive_args \
    $cookies \
    --output "${_out}/${_album}/%(playlist_index)02d - %(title)s.%(ext)s" \
    --yes-playlist \
    "$_url"

  _ytdlp_summary "$_archive_file" "$?" "$_before"
}

# Download an entire YouTube channel or artist page as MP3s.
# Usage: dlchannel <url> [outdir]
#
# Archive is ALWAYS enabled for channels — channels can have thousands of
# videos and re-downloading without an archive is almost never correct.
# Archive file: ~/.local/share/yt-dlp/archives/<channel_handle>.txt
#
# Output is organized as: outdir/Channel Name/YYYYMMDD - Title.mp3
# The upload date prefix gives chronological sort in any file manager or
# DJ software that sorts by filename, which is more useful than playlist
# index for a channel with no fixed track ordering.
#
# YTDLP_DATE_AFTER=YYYYMMDD limits downloads to videos after that date —
# useful for incremental channel updates alongside the archive.
#
# Works with SoundCloud profiles: dlchannel "https://soundcloud.com/artist"
dlchannel() {
  _url="$1"
  _out="$(_ytdlp_outdir "${2:-}")"
  _cookies=""
  [ -n "${YTDLP_COOKIES_BROWSER:-}" ] && _cookies="--cookies-from-browser ${YTDLP_COOKIES_BROWSER}"
  _genre_args=""
  [ -n "${YTDLP_GENRE:-}" ] && _genre_args="--parse-metadata genre:${YTDLP_GENRE}"
  _date_args=""
  [ -n "${YTDLP_DATE_AFTER:-}" ] && _date_args="--dateafter ${YTDLP_DATE_AFTER}"
  _archive_file="$(_ytdlp_archive_path "$_url")"
  _before=0
  [ -f "$_archive_file" ] && _before=$(wc -l < "$_archive_file" | tr -d ' ')

  # shellcheck disable=SC2086
  yt-dlp \
    -x \
    --audio-format mp3 \
    --audio-quality 0 \
    --embed-thumbnail \
    --add-metadata \
    --metadata-from-title "(?P<artist>.+?) - (?P<title>.+)" \
    $genre_args \
    $date_args \
    $cookies \
    --download-archive "$_archive_file" \
    --output "${_out}/%(uploader)s/%(upload_date)s - %(title)s.%(ext)s" \
    --yes-playlist \
    "$_url"

  _ytdlp_summary "$_archive_file" "$?" "$_before"
}

# Search YouTube by name and download the top result as MP3.
# Usage: dlsearch <query> [outdir]
#
# Uses yt-dlp's ytsearch: prefix — no URL needed.
# Downloads the single best match (ytsearch1:).
# For multiple results use: dlplaylist "ytsearch10:your query"
#
# Also works for SoundCloud search: YTDLP_SEARCH_PREFIX=scsearch dlsearch "query"
# And Bandcamp: individual track URLs work directly with dlsong.
dlsearch() {
  _query="$1"
  _out="$(_ytdlp_outdir "${2:-}")"
  _cookies=""
  [ -n "${YTDLP_COOKIES_BROWSER:-}" ] && _cookies="--cookies-from-browser ${YTDLP_COOKIES_BROWSER}"
  _prefix="${YTDLP_SEARCH_PREFIX:-ytsearch}"

  # shellcheck disable=SC2086
  yt-dlp \
    -x \
    --audio-format mp3 \
    --audio-quality 0 \
    --embed-thumbnail \
    --add-metadata \
    --metadata-from-title "(?P<artist>.+?) - (?P<title>.+)" \
    $cookies \
    --output "${_out}/%(title)s.%(ext)s" \
    "${_prefix}1:${_query}"
}

# Download a DJ mix or live set as a single audio file + generate a .cue sheet.
# Usage: dlmix <url> [outdir]
#
# The .cue sheet enables DJ software and audio players to treat the single
# file as a multi-track album:
#   - foobar2000: open the .cue file directly; each timestamp becomes a track
#   - VLC: open the .cue file to navigate chapters
#   - Mixxx: does not natively support .cue files, but the single MP3 loads fine
#   - rekordbox: does not support .cue; use the chapter markers from the video
#     description to manually set hot cues after import
#
# Cue sheet timestamps are parsed in order of preference:
#   1. YouTube chapter markers (from .info.json, via jq if available)
#   2. Timestamps in the video description (common format: "00:00 Artist - Track")
#
# YTDLP_MIX_FORMAT=flac — download as lossless FLAC instead of MP3
dlmix() {
  _url="$1"
  _out="$(_ytdlp_outdir "${2:-}")"
  _fmt="${YTDLP_MIX_FORMAT:-mp3}"
  _cookies=""
  [ -n "${YTDLP_COOKIES_BROWSER:-}" ] && _cookies="--cookies-from-browser ${YTDLP_COOKIES_BROWSER}"

  # shellcheck disable=SC2086
  yt-dlp \
    -x \
    --audio-format "$_fmt" \
    --audio-quality 0 \
    --embed-thumbnail \
    --add-metadata \
    --write-description \
    --write-info-json \
    --no-playlist \
    $cookies \
    --output "${_out}/%(title)s.%(ext)s" \
    "$_url"

  _mix_ec=$?

  # Locate the downloaded files (yt-dlp writes .description and .info.json
  # alongside the audio file using the same base name)
  _mix_base="${_out}/%(title)s"
  # Derive actual base name from info.json if present
  _mix_json=$(ls "${_out}"/*.info.json 2>/dev/null | tail -1)
  if [ -n "$_mix_json" ]; then
    _mix_base="${_mix_json%.info.json}"
    _mix_desc="${_mix_base}.description"
    _mix_audio="${_mix_base}.${_fmt}"
    _mix_cue="${_mix_base}.cue"
    _ytdlp_gen_cue "$_mix_audio" "$_mix_desc" "$_mix_json" "$_mix_cue"
  else
    printf '[yt-dlp] Could not locate .info.json — skipping cue sheet generation.\n' >&2
  fi

  [ "$_mix_ec" -ne 0 ] && printf '[yt-dlp] WARNING: yt-dlp exited with code %d.\n' "$_mix_ec"
}
