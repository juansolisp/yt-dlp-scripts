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

---

## Tutorial: Spotify playlist → YouTube → local MP3s

This workflow lets you migrate any Spotify playlist to your local music library as DJ-ready MP3s with proper metadata, using [TuneMyMusic](https://www.tunemymusic.com/es/transfer/spotify-to-youtube) as the bridge.

### Overview

```
Spotify playlist
      ↓  TuneMyMusic (free, browser-based)
YouTube playlist (your YouTube account)
      ↓  dlplaylist
~/Music/<Playlist Name>/  (MP3s with ID3 tags + album art)
```

---

### Step 1 — Transfer the Spotify playlist to YouTube

1. Go to **[tunemymusic.com/es/transfer/spotify-to-youtube](https://www.tunemymusic.com/es/transfer/spotify-to-youtube)**
2. Click **"Let's start"**
3. **Source: Spotify**
   - Click **"Load from Spotify"** and log in with your Spotify account
   - Select the playlist you want to transfer
   - Click **"Next: Select destination"**
4. **Destination: YouTube**
   - Click **"YouTube"** and log in with your Google account
   - TuneMyMusic will search YouTube for each track and create a new YouTube playlist automatically
   - Unmatched tracks will be flagged — you can skip or manually find them
5. Click **"Start moving my music"**
6. Wait for the transfer to complete (may take a few minutes for large playlists)
7. Once done, click **"Go to YouTube playlist"** — copy the URL from your browser's address bar

The URL will look like:
```
https://www.youtube.com/playlist?list=PLxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
```

> **Tip:** TuneMyMusic free tier transfers up to 500 tracks. For larger playlists, split them or use the paid plan.

---

### Step 2 — Download the YouTube playlist

With the URL copied, run:

```sh
dlplaylist "https://www.youtube.com/playlist?list=PLxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"
```

This downloads every track in the playlist to:

```
~/Music/<Playlist Name>/
  01 - Artist - Title.mp3
  02 - Artist - Title.mp3
  ...
```

yt-dlp automatically names each file from the YouTube video title. Since most official music uploads follow the `Artist - Title` convention, the `--metadata-from-title` regex will correctly split them into separate ID3 Artist and Title fields.

---

### Step 3 — Import into your DJ software

#### Mixxx
1. Open Mixxx → **Library** (left sidebar)
2. Right-click **Music Library** → **Add new directory**
3. Navigate to `~/Music/<Playlist Name>` and confirm
4. Mixxx scans the folder and reads ID3 tags — tracks appear with correct Artist/Title

#### Serato DJ
1. Open Serato → **Files** tab (bottom left)
2. Navigate to `~/Music/<Playlist Name>`
3. Drag the folder onto the **Crates** panel to create a new crate
4. Serato reads `TPE1`/`TIT2` tags; the `01 -` numeric prefix keeps tracks in Spotify order

#### rekordbox
1. Open rekordbox → **File → Import folder**
2. Select `~/Music/<Playlist Name>`
3. rekordbox imports all tracks with embedded art and ID3 tags
4. Right-click the imported tracks → **Analyze** to generate waveforms and beatgrids
5. To preserve playlist order, sort the collection view by **Filename** (the `01 -` prefix ensures correct order)

---

### Handling unmatched tracks

TuneMyMusic may not find every track on YouTube (region locks, unavailable videos, etc.). For those:

1. Search for the track manually on YouTube
2. Copy the individual video URL
3. Download it with `dlsong`:

```sh
dlsong "https://www.youtube.com/watch?v=XXXXXXXXXXX"
# → ~/Music/Artist - Title.mp3
```

Then move it into the playlist folder manually:

```sh
mv ~/Music/"Artist - Title.mp3" ~/Music/"Playlist Name/99 - Artist - Title.mp3"
```

Use a high index number (`99 -`) or adjust the prefix to place it at the correct position in the playlist order.

---

### Full end-to-end example

```sh
# 1. After TuneMyMusic finishes, copy your new YouTube playlist URL
#    e.g. https://www.youtube.com/playlist?list=PLabc123...

# 2. Download the entire playlist
dlplaylist "https://www.youtube.com/playlist?list=PLabc123..."

# Output:
# ~/Music/My Spotify Playlist/
#   01 - Daft Punk - Get Lucky.mp3
#   02 - Disclosure - Latch.mp3
#   03 - Caribou - Can't Do Without You.mp3
#   ...

# 3. Handle any tracks TuneMyMusic missed
dlsong "https://www.youtube.com/watch?v=XXXXXXXXXXX"
mv ~/Music/"Artist - Title.mp3" ~/Music/"My Spotify Playlist/07 - Artist - Title.mp3"
```
