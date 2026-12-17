package com.vibenova.app.data

import android.content.Context
import androidx.compose.ui.graphics.Color
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json

enum class AccentSwatch(val label: String, val color: Color) {
    CORAL("Coral", Color(0xFFFF6B4A)),
    VIOLET("Violet", Color(0xFF9C7CFF)),
    CYAN("Cyan", Color(0xFF2ED8C3)),
    EMERALD("Emerald", Color(0xFF34D399)),
    ROSE("Rose", Color(0xFFFF4E78)),
    AMBER("Amber", Color(0xFFF7B93E)),
    ICE("Ice", Color(0xFF4EA8FF)),
}

enum class CoverStyle(val label: String, val subtitle: String) {
    FULL("Full", "Full bleed + bass beat vibration"),
    CARD("Card", "Framed card + bass beat vibration"),
    VINYL("Vinyl", "Spinning vinyl + bass beat vibration"),
}

enum class LiteModePref(val label: String) {
    AUTO("Auto"),
    OFF("Off"),
    ON("On"),
}

enum class MusicVideoMode(val label: String) {
    ALWAYS("Always"),
    ON_WIFI("On Wi-Fi"),
    OFF("Off"),
}

enum class LyricsSourcePref(val label: String) {
    AUTO("Auto (all sources)"),
    BETTER_LYRICS("Better Lyrics"),
    LYRICS_PLUS("LyricsPlus"),
    SIMP_MUSIC("SimpMusic"),
    LRCLIB("LRCLIB"),
    KUGOU("KuGou"),
    YOUTUBE_MUSIC("YouTube Music"),
    GEMINI_AI("Gemini AI"),
}

enum class LyricsVisualStyle(val label: String, val subtitle: String) {
    BLUR_FOCUS("Blur focus", "Fluid scrolling lyrics with soft blur focus"),
    GLOW_BAR("Glow bar", "Accent side indicator bar"),
}

@Serializable
private data class StoredTrack(
    val id: String,
    val videoId: String,
    val title: String,
    val artist: String,
    val durationMs: Long = 0L,
    val thumbnailUrl: String? = null,
) {
    fun toModel(liked: Boolean = false) = MusicTrack(
        id = id,
        videoId = videoId,
        title = title,
        artist = artist,
        durationMs = durationMs,
        thumbnailUrl = thumbnailUrl,
        isLiked = liked,
    )

    companion object {
        fun from(t: MusicTrack) = StoredTrack(t.id, t.videoId, t.title, t.artist, t.durationMs, t.thumbnailUrl)
    }
}

@Serializable
private data class StoredPlaylist(
    val id: String,
    val name: String,
    val tracks: List<StoredTrack> = emptyList(),
)

@Serializable
private data class StoredArtist(
    val browseId: String,
    val name: String,
    val thumbnailUrl: String? = null,
    val subtitle: String = "Artist",
) {
    fun toModel() = FollowedArtist(browseId, name, thumbnailUrl, subtitle)
    companion object {
        fun from(a: FollowedArtist) = StoredArtist(a.browseId, a.name, a.thumbnailUrl, a.subtitle)
    }
}

@Serializable
private data class StoredLibrarySnapshot(
    val likedTracks: List<StoredTrack> = emptyList(),
    val recentTracks: List<StoredTrack> = emptyList(),
    val playlists: List<StoredPlaylist> = emptyList(),
    val followedArtists: List<StoredArtist> = emptyList(),
    val searchHistory: List<String> = emptyList(),
    val totalListeningMs: Long = 0L,
    val totalPlays: Int = 0,
    val artistPlayCounts: Map<String, Int> = emptyMap(),
    val trackPlayCounts: Map<String, Int> = emptyMap(),
    val shelfInteractionCounts: Map<String, Int> = emptyMap(),
    val accentName: String = AccentSwatch.CORAL.name,
    val coverStyleName: String = CoverStyle.FULL.name,
    val coverMovesWithBass: Boolean = true,
    val movingCovers: Boolean = true,
    val colorsFromCover: Boolean = true,
    val autoUpdate: Boolean = true,
    val wifiQualityName: String = AudioQualityTier.HIGH.name,
    val mobileQualityName: String = AudioQualityTier.MEDIUM.name,
    val musicVideoModeName: String = MusicVideoMode.ON_WIFI.name,
    val liteModePrefName: String = LiteModePref.AUTO.name,
    val lyricsSourceName: String = LyricsSourcePref.AUTO.name,
    val lyricsStyleName: String = LyricsVisualStyle.BLUR_FOCUS.name,
    val translateLyrics: Boolean = false,
    val translateLanguageName: String = LyricsLanguage.SINHALA.name,
    val pronounceLyrics: Boolean = false,
    val pronounceLanguageName: String = LyricsLanguage.SINHALA.name,
    val romaniseLyrics: Boolean = false,
)

data class UserPlaylist(
    val id: String,
    val name: String,
    val tracks: List<MusicTrack>,
)

data class LibraryAndSettingsState(
    val likedTracks: List<MusicTrack> = emptyList(),
    val recentTracks: List<MusicTrack> = emptyList(),
    val playlists: List<UserPlaylist> = emptyList(),
    val followedArtists: List<FollowedArtist> = emptyList(),
    val searchHistory: List<String> = emptyList(),
    val totalListeningMinutes: Int = 0,
    val totalPlays: Int = 0,
    val topArtists: List<Pair<String, Int>> = emptyList(),
    val topTracks: List<Pair<MusicTrack, Int>> = emptyList(),
    val shelfInteractionCounts: Map<String, Int> = emptyMap(),
    val accent: AccentSwatch = AccentSwatch.CORAL,
    val coverStyle: CoverStyle = CoverStyle.FULL,
    val coverMovesWithBass: Boolean = true,
    val movingCovers: Boolean = true,
    val colorsFromCover: Boolean = true,
    val autoUpdate: Boolean = true,
    val wifiQuality: AudioQualityTier = AudioQualityTier.HIGH,
    val mobileQuality: AudioQualityTier = AudioQualityTier.MEDIUM,
    val musicVideoMode: MusicVideoMode = MusicVideoMode.ON_WIFI,
    val liteModePref: LiteModePref = LiteModePref.AUTO,
    val lyricsSource: LyricsSourcePref = LyricsSourcePref.AUTO,
    val lyricsStyle: LyricsVisualStyle = LyricsVisualStyle.BLUR_FOCUS,
    val translateLyrics: Boolean = false,
    val translateLanguage: LyricsLanguage = LyricsLanguage.SINHALA,
    val pronounceLyrics: Boolean = false,
    val pronounceLanguage: LyricsLanguage = LyricsLanguage.SINHALA,
    val romaniseLyrics: Boolean = false,
) {
    val quality: AudioQualityTier get() = wifiQuality
    val effectiveLiteMode: Boolean get() = liteModePref == LiteModePref.ON
    fun isLiked(videoId: String): Boolean = likedTracks.any { it.videoId == videoId }
    fun isFollowing(browseId: String): Boolean = followedArtists.any { it.browseId == browseId }
}

class LocalLibraryStore(context: Context) {
    private val prefs = context.getSharedPreferences("vibenova_local_store", Context.MODE_PRIVATE)
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

    private var snapshot: StoredLibrarySnapshot = loadSnapshot()
    private val _state = MutableStateFlow(toUiState(snapshot))
    val state: StateFlow<LibraryAndSettingsState> = _state.asStateFlow()

    private fun loadSnapshot(): StoredLibrarySnapshot {
        val raw = prefs.getString("snapshot_v1", null) ?: return StoredLibrarySnapshot()
        return runCatching { json.decodeFromString<StoredLibrarySnapshot>(raw) }
            .getOrDefault(StoredLibrarySnapshot())
    }

    private fun commit(transform: (StoredLibrarySnapshot) -> StoredLibrarySnapshot) {
        snapshot = transform(snapshot)
        _state.value = toUiState(snapshot)
        runCatching {
            prefs.edit().putString("snapshot_v1", json.encodeToString(snapshot)).apply()
        }
    }

    private fun toUiState(s: StoredLibrarySnapshot): LibraryAndSettingsState {
        val likedIds = s.likedTracks.map { it.videoId }.toSet()
        val trackLookup = (s.recentTracks + s.likedTracks).associateBy { it.videoId }
        val topArtists = s.artistPlayCounts.entries
            .sortedByDescending { it.value }
            .take(10)
            .map { it.key to it.value }
        val topTracks = s.trackPlayCounts.entries
            .sortedByDescending { it.value }
            .mapNotNull { (vid, count) ->
                trackLookup[vid]?.toModel(vid in likedIds)?.let { it to count }
            }
            .take(15)

        return LibraryAndSettingsState(
            likedTracks = s.likedTracks.map { it.toModel(liked = true) },
            recentTracks = s.recentTracks.map { it.toModel(liked = it.videoId in likedIds) },
            playlists = s.playlists.map { p ->
                UserPlaylist(
                    id = p.id,
                    name = p.name,
                    tracks = p.tracks.map { it.toModel(liked = it.videoId in likedIds) },
                )
            },
            followedArtists = s.followedArtists.map { it.toModel() },
            searchHistory = s.searchHistory,
            totalListeningMinutes = (s.totalListeningMs / 60_000L).toInt(),
            totalPlays = s.totalPlays,
            topArtists = topArtists,
            topTracks = topTracks,
            shelfInteractionCounts = s.shelfInteractionCounts,
            accent = AccentSwatch.entries.firstOrNull { it.name == s.accentName } ?: AccentSwatch.CORAL,
            coverStyle = CoverStyle.entries.firstOrNull { it.name == s.coverStyleName } ?: CoverStyle.FULL,
            coverMovesWithBass = s.coverMovesWithBass,
            movingCovers = s.movingCovers,
            colorsFromCover = s.colorsFromCover,
            autoUpdate = s.autoUpdate,
            wifiQuality = AudioQualityTier.entries.firstOrNull { it.name == s.wifiQualityName } ?: AudioQualityTier.HIGH,
            mobileQuality = AudioQualityTier.entries.firstOrNull { it.name == s.mobileQualityName } ?: AudioQualityTier.MEDIUM,
            musicVideoMode = MusicVideoMode.entries.firstOrNull { it.name == s.musicVideoModeName } ?: MusicVideoMode.ON_WIFI,
            liteModePref = LiteModePref.entries.firstOrNull { it.name == s.liteModePrefName } ?: LiteModePref.AUTO,
            lyricsSource = LyricsSourcePref.entries.firstOrNull { it.name == s.lyricsSourceName } ?: LyricsSourcePref.AUTO,
            lyricsStyle = LyricsVisualStyle.entries.firstOrNull { it.name == s.lyricsStyleName } ?: LyricsVisualStyle.BLUR_FOCUS,
            translateLyrics = s.translateLyrics,
            translateLanguage = LyricsLanguage.entries.firstOrNull { it.name == s.translateLanguageName } ?: LyricsLanguage.SINHALA,
            pronounceLyrics = s.pronounceLyrics,
            pronounceLanguage = LyricsLanguage.entries.firstOrNull { it.name == s.pronounceLanguageName } ?: LyricsLanguage.SINHALA,
            romaniseLyrics = s.romaniseLyrics,
        )
    }

    fun toggleLike(track: MusicTrack) {
        commit { s ->
            val exists = s.likedTracks.any { it.videoId == track.videoId }
            val updated = if (exists) {
                s.likedTracks.filterNot { it.videoId == track.videoId }
            } else {
                listOf(StoredTrack.from(track)) + s.likedTracks
            }
            s.copy(likedTracks = updated)
        }
    }

    fun recordPlay(track: MusicTrack) {
        commit { s ->
            val recent = (listOf(StoredTrack.from(track)) + s.recentTracks.filterNot { it.videoId == track.videoId })
                .take(50)
            val artistKey = track.artist.split(",", "&", "•").firstOrNull()?.trim().orEmpty()
                .ifEmpty { track.artist }
            val artists = s.artistPlayCounts.toMutableMap()
            artists[artistKey] = (artists[artistKey] ?: 0) + 1
            val tracks = s.trackPlayCounts.toMutableMap()
            tracks[track.videoId] = (tracks[track.videoId] ?: 0) + 1
            val addMs = track.durationMs.takeIf { it in 10_000L..900_000L } ?: 180_000L
            s.copy(
                recentTracks = recent,
                totalPlays = s.totalPlays + 1,
                totalListeningMs = s.totalListeningMs + addMs,
                artistPlayCounts = artists,
                trackPlayCounts = tracks,
            )
        }
    }

    fun createPlaylist(name: String, initialTracks: List<MusicTrack> = emptyList()) {
        val clean = name.trim()
        if (clean.isEmpty()) return
        commit { s ->
            val id = "pl_${System.currentTimeMillis()}"
            val newPl = StoredPlaylist(id = id, name = clean, tracks = initialTracks.map { StoredTrack.from(it) })
            s.copy(playlists = listOf(newPl) + s.playlists)
        }
    }

    fun addTrackToPlaylist(playlistId: String, track: MusicTrack) {
        commit { s ->
            s.copy(
                playlists = s.playlists.map { pl ->
                    if (pl.id == playlistId) pl.copy(tracks = pl.tracks + StoredTrack.from(track)) else pl
                },
            )
        }
    }

    fun deletePlaylist(playlistId: String) {
        commit { s -> s.copy(playlists = s.playlists.filterNot { it.id == playlistId }) }
    }

    fun setAccent(swatch: AccentSwatch) = commit { it.copy(accentName = swatch.name) }
    fun setCoverStyle(style: CoverStyle) = commit { it.copy(coverStyleName = style.name) }
    fun setCoverMovesWithBass(enabled: Boolean) = commit { it.copy(coverMovesWithBass = enabled) }
    fun setMovingCovers(enabled: Boolean) = commit { it.copy(movingCovers = enabled) }
    fun setColorsFromCover(enabled: Boolean) = commit { it.copy(colorsFromCover = enabled) }
    fun setAutoUpdate(enabled: Boolean) = commit { it.copy(autoUpdate = enabled) }
    fun setWifiQuality(tier: AudioQualityTier) = commit { it.copy(wifiQualityName = tier.name) }
    fun setMobileQuality(tier: AudioQualityTier) = commit { it.copy(mobileQualityName = tier.name) }
    fun setQuality(tier: AudioQualityTier) = setWifiQuality(tier)
    fun setMusicVideoMode(mode: MusicVideoMode) = commit { it.copy(musicVideoModeName = mode.name) }
    fun setLiteModePref(pref: LiteModePref) = commit { it.copy(liteModePrefName = pref.name) }
    fun toggleFollowArtist(artist: FollowedArtist) {
        commit { s ->
            val exists = s.followedArtists.any { it.browseId == artist.browseId }
            val updated = if (exists) {
                s.followedArtists.filterNot { it.browseId == artist.browseId }
            } else {
                listOf(StoredArtist.from(artist)) + s.followedArtists
            }
            s.copy(followedArtists = updated)
        }
    }

    fun addSearchHistory(query: String) {
        val clean = query.trim()
        if (clean.isEmpty()) return
        commit { s ->
            val next = (listOf(clean) + s.searchHistory.filterNot { it.equals(clean, ignoreCase = true) }).take(12)
            s.copy(searchHistory = next)
        }
    }

    fun removeSearchHistory(query: String) {
        commit { s -> s.copy(searchHistory = s.searchHistory.filterNot { it == query }) }
    }

    fun clearSearchHistory() {
        commit { s -> s.copy(searchHistory = emptyList()) }
    }

    fun recordShelfInteraction(shelfTitle: String) {
        val key = shelfTitle.trim()
        if (key.isEmpty()) return
        commit { s ->
            val next = s.shelfInteractionCounts.toMutableMap()
            next[key] = (next[key] ?: 0) + 1
            s.copy(shelfInteractionCounts = next)
        }
    }

    fun setLyricsSource(source: LyricsSourcePref) = commit { it.copy(lyricsSourceName = source.name) }
    fun setLyricsStyle(style: LyricsVisualStyle) = commit { it.copy(lyricsStyleName = style.name) }
    fun setTranslateLyrics(enabled: Boolean) = commit { it.copy(translateLyrics = enabled) }
    fun setTranslateLanguage(lang: LyricsLanguage) = commit {
        it.copy(
            translateLanguageName = lang.name,
            translateLyrics = lang != LyricsLanguage.OFF,
        )
    }
    fun setPronounceLyrics(enabled: Boolean) = commit { it.copy(pronounceLyrics = enabled) }
    fun setPronounceLanguage(lang: LyricsLanguage) = commit {
        it.copy(
            pronounceLanguageName = lang.name,
            pronounceLyrics = lang != LyricsLanguage.OFF,
        )
    }
    fun setRomaniseLyrics(enabled: Boolean) = commit { it.copy(romaniseLyrics = enabled) }
}
