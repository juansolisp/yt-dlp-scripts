# yt-dlp shell functions — DJ-ready audio downloader
# Source from ~/.zshrc:  source ~/yt-dlp-scripts/yt-dlp.zsh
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

_ytdlp_outdir() {
  if [ -n "${1:-}" ]; then
    printf '%s' "$1"
  else
    printf '%s/Music' "$HOME"
  fi
}

_ytdlp_name_from_url() {
  printf '%s' "$1" | sed 's|.*[/?=]||' | tr -cd 'A-Za-z0-9_.-'
}

_ytdlp_archive_path() {
  _ar_name="${YTDLP_ARCHIVE_NAME:-$(_ytdlp_name_from_url "$1")}"
  _ar_safe=$(printf '%s' "$_ar_name" | tr ' /' '__' | tr -cd 'A-Za-z0-9_.-' | cut -c1-128)
  _ar_dir="${HOME}/.local/share/yt-dlp/archives"
  mkdir -p "$_ar_dir"
  printf '%s/%s.txt' "$_ar_dir" "$_ar_safe"
}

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

_ytdlp_ts_to_cue() {
  _ts_in="$1"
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

  if [ ! -f "$_cue_desc" ]; then
    printf '[yt-dlp] No description or chapters found — cue sheet not generated.\n' >&2
    return 1
  fi

  grep -E '([0-9]+:)?[0-9]{1,2}:[0-9]{2}' "$_cue_desc" | \
  while IFS= read -r _line; do
    _ts=$(printf '%s' "$_line" | grep -oE '([0-9]+:)?[0-9]{1,2}:[0-9]{2}' | head -1)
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
dlsong() {
  _url="$1"
  _out="$(_ytdlp_outdir "${2:-}")"
  _cookies=""
  [ -n "${YTDLP_COOKIES_BROWSER:-}" ] && _cookies="--cookies-from-browser ${YTDLP_COOKIES_BROWSER}"
  _genre_args=""
  [ -n "${YTDLP_GENRE:-}" ] && _genre_args="--parse-metadata genre:${YTDLP_GENRE}"
  _thumb_args=""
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

# Download a video as MP4.
# Usage: dlvideo <url> [outdir]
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

# Download a full playlist as MP3s with TRCK tags, archive, and progress summary.
# Usage: dlplaylist <url> [outdir]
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

# Download an entire YouTube channel as MP3s (archive always on).
# Usage: dlchannel <url> [outdir]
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


# === ZSH-ONLY EXTENSIONS =====================================================
# The functions below use zsh-specific syntax and are not present in yt-dlp.sh

# Tab completion hints for all dl* functions
if [[ -n "$ZSH_VERSION" ]]; then
  _dlsong_comp()     { _arguments '1:URL:' '2:Output dir:_files -/' }
  _dlflac_comp()     { _arguments '1:URL:' '2:Output dir:_files -/' }
  _dlvideo_comp()    { _arguments '1:URL:' '2:Output dir:_files -/' }
  _dlplaylist_comp() { _arguments '1:URL:' '2:Output dir:_files -/' }
  _dlalbum_comp()    { _arguments '1:URL:' '2:Album name:' '3:Output dir:_files -/' }
  _dlchannel_comp()  { _arguments '1:URL:' '2:Output dir:_files -/' }
  _dlsearch_comp()   { _arguments '1:Search query:' '2:Output dir:_files -/' }
  _dlmix_comp()      { _arguments '1:URL:' '2:Output dir:_files -/' }

  compdef _dlsong_comp     dlsong
  compdef _dlflac_comp     dlflac
  compdef _dlvideo_comp    dlvideo
  compdef _dlplaylist_comp dlplaylist
  compdef _dlalbum_comp    dlalbum
  compdef _dlchannel_comp  dlchannel
  compdef _dlsearch_comp   dlsearch
  compdef _dlmix_comp      dlmix
fi
# === END ZSH-ONLY EXTENSIONS =================================================
