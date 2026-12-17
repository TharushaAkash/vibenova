package com.vibenova.app.data

import androidx.compose.runtime.Immutable

enum class AudioQualityTier(val label: String, val targetBitrateBps: Int) {
    HIGH("High", 384_000),
    MEDIUM("Medium", 160_000),
    LOW("Low", 64_000),
}

enum class LyricsLanguage(
    val label: String,
    val code: String,
    val inputToolCode: String?,
) {
    OFF("Off", "off", null),
    ENGLISH("English", "en", null),
    SINHALA("Sinhala", "si", "si-t-i0-und"),
    TAMIL("Tamil", "ta", "ta-t-i0-und"),
    HINDI("Hindi", "hi", "hi-t-i0-und"),
    SPANISH("Spanish", "es", null),
    FRENCH("French", "fr", null),
    GERMAN("German", "de", null),
    JAPANESE("Japanese", "ja", "ja-t-i0-und"),
    KOREAN("Korean", "ko", null),
    PORTUGUESE("Portuguese", "pt", null),
    RUSSIAN("Russian", "ru", "ru-t-i0-und"),
    ARABIC("Arabic", "ar", "ar-t-i0-und"),
    CHINESE("Chinese", "zh-CN", "zh-t-i0-pinyin"),
}

enum class SearchFilter(val label: String, val params: String?) {
    ALL("All", null),
    SONGS("Songs", "EgWKAQIIAWoKEAkQBRAKEAMQBA=="),
    VIDEOS("Videos", "EgWKAQIQAWoKEAkQBRAKEAMQBA=="),
    ARTISTS("Artists", "EgWKAQIgAWoKEAkQBRAKEAMQBA=="),
    ALBUMS("Albums", "EgWKAQIYAWoKEAkQBRAKEAMQBA=="),
    PLAYLISTS("Playlists", "EgeKAQQoAEABagoQAxAEEAkQBRAK"),
}

enum class ShelfItemKind { TRACK, PLAYLIST, ALBUM, ARTIST }

@Immutable
data class FollowedArtist(
    val browseId: String,
    val name: String,
    val thumbnailUrl: String? = null,
    val subtitle: String = "Artist",
) {
    val highResThumbUrl: String?
        get() = upgradeCoverUrl(thumbnailUrl)
}

@Immutable
data class SearchSection(
    val title: String,
    val items: List<ShelfItem>,
)

@Immutable
data class SearchResultsPage(
    val topResult: ShelfItem? = null,
    val sections: List<SearchSection> = emptyList(),
    val flatItems: List<ShelfItem> = emptyList(),
)

@Immutable
data class MusicTrack(
    val id: String,
    val videoId: String,
    val title: String,
    val artist: String,
    val durationMs: Long = 0L,
    val thumbnailUrl: String? = null,
    val isLiked: Boolean = false,
) {
    val highResThumbUrl: String?
        get() = upgradeCoverUrl(thumbnailUrl)
}

@Immutable
data class ShelfItem(
    val title: String,
    val subtitle: String,
    val thumbnailUrl: String? = null,
    val kind: ShelfItemKind,
    val track: MusicTrack? = null,
    val browseId: String? = null,
) {
    val highResThumbUrl: String?
        get() = upgradeCoverUrl(thumbnailUrl)
}

@Immutable
data class HomeShelf(
    val title: String,
    val strapline: String? = null,
    val items: List<ShelfItem>,
    val isTrackList: Boolean = false,
)

@Immutable
data class HomeFeedPage(
    val shelves: List<HomeShelf>,
    val continuation: String? = null,
)

@Immutable
data class CollectionDetail(
    val browseId: String,
    val title: String,
    val subtitle: String,
    val thumbnailUrl: String? = null,
    val tracks: List<MusicTrack> = emptyList(),
    val isArtist: Boolean = false,
    val albums: List<ShelfItem> = emptyList(),
    val artistShelves: List<HomeShelf> = emptyList(),
    val aboutText: String? = null,
    val monthlyAudience: String? = null,
) {
    val highResThumbUrl: String?
        get() = upgradeCoverUrl(thumbnailUrl)
}

@Immutable
data class ExploreCategoryTile(
    val title: String,
    val browseId: String,
    val params: String? = null,
)

@Immutable
data class MoodsAndGenresData(
    val moods: List<ExploreCategoryTile> = emptyList(),
    val genres: List<ExploreCategoryTile> = emptyList(),
)

@Immutable
data class DailyMixCard(
    val id: String,
    val title: String,
    val subtitle: String,
    val tracks: List<MusicTrack>,
    val accentHex: Long,
)

@Immutable
data class ResolvedStream(
    val videoId: String,
    val url: String,
    val mimeType: String,
    val bitrateBps: Int,
    val sampleRateHz: Int?,
    val durationMs: Long,
    val expiresAtEpochSec: Long?,
    val clientUsed: String,
    val userAgent: String,
) {
    val codecLabel: String
        get() = when {
            mimeType.contains("opus", ignoreCase = true) ||
                mimeType.contains("webm", ignoreCase = true) -> "OPUS"
            mimeType.contains("mp4", ignoreCase = true) ||
                mimeType.contains("aac", ignoreCase = true) -> "AAC"
            else -> "AUDIO"
        }

    val qualityBadge: String
        get() {
            val kbps = (bitrateBps / 1000).coerceAtLeast(64)
            val khz = ((sampleRateHz ?: 48000) / 1000)
            return "$codecLabel · $kbps kbps · $khz kHz"
        }

    fun isNearExpiry(nowEpochSec: Long = System.currentTimeMillis() / 1000L): Boolean {
        val exp = expiresAtEpochSec ?: return false
        return nowEpochSec >= (exp - 600L)
    }
}

@Immutable
data class LyricLine(
    val startMs: Long,
    val text: String,
)

@Immutable
data class LyricsResult(
    val lines: List<LyricLine>,
    val isSynced: Boolean,
    val source: String,
) {
    val isEmpty: Boolean get() = lines.isEmpty()
}

@Immutable
data class AppUpdateInfo(
    val latestVersion: String,
    val releaseUrl: String,
    val notes: String = "",
)

/**
 * Upgrades all YouTube Music / Google thumbnail URLs (`=w60-h60`, `=s120`,
 * `hqdefault.jpg?sqp=...`, `vi_webp/...`) into razor-sharp HD artwork!
 */
fun upgradeCoverUrl(rawUrl: String?): String? {
    if (rawUrl.isNullOrBlank()) return null
    val url = if (rawUrl.startsWith("//")) "https:$rawUrl" else rawUrl
    if (url.contains("lh3.googleusercontent.com") ||
        url.contains("yt3.ggpht.com") ||
        url.contains("yt3.googleusercontent.com")
    ) {
        if (Regex("=w\\d+-h\\d+").containsMatchIn(url)) {
            return url.replace(Regex("=w\\d+-h\\d+[^&\\s]*"), "=w1200-h1200-l95-rj")
        }
        if (Regex("=s\\d+").containsMatchIn(url)) {
            return url.replace(Regex("=s\\d+[^&\\s]*"), "=s1200-c-k-c0x00ffffff-no-rj")
        }
        return if (url.contains("=")) url else "$url=w1200-h1200-l95-rj"
    }
    val ytMatch = Regex("https?://i\\d*\\.ytimg\\.com/vi(?:_webp)?/([a-zA-Z0-9_-]{11})/").find(url)
    if (ytMatch != null) {
        val vid = ytMatch.groupValues[1]
        return "https://i.ytimg.com/vi/$vid/maxresdefault.jpg"
    }
    return url
}

/**
 * Fallback HD URL for YouTube thumbnails when `maxresdefault.jpg` returns 404
 * (older uploads only have `sddefault.jpg` or `hqdefault.jpg`).
 */
fun fallbackCoverUrl(rawUrl: String?): String? {
    if (rawUrl.isNullOrBlank()) return null
    val ytMatch = Regex("https?://i\\d*\\.ytimg\\.com/vi(?:_webp)?/([a-zA-Z0-9_-]{11})/").find(rawUrl)
    if (ytMatch != null) {
        val vid = ytMatch.groupValues[1]
        return when {
            rawUrl.contains("maxresdefault") -> "https://i.ytimg.com/vi/$vid/sddefault.jpg"
            rawUrl.contains("sddefault") -> "https://i.ytimg.com/vi/$vid/hqdefault.jpg"
            else -> null
        }
    }
    return null
}

fun formatDuration(ms: Long): String {
    val totalSec = (ms / 1000L).coerceAtLeast(0L)
    val mins = totalSec / 60L
    val secs = totalSec % 60L
    return "$mins:${secs.toString().padStart(2, '0')}"
}
