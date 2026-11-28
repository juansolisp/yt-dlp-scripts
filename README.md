# yt-dlp-scripts

Shell functions to download audio from YouTube, SoundCloud, and Bandcamp as high-quality MP3s or lossless FLAC, with metadata structured for DJ software and audio players.

---

## Requirements

- [`yt-dlp`](https://github.com/yt-dlp/yt-dlp) — `pip install yt-dlp` or your package manager
- [`ffmpeg`](https://ffmpeg.org) — required for audio extraction and thumbnail embedding
- [`jq`](https://jqlang.org) — optional, needed for cue sheet generation from chapter markers (`dlmix`)

---

## Installation

### Option A — zsh (recommended)

Add to your `~/.zshrc`:

```zsh
source ~/yt-dlp-scripts/yt-dlp.zsh
```

`yt-dlp.zsh` loads the functions from `yt-dlp.sh` (one shared copy of the code) and adds tab completion, so keep both files in the same folder.

Then reload:

```zsh
source ~/.zshrc
```

### Option B — POSIX sh / bash

Source in your shell profile (`.bashrc`, `.profile`, etc.):

```sh
. ~/yt-dlp-scripts/yt-dlp.sh
```

### Option C — Windows (PowerShell / CMD)

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

Installs yt-dlp, ffmpeg and Deno via winget, loads `yt-dlp.ps1` from your PowerShell profile, and adds `bin\` to PATH so the same commands work in CMD. Full guide (in Spanish): **[WINDOWS.md](WINDOWS.md)**.

---

## Functions

| Command | Description |
|---|---|
| `dlsong <url> [outdir]` | Download a single track as MP3 |
| `dlflac <url> [outdir]` | Download a single track as lossless FLAC |
| `dlvideo <url> [outdir]` | Download a music video or DJ set as MP4 |
| `dlplaylist <url> [outdir]` | Download a full playlist as MP3s |
| `dlalbum <url> <album_name> [outdir]` | Download a playlist and tag it as an album |
| `dlchannel <url> [outdir]` | Download an entire channel or artist page |
| `dlsearch <query> [outdir]` | Search by name and download the top result |
| `dlmix <url> [outdir]` | Download a DJ mix and generate a `.cue` sheet |

All functions save to `~/Music/` by default. Pass a second argument to override.

---

## Environment variables

These apply to the relevant functions — set them inline before the command or `export` them.

| Variable | Default | Functions | Description |
|---|---|---|---|
| `YTDLP_COOKIES_BROWSER` | _(unset)_ | all | Pass browser cookies — required for age-restricted or private content. Values: `firefox`, `chrome`, `chromium`, `brave`, `edge` |
| `YTDLP_COOKIES_FILE` | _(unset)_ | all | Path to a Netscape `cookies.txt` file (alternative to browser cookies) |
| `YTDLP_GENRE` | _(unset)_ | all audio commands | Write a genre to the `TCON` ID3 frame. Any text works, including spaces and symbols (`"Deep House"`, `"Drum & Bass"`) |
| `YTDLP_SQUARE_THUMB` | `0` | all audio commands | Crop thumbnail to 1:1 square before embedding (Serato/rekordbox prefer square art) |
| `YTDLP_ARCHIVE` | `0` | dlplaylist, dlalbum | Enable `--download-archive` for resumable downloads |
| `YTDLP_ARCHIVE_NAME` | _(url-derived)_ | dlplaylist, dlalbum, dlchannel | Override the archive file name |
| `YTDLP_DATE_AFTER` | _(unset)_ | dlchannel | Only download videos uploaded after this date (`YYYYMMDD`) |
| `YTDLP_VIDEO_FORMAT` | `bestvideo+bestaudio/best` | dlvideo | yt-dlp format selector string |
| `YTDLP_MIX_FORMAT` | `mp3` | dlmix | Audio format for mix downloads (`mp3` or `flac`) |
| `YTDLP_ALBUM_ARTIST` | _(unset)_ | dlalbum | Write `TPE2` (Album Artist) tag |
| `YTDLP_SEARCH_PREFIX` | `ytsearch` | dlsearch | Search engine prefix (`ytsearch`, `scsearch` for SoundCloud) |

---

## Usage

### `dlsong` — single track

```sh
dlsong "https://www.youtube.com/watch?v=XXXXXXXXXXX"
dlsong "https://www.youtube.com/watch?v=XXXXXXXXXXX" ~/Music/Downloads
```

Output: `~/Music/Artist - Title.mp3`

With cookies (age-restricted video):
```sh
YTDLP_COOKIES_BROWSER=firefox dlsong "https://..."
```

With genre tag:
```sh
YTDLP_GENRE="House" dlsong "https://..."
```

With square thumbnail (recommended for rekordbox / Serato):
```sh
YTDLP_SQUARE_THUMB=1 dlsong "https://..."
```

---

### `dlflac` — lossless FLAC

```sh
dlflac "https://www.youtube.com/watch?v=XXXXXXXXXXX"
```

Output: `~/Music/Artist - Title.flac`

> **Note:** FLAC is ideal for archiving and software players (Mixxx, VLC, foobar2000). rekordbox does not analyse FLAC for BPM/key — use `dlsong` if you plan to export to CDJ/XDJ hardware.

---

### `dlvideo` — music video or DJ set

```sh
dlvideo "https://www.youtube.com/watch?v=XXXXXXXXXXX"
```

Output: `~/Music/Artist - Title.mp4`

Downloads the best available video + audio, merged into MP4/H.264. Limit resolution:
```sh
YTDLP_VIDEO_FORMAT="bestvideo[height<=1080]+bestaudio/best" dlvideo "https://..."
```

---

### `dlplaylist` — full playlist

```sh
dlplaylist "https://www.youtube.com/playlist?list=XXXXXXXXXXX"
```

Output:
```
~/Music/Playlist Name/
  01 - Artist - Title.mp3
  02 - Artist - Title.mp3
  ...
```

With resumable archive (safe to interrupt and re-run):
```sh
YTDLP_ARCHIVE=1 dlplaylist "https://..."
```

After the download completes, a summary is printed:
```
[yt-dlp] Done: 47 new track(s) downloaded.
```

---

### `dlalbum` — playlist as a tagged album

```sh
dlalbum "https://www.youtube.com/playlist?list=XXXXXXXXXXX" "Bicep - Isles"
```

Output:
```
~/Music/Bicep - Isles/
  01 - Bicep - Atlas.mp3
  02 - Bicep - Glue.mp3
  ...
```

Every track gets `TALB = "Bicep - Isles"` in its ID3 tags. Set the album artist:
```sh
YTDLP_ALBUM_ARTIST="Bicep" dlalbum "https://..." "Bicep - Isles"
```

---

### `dlchannel` — entire channel or artist page

```sh
dlchannel "https://www.youtube.com/@ArtistName"
dlchannel "https://www.youtube.com/channel/UCxxxxxxxxx"
```

Output: `~/Music/Artist Name/YYYYMMDD - Title.mp3`

Archive is **always enabled** for channels — the archive file lives at `~/.local/share/yt-dlp/archives/<channel>.txt` and ensures re-running only downloads new content.

Download only recent uploads:
```sh
YTDLP_DATE_AFTER=20240101 dlchannel "https://www.youtube.com/@ArtistName"
```

---

### `dlsearch` — search by name

```sh
dlsearch "Bicep Glue"
dlsearch "Four Tet Live Boiler Room 2019"
```

Downloads the top YouTube search result. For multiple results:
```sh
dlplaylist "ytsearch10:Bicep live sets"
```

Search SoundCloud instead:
```sh
YTDLP_SEARCH_PREFIX=scsearch dlsearch "Aphex Twin unreleased"
```

---

### `dlmix` — DJ mix with cue sheet

```sh
dlmix "https://www.youtube.com/watch?v=XXXXXXXXXXX"
```

Output:
```
~/Music/Artist - Mix Title.mp3
~/Music/Artist - Mix Title.cue
~/Music/Artist - Mix Title.description
```

The `.cue` sheet is generated automatically from:
1. **YouTube chapter markers** (preferred — if the video has chapters set, parsed via `jq` from `.info.json`)
2. **Description timestamps** (fallback — common format: `00:00 Artist - Track Title`)

Example cue sheet:
```
TITLE "Bicep Live at Fabric 2019"
FILE "Bicep Live at Fabric 2019.mp3" MP3
  TRACK 01 AUDIO
    PERFORMER "Bicep"
    TITLE "Glue"
    INDEX 01 00:00:00
  TRACK 02 AUDIO
    PERFORMER "Bicep"
    TITLE "Atlas"
    INDEX 01 08:32:00
```

Times are `MM:SS:FF` (75 frames per second; minutes go past 59 for long sets). Track names in `Artist - Track` form get a `PERFORMER` line. FLAC files are listed as `WAVE`, as the cue format requires for lossless audio.

**Using the cue sheet:**
- **foobar2000** — open the `.cue` file directly; each timestamp becomes a navigable track
- **VLC** — open the `.cue` file to enable chapter navigation
- **Mixxx** — load the MP3 directly; use the waveform to find tracks manually
- **rekordbox** — import the MP3; use the description timestamps as a reference to manually set hot cues

Download as lossless FLAC:
```sh
YTDLP_MIX_FORMAT=flac dlmix "https://..."
```

---

## Why this naming format? (DJ software compatibility)

The `Artist - Title` filename pattern and the ID3 tags written by these scripts are specifically chosen to be compatible with the metadata structure expected by Mixxx, Serato DJ, rekordbox, and standard audio players.

### ID3v2 / MP4 tags written

| Tag field | ID3 frame | What it contains |
|---|---|---|
| Title | `TIT2` | Track title (extracted from video title) |
| Artist | `TPE1` | Artist name (extracted from video title) |
| Album | `TALB` | Set by `dlalbum`; otherwise upload channel name |
| Album Artist | `TPE2` | Set via `YTDLP_ALBUM_ARTIST` |
| Track number | `TRCK` | Playlist index — written by `dlplaylist` and `dlalbum` |
| Genre | `TCON` | Set via `YTDLP_GENRE` |
| Album art | `APIC` | Thumbnail image embedded as cover art |
| Date | `TDRC` | Upload date |
| Comment | `COMM` | Original URL and description |

The `--parse-metadata "title:(?P<meta_artist>.+?) - (?P<meta_title>.+)"` rule splits video titles formatted as `"Artist - Title"` and writes them into the correct separate ID3 fields. Without this, the full video title lands in the Title field and the Artist field is left blank. The `meta_` prefix changes only the tags, so the file keeps the full `Artist - Title` name. Fixed values (genre, album, album artist) are written with `--parse-metadata` + `--replace-in-metadata`, so they can contain any text.

The `TRCK` tag is written from `playlist_index` via `--parse-metadata "%(playlist_index)s:%(track_number)s"`. This means DJ software can sort tracks by tag rather than relying on the filename prefix alone.

---

### Mixxx

- Reads `TPE1` (Artist) and `TIT2` (Title) from ID3v2 tags for its library view
- Falls back to parsing the filename as `Artist - Title` when tags are absent
- Embedded `APIC` thumbnail is displayed in the deck art panel
- Import via **Library → Add new directory**; Mixxx scans recursively

### Serato DJ

- Reads `TPE1` and `TIT2` as primary Artist/Title fields
- `Artist - Title` filename format matches Serato's auto-tagging heuristic used during file rescans
- Embedded album art shows in the track browser and on the deck
- Drag a playlist folder directly onto the **Crates** panel to create a crate
- The `01 -` numeric prefix keeps tracks in original playlist order since Serato sorts crates alphabetically by filename when no manual order is set

### rekordbox

- Parses `TIT2` for Title and `TPE1` for Artist
- Import via **File → Import folder**
- `APIC` embedded art appears in the waveform view and exports to CDJ/XDJ hardware
- `TRCK` tag enables track number display in the browser without relying on the filename prefix
- Right-click imported tracks → **Analyze** to generate waveforms and beatgrids

### VLC / AIMP / general audio players

- All major players read `TIT2` and `TPE1` directly
- Players that fall back to filename parsing expect the `Artist - Title` format — the de-facto standard
- `APIC` embedded art shows in the Now Playing view without requiring a separate `folder.jpg`

---

## Platform support

### YouTube
All functions work with any YouTube URL: videos, playlists, channels, search results.

### SoundCloud

`dlsong`, `dlplaylist`, and `dlchannel` all work with SoundCloud URLs:

```sh
dlsong     "https://soundcloud.com/artist/track-name"
dlplaylist "https://soundcloud.com/artist/sets/playlist-name"
dlchannel  "https://soundcloud.com/artist"
dlsearch   "track name"   # set YTDLP_SEARCH_PREFIX=scsearch for SoundCloud search
```

SoundCloud tracks often include native `artist` metadata — the title split is harmless when native tags are already present. Private or age-restricted tracks require cookies:
```sh
YTDLP_COOKIES_BROWSER=firefox dlsong "https://soundcloud.com/..."
```

### Bandcamp

`dlsong` and `dlalbum` work with Bandcamp URLs:

```sh
dlsong  "https://artist.bandcamp.com/track/track-name"
dlalbum "https://artist.bandcamp.com/album/album-name" "Album Name"
```

Bandcamp provides native `album`, `track_number`, and `artist` metadata — the ID3 tags will be correct without needing the title regex. Private/paid albums require cookies.

---

## Download archive

`dlplaylist`, `dlalbum`, and `dlchannel` (always) use a download archive to track completed downloads. Archive files live at:

```
~/.local/share/yt-dlp/archives/<playlist-or-channel-id>.txt
```

Each line in the archive is a video ID. yt-dlp skips any video whose ID is already in the file. This means:

- Interrupted playlist downloads can be resumed by re-running the same command with `YTDLP_ARCHIVE=1`
- Running `dlchannel` again on the same channel only downloads new uploads

Override the archive file name:
```sh
YTDLP_ARCHIVE=1 YTDLP_ARCHIVE_NAME="my-house-collection" dlplaylist "https://..."
# Archive: ~/.local/share/yt-dlp/archives/my-house-collection.txt
```

---

## Output locations

| Command | Default output path |
|---|---|
| `dlsong` | `~/Music/<title>.mp3` |
| `dlflac` | `~/Music/<title>.flac` |
| `dlvideo` | `~/Music/<title>.mp4` |
| `dlplaylist` | `~/Music/<playlist_title>/<index> - <title>.mp3` |
| `dlalbum` | `~/Music/<album_name>/<index> - <title>.mp3` |
| `dlchannel` | `~/Music/<uploader>/<upload_date> - <title>.mp3` |
| `dlsearch` | `~/Music/<title>.mp3` |
| `dlmix` | `~/Music/<title>.mp3` + `~/Music/<title>.cue` |

---

## Tutorial: Spotify playlist → YouTube → local MP3s

This workflow migrates any Spotify playlist to your local library as DJ-ready MP3s using [TuneMyMusic](https://www.tunemymusic.com/es/transfer/spotify-to-youtube) as the bridge.

### Overview

```
Spotify playlist
      ↓  TuneMyMusic (free, browser-based)
YouTube playlist (your YouTube account)
      ↓  dlplaylist
~/Music/<Playlist Name>/  (MP3s with ID3 tags + album art)
```

### Step 1 — Transfer the Spotify playlist to YouTube

1. Go to **[tunemymusic.com/es/transfer/spotify-to-youtube](https://www.tunemymusic.com/es/transfer/spotify-to-youtube)**
2. Click **"Let's start"**
3. **Source: Spotify** — log in, select the playlist, click **"Next"**
4. **Destination: YouTube** — log in with your Google account
5. TuneMyMusic searches YouTube for each track and creates a new YouTube playlist automatically. Unmatched tracks are flagged.
6. Click **"Start moving my music"** and wait for completion
7. Click **"Go to YouTube playlist"** — copy the URL from your browser

The URL looks like:
```
https://www.youtube.com/playlist?list=PLxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
```

> **Tip:** The free tier transfers up to 500 tracks. Split larger playlists or use the paid plan.

### Step 2 — Download the YouTube playlist

```sh
YTDLP_ARCHIVE=1 dlplaylist "https://www.youtube.com/playlist?list=PLxxxxxxxxxxxxxxxx"
```

Output:
```
~/Music/My Spotify Playlist/
  01 - Daft Punk - Get Lucky.mp3
  02 - Disclosure - Latch.mp3
  ...

[yt-dlp] Done: 42 new track(s) downloaded.
```

### Step 3 — Handle unmatched tracks

For any tracks TuneMyMusic couldn't find, search by name:

```sh
dlsearch "Daft Punk Get Lucky"
```

Or find the video manually and use:
```sh
dlsong "https://www.youtube.com/watch?v=XXXXXXXXXXX"
```

Move it into the playlist folder with the correct index prefix:
```sh
mv ~/Music/"Artist - Title.mp3" ~/Music/"My Spotify Playlist/07 - Artist - Title.mp3"
```

### Step 4 — Import into your DJ software

**Mixxx:** Library → Add new directory → select `~/Music/My Spotify Playlist`

**Serato DJ:** Files tab → navigate to the folder → drag onto Crates panel

**rekordbox:** File → Import folder → select the folder → right-click tracks → Analyze

---

## Audio quality

All functions use `--audio-quality 0` — the highest available VBR bitrate (~245 kbps average for MP3, equivalent to V0). The source is always the best available audio stream from the site.
