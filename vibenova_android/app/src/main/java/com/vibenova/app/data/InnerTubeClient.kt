package com.vibenova.app.data

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit

/**
 * Complete native Kotlin YouTube Music InnerTube client (1:1 parity with
 * Flutter `InnerTubeClient` & `InnerTubeParsers`):
 * - Home feed with infinite scroll (`continuation`) & ALL shelf item types
 *   (Songs, Playlists, Albums, Artists)
 * - Explore feed, Moods & Moments, Genres, Category Browse (`page.jpg`),
 *   Playlist/Album/Artist Collection detail (`playlist.jpg`)
 * - Search returning rich Songs, Playlists, Albums, Artists
 * - Full-song audio stream resolution (`VISIONOS -> ANDROID_VR -> IOS -> TV`)
 *   with HTTP 206 reachability verification & dynamic User-Agent matching.
 */
class InnerTubeClient(
    val okHttp: OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(20, TimeUnit.SECONDS)
        .followRedirects(true)
        .build(),
) {
    private val json = Json { ignoreUnknownKeys = true; isLenient = true }
    private val jsonMediaType = "application/json; charset=utf-8".toMediaType()
    private val streamCache = ConcurrentHashMap<String, ResolvedStream>()

    @Volatile
    private var visitorData: String? = null

    @Volatile
    var activeStreamUserAgent: String =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

    private data class PlayerClientSpec(
        val name: String,
        val clientName: String,
        val clientVersion: String,
        val userAgent: String,
        val endpoint: String = "https://www.youtube.com/youtubei/v1/player?prettyPrint=false",
        val deviceMake: String? = null,
        val deviceModel: String? = null,
        val osName: String? = null,
        val osVersion: String? = null,
        val androidSdkVersion: Int? = null,
    )

    private val playerClients = listOf(
        PlayerClientSpec(
            name = "ANDROID_VR",
            clientName = "ANDROID_VR",
            clientVersion = "1.65.10",
            userAgent = "com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip",
            deviceMake = "Oculus",
            deviceModel = "Quest 3",
            osName = "Android",
            osVersion = "12L",
            androidSdkVersion = 32,
        ),
        PlayerClientSpec(
            name = "VISIONOS",
            clientName = "VISIONOS",
            clientVersion = "0.1",
            userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
            deviceMake = "Apple",
            deviceModel = "RealityDevice14,1",
            osName = "visionOS",
            osVersion = "1.3.21O771",
        ),
        PlayerClientSpec(
            name = "IOS",
            clientName = "IOS",
            clientVersion = "20.14.2",
            userAgent = "com.google.ios.youtube/20.14.2 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)",
            deviceMake = "Apple",
            deviceModel = "iPhone16,2",
            osName = "iPhone",
            osVersion = "18.3.2.22D82",
        ),
        PlayerClientSpec(
            name = "ANDROID_MUSIC",
            clientName = "ANDROID_MUSIC",
            clientVersion = "8.05.51",
            userAgent = "com.google.android.apps.youtube.music/8.05.51 (Linux; U; Android 14; Pixel 8 Build/AP1A.240305.019.A1) gzip",
            endpoint = "https://music.youtube.com/youtubei/v1/player?prettyPrint=false",
            deviceMake = "Google",
            deviceModel = "Pixel 8",
            osName = "Android",
            osVersion = "14",
            androidSdkVersion = 34,
        ),
        PlayerClientSpec(
            name = "TV",
            clientName = "TVHTML5_SIMPLY_EMBEDDED_PLAYER",
            clientVersion = "2.0",
            userAgent = "Mozilla/5.0 (ChromiumStylePlatform) Cobalt/Version",
        ),
    )

    private fun ensureVisitorData(): String? {
        visitorData?.let { return it }
        runCatching {
            val req = Request.Builder()
                .url("https://music.youtube.com/youtubei/v1/visitor_id?prettyPrint=false")
                .post("""{"context": ${webRemixContext()}}""".toRequestBody(jsonMediaType))
                .header("Content-Type", "application/json")
                .build()
            okHttp.newCall(req).execute().use { resp ->
                val raw = resp.body?.string() ?: return@use
                val root = json.parseToJsonElement(raw).jsonObject
                visitorData = root["responseContext"]?.jsonObject
                    ?.get("visitorData")?.jsonPrimitive?.contentOrNull
            }
        }
        return visitorData
    }

    suspend fun getHomeFeedPage(continuation: String? = null): HomeFeedPage = withContext(Dispatchers.IO) {
        ensureVisitorData()
        val body = if (!continuation.isNullOrBlank()) {
            """{"context": ${webRemixContext()}, "continuation": "$continuation"}"""
        } else {
            """{"context": ${webRemixContext()}, "browseId": "FEmusic_home"}"""
        }
        val root = postMusicJson("browse", body) ?: return@withContext HomeFeedPage(emptyList(), null)
        HomeFeedPage(
            shelves = parseAllShelves(root),
            continuation = parseContinuationToken(root),
        )
    }

    suspend fun getExploreFeed(): List<HomeShelf> = withContext(Dispatchers.IO) {
        ensureVisitorData()
        val body = """{"context": ${webRemixContext()}, "browseId": "FEmusic_explore"}"""
        val root = postMusicJson("browse", body) ?: return@withContext emptyList()
        parseAllShelves(root)
    }

    /**
     * Supplements anonymous `FEmusic_home` with signature YouTube Music Home shelves
     * (`Quick picks`, `Trending songs for you`, `Forgotten favourites`, `Long listens`,
     * `From the community`, `Covers and remixes`, `This year in music`) whenever
     * they are not already present in the feed!
     */
    suspend fun getSupplementalHomeShelves(
        existingTitles: Set<String>,
        recentTracks: List<MusicTrack>,
        likedTracks: List<MusicTrack>,
    ): List<HomeShelf> = withContext(Dispatchers.IO) {
        val out = mutableListOf<HomeShelf>()
        val lowerExisting = existingTitles.map { it.lowercase() }
        fun missing(keyword: String): Boolean = lowerExisting.none { it.contains(keyword) }

        val exploreShelves = runCatching { getExploreFeed() }.getOrDefault(emptyList())
        val exploreTracks = exploreShelves.flatMap { s -> s.items.filter { it.kind == ShelfItemKind.TRACK } }
            .distinctBy { it.track?.videoId }

        if (missing("quick picks") && exploreTracks.isNotEmpty()) {
            out.add(
                HomeShelf(
                    title = "Quick picks",
                    strapline = "START RADIO FROM A SONG",
                    items = exploreTracks.take(16),
                    isTrackList = true,
                ),
            )
        }

        if (missing("trending")) {
            val trending = runCatching { searchStructured("top trending songs 2026", SearchFilter.SONGS).flatItems }
                .getOrDefault(emptyList())
                .ifEmpty { exploreTracks.drop(4).take(12) }
            if (trending.isNotEmpty()) {
                out.add(
                    HomeShelf(
                        title = "Trending songs for you",
                        strapline = "CHARTS & RISING",
                        items = trending.take(12),
                        isTrackList = true,
                    ),
                )
            }
        }

        if (missing("forgotten")) {
            val localOld = (likedTracks.drop(3) + recentTracks.drop(5)).distinctBy { it.videoId }.take(12)
            val items = if (localOld.size >= 4) {
                localOld.map { ShelfItem(it.title, it.artist, it.thumbnailUrl, ShelfItemKind.TRACK, track = it) }
            } else {
                runCatching { searchStructured("greatest throwback hits classics", SearchFilter.SONGS).flatItems }
                    .getOrDefault(emptyList())
                    .take(12)
            }
            if (items.isNotEmpty()) {
                out.add(
                    HomeShelf(
                        title = "Forgotten favourites",
                        strapline = "THROWBACKS & CLASSICS",
                        items = items,
                        isTrackList = false,
                    ),
                )
            }
        }

        if (missing("long listens")) {
            val longListens = runCatching { searchStructured("full album mix dj set", SearchFilter.PLAYLISTS).flatItems }
                .getOrDefault(emptyList())
                .take(10)
            if (longListens.isNotEmpty()) {
                out.add(
                    HomeShelf(
                        title = "Long listens",
                        strapline = "SESSIONS & MIXES",
                        items = longListens,
                        isTrackList = false,
                    ),
                )
            }
        }

        if (missing("community")) {
            val community = runCatching { searchStructured("best community playlist hits", SearchFilter.PLAYLISTS).flatItems }
                .getOrDefault(emptyList())
                .take(10)
            if (community.isNotEmpty()) {
                out.add(
                    HomeShelf(
                        title = "From the community",
                        strapline = "CURATED PLAYLISTS",
                        items = community,
                        isTrackList = false,
                    ),
                )
            }
        }

        if (missing("covers") && missing("remix")) {
            val remixes = runCatching { searchStructured("acoustic covers and remixes", SearchFilter.SONGS).flatItems }
                .getOrDefault(emptyList())
                .take(12)
            if (remixes.isNotEmpty()) {
                out.add(
                    HomeShelf(
                        title = "Covers and remixes",
                        strapline = "FRESH TAKES",
                        items = remixes,
                        isTrackList = false,
                    ),
                )
            }
        }

        if (missing("this year")) {
            val yearHits = runCatching { searchStructured("best hits of the year playlist", SearchFilter.PLAYLISTS).flatItems }
                .getOrDefault(emptyList())
                .take(10)
            if (yearHits.isNotEmpty()) {
                out.add(
                    HomeShelf(
                        title = "This year in music",
                        strapline = "YEAR IN REVIEW",
                        items = yearHits,
                        isTrackList = false,
                    ),
                )
            }
        }

        out
    }

    suspend fun getMoodsAndGenres(): MoodsAndGenresData = withContext(Dispatchers.IO) {
        ensureVisitorData()
        val body = """{"context": ${webRemixContext()}, "browseId": "FEmusic_moods_and_genres"}"""
        val root = postMusicJson("browse", body) ?: return@withContext MoodsAndGenresData()
        val moods = mutableListOf<ExploreCategoryTile>()
        val genres = mutableListOf<ExploreCategoryTile>()

        var gridIndex = 0
        walkJson(root) { obj ->
            val grid = obj["gridRenderer"]?.jsonObject ?: return@walkJson
            val headerTitle = extractText(
                grid["header"]?.jsonObject?.get("gridHeaderRenderer")?.jsonObject?.get("title"),
            )
            val items = grid["items"]?.jsonArray ?: return@walkJson
            val target = if (headerTitle.contains("Genre", ignoreCase = true) || gridIndex > 0) genres else moods
            gridIndex++
            for (item in items) {
                val btn = (item as? JsonObject)?.get("musicNavigationButtonRenderer")?.jsonObject ?: continue
                val title = extractText(btn["buttonText"]).trim()
                val ep = btn["clickCommand"]?.jsonObject?.get("browseEndpoint")?.jsonObject ?: continue
                val browseId = ep["browseId"]?.jsonPrimitive?.contentOrNull ?: continue
                val params = ep["params"]?.jsonPrimitive?.contentOrNull
                if (title.isNotEmpty()) {
                    target.add(ExploreCategoryTile(title = title, browseId = browseId, params = params))
                }
            }
        }
        MoodsAndGenresData(
            moods = moods.distinctBy { "${it.browseId}_${it.params}_${it.title}" },
            genres = genres.distinctBy { "${it.browseId}_${it.params}_${it.title}" },
        )
    }

    suspend fun browseCategoryShelves(
        browseId: String,
        params: String? = null,
    ): List<HomeShelf> = withContext(Dispatchers.IO) {
        ensureVisitorData()
        val paramsField = if (!params.isNullOrBlank()) """, "params": "$params"""" else ""
        val body = """{"context": ${webRemixContext()}, "browseId": "$browseId"$paramsField}"""
        val root = postMusicJson("browse", body) ?: return@withContext emptyList()
        val shelves = parseAllShelves(root).toMutableList()
        if (shelves.isEmpty()) {
            val flat = mutableListOf<ShelfItem>()
            walkJson(root) { obj ->
                obj["musicTwoRowItemRenderer"]?.jsonObject?.let { parseTwoRowShelfItem(it)?.let(flat::add) }
                obj["musicResponsiveListItemRenderer"]?.jsonObject?.let { parseResponsiveShelfItem(it)?.let(flat::add) }
            }
            if (flat.isNotEmpty()) {
                shelves.add(
                    HomeShelf(
                        title = "Featured",
                        items = flat.distinctBy { it.track?.videoId ?: it.browseId ?: it.title },
                        isTrackList = flat.all { it.kind == ShelfItemKind.TRACK },
                    ),
                )
            }
        }
        shelves
    }

    suspend fun getCollectionDetail(
        rawBrowseId: String,
        fallbackTitle: String = "",
        fallbackSubtitle: String = "",
        fallbackThumb: String? = null,
    ): CollectionDetail = withContext(Dispatchers.IO) {
        ensureVisitorData()
        val browseId = if (rawBrowseId.startsWith("PL") || rawBrowseId.startsWith("RDCLAK")) {
            "VL$rawBrowseId"
        } else {
            rawBrowseId
        }
        val body = """{"context": ${webRemixContext()}, "browseId": "$browseId"}"""
        val root = postMusicJson("browse", body)
            ?: return@withContext CollectionDetail(browseId, fallbackTitle, fallbackSubtitle, fallbackThumb)

        var title = fallbackTitle
        var subtitle = fallbackSubtitle
        var thumb = fallbackThumb
        val tracks = mutableListOf<MusicTrack>()
        val albums = mutableListOf<ShelfItem>()
        val isArtist = browseId.startsWith("UC")
        var artistAllSongsBrowseId: String? = null
        var aboutText: String? = null
        var monthlyAudience: String? = null

        walkJson(root) { obj ->
            val hdr = obj["musicResponsiveHeaderRenderer"]?.jsonObject
                ?: obj["musicDetailHeaderRenderer"]?.jsonObject
                ?: obj["musicImmersiveHeaderRenderer"]?.jsonObject
            if (hdr != null) {
                extractText(hdr["title"]).takeIf { it.isNotBlank() }?.let { title = it }
                extractText(hdr["subtitle"]).takeIf { it.isNotBlank() }?.let { subtitle = it }
                if (isArtist && subtitle.isBlank()) {
                    extractText(
                        hdr["subscriptionButton"]?.jsonObject
                            ?.get("subscribeButtonRenderer")?.jsonObject
                            ?.get("subscriberCountText"),
                    ).takeIf { it.isNotBlank() }?.let { subtitle = it }
                }
                if (isArtist && aboutText.isNullOrBlank()) {
                    extractText(hdr["description"]).takeIf { it.isNotBlank() }?.let { aboutText = it }
                }
                extractBestThumb(hdr["thumbnail"])?.let { thumb = it }
            }
            if (isArtist) {
                obj["musicDescriptionShelfRenderer"]?.jsonObject?.let { descShelf ->
                    val desc = extractText(descShelf["description"]).trim()
                    if (desc.isNotBlank() && aboutText.isNullOrBlank()) aboutText = desc
                    val sub = extractText(descShelf["subheader"]).trim()
                    if (sub.isNotBlank() && monthlyAudience.isNullOrBlank()) monthlyAudience = sub
                }
            }
            if (isArtist && artistAllSongsBrowseId == null) {
                obj["musicShelfRenderer"]?.jsonObject?.let { shelf ->
                    val bId = shelf["bottomEndpoint"]?.jsonObject
                        ?.get("browseEndpoint")?.jsonObject
                        ?.get("browseId")?.jsonPrimitive?.contentOrNull
                    if (!bId.isNullOrBlank()) artistAllSongsBrowseId = bId
                }
            }
            obj["musicResponsiveListItemRenderer"]?.jsonObject?.let { r ->
                parseResponsiveShelfItem(r)?.track?.let { t ->
                    tracks.add(if (t.thumbnailUrl == null && thumb != null) t.copy(thumbnailUrl = thumb) else t)
                }
            }
            if (isArtist) {
                obj["musicTwoRowItemRenderer"]?.jsonObject?.let { r ->
                    parseTwoRowShelfItem(r)?.let { item ->
                        if (item.kind == ShelfItemKind.ALBUM || item.kind == ShelfItemKind.PLAYLIST) {
                            albums.add(item)
                        }
                    }
                }
            }
        }

        // For Artist pages: parse all YouTube Music shelves (Albums, Singles, Videos, Featured on, Fans might also like)
        val artistShelves = if (isArtist) {
            parseAllShelves(root).filter { shelf ->
                !shelf.title.equals("Songs", ignoreCase = true) && shelf.items.isNotEmpty()
            }
        } else {
            emptyList()
        }

        // If artist has a "Show all songs" playlist/browseId, fetch the full tracklist!
        if (isArtist && !artistAllSongsBrowseId.isNullOrBlank() && tracks.size <= 6) {
            runCatching {
                val allSongsRoot = postMusicJson(
                    "browse",
                    """{"context": ${webRemixContext()}, "browseId": "$artistAllSongsBrowseId"}""",
                )
                if (allSongsRoot != null) {
                    walkJson(allSongsRoot) { obj ->
                        obj["musicResponsiveListItemRenderer"]?.jsonObject?.let { r ->
                            parseResponsiveShelfItem(r)?.track?.let { t ->
                                tracks.add(if (t.thumbnailUrl == null && thumb != null) t.copy(thumbnailUrl = thumb) else t)
                            }
                        }
                    }
                }
            }
        }

        CollectionDetail(
            browseId = browseId,
            title = title.ifBlank { if (isArtist) "Artist" else "Playlist" },
            subtitle = subtitle,
            thumbnailUrl = thumb ?: tracks.firstOrNull()?.thumbnailUrl,
            tracks = tracks.distinctBy { it.videoId },
            isArtist = isArtist,
            albums = albums.distinctBy { it.browseId ?: it.title }.take(20),
            artistShelves = artistShelves,
            aboutText = aboutText,
            monthlyAudience = monthlyAudience,
        )
    }

    suspend fun getPlaylistTracks(playlistId: String): List<MusicTrack> {
        return getCollectionDetail(playlistId).tracks
    }

    suspend fun getSearchSuggestions(query: String): List<String> = withContext(Dispatchers.IO) {
        ensureVisitorData()
        val q = query.trim()
        if (q.isEmpty()) return@withContext emptyList()
        val escaped = q.replace("\\", "\\\\").replace("\"", "\\\"")
        val body = """{"context": ${webRemixContext()}, "input": "$escaped"}"""
        val root = postMusicJson("music/get_search_suggestions", body) ?: return@withContext emptyList()
        val out = mutableListOf<String>()
        walkJson(root) { obj ->
            val sug = obj["searchSuggestionRenderer"]?.jsonObject ?: return@walkJson
            val qText = sug["navigationEndpoint"]?.jsonObject
                ?.get("searchEndpoint")?.jsonObject
                ?.get("query")?.jsonPrimitive?.contentOrNull
                ?: extractText(sug["suggestion"])
            if (qText.isNotBlank()) out.add(qText.trim())
        }
        out.distinct().take(8)
    }

    suspend fun searchStructured(
        query: String,
        filter: SearchFilter = SearchFilter.ALL,
    ): SearchResultsPage = withContext(Dispatchers.IO) {
        ensureVisitorData()
        val q = query.trim()
        if (q.isEmpty()) return@withContext SearchResultsPage()
        if (filter == SearchFilter.ALL) {
            return@withContext coroutineScope {
                val allDef = async { runCatching { searchSingleFilter(q, SearchFilter.ALL) }.getOrDefault(SearchResultsPage()) }
                val artistsDef = async { runCatching { searchSingleFilter(q, SearchFilter.ARTISTS) }.getOrDefault(SearchResultsPage()) }
                val songsDef = async { runCatching { searchSingleFilter(q, SearchFilter.SONGS) }.getOrDefault(SearchResultsPage()) }
                val albumsDef = async { runCatching { searchSingleFilter(q, SearchFilter.ALBUMS) }.getOrDefault(SearchResultsPage()) }
                val playlistsDef = async { runCatching { searchSingleFilter(q, SearchFilter.PLAYLISTS) }.getOrDefault(SearchResultsPage()) }

                val allRes = allDef.await()
                val artists = (allRes.flatItems.filter { it.kind == ShelfItemKind.ARTIST } + artistsDef.await().flatItems)
                    .distinctBy { it.browseId ?: it.title }.take(8)
                val songs = (allRes.flatItems.filter { it.kind == ShelfItemKind.TRACK } + songsDef.await().flatItems)
                    .distinctBy { it.track?.videoId ?: it.title }.take(15)
                val albums = (allRes.flatItems.filter { it.kind == ShelfItemKind.ALBUM } + albumsDef.await().flatItems)
                    .distinctBy { it.browseId ?: it.title }.take(10)
                val playlists = (allRes.flatItems.filter { it.kind == ShelfItemKind.PLAYLIST } + playlistsDef.await().flatItems)
                    .distinctBy { it.browseId ?: it.title }.take(10)

                val mergedSections = mutableListOf<SearchSection>()
                if (artists.isNotEmpty()) mergedSections.add(SearchSection("Artists", artists))
                if (songs.isNotEmpty()) mergedSections.add(SearchSection("Songs", songs))
                if (albums.isNotEmpty()) mergedSections.add(SearchSection("Albums", albums))
                if (playlists.isNotEmpty()) mergedSections.add(SearchSection("Playlists", playlists))

                val top = allRes.topResult ?: artists.firstOrNull() ?: songs.firstOrNull()
                val flat = (listOfNotNull(top) + artists + songs + albums + playlists)
                    .distinctBy { it.track?.videoId ?: it.browseId ?: it.title }
                SearchResultsPage(topResult = top, sections = mergedSections, flatItems = flat)
            }
        }
        searchSingleFilter(q, filter)
    }

    private fun searchSingleFilter(
        q: String,
        filter: SearchFilter,
    ): SearchResultsPage {
        val escaped = q.replace("\\", "\\\\").replace("\"", "\\\"")
        val paramsField = if (!filter.params.isNullOrBlank()) """, "params": "${filter.params}"""" else ""
        val body = """{"context": ${webRemixContext()}, "query": "$escaped"$paramsField}"""
        val root = postMusicJson("search", body) ?: return SearchResultsPage()

        var topResult: ShelfItem? = null
        val sections = mutableListOf<SearchSection>()
        val flat = mutableListOf<ShelfItem>()

        // 1. Parse YouTube Music "Top result" card (`musicCardShelfRenderer`) + its nested `contents`
        val cardNestedItems = mutableListOf<ShelfItem>()
        walkJson(root) { obj ->
            val card = obj["musicCardShelfRenderer"]?.jsonObject ?: return@walkJson
            if (topResult == null) {
                val title = extractText(card["title"]).trim()
                if (title.isNotEmpty()) {
                    val subtitle = extractText(card["subtitle"]).trim().ifEmpty { "Top result" }
                    val thumb = extractBestThumb(card["thumbnail"])
                    val onTap = card["onTap"]?.jsonObject
                        ?: card["title"]?.jsonObject?.get("runs")?.jsonArray
                            ?.firstOrNull()?.jsonObject?.get("navigationEndpoint")?.jsonObject
                    val videoId = onTap?.get("watchEndpoint")?.jsonObject?.get("videoId")?.jsonPrimitive?.contentOrNull
                    val browseId = onTap?.get("browseEndpoint")?.jsonObject?.get("browseId")?.jsonPrimitive?.contentOrNull
                    topResult = if (!videoId.isNullOrBlank()) {
                        val track = MusicTrack(videoId, videoId, title, subtitle, 0L, thumb)
                        ShelfItem(title, subtitle, thumb, ShelfItemKind.TRACK, track = track)
                    } else if (!browseId.isNullOrBlank()) {
                        val kind = if (subtitle.contains("Artist", ignoreCase = true) || browseId.startsWith("UC")) {
                            ShelfItemKind.ARTIST
                        } else {
                            classifyBrowseId(browseId)
                        }
                        ShelfItem(title, subtitle, thumb, kind, browseId = browseId)
                    } else {
                        null
                    }
                    topResult?.let(flat::add)
                }
            }
            card["contents"]?.jsonArray?.forEach { el ->
                (el as? JsonObject)?.get("musicResponsiveListItemRenderer")?.jsonObject?.let { r ->
                    parseResponsiveShelfItem(r)?.let { item ->
                        cardNestedItems.add(item)
                        flat.add(item)
                    }
                }
            }
        }
        if (cardNestedItems.isNotEmpty()) {
            sections.add(
                SearchSection(
                    title = "Related",
                    items = cardNestedItems.distinctBy { it.track?.videoId ?: it.browseId ?: it.title },
                ),
            )
        }

        // 2. Parse categorized `musicShelfRenderer` sections (Songs, Artists, Albums, Playlists, Videos)
        walkJson(root) { obj ->
            val shelf = obj["musicShelfRenderer"]?.jsonObject ?: return@walkJson
            val shelfTitle = extractText(shelf["title"]).trim().ifEmpty {
                if (filter != SearchFilter.ALL) filter.label else "Results"
            }
            val contents = shelf["contents"]?.jsonArray ?: return@walkJson
            val secItems = mutableListOf<ShelfItem>()
            for (el in contents) {
                val r = (el as? JsonObject)?.get("musicResponsiveListItemRenderer")?.jsonObject ?: continue
                parseResponsiveShelfItem(r)?.let { item ->
                    secItems.add(item)
                    flat.add(item)
                }
            }
            if (secItems.isNotEmpty()) {
                sections.add(
                    SearchSection(
                        title = shelfTitle,
                        items = secItems.distinctBy { it.track?.videoId ?: it.browseId ?: it.title },
                    ),
                )
            }
        }

        // 3. Fallback: if sections are still empty, collect ALL responsive/twoRow items and group them
        if (sections.isEmpty()) {
            val allFound = mutableListOf<ShelfItem>()
            walkJson(root) { obj ->
                obj["musicResponsiveListItemRenderer"]?.jsonObject?.let { r ->
                    parseResponsiveShelfItem(r)?.let(allFound::add)
                }
                obj["musicTwoRowItemRenderer"]?.jsonObject?.let { r ->
                    parseTwoRowShelfItem(r)?.let(allFound::add)
                }
            }
            val distinct = allFound.distinctBy { it.track?.videoId ?: it.browseId ?: it.title }
            flat.addAll(distinct)
            val songs = distinct.filter { it.kind == ShelfItemKind.TRACK }
            val artists = distinct.filter { it.kind == ShelfItemKind.ARTIST }
            val albums = distinct.filter { it.kind == ShelfItemKind.ALBUM }
            val playlists = distinct.filter { it.kind == ShelfItemKind.PLAYLIST }
            if (songs.isNotEmpty()) sections.add(SearchSection("Songs", songs))
            if (artists.isNotEmpty()) sections.add(SearchSection("Artists", artists))
            if (albums.isNotEmpty()) sections.add(SearchSection("Albums", albums))
            if (playlists.isNotEmpty()) sections.add(SearchSection("Playlists", playlists))
        }

        return SearchResultsPage(
            topResult = topResult,
            sections = sections,
            flatItems = flat.distinctBy { it.track?.videoId ?: it.browseId ?: it.title },
        )
    }

    suspend fun searchAll(query: String): List<ShelfItem> {
        return searchStructured(query, SearchFilter.ALL).flatItems
    }

    suspend fun getRadioTracks(seedVideoId: String): List<MusicTrack> = withContext(Dispatchers.IO) {
        ensureVisitorData()
        val body = """
            {
              "context": ${webRemixContext()},
              "videoId": "$seedVideoId",
              "playlistId": "RDAMVM$seedVideoId",
              "isAudioOnly": true
            }
        """.trimIndent()
        val root = postMusicJson("next", body) ?: return@withContext emptyList()
        val tracks = mutableListOf<MusicTrack>()
        walkJson(root) { obj ->
            val renderer = obj["playlistPanelVideoRenderer"]?.jsonObject ?: return@walkJson
            val videoId = renderer["videoId"]?.jsonPrimitive?.contentOrNull ?: return@walkJson
            val title = extractText(renderer["title"]).ifBlank { return@walkJson }
            val artist = extractText(renderer["shortBylineText"]).ifBlank { "YouTube Music" }
            val thumb = extractBestThumb(renderer["thumbnail"])
            val durMs = parseDurationText(extractText(renderer["lengthText"]))
            tracks.add(MusicTrack(videoId, videoId, title, artist, durMs, thumb))
        }
        tracks.distinctBy { it.videoId }
    }

    suspend fun resolveStream(
        videoId: String,
        quality: AudioQualityTier = AudioQualityTier.HIGH,
        skipClients: Set<String> = emptySet(),
    ): ResolvedStream = withContext(Dispatchers.IO) {
        val cacheKey = "${videoId}_${quality.name}"
        if (skipClients.isEmpty()) {
            streamCache[cacheKey]?.let { cached ->
                if (!cached.isNearExpiry()) {
                    activeStreamUserAgent = cached.userAgent
                    return@withContext cached
                }
            }
        }

        val vData = ensureVisitorData()
        var lastError: Exception? = null
        var bestHighStream: ResolvedStream? = null

        for (spec in playerClients) {
            if (spec.name in skipClients) continue
            try {
                val resolved = resolveWithClient(videoId, quality, spec, vData)
                if (resolved != null && verifyStreamReachable(resolved)) {
                    if (quality == AudioQualityTier.HIGH && spec.name in setOf("VISIONOS", "IOS")) {
                        if (bestHighStream == null || resolved.bitrateBps > bestHighStream.bitrateBps) {
                            bestHighStream = resolved
                        }
                        // Return immediately if we have a solid stereo HQ stream (>= 150 kbps) from VISIONOS/IOS
                        if (resolved.bitrateBps >= 150_000) {
                            activeStreamUserAgent = resolved.userAgent
                            streamCache[cacheKey] = resolved
                            return@withContext resolved
                        }
                    } else {
                        if (bestHighStream != null) {
                            activeStreamUserAgent = bestHighStream.userAgent
                            streamCache[cacheKey] = bestHighStream
                            return@withContext bestHighStream
                        }
                        activeStreamUserAgent = resolved.userAgent
                        streamCache[cacheKey] = resolved
                        return@withContext resolved
                    }
                }
            } catch (e: Exception) {
                lastError = e
            }
        }
        if (bestHighStream != null) {
            activeStreamUserAgent = bestHighStream.userAgent
            streamCache[cacheKey] = bestHighStream
            return@withContext bestHighStream
        }
        // Final resilient fallback via Piped API when YouTube InnerTube blocks all direct clients
        val piped = resolveViaPipedFallback(videoId, quality)
        if (piped != null) {
            activeStreamUserAgent = piped.userAgent
            streamCache[cacheKey] = piped
            return@withContext piped
        }
        throw lastError ?: IllegalStateException("All stream clients failed for $videoId")
    }

    private fun resolveViaPipedFallback(videoId: String, quality: AudioQualityTier): ResolvedStream? {
        val hosts = listOf(
            "https://pipedapi.kavin.rocks",
            "https://pipedapi.adminforge.de",
            "https://pipedapi.drgns.space",
        )
        val ua = "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/133.0.0.0 Mobile Safari/537.36"
        for (host in hosts) {
            val resolved = runCatching {
                val req = Request.Builder()
                    .url("$host/streams/$videoId")
                    .header("User-Agent", ua)
                    .build()
                okHttp.newCall(req).execute().use { resp ->
                    if (!resp.isSuccessful) return@use null
                    val raw = resp.body?.string() ?: return@use null
                    val root = json.parseToJsonElement(raw).jsonObject
                    val streams = root["audioStreams"]?.jsonArray ?: return@use null
                    val candidates = streams.mapNotNull { el ->
                        val o = el as? JsonObject ?: return@mapNotNull null
                        val u = o["url"]?.jsonPrimitive?.contentOrNull ?: return@mapNotNull null
                        val br = o["bitrate"]?.jsonPrimitive?.intOrNull ?: 128_000
                        val mime = o["mimeType"]?.jsonPrimitive?.contentOrNull ?: "audio/mp4"
                        Triple(u, mime, br)
                    }
                    if (candidates.isEmpty()) return@use null
                    val pick = when (quality) {
                        AudioQualityTier.HIGH -> candidates.maxByOrNull { it.third }
                        AudioQualityTier.LOW -> candidates.minByOrNull { it.third }
                        AudioQualityTier.MEDIUM -> candidates.minByOrNull { kotlin.math.abs(it.third - quality.targetBitrateBps) }
                    } ?: return@use null
                    ResolvedStream(
                        videoId = videoId,
                        url = pick.first,
                        mimeType = pick.second.substringBefore(';'),
                        bitrateBps = pick.third,
                        sampleRateHz = 48000,
                        durationMs = (root["duration"]?.jsonPrimitive?.longOrNull ?: 0L) * 1000L,
                        expiresAtEpochSec = null,
                        clientUsed = "PIPED",
                        userAgent = ua,
                    )
                }
            }.getOrNull()
            if (resolved != null && verifyStreamReachable(resolved)) return resolved
        }
        return null
    }

    fun clearStreamCache() = streamCache.clear()

    private fun verifyStreamReachable(stream: ResolvedStream): Boolean {
        return runCatching {
            val probe = Request.Builder()
                .url(stream.url)
                .header("User-Agent", stream.userAgent)
                .header("Range", "bytes=0-1023")
                .build()
            okHttp.newCall(probe).execute().use { resp -> resp.code == 200 || resp.code == 206 }
        }.getOrDefault(false)
    }

    private fun resolveWithClient(
        videoId: String,
        quality: AudioQualityTier,
        spec: PlayerClientSpec,
        vData: String?,
    ): ResolvedStream? {
        val extraFields = buildString {
            if (vData != null) append(", \"visitorData\": \"$vData\"")
            if (spec.deviceMake != null) append(", \"deviceMake\": \"${spec.deviceMake}\"")
            if (spec.deviceModel != null) append(", \"deviceModel\": \"${spec.deviceModel}\"")
            if (spec.osName != null) append(", \"osName\": \"${spec.osName}\"")
            if (spec.osVersion != null) append(", \"osVersion\": \"${spec.osVersion}\"")
            if (spec.androidSdkVersion != null) append(", \"androidSdkVersion\": ${spec.androidSdkVersion}")
        }
        val payload = """
            {
              "videoId": "$videoId",
              "contentCheckOk": true,
              "racyCheckOk": true,
              "context": {
                "client": {
                  "clientName": "${spec.clientName}",
                  "clientVersion": "${spec.clientVersion}",
                  "hl": "en",
                  "gl": "US"$extraFields
                }
              }
            }
        """.trimIndent()

        val reqBuilder = Request.Builder()
            .url(spec.endpoint)
            .post(payload.toRequestBody(jsonMediaType))
            .header("User-Agent", spec.userAgent)
            .header("Content-Type", "application/json")
        if (spec.endpoint.contains("music.youtube.com")) {
            reqBuilder.header("Origin", "https://music.youtube.com")
        }

        okHttp.newCall(reqBuilder.build()).execute().use { resp ->
            if (!resp.isSuccessful) return null
            val raw = resp.body?.string() ?: return null
            val root = json.parseToJsonElement(raw).jsonObject
            val status = root["playabilityStatus"]?.jsonObject?.get("status")?.jsonPrimitive?.contentOrNull
            if (status != "OK") return null

            val streamingData = root["streamingData"]?.jsonObject ?: return null
            val adaptive = streamingData["adaptiveFormats"]?.jsonArray ?: JsonArray(emptyList())
            val muxed = streamingData["formats"]?.jsonArray ?: JsonArray(emptyList())

            data class Candidate(
                val url: String,
                val mimeType: String,
                val bitrate: Int,
                val sampleRate: Int?,
                val durationMs: Long,
            )

            val audioPool = (adaptive + muxed).mapNotNull { el ->
                val obj = el as? JsonObject ?: return@mapNotNull null
                val url = obj["url"]?.jsonPrimitive?.contentOrNull ?: return@mapNotNull null
                val mime = obj["mimeType"]?.jsonPrimitive?.contentOrNull ?: ""
                if (!mime.startsWith("audio/") && !mime.startsWith("video/mp4")) return@mapNotNull null
                // Filter out multichannel / spatial / unsupported codecs that trigger ExoPlayer Source error
                val channels = obj["audioChannels"]?.jsonPrimitive?.intOrNull ?: 2
                if (channels > 2) return@mapNotNull null
                val lowerMime = mime.lowercase()
                if (lowerMime.contains("ec-3") ||
                    lowerMime.contains("ac-3") ||
                    lowerMime.contains("ac-4") ||
                    lowerMime.contains("dtse") ||
                    lowerMime.contains("iamf") ||
                    lowerMime.contains("mp4a.40.42")
                ) {
                    return@mapNotNull null
                }
                val avgBitrate = obj["averageBitrate"]?.jsonPrimitive?.intOrNull ?: 0
                val peakBitrate = obj["bitrate"]?.jsonPrimitive?.intOrNull ?: 0
                val bitrate = maxOf(avgBitrate, peakBitrate).takeIf { it > 0 } ?: 128_000
                val sampleRate = obj["audioSampleRate"]?.jsonPrimitive?.contentOrNull?.toIntOrNull()
                val durMs = obj["approxDurationMs"]?.jsonPrimitive?.contentOrNull?.toLongOrNull() ?: 0L
                Candidate(url, mime, bitrate, sampleRate, durMs)
            }

            if (audioPool.isEmpty()) return null
            val chosen = when (quality) {
                AudioQualityTier.HIGH -> audioPool.maxByOrNull { it.bitrate }
                AudioQualityTier.LOW -> audioPool.minByOrNull { it.bitrate }
                AudioQualityTier.MEDIUM -> audioPool.minByOrNull { kotlin.math.abs(it.bitrate - quality.targetBitrateBps) }
            } ?: return null

            val expireEpoch = Regex("[?&]expire=(\\d+)").find(chosen.url)?.groupValues?.getOrNull(1)?.toLongOrNull()
            return ResolvedStream(
                videoId = videoId,
                url = chosen.url,
                mimeType = chosen.mimeType.substringBefore(';'),
                bitrateBps = chosen.bitrate,
                sampleRateHz = chosen.sampleRate,
                durationMs = chosen.durationMs,
                expiresAtEpochSec = expireEpoch,
                clientUsed = spec.name,
                userAgent = spec.userAgent,
            )
        }
    }

    private fun postMusicJson(endpoint: String, body: String): JsonObject? {
        val reqBuilder = Request.Builder()
            .url("https://music.youtube.com/youtubei/v1/$endpoint?prettyPrint=false")
            .post(body.toRequestBody(jsonMediaType))
            .header(
                "User-Agent",
                "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/133.0.0.0 Safari/537.36",
            )
            .header("Origin", "https://music.youtube.com")
            .header("Referer", "https://music.youtube.com/")
            .header("X-YouTube-Client-Name", "67")
            .header("X-YouTube-Client-Version", "1.20250301.01.00")
        visitorData?.let { reqBuilder.header("X-Goog-Visitor-Id", it) }

        okHttp.newCall(reqBuilder.build()).execute().use { resp ->
            if (!resp.isSuccessful) return null
            val raw = resp.body?.string() ?: return null
            return json.parseToJsonElement(raw).jsonObject
        }
    }

    private fun webRemixContext(): String {
        val vd = visitorData?.let { """, "visitorData": "$it"""" }.orEmpty()
        return """
            {
              "client": {
                "clientName": "WEB_REMIX",
                "clientVersion": "1.20250301.01.00",
                "hl": "en",
                "gl": "US"$vd
              }
            }
        """.trimIndent()
    }

    private fun parseContinuationToken(root: JsonObject): String? {
        var found: String? = null
        walkJson(root) { obj ->
            if (found != null) return@walkJson
            val tok = obj["nextContinuationData"]?.jsonObject?.get("continuation")?.jsonPrimitive?.contentOrNull
            if (!tok.isNullOrBlank()) found = tok
        }
        return found
    }

    private fun parseAllShelves(root: JsonObject): List<HomeShelf> {
        val shelves = mutableListOf<HomeShelf>()
        walkJson(root) { obj ->
            // 1. Standard Carousel Shelves (Home, Explore, Moods/Genres categories)
            obj["musicCarouselShelfRenderer"]?.jsonObject?.let { carousel ->
                val header = carousel["header"]?.jsonObject
                    ?.get("musicCarouselShelfBasicHeaderRenderer")?.jsonObject
                val title = extractText(header?.get("title")).trim()
                val strapline = extractText(header?.get("strapline")).trim().ifEmpty { null }
                val contents = carousel["contents"]?.jsonArray ?: return@let
                val items = mutableListOf<ShelfItem>()
                var hasResponsive = false
                for (el in contents) {
                    val itemObj = el as? JsonObject ?: continue
                    itemObj["musicResponsiveListItemRenderer"]?.jsonObject?.let {
                        parseResponsiveShelfItem(it)?.let { s -> items.add(s); hasResponsive = true }
                    }
                    itemObj["musicTwoRowItemRenderer"]?.jsonObject?.let {
                        parseTwoRowShelfItem(it)?.let { s -> items.add(s) }
                    }
                }
                if (items.isNotEmpty()) {
                    shelves.add(
                        HomeShelf(
                            title = title.ifEmpty { "Featured" },
                            strapline = strapline,
                            items = items.distinctBy { it.track?.videoId ?: it.browseId ?: it.title },
                            isTrackList = hasResponsive && items.all { it.kind == ShelfItemKind.TRACK },
                        ),
                    )
                }
            }

            // 2. Grid Shelves (used inside Moods & Moments / Genres category pages!)
            obj["gridRenderer"]?.jsonObject?.let { grid ->
                val title = extractText(
                    grid["header"]?.jsonObject?.get("gridHeaderRenderer")?.jsonObject?.get("title"),
                ).trim()
                val contents = grid["items"]?.jsonArray ?: return@let
                val items = mutableListOf<ShelfItem>()
                for (el in contents) {
                    val itemObj = el as? JsonObject ?: continue
                    itemObj["musicTwoRowItemRenderer"]?.jsonObject?.let {
                        parseTwoRowShelfItem(it)?.let(items::add)
                    }
                }
                if (items.isNotEmpty()) {
                    shelves.add(
                        HomeShelf(
                            title = title.ifEmpty { "Playlists & Albums" },
                            items = items.distinctBy { it.track?.videoId ?: it.browseId ?: it.title },
                            isTrackList = false,
                        ),
                    )
                }
            }

            // 3. Flat Music Shelves (Charts / New Releases track lists)
            obj["musicShelfRenderer"]?.jsonObject?.let { shelf ->
                val title = extractText(shelf["title"]).trim()
                val contents = shelf["contents"]?.jsonArray ?: return@let
                val items = mutableListOf<ShelfItem>()
                for (el in contents) {
                    val itemObj = el as? JsonObject ?: continue
                    itemObj["musicResponsiveListItemRenderer"]?.jsonObject?.let {
                        parseResponsiveShelfItem(it)?.let(items::add)
                    }
                }
                if (items.isNotEmpty()) {
                    shelves.add(
                        HomeShelf(
                            title = title.ifEmpty { "Top songs" },
                            items = items.distinctBy { it.track?.videoId ?: it.browseId ?: it.title },
                            isTrackList = items.all { it.kind == ShelfItemKind.TRACK },
                        ),
                    )
                }
            }
        }
        return shelves
    }

    private fun parseResponsiveShelfItem(renderer: JsonObject): ShelfItem? {
        val flex = renderer["flexColumns"]?.jsonArray ?: return null
        val title = flex.getOrNull(0)?.jsonObject
            ?.get("musicResponsiveListItemFlexColumnRenderer")?.jsonObject
            ?.get("text")?.let { extractText(it) }?.trim().orEmpty()
        if (title.isEmpty()) return null

        val subRuns = flex.getOrNull(1)?.jsonObject
            ?.get("musicResponsiveListItemFlexColumnRenderer")?.jsonObject
            ?.get("text")?.jsonObject?.get("runs")?.jsonArray
        val subParts = subRuns?.mapNotNull { it.jsonObject["text"]?.jsonPrimitive?.contentOrNull }
            ?.filter { it.isNotBlank() && it.trim() != "•" }
            ?: emptyList()
        val subtitle = subParts.joinToString(" · ").ifEmpty { "YouTube Music" }
        val artist = subParts.firstOrNull { !it.contains(":") && !it.equals("Song", true) && !it.equals("Video", true) }
            ?: "YouTube Music"
        val durStr = subParts.lastOrNull { it.contains(":") }
        val thumb = extractBestThumb(renderer["thumbnail"])

        val firstRunNav = flex.getOrNull(0)?.jsonObject
            ?.get("musicResponsiveListItemFlexColumnRenderer")?.jsonObject
            ?.get("text")?.jsonObject?.get("runs")?.jsonArray
            ?.firstOrNull()?.jsonObject?.get("navigationEndpoint")?.jsonObject

        val videoId = renderer["playlistItemData"]?.jsonObject?.get("videoId")?.jsonPrimitive?.contentOrNull
            ?: firstRunNav?.get("watchEndpoint")?.jsonObject?.get("videoId")?.jsonPrimitive?.contentOrNull
            ?: renderer["overlay"]?.jsonObject
                ?.get("musicItemThumbnailOverlayRenderer")?.jsonObject
                ?.get("content")?.jsonObject
                ?.get("musicPlayButtonRenderer")?.jsonObject
                ?.get("playNavigationEndpoint")?.jsonObject
                ?.get("watchEndpoint")?.jsonObject
                ?.get("videoId")?.jsonPrimitive?.contentOrNull

        if (!videoId.isNullOrBlank()) {
            val track = MusicTrack(
                id = videoId,
                videoId = videoId,
                title = title,
                artist = artist,
                durationMs = parseDurationText(durStr),
                thumbnailUrl = thumb,
            )
            return ShelfItem(title, artist, thumb, ShelfItemKind.TRACK, track = track)
        }

        val browseId = renderer["navigationEndpoint"]?.jsonObject
            ?.get("browseEndpoint")?.jsonObject
            ?.get("browseId")?.jsonPrimitive?.contentOrNull
            ?: firstRunNav?.get("browseEndpoint")?.jsonObject
                ?.get("browseId")?.jsonPrimitive?.contentOrNull
            ?: return null

        val kind = if (subtitle.contains("Artist", ignoreCase = true) || browseId.startsWith("UC")) {
            ShelfItemKind.ARTIST
        } else {
            classifyBrowseId(browseId)
        }
        return ShelfItem(title, subtitle, thumb, kind, browseId = browseId)
    }

    private fun parseTwoRowShelfItem(renderer: JsonObject): ShelfItem? {
        val title = extractText(renderer["title"]).trim()
        if (title.isEmpty()) return null
        val subtitle = extractText(renderer["subtitle"]).trim().ifEmpty { "YouTube Music" }
        val thumb = extractBestThumb(renderer["thumbnailRenderer"])

        val nav = renderer["navigationEndpoint"]?.jsonObject
        val videoId = nav?.get("watchEndpoint")?.jsonObject?.get("videoId")?.jsonPrimitive?.contentOrNull
        if (!videoId.isNullOrBlank()) {
            val track = MusicTrack(videoId, videoId, title, subtitle, 0L, thumb)
            return ShelfItem(title, subtitle, thumb, ShelfItemKind.TRACK, track = track)
        }

        val browseId = nav?.get("browseEndpoint")?.jsonObject?.get("browseId")?.jsonPrimitive?.contentOrNull
            ?: return null
        val kind = classifyBrowseId(browseId)
        return ShelfItem(title, subtitle, thumb, kind, browseId = browseId)
    }

    private fun classifyBrowseId(browseId: String): ShelfItemKind = when {
        browseId.startsWith("MPREb_") || browseId.startsWith("OLAK") -> ShelfItemKind.ALBUM
        browseId.startsWith("UC") -> ShelfItemKind.ARTIST
        else -> ShelfItemKind.PLAYLIST
    }

    private fun extractText(el: JsonElement?): String {
        val obj = el as? JsonObject ?: return ""
        obj["simpleText"]?.jsonPrimitive?.contentOrNull?.let { return it }
        val runs = obj["runs"] as? JsonArray ?: return ""
        return runs.mapNotNull { (it as? JsonObject)?.get("text")?.jsonPrimitive?.contentOrNull }
            .joinToString("")
    }

    private fun extractBestThumb(el: JsonElement?): String? {
        val obj = el as? JsonObject ?: return null
        val arr = obj["thumbnails"] as? JsonArray
            ?: obj["musicThumbnailRenderer"]?.jsonObject?.get("thumbnail")?.jsonObject?.get("thumbnails") as? JsonArray
            ?: return null
        val best = arr.mapNotNull { it as? JsonObject }.maxByOrNull { t ->
            val w = t["width"]?.jsonPrimitive?.intOrNull ?: 0
            val h = t["height"]?.jsonPrimitive?.intOrNull ?: 0
            w * h
        } ?: arr.lastOrNull()?.jsonObject
        return best?.get("url")?.jsonPrimitive?.contentOrNull
    }

    private fun parseDurationText(text: String?): Long {
        if (text.isNullOrBlank()) return 0L
        val parts = text.trim().split(":").mapNotNull { it.toLongOrNull() }
        return when (parts.size) {
            2 -> (parts[0] * 60L + parts[1]) * 1000L
            3 -> (parts[0] * 3600L + parts[1] * 60L + parts[2]) * 1000L
            else -> 0L
        }
    }

    private fun walkJson(el: JsonElement, visitor: (JsonObject) -> Unit) {
        when (el) {
            is JsonObject -> {
                visitor(el)
                for (value in el.values) walkJson(value, visitor)
            }
            is JsonArray -> {
                for (item in el) walkJson(item, visitor)
            }
            else -> Unit
        }
    }
}
