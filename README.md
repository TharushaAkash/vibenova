<div align="center">

<img src="assets/logo/vibenova_logo.png" alt="VibeNova Logo" width="108" />

# VibeNova

**A next-generation, ad-free, local-first Music Streaming & Audio Studio for Android & Windows Desktop.**

[![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows-F26E35?style=for-the-badge)](https://github.com/TharushaAkash/vibenova)
[![Android](https://img.shields.io/badge/Android-Kotlin%20%2B%20Jetpack%20Compose%20%2B%20Media3-3DDC84?style=for-the-badge&logo=android&logoColor=white)](vibenova_android/)
[![Desktop](https://img.shields.io/badge/Windows-Flutter%20%2B%20libmpv-02569B?style=for-the-badge&logo=flutter&logoColor=white)](lib/)
[![Privacy](https://img.shields.io/badge/Privacy-100%25%20Local--First%20%7C%20No%20Login-8A56FF?style=for-the-badge)](#security--privacy)
[![Download VibeNova](https://img.shields.io/sourceforge/dm/vibenova.svg)](https://sourceforge.net/projects/vibenova/files/latest/download)

<br />

[![Download VibeNova](https://a.fsdn.com/con/app/sf-download-button)](https://sourceforge.net/projects/vibenova/files/latest/download)

<br />

<img src="docs/mockups/hero_banner.png" alt="VibeNova Desktop & Mobile Hero Showcase" width="100%" />

</div>

---

## Overview

**VibeNova** delivers a flagship, OLED-black music listening experience across **native Android (Kotlin + Jetpack Compose + Media3)** and **Windows Desktop (Flutter + `mpv_audio_kit`)** — with zero ads, zero mandatory accounts, real-time 8D Spatial DSP effects, synced multi-language lyrics, cross-device LAN Jam sessions, and complete local ownership of your library.

---

## Visual Showcase

### Windows Desktop — Cinema Player, 8D Spatial Studio, Queue & Explore
<img src="docs/mockups/desktop_showcase.png" alt="VibeNova Desktop Showcase" width="100%" />

### Android Mobile — Frosted Glass Nav, Full-Bleed Player, Translated Lyrics & Daily Mixes
<img src="docs/mockups/mobile_showcase.png" alt="VibeNova Mobile Showcase" width="100%" />

---

## Complete Feature Set

### Streaming, Discovery & Personalization
- **High-Bitrate Ad-Free Streaming**: Multi-client InnerTube resolver (`ANDROID_VR`, `VISIONOS`, `IOS`, `ANDROID_MUSIC`, `TV`) with automatic Piped API fallback and configurable **High / Medium / Low** quality tiers (up to max available OPUS / AAC bitrates).
- **6 Daily Mixes ("Top picks for you")**: 2×2 cover-collage playlist cards generated from your listening history and genre seeds; tapping opens the full Playlist view before playing.
- **Smart Auto-Ranked Home Feed**: Daily Mixes pinned at top, **Speed Dial** quick-tap grid in the middle, and YouTube Music shelves (*Song mixes*, *Quick picks*, *Trending songs for you*, *Forgotten favourites*, *Long listens*, *From the community*, *Covers and remixes*, *This year in music*) automatically re-ordered by your interaction frequency.
- **Full YouTube Music Search & Artist Pages**: Parallel-merged `All` filter (combining Artists, Songs, Albums, and Playlists), Top Result Artist hero card, **Follow / Following** artists, Top Songs, Albums & Singles, Featured Playlists, *Fans might also like*, and expandable Artist About.
- **Explore & Moods/Genres**: Live YouTube Music Moods, Moments, Genres, Charts, and New Releases.
- **Time-Aware Greetings**: Dynamic Home greeting (*Good morning*, *Good afternoon*, *Good evening*, and *Late night* after 9:00 PM).

### Lyrics, Translation & Phonetic Pronunciation
- **7-Provider Parallel Lyrics Waterfall**: Races **Better Lyrics (TTML)**, **LyricsPlus**, **SimpMusic**, **LRCLIB**, **KuGou**, and **YouTube Music** in parallel, with **Gemini AI** smart-calibrated fallback when online lyrics aren't available.
- **Manual Lyrics Source Switcher**: View the active lyrics provider badge and switch sources on the fly from the player header or More menu.
- **14-Language Meaning Translation**: Live batched Unicode translation (including full Sinhala, Tamil, Hindi, Japanese, Korean, Arabic, Spanish, French, etc.).
- **Phonetic Pronunciation Mode**: Transliterates *how foreign lyrics sound* (e.g., Tamil, Hindi, Korean, Japanese) into your chosen friendly script so you can sing along effortlessly.
- **Blur-Focus Synced Lyrics**: Smooth auto-scrolling, tap-to-seek lines, and live active-line ticker on both Mobile and Desktop Cinema Player.

### Real Audio Song Search (Mobile & Desktop)
- **Identify Playing Music by Sound**: Records live microphone audio (`AudioRecord` 16kHz PCM WAV on Android; built-in `winmm.dll` WAV capture on Windows) with a reactive sonar wave orb and identifies playing songs, vocals, or humming via **Gemini Multimodal Audio**.
- **Lyric Snippet Fallback**: Type any remembered lyric phrase on Desktop to jump straight to the matching track.

### Studio Sound Effects & 8D Spatial Audio Engine
- **Real-Time DSP Processing**: Custom 16-bit PCM `AudioProcessor` on Android Media3 and live `libmpv` audio filter graph (`apulsator`, `aecho`, 10-band graphic EQ) on Windows Desktop.
- **10 Built-In Presets**: *Flat*, *Bass Boost*, *Slowed + Reverb*, *Nightcore*, *Vocal Clarity*, *8D Spatial*, *Concert Hall*, *Lo-Fi Chill*, *Club / EDM*, and *Studio Crisp*.
- **8D Spatial Engine Controls**: Interactive rotating head visualizer, 8D depth/intensity, rotation speed (`2–20s / turn`), room depth reverb, stereo stage width, sub-bass warmth, and quick spatial modes (*Studio Orbit*, *Slow Dreamy*, *Fast Club*, *Deep Hall*).

### VibeConnect, VibeJam (5-User Group Sessions) & NFC Sharing
- **VibeJam (Android ↔ Windows & Android ↔ Android)**: Host or join live synchronized listening rooms over local Wi-Fi or phone hotspot, strictly capped at **5 listeners** (1 Host + 4 Guests).
  - **Join by 6-Character Code or IP**: Automatic UDP broadcast + ARP neighbor cache + Wi-Fi `/24` TCP subnet discovery.
  - **Live Sync**: Syncs current track, play/pause state, seek position, and collaborative queue additions, with automatic heartbeat pruning and live disconnect refresh.
- **VibeConnect**: Quick audio output / Bluetooth / Cast switcher and instant VibeJam hub.
- **NFC Tap-to-Share (Android)**: Tap two NFC-enabled phones back-to-back to share a **Playlist** or instantly join a live **VibeJam** (`vibenova://jam/...` and `vibenova://playlist/...`).

### Companion Downloader & Polish
- **VeloGrab Auto-Handoff**: One-tap Download copies the track URL and automatically detects & launches **VeloGrab** (`com.tharusha.mediadownloader` on Android; `media_downloader.exe` / Registry / Start Menu detection on Windows).
- **Frosted Glass Mobile UI**: Hardware-accelerated real-time GPU backdrop blur (`Haze` / Android 12+ `RenderEffect`) on the floating pill nav bar and mini-player.
- **Desktop Cinema Now Playing & Keyboard Shortcuts**: Full-window widescreen split player with artwork bass-pulse, tabbed Lyrics / Up Next / Sound Effects, and smart keyboard shortcuts (`Ctrl+K` Search, `Ctrl+Left/Right` Skip, `Space` Play/Pause, `M` Mute — automatically ignored while typing in text fields).

---

## Security & Privacy

VibeNova is designed from the ground up with a **strict privacy-first and least-privilege** model:

| Area | Safeguard Implemented |
| :--- | :--- |
| **Zero Telemetry & Zero Accounts** | No analytics SDKs, no ad networks, no crash trackers, and no Google/YouTube/Spotify login credentials are ever requested or stored. |
| **API Key Isolation** | Android reads `GEMINI_API_KEY` from git-ignored `vibenova_android/local.properties` into `BuildConfig`; Desktop supports `--dart-define=GEMINI_API_KEY=...` so secrets stay out of version control. |
| **Local-Only VibeJam Server** | VibeJam binds exclusively to your local LAN/hotspot interface (ports `47821` TCP / `47822` UDP), enforces a hard **5-participant cap**, rejects oversized payloads (`> 16 KB` → HTTP `413`), and auto-prunes stale guests after 8s. |
| **Stream Header Sanitization** | HTTP headers passed to `libmpv` and Media3 are sanitized to strip CR/LF/NUL/comma injection characters (`sanitizeMpvHeaders`), preventing header smuggling. |
| **Android 11+ Scoped Visibility** | Uses explicit `<queries>` package declarations in `AndroidManifest.xml` for VeloGrab detection rather than broad `QUERY_ALL_PACKAGES` permission. |
| **Release Hardening** | Android Release builds run **R8 code shrinking & resource optimization** (`minifyReleaseWithR8`, `optimizeReleaseResources`) with automated unit tests verifying security & input validation (`VibeNovaQualityAndSecurityTest.kt`). |
| **Minimal Permissions** | Requests only what each feature needs: `INTERNET`, `RECORD_AUDIO` (only on demand for Song Search), `NFC` (optional hardware), `READ_MEDIA_AUDIO` (only for local phone audio files), and `POST_NOTIFICATIONS` (media controls). |

---

## Storage & Offline Architecture

All user data lives **100% locally on your device** — no cloud database, no vendor lock-in:

### Windows Desktop (Flutter)
- **Primary Database**: **Drift (SQLite)** (`lib/core/database/app_database.dart`) storing:
  - `tracks` (metadata, high-res artwork URLs, `isLiked`, `likedAt`, `bestPartMs`, local file path)
  - `playlists` & `playlist_tracks` (custom user playlists & ordering)
  - `listening_history` (powers *Recently Played*, *Daily Mixes*, and *Ranks*)
  - `lyrics_cache` (offline synced & plain lyrics cache)
  - `search_history` (instant local search recall)
- **Preferences**: `SharedPreferences` (`lib/core/settings/app_settings.dart`) storing theme accent, Lite Mode, Wi-Fi/Mobile audio quality tiers, followed artists, lyrics language/pronunciation preferences, and Home shelf interaction rankings.
- **Local Audio Scanner**: Scans `Music` and `Downloads` folders for offline `MP3`, `M4A`, and `FLAC` playback.
- **Portable Backup & Free Importers**:
  - **JSON Backup / Restore**: Export or restore all Liked Songs & Playlists as clean JSON.
  - **Free Playlist Importer**: Paste any public YouTube Music or Spotify playlist URL (no API login required).

### Android Mobile (Native Kotlin)
- **Preferences & Library Store**: **Jetpack DataStore Preferences** (`LocalLibraryStore.kt`) persisting Liked Songs, Custom Playlists, Listening History, Followed Artists, Quality Tier, Accent Theme, Lyrics Source/Language settings, and Home Shelf Interaction Counts.
- **Offline Device Music**: Queries Android `MediaStore.Audio` via `DefaultDataSource` (`content://` URIs) for seamless offline playback of local tracks right alongside streamed music.
- **Media Cache & Memory Efficiency**: Coil image disk/memory caching + bounded stream URL expiry cache (`expire=` timestamp validation).

---

## Tech Stack & Project Structure

```text
vibenova/
├── lib/                          # Windows Desktop (Flutter + Riverpod + Drift + mpv_audio_kit)
│   ├── app/                      # Theme, GoRouter, Glass widgets, ScrollBehavior
│   ├── core/                     # Drift SQLite DB, AppSettings, Models, Providers
│   ├── features/                 # Home, Explore, Search, Library, Ranks, Player, Sound FX, Settings
│   └── services/                 # InnerTube, StreamResolver, DSP, Lyrics, DailyMix, VibeJam, VeloGrab
├── vibenova_android/             # Android Mobile (Native Kotlin + Jetpack Compose + Media3)
│   └── app/src/main/java/com/vibenova/app/
│       ├── data/                 # InnerTubeClient, LyricsRepository, LocalLibraryStore, VibeJamManager, NfcShareManager
│       ├── player/               # VibeNovaPlaybackService, PlayerManager, VibeNovaAudioProcessor (8D/DSP)
│       └── ui/                   # VibeNovaScreens, NowPlayingOverlay, SongSearchOverlay, SoundEffectsSheet, ConnectAndJamSheets
├── windows/installer/            # Inno Setup 6 script (vibenova_setup.iss)
├── docs/mockups/                 # Framed Desktop & Mobile device mockups
└── test/                         # 44 Flutter unit & widget tests
```

---

## Installation & Building from Source

### Pre-Built Releases
Download the latest binaries from the [Releases](https://github.com/TharushaAkash/vibenova/releases) page:
- **Windows Installer**: `VibeNova-Setup-1.0.0.exe` (recommended — installs with Start Menu & optional Desktop shortcut)
- **Android APK**: `app-release.apk` (Android 8.0+ / API 26+)

### Clone the Repository
```bash
git clone https://github.com/TharushaAkash/vibenova.git
cd vibenova
```

### Build Windows Desktop & Setup Installer
> Requires **Flutter 3.27+**, **Visual Studio 2022 (Desktop C++ workload)**, and **Inno Setup 6** (for the installer).

```powershell
flutter pub get
flutter test
flutter build windows --release

# Compile single-file Windows installer (optional)
ISCC.exe windows\installer\vibenova_setup.iss
# Output: build\windows\installer\VibeNova-Setup-1.0.0.exe
```

### Build Android Native APK
> Requires **JDK 17+** (or Android Studio JBR) and **Android SDK (API 35)**.

1. Create `vibenova_android/local.properties` (git-ignored):
   ```properties
   sdk.dir=C\:\\Users\\<YourUser>\\AppData\\Local\\Android\\Sdk
   gemini.api.key=YOUR_GEMINI_API_KEY
   ```
2. Run unit tests & build the release APK:
   ```powershell
   cd vibenova_android
   .\gradlew.bat testDebugUnitTest assembleRelease
   # Output: vibenova_android\app\build\outputs\apk\release\app-release.apk
   ```

---

## Contributing & Support

Found a bug or have a feature idea? Open an issue or pull request at [github.com/TharushaAkash/vibenova](https://github.com/TharushaAkash/vibenova).

<div align="center">
  <sub>Built with love for ad-free, high-fidelity music across Android & Windows.</sub>
</div>
