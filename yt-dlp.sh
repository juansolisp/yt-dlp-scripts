#!/usr/bin/env sh
# yt-dlp helper scripts — DJ-ready audio downloader (POSIX sh compatible)
#
# Usage:
#   dlsong <url>       — download a single song as MP3
#   dlplaylist <url>   — download a full playlist as MP3s
#
# Source this file or call functions directly:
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
#   - Mixxx and most file managers sort alphabetically, so the prefix
#     guarantees correct track order regardless of ID3 track-number tags
# ────────────────────────────────────────────────────────────────────────────


# Download a single song as MP3 with full DJ-compatible metadata
dlsong() {
  yt-dlp \
    -x \
    --audio-format mp3 \
    --audio-quality 0 \
    --embed-thumbnail \
    --add-metadata \
    --metadata-from-title "(?P<artist>.+?) - (?P<title>.+)" \
    --output "$HOME/Music/%(title)s.%(ext)s" \
    "$1"
}

# Download a full playlist as MP3s organized into a named subfolder
# Folder: ~/Music/<Playlist Name>/
# Files:  01 - Artist - Title.mp3  (index keeps original playlist order)
dlplaylist() {
  yt-dlp \
    -x \
    --audio-format mp3 \
    --audio-quality 0 \
    --embed-thumbnail \
    --add-metadata \
    --metadata-from-title "(?P<artist>.+?) - (?P<title>.+)" \
    --output "$HOME/Music/%(playlist_title)s/%(playlist_index)s - %(title)s.%(ext)s" \
    --yes-playlist \
    "$1"
}
