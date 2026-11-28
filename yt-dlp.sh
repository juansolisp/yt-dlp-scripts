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
#   YTDLP_COOKIES_FILE=/path/cookies.txt   — pass a Netscape cookies.txt file instead
#   YTDLP_GENRE="Deep House"               — write TCON (genre) tag (all audio commands)
#   YTDLP_SQUARE_THUMB=1                   — crop cover art to a 1:1 square (all audio commands)
#   YTDLP_ARCHIVE=1                        — enable --download-archive (dlplaylist/dlalbum)
#   YTDLP_ARCHIVE_NAME="name"              — override archive file name
#   YTDLP_ALBUM_ARTIST="Various Artists"   — write TPE2 (album artist) tag (dlalbum)
#   YTDLP_DATE_AFTER=YYYYMMDD              — only download videos after date (dlchannel)
#   YTDLP_VIDEO_FORMAT="bestvideo+bestaudio/best"  — override video format (dlvideo)
#   YTDLP_MIX_FORMAT=mp3|flac              — audio format for dlmix (default: mp3)
#   YTDLP_SEARCH_PREFIX=ytsearch|scsearch  — search site for dlsearch (default: ytsearch)
#
# Values may contain spaces, colons, parentheses and other symbols.
#
# SOURCE THIS FILE:
#   . ~/yt-dlp-scripts/yt-dlp.sh
# (zsh users source yt-dlp.zsh, which loads this file and adds tab completion)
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
#   --embed-metadata    → writes available fields: title, artist, album,
#                         upload date, description, webpage URL
#   --parse-metadata "title:(?P<meta_artist>.+?) - (?P<meta_title>.+)"
#                       → splits an "Artist - Title" video title into
#                         ID3 TPE1 (Artist) + TIT2 (Title). The meta_ prefix
#                         only changes the tags, so the file name keeps the
#                         full "Artist - Title" video title.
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

# Argument list. POSIX sh has no arrays, so each argument is appended to
# $_ytdlp_args single-quoted, and _ytdlp_run expands it with eval. This keeps
# values with spaces or symbols (genre, album, cookie paths) as one argument.
_ytdlp_reset() { _ytdlp_args=''; }

_ytdlp_add() {
  for _ya_w in "$@"; do
    _ya_q=$(printf '%s' "$_ya_w" | sed "s/'/'\\\\''/g")
    _ytdlp_args="$_ytdlp_args '$_ya_q'"
  done
}

_ytdlp_run() { eval "yt-dlp $_ytdlp_args"; }

_ytdlp_usage() { printf 'Usage: %s\n' "$1" >&2; }

_ytdlp_check() {
  if ! command -v yt-dlp > /dev/null 2>&1; then
    printf '[yt-dlp] yt-dlp was not found on PATH.\n' >&2
    return 1
  fi
}

# Resolve output directory: use $1 if provided, otherwise ~/Music
_ytdlp_outdir() {
  if [ -n "${1:-}" ]; then
    printf '%s' "$1"
  else
    printf '%s/Music' "$HOME"
  fi
}

# Extract-audio + best quality + cover art + tags (shared by every audio command)
_ytdlp_audio_args() {
  _ytdlp_add -x --audio-format "$1" --audio-quality 0 --embed-thumbnail --embed-metadata
}

# "Artist - Title" → separate Artist (TPE1) and Title (TIT2) tags, file name untouched.
# Titles without " - " are left alone (yt-dlp prints a harmless "Could not interpret").
_ytdlp_title_parse() {
  _ytdlp_add --parse-metadata 'title:(?P<meta_artist>.+?) - (?P<meta_title>.+)'
}

# Write a fixed tag value (genre, album, album_artist) to every file.
# Two steps so ANY text works: copy a field that always exists (id) into
# meta_<field>, then replace its whole content with the value.
# ("--parse-metadata genre:House" would instead read "House" as a regex.)
_ytdlp_const_meta() {
  [ -n "$2" ] || return 0
  _cm_val=$(printf '%s' "$2" | sed 's/\\/\\\\/g')   # re.sub replacement: escape backslashes
  _ytdlp_add --parse-metadata "id:(?P<meta_$1>.+)" --replace-in-metadata "meta_$1" '^.*$' "$_cm_val"
}

_ytdlp_cookie_args() {
  [ -n "${YTDLP_COOKIES_BROWSER:-}" ] && _ytdlp_add --cookies-from-browser "$YTDLP_COOKIES_BROWSER"
  [ -n "${YTDLP_COOKIES_FILE:-}" ] && _ytdlp_add --cookies "$YTDLP_COOKIES_FILE"
  return 0
}

_ytdlp_genre_args() { _ytdlp_const_meta genre "${YTDLP_GENRE:-}"; }

# YTDLP_SQUARE_THUMB=1: centre-crop the cover to 1:1 before embedding.
# Serato and rekordbox show art in square containers; 16:9 YouTube thumbnails
# get letterboxed or stretched. The crop runs in the thumbnail conversion step,
# because the embed step copies streams (-c copy) and cannot apply filters.
_ytdlp_square_thumb_args() {
  [ "${YTDLP_SQUARE_THUMB:-0}" = "1" ] || return 0
  _ytdlp_add --convert-thumbnails jpg --ppa \
    "ThumbnailsConvertor+ffmpeg_o:-c:v mjpeg -qmin 1 -qscale:v 1 -vf crop='min(iw\\,ih):min(iw\\,ih)'"
}

# Derive a safe archive file name from a URL. Trailing slashes and channel tab
# suffixes are dropped so ".../@Artist/videos" and ".../@Artist" share one archive.
_ytdlp_name_from_url() {
  printf '%s' "$1" \
    | sed -E 's|/+$||; s#/(videos|streams|shorts|featured|releases|playlists)$##; s|.*[/?=]||' \
    | tr -cd 'A-Za-z0-9_.-'
}

# Return the path to the archive file for a given name, creating the dir if needed
_ytdlp_archive_path() {
  _ar_name="${YTDLP_ARCHIVE_NAME:-$(_ytdlp_name_from_url "$1")}"
  # Sanitize: spaces/slashes → underscore, strip special chars, max 128 chars
  _ar_safe=$(printf '%s' "$_ar_name" | tr ' /' '__' | tr -cd 'A-Za-z0-9_.-' | cut -c1-128)
  [ -n "$_ar_safe" ] || _ar_safe=default
  _ar_dir="${HOME}/.local/share/yt-dlp/archives"
  mkdir -p "$_ar_dir"
  printf '%s/%s.txt' "$_ar_dir" "$_ar_safe"
}

_ytdlp_line_count() {
  if [ -n "$1" ] && [ -f "$1" ]; then wc -l < "$1" | tr -d ' '; else printf '0'; fi
}

# Print a download summary. $1=archive path, $2=yt-dlp exit code, $3=line count before
_ytdlp_summary() {
  if [ -n "$1" ] && [ -f "$1" ]; then
    printf '\n[yt-dlp] Done: %d new track(s) downloaded.\n' "$(( $(_ytdlp_line_count "$1") - ${3:-0} ))"
  else
    printf '\n[yt-dlp] Done.\n'
  fi
  if [ "$2" -ne 0 ]; then
    printf '[yt-dlp] WARNING: yt-dlp exited with code %d (some tracks may have failed).\n' "$2"
  fi
}

# A literal folder name inside an output template: no "/" and "%" escaped as "%%"
_ytdlp_template_folder() {
  _tf=$(printf '%s' "$1" | tr '/' '_' | sed 's/%/%%/g')
  [ -n "$_tf" ] || _tf=Album
  printf '%s' "$_tf"
}

# Seconds (may be fractional) → cue sheet MM:SS:FF (75 frames/s; minutes may exceed 59)
_ytdlp_cue_time() {
  printf '%s\n' "$1" | awk '{ s = $1 + 0; if (s < 0) s = 0; w = int(s); f = int((s - w) * 75 + 0.0001); if (f > 74) f = 74;
    printf "%02d:%02d:%02d", int(w / 60), w % 60, f }'
}

# Timestamp H:MM:SS or MM:SS → seconds
_ytdlp_ts_to_seconds() {
  printf '%s\n' "$1" | awk -F: '{ if (NF == 3) print $1 * 3600 + $2 * 60 + $3; else print $1 * 60 + $2 }'
}

# Append one TRACK block. $1=track number $2=start seconds $3=title $4=cue file
# "Artist - Track" titles get a PERFORMER line. Double quotes become single quotes.
_ytdlp_cue_track() {
  _ct_title=$(printf '%s' "$3" | tr '"' "'" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
  printf '  TRACK %02d AUDIO\n' "$1" >> "$4"
  case "$_ct_title" in
    ?*' - '?*)
      printf '    PERFORMER "%s"\n' "${_ct_title%% - *}" >> "$4"
      printf '    TITLE "%s"\n' "${_ct_title#* - }" >> "$4" ;;
    *)
      printf '    TITLE "%s"\n' "$_ct_title" >> "$4" ;;
  esac
  printf '    INDEX 01 %s\n' "$(_ytdlp_cue_time "$2")" >> "$4"
}

# Generate a .cue sheet next to the audio file.
# Source order: 1) YouTube chapters from .info.json (needs jq)
#               2) timestamps in the .description file (or info.json description)
# $1=audio file path  $2=description file  $3=info.json file  $4=cue output path
_ytdlp_gen_cue() {
  _cue_audio="$1"
  _cue_desc="$2"
  _cue_json="$3"
  _cue_out="$4"
  _cue_tmp="${_cue_out}.tracks.tmp"
  : > "$_cue_tmp"
  _cue_source=''
  _jq_installed=0
  command -v jq > /dev/null 2>&1 && _jq_installed=1
  _have_jq=0
  [ "$_jq_installed" -eq 1 ] && [ -f "$_cue_json" ] && _have_jq=1

  # 1) Chapters: "start<TAB>title" lines
  if [ "$_have_jq" -eq 1 ] && [ "$(jq '.chapters // [] | length' "$_cue_json" 2>/dev/null || echo 0)" -gt 0 ]; then
    jq -r '.chapters[] | "\(.start_time)\t\(.title)"' "$_cue_json" > "$_cue_tmp.raw"
    _cue_source=chapters
  else
    # 2) Description timestamps
    if [ -f "$_cue_desc" ]; then
      cat "$_cue_desc" > "$_cue_tmp.desc"
    elif [ "$_have_jq" -eq 1 ]; then
      jq -r '.description // empty' "$_cue_json" > "$_cue_tmp.desc" 2>/dev/null
    else
      : > "$_cue_tmp.desc"
    fi
    : > "$_cue_tmp.raw"
    _ts_re='([0-9]+:)?[0-9]{1,3}:[0-9]{2}'
    grep -E "$_ts_re" "$_cue_tmp.desc" | while IFS= read -r _line; do
      _ts=$(printf '%s\n' "$_line" | grep -oE "$_ts_re" | head -1)
      [ -n "$_ts" ] || continue
      # Title = line minus the timestamp, track numbering, empty brackets and separators
      _t=$(printf '%s\n' "$_line" | sed -E \
        -e "s/$_ts_re//" \
        -e 's/^[[:space:]]*[0-9]+[.)][[:space:]]*//' \
        -e 's/^[[:space:]]*[[(][[:space:]]*[])]//' \
        -e 's/^[[:space:]]*(-|–|—|[|]|:)[[:space:]]*//')
      printf '%s\t%s\n' "$(_ytdlp_ts_to_seconds "$_ts")" "$_t" >> "$_cue_tmp.raw"
    done
    rm -f "$_cue_tmp.desc"
    [ -s "$_cue_tmp.raw" ] && _cue_source=description
  fi

  if [ -z "$_cue_source" ]; then
    rm -f "$_cue_tmp" "$_cue_tmp.raw"
    if [ "$_jq_installed" -eq 0 ]; then
      printf '[yt-dlp] No description timestamps found (install jq to also read YouTube chapters) — cue sheet not generated.\n' >&2
    else
      printf '[yt-dlp] No chapters or description timestamps found — cue sheet not generated.\n' >&2
    fi
    return 1
  fi

  _cue_n=1
  while IFS='	' read -r _start _ctitle; do
    _ytdlp_cue_track "$_cue_n" "$_start" "$_ctitle" "$_cue_tmp"
    _cue_n=$((_cue_n + 1))
  done < "$_cue_tmp.raw"

  _cue_file=$(basename "$_cue_audio")
  _cue_title=$(printf '%s' "${_cue_file%.*}" | tr '"' "'")
  case "$_cue_file" in
    *.[mM][pP]3) _cue_type=MP3 ;;
    *) _cue_type=WAVE ;;              # cue spec: lossless files (FLAC) use WAVE
  esac
  {
    printf 'TITLE "%s"\n' "$_cue_title"
    printf 'FILE "%s" %s\n' "$_cue_file" "$_cue_type"
    cat "$_cue_tmp"
  } > "$_cue_out"
  rm -f "$_cue_tmp" "$_cue_tmp.raw"
  printf '[yt-dlp] Cue sheet written (from %s): %s\n' "$_cue_source" "$_cue_out"
}


# ── Public functions ───────────────────────────────────────────────────────────

# Download a single song as MP3 with full DJ-compatible metadata.
# Usage: dlsong <url> [outdir]
#
# The "Artist - Title" video title format is the de-facto standard on YouTube
# for music uploads. The title is split into separate TPE1/TIT2 ID3 fields so
# Mixxx, Serato, and rekordbox each get discrete Artist + Title columns rather
# than the full string landing in the Title field only.
dlsong() {
  [ -n "${1:-}" ] || { _ytdlp_usage 'dlsong <url> [outdir]'; return 2; }
  _ytdlp_check || return 1
  _ytdlp_reset
  _ytdlp_audio_args mp3
  _ytdlp_title_parse
  _ytdlp_genre_args
  _ytdlp_square_thumb_args
  _ytdlp_cookie_args
  _ytdlp_add --no-playlist -P "$(_ytdlp_outdir "${2:-}")" -o '%(title)s.%(ext)s' "$1"
  _ytdlp_run
}

# Download a single track as lossless FLAC.
# Usage: dlflac <url> [outdir]
#
# FLAC stores cover art as METADATA_BLOCK_PICTURE — supported natively by
# foobar2000, VLC, and Mixxx. rekordbox does not analyse FLAC for BPM/key;
# use MP3 for CDJ/XDJ export workflows. Best used for archiving or software
# players (Mixxx, VLC, foobar2000) where lossless quality matters.
dlflac() {
  [ -n "${1:-}" ] || { _ytdlp_usage 'dlflac <url> [outdir]'; return 2; }
  _ytdlp_check || return 1
  _ytdlp_reset
  _ytdlp_audio_args flac
  _ytdlp_title_parse
  _ytdlp_genre_args
  _ytdlp_square_thumb_args
  _ytdlp_cookie_args
  _ytdlp_add --no-playlist -P "$(_ytdlp_outdir "${2:-}")" -o '%(title)s.%(ext)s' "$1"
  _ytdlp_run
}

# Download a video (music video, live DJ set, festival recording) as MP4.
# Usage: dlvideo <url> [outdir]
#
# Output is always merged to MP4/H.264 for maximum compatibility:
#   - rekordbox accepts MP4 for video tracks on CDJ-3000 / XDJ-XZ
#   - VirtualDJ and Serato Video both support MP4/H.264
# Override format: YTDLP_VIDEO_FORMAT="bestvideo[height<=1080]+bestaudio/best"
dlvideo() {
  [ -n "${1:-}" ] || { _ytdlp_usage 'dlvideo <url> [outdir]'; return 2; }
  _ytdlp_check || return 1
  _ytdlp_reset
  _ytdlp_add --format "${YTDLP_VIDEO_FORMAT:-bestvideo+bestaudio/best}" \
    --merge-output-format mp4 --embed-thumbnail --embed-metadata
  _ytdlp_title_parse
  _ytdlp_cookie_args
  _ytdlp_add --no-playlist -P "$(_ytdlp_outdir "${2:-}")" -o '%(title)s.%(ext)s' "$1"
  _ytdlp_run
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
  [ -n "${1:-}" ] || { _ytdlp_usage 'dlplaylist <url> [outdir]'; return 2; }
  _ytdlp_check || return 1
  _ytdlp_reset
  _ytdlp_audio_args mp3
  _ytdlp_title_parse
  _ytdlp_add --parse-metadata '%(playlist_index)s:%(track_number)s'
  _ytdlp_genre_args
  _ytdlp_square_thumb_args
  _ytdlp_cookie_args
  _pl_archive=''
  _pl_before=0
  if [ "${YTDLP_ARCHIVE:-0}" = "1" ]; then
    _pl_archive=$(_ytdlp_archive_path "$1")
    _pl_before=$(_ytdlp_line_count "$_pl_archive")
    _ytdlp_add --download-archive "$_pl_archive"
  fi
  _ytdlp_add --yes-playlist -P "$(_ytdlp_outdir "${2:-}")" \
    -o '%(playlist_title)s/%(playlist_index)02d - %(title)s.%(ext)s' "$1"
  _ytdlp_run
  _pl_ec=$?
  _ytdlp_summary "$_pl_archive" "$_pl_ec" "$_pl_before"
  return "$_pl_ec"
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
  if [ -z "${1:-}" ] || [ -z "${2:-}" ]; then
    _ytdlp_usage 'dlalbum <url> <album_name> [outdir]'; return 2
  fi
  _ytdlp_check || return 1
  _ytdlp_reset
  _ytdlp_audio_args mp3
  _ytdlp_title_parse
  _ytdlp_add --parse-metadata '%(playlist_index)s:%(track_number)s'
  _ytdlp_const_meta album "$2"
  _ytdlp_const_meta album_artist "${YTDLP_ALBUM_ARTIST:-}"
  _ytdlp_genre_args
  _ytdlp_square_thumb_args
  _ytdlp_cookie_args
  _al_archive=''
  _al_before=0
  if [ "${YTDLP_ARCHIVE:-0}" = "1" ]; then
    # The album name is used as-is (not parsed like a URL)
    _al_archive=$(YTDLP_ARCHIVE_NAME="${YTDLP_ARCHIVE_NAME:-$2}"; _ytdlp_archive_path "$2")
    _al_before=$(_ytdlp_line_count "$_al_archive")
    _ytdlp_add --download-archive "$_al_archive"
  fi
  _ytdlp_add --yes-playlist -P "$(_ytdlp_outdir "${3:-}")" \
    -o "$(_ytdlp_template_folder "$2")/%(playlist_index)02d - %(title)s.%(ext)s" "$1"
  _ytdlp_run
  _al_ec=$?
  _ytdlp_summary "$_al_archive" "$_al_ec" "$_al_before"
  return "$_al_ec"
}

# Download an entire YouTube channel or artist page as MP3s.
# Usage: dlchannel <url> [outdir]
#
# Archive is ALWAYS enabled for channels — channels can have thousands of
# videos and re-downloading without an archive is almost never correct.
# Archive file: ~/.local/share/yt-dlp/archives/<channel_handle>.txt
# (".../@Artist" and ".../@Artist/videos" share the same archive)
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
  [ -n "${1:-}" ] || { _ytdlp_usage 'dlchannel <url> [outdir]'; return 2; }
  _ytdlp_check || return 1
  _ytdlp_reset
  _ytdlp_audio_args mp3
  _ytdlp_title_parse
  _ytdlp_genre_args
  _ytdlp_square_thumb_args
  _ytdlp_cookie_args
  [ -n "${YTDLP_DATE_AFTER:-}" ] && _ytdlp_add --dateafter "$YTDLP_DATE_AFTER"
  _ch_archive=$(_ytdlp_archive_path "$1")
  _ch_before=$(_ytdlp_line_count "$_ch_archive")
  _ytdlp_add --download-archive "$_ch_archive" --yes-playlist -P "$(_ytdlp_outdir "${2:-}")" \
    -o '%(uploader)s/%(upload_date)s - %(title)s.%(ext)s' "$1"
  _ytdlp_run
  _ch_ec=$?
  _ytdlp_summary "$_ch_archive" "$_ch_ec" "$_ch_before"
  return "$_ch_ec"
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
  [ -n "${1:-}" ] || { _ytdlp_usage 'dlsearch <query> [outdir]'; return 2; }
  _ytdlp_check || return 1
  _ytdlp_reset
  _ytdlp_audio_args mp3
  _ytdlp_title_parse
  _ytdlp_genre_args
  _ytdlp_square_thumb_args
  _ytdlp_cookie_args
  _ytdlp_add -P "$(_ytdlp_outdir "${2:-}")" -o '%(title)s.%(ext)s' "${YTDLP_SEARCH_PREFIX:-ytsearch}1:$1"
  _ytdlp_run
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
  [ -n "${1:-}" ] || { _ytdlp_usage 'dlmix <url> [outdir]'; return 2; }
  _ytdlp_check || return 1
  # yt-dlp writes the final file path here, so we know exactly which file
  # belongs to this download (no guessing from the folder contents).
  _mx_pathfile=$(mktemp "${TMPDIR:-/tmp}/dlmix.XXXXXX") || return 1
  _ytdlp_reset
  _ytdlp_audio_args "${YTDLP_MIX_FORMAT:-mp3}"
  _ytdlp_genre_args
  _ytdlp_square_thumb_args
  _ytdlp_cookie_args
  _ytdlp_add --write-description --write-info-json --no-playlist \
    --print-to-file after_move:filepath "$_mx_pathfile" \
    -P "$(_ytdlp_outdir "${2:-}")" -o '%(title)s.%(ext)s' "$1"
  _ytdlp_run
  _mx_ec=$?

  _mx_audio=$(grep -v '^$' "$_mx_pathfile" | tail -1)
  rm -f "$_mx_pathfile"
  if [ -n "$_mx_audio" ] && [ -f "$_mx_audio" ]; then
    _mx_base="${_mx_audio%.*}"
    _ytdlp_gen_cue "$_mx_audio" "${_mx_base}.description" "${_mx_base}.info.json" "${_mx_base}.cue"
  else
    printf '[yt-dlp] Could not locate the downloaded file — skipping cue sheet generation.\n' >&2
  fi

  if [ "$_mx_ec" -ne 0 ]; then
    printf '[yt-dlp] WARNING: yt-dlp exited with code %d.\n' "$_mx_ec"
  fi
  return "$_mx_ec"
}
