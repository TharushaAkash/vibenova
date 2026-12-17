# VibeNova — Implementation Plan (Android + Windows Desktop)

**VibeNova** (`com.vibenova.app`) is a **100% free-of-charge**, ad-free, cross-platform YouTube Music client built with **Flutter** targeting **Android** (`minSdkVersion = 24`, Android 7.0+) and **Windows Desktop** from a single codebase — inspired by the **Liquid Glass OLED** design language and rich audio/lyrics experience seen in the reference screenshots (`ss/`).

- **$0 Server / API Cost:** 100% client-side architecture. No paid backend, no paid API keys, no subscriptions.
- **Instant Live Sync with YouTube Music:** Real-time InnerTube queries mean newly released tracks appear immediately.
- **Zero Ads + Background Play + Offline Downloads + Word-by-Word Synced Lyrics + Glitch-Free 8D / Tune / EQ Audio Engine.**

---

## 1. Visual Design System (Inspired by `ss/` Screenshots)

### A. Theme, Liquid Glass & Performance
- **Pure OLED Dark Canvas:** `#000000` primary background, `#141416` / `#1A1A1E` rounded grouped containers (`20–24px` radius) with subtle `1px` `rgba(255,255,255,0.08)` borders.
- **Liquid Glass Chrome:** Frosted translucent glass surfaces (`BackdropFilter` + subtle specular rim highlight) applied **strictly to fixed chrome only** (never inside scrolling cards/list items, guaranteeing locked 60 fps):
  - Floating pill navigation bar & detached circular **Search** button (Mobile)
  - Floating pill Mini-Player docked directly above the bottom navigation bar
  - Circular glass back (`<`), profile, like, more (`...`), and transport buttons
  - Now Playing bottom 4-action glass pill (`Lyrics`, `Sound FX`, `Radio`, `Queue`)
- **7 Custom Accent Colour Swatches** (Settings → Appearance):
  - Warm Orange (`#F26E35`, default), Coral Pink (`#FF4E78`), Lavender (`#B084FF`), Sky Blue (`#4EA8FF`), Teal (`#2ED8C3`), Lime Green (`#8CD943`), Amber Gold (`#F7B93E`).
  - Accent tints active nav icons, buttons, sliders, and toggles — while **Now Playing** dynamically adapts to the active track's album artwork palette.
- **Lite Mode (Auto + Manual Performance Toggle):**
  - Disables heavy real-time glass blur and animated backgrounds for smooth 60fps on lower-end Android devices.
  - **Auto-Enable:** Automatically activates on low-end devices based on detected device RAM (e.g., `<= 4 GB`) or first-launch frame timing jank, while keeping a manual override toggle in Settings.

### B. Adaptive Layout (Mobile vs. Windows Desktop)
| Region | Android Mobile (`< 840px`) | Windows Desktop (`>= 840px`) |
| :--- | :--- | :--- |
| **Navigation** | Floating Liquid-Glass pill bar (**Home**, **Explore**, **Library**, **Ranks**) + detached circular **Search** button on the right | Persistent glass-tinted Left Sidebar (**Home**, **Explore**, **Search**, **Library**, **Downloads**, **Ranks**, **Settings**) + pinned playlists |
| **Mini / Bottom Player** | Floating glass pill directly above the nav bar (Artwork + Title/Artist + Play/Pause + Next; swipe left/right to skip, tap/swipe up to expand) | Full-width docked glass Player Bar with artwork, title/artist, like, transport controls, seekbar + **Best part** marker, volume, and right-panel toggles |
| **Now Playing** | Full-screen sheet with **Full-bleed Cover** (melting seamlessly into artwork-tinted gradient), Glass Track Pill, **Inline live lyric line**, Seekbar + **✨ Best part** pill, Glass Transport controls, and 4-icon bottom pill | Expandable Immersive View + Right Collapsible Drawer switching between **Synced Lyrics**, **Up Next Queue**, and **Sound Effects (8D / Tune / EQ)** |
| **Platform Extras** | Android foreground MediaSession, audio focus, Bluetooth disconnect pause, battery optimisation prompt | **Single-instance enforcement** (second launch focuses existing window), keyboard shortcuts (`Space`, `Ctrl+Left/Right`, `M`, `Ctrl+K`), native Win32 C++ global media keys / SMTC (zero Rust dependency), Minimize to System Tray (`tray_manager`) |

---

## 2. Feature Specification (From Screenshots — 100% Free)

### 2.1 Home, Explore & Ranks
- **Time-Aware Greeting Header:** Mini VibeNova logo mark + **"Good morning / afternoon / evening"** + top-right Profile/Settings avatar button.
- **In-App Update Banner Card:** Automatically checks GitHub Releases API (free) for newer versions (`VibeNova vX.Y.Z is out` + `Download` / `Hide`). Also serves as the **hotfix distribution channel** when YouTube stream changes break playback.
- **Top Picks for You — Daily Mix Algorithm:**
  - Tall vertical rounded hero cards (`MADE FOR YOU — Daily Mix 1, Daily Mix 2...`).
  - **Algorithm:** Query the user's top 3–5 artists from the last 30 days in `LISTENING_HISTORY`, seed the InnerTube `/next` radio endpoint with one top track per artist, merge and de-duplicate candidates, and exclude tracks played in the last 24 hours. (Falls back to InnerTube home quick picks for brand-new installs with empty history.)
- **Recently Played & Quick Picks:** Horizontal scrollable carousels powered by local SQLite history and InnerTube home feed.
- **Explore Tab:** Trending Charts, New Releases, Moods & Genres directly from YouTube Music InnerTube.
- **Ranks / Listening Stats Tab (100% Local & Free):** Personal top songs, top artists, total minutes listened, and daily listening streaks computed locally from Drift SQLite.

### 2.2 Full-Screen Now Playing, Playback Reliability & "Best Part" Fallback
- **Cover Style Options:** `Full` (full-bleed top artwork blending into dynamic gradient) or `Card` (framed rounded artwork), plus optional **Cover moves with the bass** toggle.
- **Inline Live Lyric Preview:** Shows the active synced lyric line right below the glass track pill on the main player screen.
- **✨ Best Part Button (4-Step Fallback Chain):**
  - *Important caveat:* YouTube `mostReplayed` heatmap data is often missing for pure music ("song" / ATV) tracks.
  - **Fallback Chain:**
    1. Extract `mostReplayed` heatmap peak from the track itself.
    2. Query the matching official music video (OMV) and extract its heatmap peak.
    3. Compute the most-repeated lyric line (chorus start timestamp) from synced lyrics.
    4. Hide the **Best Part** button cleanly.
  - **Validity Rule:** Reject timestamps `<= 5000 ms` or `>= durationMs - 5000 ms` (avoids jumping to `0:00` intro peaks) and advance to the next fallback step.
  - Cache the resolved timestamp in `TRACKS.bestPartMs` (nullable — `null` means "not available").
- **Playback Polish & Error Handling:**
  - **Gapless Playback** (`mpv` `gapless-audio=yes`) and optional **Crossfade** setting.
  - **Sleep Timer** (countdown minutes or "end of current track").
  - **Session Persistence:** Automatically restores queue, current track, playback position (in paused state), shuffle, and repeat mode from `QUEUE_STATE` on app launch.
  - **Resilient Error States:** Clear user-facing messages for no network, stream resolve failure, and region-blocked/unavailable tracks (with automatic skip to the next track in queue).

### 2.3 Parallel Multi-Source Synced Lyrics + Translate & Romanise
- **Full-Screen Lyrics View:** Large bold karaoke-style word-by-word highlighting (Sinhala, English, Tamil, Japanese, Korean, etc.), depth-blurred upcoming lines, and tap-any-line to seek.
- **Parallel `LyricsProvider` Architecture (Replaces Sequential Waterfall):**
  - Every lyrics source implements a common `LyricsProvider` interface with a strict per-provider timeout (`1.5 s`, keeping total Tier 1 + Tier 2 resolution within `<= 3 s`).
  - **Tier 1 (Parallel Query — `1.5 s` max):** Query the top 2–3 highest-quality providers simultaneously (**BetterLyrics / LyricsPlus**, **SimpMusic**, **LRCLIB**) and accept the best result by priority: **`word-synced > line-synced > plain`**.
  - **Tier 2 (Fallback — `1.5 s` max):** Query remaining providers (**KuGou**, **YouTube Music InnerTube**) in parallel only if all Tier 1 providers fail or time out.
  - *Resilience note:* All lyrics providers are unofficial and may break at any time; each provider **must fail silently** without affecting playback or blocking the UI.
- **Translate (`文A`) — Optional / Experimental:**
  - Uses an unofficial free Google Translate endpoint (e.g., `translate.googleapis.com/translate_a/single`) to display line-by-line translations underneath lyrics; explicitly marked optional/experimental and fails silently if rate-limited.
- **Romanise:**
  - **Sinhala:** Build a dedicated **custom Sinhala-to-Latin transliteration table** (Unicode Sinhala vowels, consonants, pillam/vowel modifiers, and hal-kirima rules), since no production-ready Dart package exists.
  - **Other Scripts:** Use existing open-source packages/mappings for Japanese (Romaji), Korean (Hangul Romanization), and Hindi (Devanagari).
- **Local Caching:** Resolved lyrics are cached in `LYRICS_CACHE` so downloaded tracks retain synced lyrics offline.

### 2.4 Glitch-Free Interactive Sound Effects (`libmpv` DSP — Android & Windows)
- **Master Toggle + Reset to Flat** + Quick Preset Chips: `Flat`, `Bass boost`, `Slowed + reverb`, `Nightcore`, `Vocal boost`, `Lo-fi`.
- **Exact Filter Mapping (Verified in Phase 0 on `mpv_audio_kit 0.8.1`):**
  - **`asetrate` / `pitchCorrection=false`:** changes speed and pitch together -> used **only** for the linked `Slowed + reverb` and `Nightcore` presets (or linked speed+pitch mode).
  - **Independent Pitch Slider (`-12` to `+12` semitones):** uses **mpv v0.42's native built-in `pitch` property** (`player.setPitch(...)`, powered internally by `scaletempo2` — verified on both Windows & Android; avoids external GPL `lavfi-rubberband` which is absent from LGPL `mpv_audio_kit` binaries).
  - **Independent Speed Slider (`0.5x – 2.0x`):** uses **`scaletempo2`** (`player.setRate(...)` with `pitchCorrection = true`).
  - **8D Spatial Audio Tab:** Interactive circular head visualizer (tap to toggle on/off), intensity slider, turn-speed slider (`2s – 20s a turn`), path/rise-and-fall modes -> powered by **`apulsator`** (`ApulsatorEffect`).
  - **Reverb (Tune Tab):** powered by **`aecho`** (`AechoEffect`).
  - **10-Band Equalizer Tab (`32Hz – 16kHz`):** powered by **`equalizer`** (`EqualizerEffect` / `SuperequalizerEffect`).
- **Glitch-Free Real-Time Parameter Updates:**
  - Assign a unique label to every filter in the `libmpv` chain (e.g., `@pitch`, `@speed`, `@spatial8d`, `@reverb`, `@eq0..@eq9`) and initialize the chain with neutral bypass values (`gain=0`, `amount=0`) when Sound FX Master is ON so slider changes never rebuild the audio graph.
  - Update filter parameters live via **`mpv` `af-command`** instead of tearing down and resetting the entire `af` property (prevents audio pops/dropouts).
  - **Debounce all slider inputs (`~50–100 ms`)** before dispatching `af-command` calls.
- **Filter Availability Gate (Verified in Phase 0):**
  - Phase 0 binary inspection proved that `media_kit_libs_audio` ships stripped minimal FFmpeg binaries missing `rubberband`, `apulsator`, `aecho`, and `asetrate`.
  - **Resolved via `mpv_audio_kit`:** Switched to `mpv_audio_kit` (100% free/open-source, Android + Windows), which bundles full custom-compiled `libmpv` + FFmpeg binaries with `rubberband`, `apulsator`, `equalizer`, `aecho`, `scaletempo2`, and real-time audio visualization out-of-the-box.

### 2.5 Library, Offline Downloads, Scoped Storage & Free Imports
- **Local Library:** Liked Songs, Custom Playlists (duplicates allowed), Listening History, Downloaded Tracks (with offline artwork), and Local Audio Files (MP3/M4A/FLAC scanner).
- **Android Scoped Storage:** Store all downloaded audio files and cached cover art inside app-specific storage (`getApplicationDocumentsDirectory` / `getExternalFilesDir`) — requires zero broad storage permissions (`MANAGE_EXTERNAL_STORAGE` not needed). Optional local music scanning uses Android Storage Access Framework (SAF / `file_picker` folder access).
- **Network-Aware Audio Quality (Separate Settings for `On Wi-Fi` & `On mobile data`):**
  - **High:** Up to 256–320 kbps AAC / Best Opus (`~144 MB/hr`)
  - **Medium:** ~160 kbps Opus (`~77 MB/hr`)
  - **Low:** ~64 kbps Opus data saver (`~29 MB/hr`)
  - Active tracks keep their starting quality; network changes (`connectivity_plus`) apply from the next track.
- **Free Imports & Cross-Device Backup:**
  - **Add a playlist from a link:** Paste any public YouTube / YouTube Music playlist URL to import directly via InnerTube.
  - **Import from Spotify (Free):** Paste any public Spotify playlist URL -> extracts track list from Spotify's public embed metadata and auto-matches every song on YouTube Music (plays from YouTube Music, zero Spotify API cost).
  - **Optional Client-Side YT Music Sign-In:** Sign-in cookie kept strictly sealed in device secure storage (`flutter_secure_storage`).
  - **JSON Export / Import Backup:** Free library transfer between Android and Windows PC.

---

## 3. System Architecture

```mermaid
flowchart TD
    UI["VibeNova Adaptive UI (Liquid Glass OLED + Dynamic Cover Theme)"] --> State["Riverpod State & Controllers"]

    State --> InnerTube["InnerTube Client (Home, Explore, Search, Browse, Radio, Best Part)"]
    State --> Stream["StreamResolver (StreamSource Interface + Client Fallback Chain)"]
    State --> Lyrics["Parallel Lyrics Engine (LyricsProvider Interface + Translate/Romanise)"]
    State --> Importer["Playlist Importer (YT Link / Public Spotify Link / JSON Backup)"]
    State --> Download["Offline Download Manager (Dio + App-Specific Storage)"]
    State --> DB["Drift SQLite Database"]
    State --> PlayerCore["VibeNovaPlayerCore (Platform-Agnostic: mpv_audio_kit v0.42+ Queue + Typed Labeled DSP)"]

    Stream --> DB
    Stream --> YTExplode["YoutubeExplodeStreamSource (Swappable)"]
    Stream --> ClientChain["InnerTube Client Chain (IOS -> ANDROID_VR -> TV -> WEB_REMIX)"]

    PlayerCore --> DSP["mpv_audio_kit Typed Filters via af-command (pitch, scaletempo2, apulsator, aecho, equalizer)"]
    PlayerCore --> AndroidAdapter["AndroidMediaAdapter (Media3 MpvMediaSessionService: Notification, Lockscreen, Bluetooth, AudioFocus)"]
    PlayerCore --> WinAdapter["WindowsMediaAdapter (Native SMTC + Win32 Media Keys + tray_manager + Single Instance)"]
```

### Key Architectural Guarantees
1. **Swappable `StreamSource` & Ordered Client Fallback Chain:**
   - `StreamResolver` depends on an abstract `StreamSource` interface so `youtube_explode_dart` can be replaced cleanly without touching UI, queue, or audio code.
   - Resolution order: `Local Download / Local File` → `Valid Cached URL` → `YoutubeExplodeStreamSource` → ordered InnerTube `/player` client fallback chain (**`ANDROID_VR` → `IOS` → `TV` → `WEB_REMIX`**), retrying the next client on failure.
   - **Dynamic Stream Expiry & Network-Keyed Cache:** Key cached URLs by **`(trackId, qualityTier)`** so switching between Wi-Fi and Mobile Data never serves a prefetched stream of the wrong quality. Parse the `expire` query parameter (Unix timestamp) from each resolved stream URL and refresh automatically **~10 minutes before expiry**.
   - **Hotfix Channel:** The free GitHub Releases in-app updater allows pushing rapid stream-extractor hotfixes whenever YouTube updates its API.
2. **Platform-Split Media Adapters:**
   - Because `audio_service` does not support Windows, platform integration is strictly separated:
     - `VibeNovaPlayerCore`: Platform-agnostic Dart core wrapping `media_kit`, owning playback queue, gapless/crossfade, sleep timer, and labeled DSP state.
     - `AndroidMediaAdapter`: Wraps `audio_service` + `audio_session` for Android Foreground `MediaSession`, lockscreen/notification controls, Bluetooth buttons, audio focus ducking/pausing, and `ACTION_AUDIO_BECOMING_NOISY` (pause on headphone unplug).
     - `WindowsMediaAdapter`: Wraps native Win32 C++ global media keys / SMTC (zero Rust/cargokit build dependency) + `tray_manager` (background tray play) + single-instance window focus handling.

---

## 4. Database Schema (Drift SQLite)

```mermaid
erDiagram
    ARTISTS {
        string id PK
        string name
        string thumbnailUrl
    }
    ALBUMS {
        string id PK
        string title
        string artistId FK
        string thumbnailUrl
        int year
    }
    TRACKS {
        string id PK
        string source
        string videoId
        string title
        string artistDisplay
        string albumId FK
        int durationMs
        string thumbnailUrl
        int bestPartMs
        bool isLiked
        datetime likedAt
    }
    TRACK_ARTISTS {
        string trackId FK
        string artistId FK
        int position
    }
    LOCAL_FILES {
        string trackId PK
        string localPath
        int fileSizeBytes
        datetime modifiedAt
    }
    PLAYLISTS {
        int id PK
        string name
        string description
        string coverUrl
        string sourceUrl
        datetime createdAt
        datetime updatedAt
    }
    PLAYLIST_TRACKS {
        int id PK
        int playlistId FK
        string trackId FK
        int position
        datetime addedAt
    }
    LISTENING_HISTORY {
        int id PK
        string trackId FK
        int listenDurationMs
        datetime playedAt
    }
    DOWNLOADS {
        string trackId PK
        string filePath
        string artworkPath
        int fileSizeBytes
        string quality
        string status
        double progress
        datetime downloadedAt
    }
    LYRICS_CACHE {
        string trackId PK
        string syncedContent
        string formatType
        string plainLyrics
        string source
        datetime cachedAt
    }
    QUEUE_STATE {
        int id PK
        string queueTrackIdsJson
        int currentIndex
        int positionMs
        bool shuffleEnabled
        string repeatMode
        datetime updatedAt
    }
    SEARCH_HISTORY {
        int id PK
        string query
        datetime searchedAt
    }

    ARTISTS ||--o{ ALBUMS : creates
    ALBUMS ||--o{ TRACKS : contains
    TRACKS ||--o{ TRACK_ARTISTS : performed_by
    ARTISTS ||--o{ TRACK_ARTISTS : performs_on
    TRACKS ||--o| LOCAL_FILES : backed_by_local
    PLAYLISTS ||--o{ PLAYLIST_TRACKS : includes
    TRACKS ||--o{ PLAYLIST_TRACKS : referenced_in
    TRACKS ||--o{ LISTENING_HISTORY : logged_in
    TRACKS ||--o| DOWNLOADS : stored_offline_as
    TRACKS ||--o| LYRICS_CACHE : caches
```

### Schema Notes
- **`TRACKS.id` (PK):** Unified string identifier (`<youtubeVideoId>` when `source = 'youtube'`, or `local:<contentHash>` when `source = 'local'`). `videoId` is nullable (set for YouTube tracks, `null` for local files).
- **Multi-Artist Support:** `ARTISTS` + `TRACK_ARTISTS` preserve every featured artist cleanly while `TRACKS.artistDisplay` keeps list rendering fast without extra joins.
- **No Duplication:** Local scanned paths live exclusively in `LOCAL_FILES.localPath`; downloaded offline audio + artwork live exclusively in `DOWNLOADS.filePath` and `DOWNLOADS.artworkPath`.
- **Duplicate Playlist Entries Supported:** `PLAYLIST_TRACKS` uses surrogate `id PK`.

---

## 5. Folder Structure (`E:\Projects\yt_clone`)

```text
E:\Projects\yt_clone\
├── lib/
│   ├── main.dart
│   ├── app/
│   │   ├── app.dart
│   │   ├── router.dart                 # GoRouter routes (Home, Explore, Library, Ranks, Search, Settings)
│   │   └── theme.dart                  # OLED Dark + 7 Accent Swatches + Liquid Glass widgets + Auto/Manual Lite Mode
│   ├── core/
│   │   ├── database/                   # Drift SQLite DB, tables, DAOs (built in Phase 2)
│   │   ├── models/                     # Track, Artist, Album, Playlist, SyncedLyricLine/Word, AudioFxState, QualitySettings
│   │   ├── network/                    # Dio client, connectivity_plus Wi-Fi/Mobile detector
│   │   └── utils/                      # Duration/bitrate formatters, Sinhala/Asian Romaniser, responsive helpers
│   ├── services/
│   │   ├── innertube/                  # InnerTubeClient (Home, Explore, Search, Browse, Next/Radio, MostReplayed/OMV)
│   │   ├── stream/                     # StreamSource interface, StreamResolver, dynamic expire parser, client fallback chain
│   │   ├── audio/
│   │   │   ├── player_core.dart        # VibeNovaPlayerCore (platform-agnostic media_kit + queue + labeled af-command DSP)
│   │   │   ├── android_adapter.dart    # AndroidMediaAdapter (audio_service + audio_session focus/noisy handling)
│   │   │   └── windows_adapter.dart    # WindowsMediaAdapter (smtc_windows + tray_manager)
│   │   ├── lyrics/                     # LyricsProvider interface, parallel Tier 1/Tier 2 resolver, LRCLIB, Translate, Romanise
│   │   ├── download/                   # Offline DownloadManager (audio + artwork to app-specific storage)
│   │   ├── importer/                   # YouTube playlist link, Public Spotify link matcher, JSON Backup/Restore
│   │   ├── local_files/                # Scoped/SAF local audio folder scanner (MP3/M4A/FLAC)
│   │   └── updater/                    # Free GitHub Releases hotfix/update checker
│   └── features/
│       ├── shell/                      # Liquid Glass floating BottomNav + Detached Search + MiniPlayer / Desktop Sidebar
│       ├── home/                       # Greeting header, Update banner, Daily Mix algorithm cards, Recently Played
│       ├── explore/                    # Charts, New Releases, Moods & Genres
│       ├── search/                     # Instant suggestions, Search History, Songs / Albums / Artists / Playlists tabs
│       ├── player/                     # Full-bleed Now Playing, Best Part pill, Synced Lyrics, Queue, Sleep Timer, Sound FX
│       ├── library/                    # Liked Songs, Playlists, Downloads, Local Files, History
│       ├── ranks/                      # Personal Top Tracks, Top Artists, Listening Time & Streaks (100% local SQLite)
│       ├── details/                    # Album, Artist, & Playlist screens
│       └── settings/                   # Appearance (7 accents, Lite mode, Cover style), Quality (Wi-Fi vs Mobile), Lyrics, Imports, Battery Opt
├── test/                               # Continuous unit tests per phase (parsers, resolvers, DAOs, transliterator)
├── android/                            # minSdkVersion=24, FOREGROUND_SERVICE_MEDIA_PLAYBACK, AudioService, scoped storage
├── windows/                            # Single-instance mutex, window sizing, system tray, SMTC config
└── .github/workflows/release.yml       # Free GitHub Actions CI building Android APK + Windows Release ZIP
```

---

## 6. Phased Execution Roadmap

### Phase 0 — Technical Spike (Hard Gate Before Phase 1)
Build a minimal-UI prototype in `E:\Projects\yt_clone` and verify **all 4 criteria on BOTH Android and Windows**:
1. Resolve one live YouTube Music track's direct ad-free audio stream URL.
2. Play it cleanly using `media_kit`.
3. Keep playback running in the background with **screen off (Android)** and **window minimised to tray (Windows)**.
4. Verify that `media_kit_libs_audio` ships **`rubberband`, `apulsator`, `equalizer`, `aecho`, and `scaletempo2`** on both Android and Windows, and apply a live DSP filter (e.g., `rubberband` pitch shift via labeled `af-command`).
   - *Gate rule:* Do **not** start Phase 1 until all 4 pass on both platforms. If any DSP filter is missing, decide immediately to either compile a custom `libmpv` or drop/redesign the affected Sound FX control before building UI.

### Phase 1 — Project Setup, Platform Wiring & Liquid Glass Shell
- Finalize Flutter project **VibeNova** (`com.vibenova.app`, Android `minSdkVersion = 24` + Windows).
- Configure Android platform requirements:
  - `AndroidManifest.xml`: `INTERNET`, `WAKE_LOCK`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK` (Android 14+), `POST_NOTIFICATIONS` (requested at runtime on Android 13+), `AudioService` with `android:foregroundServiceType="mediaPlayback"`, and `MediaButtonReceiver`.
  - App-specific scoped storage setup and battery-optimisation exclusion prompt helper.
- Configure Windows platform requirements:
  - Enforce **single-instance** launch (second launch focuses existing window), window sizing, and system tray (`tray_manager`).
- Build OLED Dark Theme, 7 Accent Swatches, Auto + Manual `Lite Mode`, reusable `GlassContainer` / `GlassPill` components, and the adaptive shell (Mobile floating pill nav + detached Search + floating Mini-Player; Desktop sidebar + bottom bar).
- **Tests:** Write unit tests for theme/Lite-mode auto-detection logic and responsive shell routing.

### Phase 2 — Drift SQLite Database, InnerTube Engine & Hardened StreamResolver
- Implement the complete **Drift SQLite database & DAOs** (`TRACKS`, `ARTISTS`, `TRACK_ARTISTS`, `ALBUMS`, `LOCAL_FILES`, `PLAYLISTS`, `PLAYLIST_TRACKS`, `LISTENING_HISTORY`, `DOWNLOADS`, `LYRICS_CACHE`, `QUEUE_STATE`, `SEARCH_HISTORY`) so `StreamResolver` and playback persistence can rely on them immediately.
- Implement `InnerTubeClient` for Home Feed, Explore (Charts/New Releases/Moods), Search + Live Suggestions, Album/Artist detail pages, Up Next Radio (`/next`), and `mostReplayed` (track + OMV) heatmap lookup.
- Implement `StreamSource` interface + hardened `StreamResolver`:
  - `Local Download / Local File` → `Valid Cached URL` (parsed from URL `expire` query param, refreshed ~10 min before expiry) → `YoutubeExplodeStreamSource` → ordered InnerTube client fallback chain (`ANDROID_VR` → `IOS` → `TV` → `WEB_REMIX`).
  - Network-aware quality selection (`On Wi-Fi` vs `On mobile data`).
- **Tests:** Write unit tests for every InnerTube JSON parser, `expire` URL parser, fallback chain order, and all Drift DAOs (in-memory SQLite).

### Phase 3 — Platform-Split Audio Engine, Background Play, Now Playing & Basic Synced Lyrics
- Implement the 3-part audio architecture:
  - `VibeNovaPlayerCore` (platform-agnostic `media_kit` wrapper, queue & `QUEUE_STATE` persistence, `gapless-audio`, optional crossfade, sleep timer, error handling with user-facing messages and auto-skip for region-blocked/unavailable tracks).
  - `AndroidMediaAdapter` (`audio_service` + `audio_session`: MediaSession, lockscreen, Bluetooth controls, audio focus duck/pause on calls, pause on headphone disconnect via `ACTION_AUDIO_BECOMING_NOISY`).
  - `WindowsMediaAdapter` (`smtc_windows` + `tray_manager` + keyboard shortcuts).
- Implement **basic LRC line-synced lyrics (`LRCLIB` via `LyricsProvider` interface)** so the Now Playing inline live lyric line works immediately in Phase 3.
- Build Full-Screen Now Playing UI (`Full` bleed / `Card` cover styles, dynamic cover gradient, optional bass-reactive cover pulse, glass track pill, inline live lyric line, seekbar + **✨ Best part** with 4-step fallback, glass transport controls, 4-icon bottom pill, and reorderable Queue sheet).
- **Tests:** Write unit tests for queue state persistence, sleep timer, error auto-skip logic, Best Part fallback chain, and LRCLIB LRC timestamp parser.

### Phase 4 — Home Daily Mix, Library, Ranks, Offline Downloads & Free Imports
- Build **Home** (greeting header, GitHub Releases update banner, **Daily Mix algorithm** from top 3–5 artists in last 30 days excluding last 24h plays, Recently Played), **Explore**, and **Search** (with `SEARCH_HISTORY`).
- Build **Library** (Liked Songs, Playlists supporting duplicates, Local Audio Files SAF/folder scanner, History) and **Ranks** (Top Tracks, Top Artists, Listening Minutes & Streaks from `LISTENING_HISTORY`).
- Build **Offline Download Manager** saving audio streams + cover art (`artworkPath`) into app-specific storage **and proactively caching synced lyrics into `LYRICS_CACHE` at download time** so tracks downloaded directly from Search still show lyrics offline.
- Build **Free Importers:** YouTube/YT Music playlist URL importer, public Spotify playlist URL matcher, and cross-device JSON Backup/Restore.
- **Tests:** Write unit tests for the Daily Mix algorithm, Ranks aggregation queries, Spotify/YouTube link parsers, and JSON backup/restore round-trips.

### Phase 5 — Parallel Word-by-Word Lyrics, Sinhala Romanise & Glitch-Free Sound Effects
- Expand the `LyricsProvider` engine to **parallel Tier 1 querying** (`1.5 s` timeout per provider across BetterLyrics/LyricsPlus, SimpMusic, LRCLIB picking `word-synced > line-synced > plain`) with silent Tier 2 fallback (`1.5 s` timeout across KuGou, YouTube Music).
- Add full-screen karaoke word-by-word synced lyrics view, optional/experimental **Translate (`文A`)**, and **Romanise** including a dedicated **custom Sinhala-to-Latin transliteration table** (plus Japanese/Korean/Hindi support).
- Build the **Sound Effects** suite matching the screenshots:
  - Presets (`Flat`, `Bass boost`, `Slowed + reverb`, `Nightcore`, `Vocal boost`, `Lo-fi`).
  - **`8D` Tab** (interactive tap-to-toggle circular head visualizer, intensity & turn-speed sliders via `apulsator`).
  - **`Tune` Tab** (independent Speed via `scaletempo2`, independent Pitch via `rubberband`, Reverb via `aecho`; linked `asetrate` reserved strictly for `Slowed + reverb` and `Nightcore`).
  - **`Equalizer` Tab** (10-band `equalizer`).
  - All filters labeled, initialized with neutral values when Sound FX Master is ON, and updated live with **`mpv` `af-command`** + **50–100 ms slider debouncing**.
- **Tests:** Write unit tests for parallel provider priority/timeout selection, TTML/word-sync parser, custom Sinhala-to-Latin transliteration table, and `af-command` filter string builder.

### Phase 6 — Settings Polish, Release Pipeline & Acceptance Verification
- Build the complete **Settings** screen matching the grouped OLED design (Appearance & 7 Accent Swatches, Auto/Manual Lite Mode, Cover Style, Separate Wi-Fi & Mobile Quality, Lyrics Source & Translate/Romanise, Imports, Battery Optimisation helper, GitHub Releases Updater, and YT Music cookie sign-in notice).
- Set up free **GitHub Actions** release workflow (`.github/workflows/release.yml`):
  - **Android:** Store the release signing keystore (base64 `.jks`) and passwords in **GitHub Actions Secrets**; automatically build and attach signed `.apk` to GitHub Releases.
  - **Windows:** Package as both an **Inno Setup `.exe` installer** (primary) and a **Portable `.zip`** (secondary) — both 100% free to build on GitHub Actions `windows-latest`.
  - **README Notice:** Document clearly that Windows builds are unsigned, so Windows SmartScreen will display an "Unknown publisher" warning (`More info → Run anyway`).
- Execute all measurable pass/fail criteria in Section 8 across physical/emulated Android and Windows Desktop.

---

## 7. Distribution & Account Notes
- **GitHub Releases Only:** VibeNova is distributed strictly via **GitHub Releases** (APK + Windows Inno Setup `.exe` / Portable `.zip`), **not** Google Play Store or Microsoft Store, due to YouTube Terms of Service.
- **YT Music Sign-In Risk Warning:** In Settings, directly next to the optional YT Music cookie sign-in option, display a clear user notice stating that signing in with a cookie on an unofficial client may risk the account being flagged by Google/YouTube.

---

## 8. Verification Plan (Measurable Acceptance Criteria)

### Continuous Automated Tests (`flutter test` in Phases 1–5)
Every parser (InnerTube, TTML/LRC lyrics, Spotify/YT link importers, stream `expire` parameter), transliterator (custom Sinhala-to-Latin table), DSP `af-command` builder, and Drift DAO is unit-tested in the phase where it is built.

### End-to-End Pass / Fail Criteria
| Area | Acceptance Criterion |
| :--- | :--- |
| **Phase 0 Gate** | Stream playback, background play (screen off / tray), and all 5 `libmpv` filters (`rubberband`, `apulsator`, `equalizer`, `aecho`, `scaletempo2`) verified on both Android & Windows before Phase 1 starts |
| **Playback start** | Audio starts within `<= 2 s` of tapping a cached/prefetched track (`<= 3 s` on cold uncached resolution) on Wi-Fi |
| **Background play** | `30 min` continuous playback with screen off (Android, after battery-optimisation exclusion) and minimised to system tray (Windows) |
| **Network switch** | Next track resolves and plays using the new network's quality tier after switching Wi-Fi ↔ mobile data (`(trackId, qualityTier)` cache key) |
| **Offline** | Downloaded tracks play with locally cached lyrics and cover artwork (`artworkPath`) in Airplane Mode |
| **Lyrics** | Synced lyrics appear within `<= 3 s` (Tier 1 `1.5 s` + Tier 2 `1.5 s`), or the clean "no lyrics" state is shown |
| **DSP** | Moving any Sound FX slider (8D, Tune, EQ) causes zero audible dropout (`af-command` + 50–100 ms debounce) |
| **UI performance** | Home feed scrolls at locked `60 fps` on a mid-range Android device with Lite Mode off (`BackdropFilter` restricted to fixed chrome) |
| **Best Part** | Button either jumps to a valid timestamp (`> 5 s` and `< duration - 5 s`) or is hidden — never jumps to `0:00` |
| **Session restore** | Relaunching the app restores the last queue, current track, and seekbar position (in paused state) |
| **Windows instance** | Launching VibeNova a second time on Windows focuses the existing window rather than spawning a duplicate process |
