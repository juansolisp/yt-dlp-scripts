# yt-dlp-scripts

Shell functions to download audio from YouTube (and any yt-dlp-supported site) as high-quality MP3s with metadata structured for DJ software and audio players.

---

## Requirements

- [`yt-dlp`](https://github.com/yt-dlp/yt-dlp) — install via `pip install yt-dlp` or your package manager
- [`ffmpeg`](https://ffmpeg.org) — required by yt-dlp for audio extraction and thumbnail embedding

---

## Installation

### Option A — zsh (recommended)

Add to your `~/.zshrc`:

```zsh
source ~/yt-dlp-scripts/yt-dlp.zsh
```

Then reload:

```zsh
source ~/.zshrc
```

### Option B — POSIX sh / bash

Source the `.sh` file in your shell profile (`.bashrc`, `.profile`, etc.):

```sh
. ~/yt-dlp-scripts/yt-dlp.sh
```

Or run it directly in any POSIX shell:

```sh
. ~/yt-dlp-scripts/yt-dlp.sh && dlsong "https://..."
```

---

## Usage

### `dlsong` — single track

```sh
dlsong "https://www.youtube.com/watch?v=XXXXXXXXXXX"
```

Downloads a single video as MP3 and saves it to `~/Music/`.

**Output path:**
```
~/Music/Artist - Title.mp3
```

---

### `dlplaylist` — full playlist

```sh
dlplaylist "https://www.youtube.com/playlist?list=XXXXXXXXXXX"
```

Downloads every track in a playlist as MP3 and organizes them into a subfolder named after the playlist.

**Output path:**
```
~/Music/Playlist Name/
  01 - Artist - Title.mp3
  02 - Artist - Title.mp3
  03 - Artist - Title.mp3
  ...
```

---

## Why this naming format? (DJ software compatibility)

The `Artist - Title` filename pattern and the ID3 tags written by these scripts are specifically chosen to be compatible with the metadata structure expected by Mixxx, Serato DJ, rekordbox, and standard audio players.

### ID3v2 / MP4 tags written

| Tag field | ID3 frame | What it contains |
|-----------|-----------|-----------------|
| Title     | `TIT2`    | Track title (extracted from video title) |
| Artist    | `TPE1`    | Artist name (extracted from video title) |
| Album art | `APIC`    | Thumbnail image embedded as cover art |
| Date      | `TDRC`    | Upload date |
| Comment   | `COMM`    | Original URL and description |

The `--metadata-from-title "(?P<artist>.+?) - (?P<title>.+)"` regex splits video titles formatted as `"Artist - Title"` and writes them into the correct separate ID3 fields. Without this, the full video title lands in the Title field and the Artist field is left blank.

---

### Mixxx

- Reads `TPE1` (Artist) and `TIT2` (Title) from ID3v2 tags for its library view
- When tags are missing, falls back to parsing the filename using the `Artist - Title` convention
- Embedded `APIC` thumbnail is displayed in the deck art panel
- Playlist folders imported via **Library → Add folder** preserve the numeric `01 -` prefix sort order

### Serato DJ

- Reads `TPE1` and `TIT2` as primary Artist/Title fields
- The `Artist - Title` filename format matches Serato's auto-tagging heuristic, which it uses when rescanning files with incomplete tags
- Embedded album art shows in the track browser and on the deck
- Playlist subfolders created by `dlplaylist` can be dragged directly into a Serato crate
- The numeric `playlist_index` prefix (`01 -`, `02 -`, ...) ensures tracks stay in original playlist order inside the crate, since Serato sorts crates by filename when no manual order is set

### rekordbox

- Parses `TIT2` for Title and `TPE1` for Artist in the track browser
- Importing a folder via **File → Import folder** picks up all MP3s with their embedded tags
- `APIC` embedded art appears in the waveform view and export to CDJ/XDJ hardware
- The `playlist_index` prefix is important: rekordbox sorts tracks alphabetically by filename when adding a folder, so `01 - ...`, `02 - ...` preserves the intended playback order without needing to manually reorder the playlist

### VLC / AIMP / general audio players

- All major players read `TIT2` and `TPE1` directly
- Players that fall back to filename parsing (e.g. older versions of VLC, foobar2000 without plugins) expect the `Artist - Title` format — this is the de-facto standard
- `APIC` embedded art shows in the Now Playing view without requiring a separate `folder.jpg`

---

## Output locations

| Command      | Default output path |
|--------------|---------------------|
| `dlsong`     | `~/Music/<title>.mp3` |
| `dlplaylist` | `~/Music/<playlist_title>/<index> - <title>.mp3` |

To change the output directory, edit the `--output` line in either script.

---

## Audio quality

Both functions use:

- `--audio-quality 0` — highest available VBR quality (V0 equivalent, ~245 kbps average)
- Source is the best available audio stream from the site

---

## Examples

```sh
# Single track
dlsong "https://www.youtube.com/watch?v=dQw4w9WgXcQ"
# → ~/Music/Rick Astley - Never Gonna Give You Up.mp3

# Full playlist
dlplaylist "https://www.youtube.com/playlist?list=PLxxxxxxxxxxxxxxxx"
# → ~/Music/My Playlist/
#     01 - Artist A - Track One.mp3
#     02 - Artist B - Track Two.mp3
```
