package com.vibenova.app.data

import android.util.Base64
import com.vibenova.app.BuildConfig
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.util.concurrent.ConcurrentHashMap

/**
 * Complete 6-provider parallel lyrics engine matching Hidara's lyrics sources:
 * 1. **Better Lyrics** (`lyrics-api.boidu.dev` TTML synced)
 * 2. **LyricsPlus** (`lyricsplus.prjktla.workers.dev` synced)
 * 3. **SimpMusic** (`api-lyrics.simpmusic.org` videoId synced)
 * 4. **LRCLIB** (exact `/api/get` + `/api/search` + broad title-only fallback)
 * 5. **KuGou** (`krcs.kugou.com` -> `lyrics.kugou.com` base64 LRC)
 * 6. **YouTube Music** (native InnerTube `/next` -> `MPLYt_` `/browse`)
 *
 * In `AUTO` mode, queries all 6 providers in parallel with a 3.5s per-provider
 * timeout and picks the highest-priority synced result (falling back to plain).
 */
class LyricsRepository(private val okHttp: OkHttpClient) {
    private val geminiOkHttp: OkHttpClient by lazy {
        okHttp.newBuilder()
            .connectTimeout(10, java.util.concurrent.TimeUnit.SECONDS)
            .readTimeout(25, java.util.concurrent.TimeUnit.SECONDS)
            .callTimeout(30, java.util.concurrent.TimeUnit.SECONDS)
            .build()
    }
    private val json = Json { ignoreUnknownKeys = true; isLenient = true }
    private val jsonMediaType = "application/json; charset=utf-8".toMediaType()
    private val lrcLineRegex = Regex("\\[(\\d{1,2}):(\\d{2})(?:\\.(\\d{1,3}))?](.*)")
    private val ttmlLineRegex = Regex("""<p[^>]*begin="([^"]+)"[^>]*>(.*?)</p>""", RegexOption.DOT_MATCHES_ALL)
    private val translationCache = ConcurrentHashMap<String, String>()
    private val romaniseCache = ConcurrentHashMap<String, String>()
    private val pronounceCache = ConcurrentHashMap<String, String>()

    suspend fun fetchLyrics(
        track: MusicTrack,
        sourcePref: LyricsSourcePref = LyricsSourcePref.AUTO,
    ): LyricsResult? = withContext(Dispatchers.IO) {
        val cleanTitle = cleanQueryTitle(track.title)
        val cleanArtist = cleanQueryArtist(track.artist)
        val durationSec = (track.durationMs / 1000L).toInt().takeIf { it > 0 }

        if (sourcePref != LyricsSourcePref.AUTO) {
            return@withContext runCatching {
                when (sourcePref) {
                    LyricsSourcePref.BETTER_LYRICS -> fetchFromBetterLyrics(cleanTitle, cleanArtist, durationSec)
                    LyricsSourcePref.LYRICS_PLUS -> fetchFromLyricsPlus(cleanTitle, cleanArtist, durationSec)
                    LyricsSourcePref.SIMP_MUSIC -> fetchFromSimpMusic(track.videoId)
                    LyricsSourcePref.LRCLIB -> fetchFromLrcLib(cleanTitle, cleanArtist, durationSec)
                    LyricsSourcePref.KUGOU -> fetchFromKuGou(cleanTitle, cleanArtist, track.durationMs)
                    LyricsSourcePref.YOUTUBE_MUSIC -> fetchFromYouTubeMusic(track.videoId)
                    LyricsSourcePref.GEMINI_AI -> fetchFromGeminiAi(cleanTitle, cleanArtist, durationSec)
                    LyricsSourcePref.AUTO -> null
                }
            }.getOrNull()
        }

        // AUTO mode: race ALL 6 real providers in parallel (3.5s timeout each!)
        val orderedResults: List<LyricsResult?> = coroutineScope {
            val tasks = listOf(
                async { withTimeoutOrNull(3500L) { runCatching { fetchFromBetterLyrics(cleanTitle, cleanArtist, durationSec) }.getOrNull() } },
                async { withTimeoutOrNull(3500L) { runCatching { fetchFromLyricsPlus(cleanTitle, cleanArtist, durationSec) }.getOrNull() } },
                async { withTimeoutOrNull(3500L) { runCatching { fetchFromSimpMusic(track.videoId) }.getOrNull() } },
                async { withTimeoutOrNull(3500L) { runCatching { fetchFromLrcLib(cleanTitle, cleanArtist, durationSec) }.getOrNull() } },
                async { withTimeoutOrNull(3500L) { runCatching { fetchFromKuGou(cleanTitle, cleanArtist, track.durationMs) }.getOrNull() } },
                async { withTimeoutOrNull(4000L) { runCatching { fetchFromYouTubeMusic(track.videoId) }.getOrNull() } },
            )
            tasks.awaitAll()
        }

        // Priority: first non-empty SYNCED result -> first non-empty PLAIN result -> Gemini AI fallback!
        orderedResults.firstOrNull { it != null && it.isSynced && !it.isEmpty }
            ?: orderedResults.firstOrNull { it != null && !it.isEmpty }
            ?: withTimeoutOrNull(25000L) { runCatching { fetchFromGeminiAi(cleanTitle, cleanArtist, durationSec) }.getOrNull() }
    }

    /**
     * Gemini AI Lyrics fallback using verified live 2026 models
     * (`gemini-3.5-flash-lite` -> `gemini-flash-latest` -> `gemma-4-26b-a4b-it`).
     * Uses the track's duration to generate timed `[mm:ss]` LRC lines when possible!
     */
    suspend fun fetchFromGeminiAi(
        title: String,
        artist: String,
        durationSec: Int? = null,
    ): LyricsResult? = withContext(Dispatchers.IO) {
        val apiKey = BuildConfig.GEMINI_API_KEY
        if (apiKey.isBlank()) return@withContext null
        val durHint = if (durationSec != null && durationSec > 10) {
            val m = durationSec / 60
            val s = durationSec % 60
            " The track length is $m:${s.toString().padStart(2, '0')}."
        } else {
            ""
        }
        val prompt = buildString {
            append("You are a strict, factual song lyrics database. ")
            append("Provide the EXACT, VERIFIED original lyrics for the song \"$title\"")
            if (artist.isNotBlank()) append(" by \"$artist\"")
            append(".$durHint ")
            append("CRITICAL RULES: ")
            append("1. ONLY output the real, authentic lyrics of this EXACT song in its original language (Sinhala/Tamil/Hindi/English/etc.). ")
            append("2. NEVER invent, guess, paraphrase, or substitute lyrics from another song. ")
            append("3. If you do not know the exact real lyrics of this specific song with high confidence, reply with ONLY the single token: NOT_FOUND ")
            append("4. If you know the exact real lyrics, format them with estimated timestamps like [00:15] line text. Output ONLY the lyrics lines with no intro, no markdown, and no commentary.")
        }
        val rawText = callGeminiPrompt(prompt) ?: return@withContext null
        val text = rawText
            .replace(Regex("""^```[a-zA-Z]*\s*""", RegexOption.MULTILINE), "")
            .replace("```", "")
            .trim()
        if (text.contains("NOT_FOUND", ignoreCase = true) ||
            text.startsWith("I'm sorry", ignoreCase = true) ||
            text.startsWith("I cannot", ignoreCase = true) ||
            text.startsWith("Sorry,", ignoreCase = true)
        ) {
            return@withContext null
        }
        val lrcParsed = parseLrc(text)
        val totalMs = (durationSec ?: 0) * 1000L
        if (lrcParsed.size >= 3) {
            val calibrated = calibrateGeminiTimestamps(lrcParsed, totalMs)
            return@withContext LyricsResult(calibrated, isSynced = true, source = "Gemini AI")
        }
        val lines = text.lines()
            .map { it.trim() }
            .filter { it.isNotEmpty() && !it.startsWith("```") }
            .map { LyricLine(0L, it) }
        if (lines.size >= 3) {
            if (totalMs >= 20_000L) {
                return@withContext LyricsResult(
                    calibrateGeminiTimestamps(lines, totalMs),
                    isSynced = true,
                    source = "Gemini AI",
                )
            }
            return@withContext LyricsResult(lines, isSynced = false, source = "Gemini AI")
        }
        null
    }

    /**
     * Validates & smoothly calibrates Gemini-generated LRC timestamps against
     * the real track duration so lines never bunch up in the first 30 seconds
     * or run past the end of the song.
     */
    private fun calibrateGeminiTimestamps(lines: List<LyricLine>, durationMs: Long): List<LyricLine> {
        if (lines.isEmpty() || durationMs < 20_000L) return lines
        val sorted = lines.sortedBy { it.startMs }
        val firstMs = sorted.first().startMs
        val lastMs = sorted.last().startMs
        val span = lastMs - firstMs
        val hasReasonableSpread = firstMs in 0L..(durationMs / 3) &&
            lastMs <= durationMs &&
            span >= (durationMs * 0.48).toLong() &&
            sorted.zipWithNext().all { (a, b) -> b.startMs >= a.startMs }
        if (hasReasonableSpread) return sorted

        val introMs = (durationMs * 0.08).toLong().coerceIn(5_000L, 18_000L)
        val outroMs = (durationMs * 0.92).toLong().coerceAtLeast(introMs + 10_000L)
        val usableMs = (outroMs - introMs).toDouble()
        val weights = lines.map { line -> line.text.length.coerceAtLeast(14).toDouble() }
        val totalWeight = weights.sum().coerceAtLeast(1.0)
        var acc = 0.0
        return lines.mapIndexed { idx, line ->
            val ts = introMs + (usableMs * (acc / totalWeight)).toLong()
            acc += weights[idx]
            LyricLine(startMs = ts, text = line.text)
        }
    }

    /**
     * Real Multimodal Audio Song Recognition (Samsung/Shazam-style):
     * Sends recorded 16kHz mono WAV microphone audio directly to Gemini
     * multimodal models so it listens to melody, vocals, instruments, and
     * Sinhala/Tamil/Hindi/English singing!
     */
    suspend fun identifySongFromAudioWav(wavBytes: ByteArray): String? = withContext(Dispatchers.IO) {
        val apiKey = BuildConfig.GEMINI_API_KEY
        if (apiKey.isBlank() || wavBytes.size < 4000) return@withContext null
        val b64 = Base64.encodeToString(wavBytes, Base64.NO_WRAP)
        val promptText = "Listen carefully to this audio recording of music (it may be a song playing from a speaker, singing, or humming in English, Sinhala, Tamil, Hindi, or any language). " +
            "Identify the exact Song Title and Artist Name. " +
            "If you recognize the song, reply with ONLY: Song Title - Artist Name (one single line, no extra text). " +
            "If it is silence, noise, or you cannot identify the song, reply with ONLY: UNKNOWN"
        val escapedPrompt = promptText.replace("\\", "\\\\").replace("\"", "\\\"")
        val body = """{"contents":[{"role":"user","parts":[{"text":"$escapedPrompt"},{"inline_data":{"mime_type":"audio/wav","data":"$b64"}}]}],"generationConfig":{"temperature":0.1}}"""
        val models = listOf(
            "gemini-3.6-flash",
            "gemini-3-flash-preview",
            "gemini-3.1-flash-lite",
        )
        for (model in models) {
            val ep = "https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$apiKey"
            val res = runCatching {
                val req = Request.Builder()
                    .url(ep)
                    .post(body.toRequestBody(jsonMediaType))
                    .header("Content-Type", "application/json")
                    .build()
                geminiOkHttp.newCall(req).execute().use { resp ->
                    if (!resp.isSuccessful) return@use null
                    val raw = resp.body?.string() ?: return@use null
                    val root = json.parseToJsonElement(raw).jsonObject
                    val parts = root["candidates"]?.jsonArray?.firstOrNull()?.jsonObject
                        ?.get("content")?.jsonObject
                        ?.get("parts")?.jsonArray
                    parts?.mapNotNull { it.jsonObject["text"]?.jsonPrimitive?.contentOrNull }
                        ?.joinToString("\n")
                        ?.trim()
                }
            }.getOrNull()
            val firstLine = res?.lines()?.firstOrNull()?.trim().orEmpty()
            if (firstLine.isNotEmpty() &&
                !firstLine.equals("UNKNOWN", ignoreCase = true) &&
                !firstLine.equals("SILENCE", ignoreCase = true) &&
                !firstLine.contains("cannot identify", ignoreCase = true)
            ) {
                return@withContext firstLine
            }
        }
        null
    }

    /**
     * Uses Gemini AI to identify a song's exact Title & Artist from heard/hummed lyrics
     * (powers Samsung-style Song Search!).
     */
    suspend fun identifySongFromHeardLyrics(heardSnippet: String): String? = withContext(Dispatchers.IO) {
        val clean = heardSnippet.trim()
        if (clean.length < 3 || BuildConfig.GEMINI_API_KEY.isBlank()) return@withContext null
        val prompt = "A user sang or played this snippet of a song: \"$clean\". " +
            "Identify the most likely song and reply with ONLY: Song Title - Artist Name (nothing else)."
        callGeminiPrompt(prompt)?.lines()?.firstOrNull()?.trim()?.takeIf { it.isNotBlank() }
    }

    private fun callGeminiPrompt(prompt: String): String? {
        val apiKey = BuildConfig.GEMINI_API_KEY
        if (apiKey.isBlank()) return null
        val escaped = prompt
            .replace("\\", "\\\\")
            .replace("\"", "\\\"")
            .replace("\n", "\\n")
        val body = """{"contents":[{"role":"user","parts":[{"text":"$escaped"}]}],"generationConfig":{"temperature":0.05,"maxOutputTokens":1536}}"""
        val models = listOf(
            "gemini-3.1-flash-lite",
            "gemini-3-flash-preview",
            "gemini-3.6-flash",
        )
        for (model in models) {
            val ep = "https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$apiKey"
            val res = runCatching {
                val req = Request.Builder()
                    .url(ep)
                    .post(body.toRequestBody(jsonMediaType))
                    .header("Content-Type", "application/json")
                    .build()
                geminiOkHttp.newCall(req).execute().use { resp ->
                    if (!resp.isSuccessful) return@use null
                    val raw = resp.body?.string() ?: return@use null
                    val root = json.parseToJsonElement(raw).jsonObject
                    val parts = root["candidates"]?.jsonArray?.firstOrNull()?.jsonObject
                        ?.get("content")?.jsonObject
                        ?.get("parts")?.jsonArray
                    parts?.mapNotNull { it.jsonObject["text"]?.jsonPrimitive?.contentOrNull }
                        ?.joinToString("\n")
                        ?.trim()
                }
            }.getOrNull()
            if (!res.isNullOrBlank()) return res
        }
        return null
    }

    private fun cleanQueryTitle(raw: String): String {
        return raw
            .replace(Regex("""\s*[\[(][^)\]]*(official|video|audio|lyrics|hd|4k|mv|feat\.?|ft\.?)[^)\]]*[\])]""", RegexOption.IGNORE_CASE), "")
            .replace(Regex("""\s*\|\s*.*$"""), "")
            .trim()
            .ifEmpty { raw.trim() }
    }

    private fun cleanQueryArtist(raw: String): String {
        return raw
            .replace(Regex("""^(Song|Video)\s*·\s*""", RegexOption.IGNORE_CASE), "")
            .split(",", "&", "•", "·", "feat.", "ft.", " x ", " X ")
            .firstOrNull()
            ?.replace(" - Topic", "", ignoreCase = true)
            ?.trim()
            .orEmpty()
    }

    // 1. Better Lyrics (Apple Music TTML synced)
    private fun fetchFromBetterLyrics(title: String, artist: String, durationSec: Int?): LyricsResult? {
        val url = "https://lyrics-api.boidu.dev/getLyrics".toHttpUrl().newBuilder()
            .addQueryParameter("s", title)
            .apply {
                if (artist.isNotEmpty()) addQueryParameter("a", artist)
                if (durationSec != null) addQueryParameter("d", durationSec.toString())
            }
            .build()
        val req = Request.Builder().url(url).header("User-Agent", "VibeNova/1.0.0").build()
        okHttp.newCall(req).execute().use { resp ->
            if (!resp.isSuccessful) return null
            val raw = resp.body?.string() ?: return null
            val ttml = runCatching { json.parseToJsonElement(raw).jsonObject["ttml"]?.jsonPrimitive?.contentOrNull }
                .getOrNull() ?: raw
            if (!ttml.contains("<p")) return null
            val lines = ttmlLineRegex.findAll(ttml).mapNotNull { m ->
                val startMs = parseTtmlTimestamp(m.groupValues[1]) ?: return@mapNotNull null
                val text = m.groupValues[2]
                    .replace(Regex("<[^>]+>"), " ")
                    .replace("&amp;", "&")
                    .replace("&apos;", "'")
                    .replace("&quot;", "\"")
                    .replace(Regex("\\s+"), " ")
                    .trim()
                if (text.isEmpty()) null else LyricLine(startMs, text)
            }.toList()
            return if (lines.isNotEmpty()) LyricsResult(lines, isSynced = true, source = "Better Lyrics") else null
        }
    }

    private fun parseTtmlTimestamp(ts: String): Long? {
        val clean = ts.trim()
        val parts = clean.split(":")
        return when (parts.size) {
            1 -> (clean.removeSuffix("s").toDoubleOrNull()?.times(1000.0))?.toLong()
            2 -> {
                val m = parts[0].toLongOrNull() ?: return null
                val s = parts[1].toDoubleOrNull() ?: return null
                m * 60_000L + (s * 1000.0).toLong()
            }
            3 -> {
                val h = parts[0].toLongOrNull() ?: return null
                val m = parts[1].toLongOrNull() ?: return null
                val s = parts[2].toDoubleOrNull() ?: return null
                h * 3_600_000L + m * 60_000L + (s * 1000.0).toLong()
            }
            else -> null
        }
    }

    // 2. LyricsPlus
    private fun fetchFromLyricsPlus(title: String, artist: String, durationSec: Int?): LyricsResult? {
        val url = "https://lyricsplus.prjktla.workers.dev/v2/lyrics/get".toHttpUrl().newBuilder()
            .addQueryParameter("title", title)
            .apply {
                if (artist.isNotEmpty()) addQueryParameter("artist", artist)
                if (durationSec != null) addQueryParameter("duration", durationSec.toString())
            }
            .build()
        val req = Request.Builder().url(url).header("User-Agent", "VibeNova/1.0.0").build()
        okHttp.newCall(req).execute().use { resp ->
            if (!resp.isSuccessful) return null
            val raw = resp.body?.string() ?: return null
            val root = json.parseToJsonElement(raw).jsonObject
            val arr = root["lyrics"]?.jsonArray ?: return null
            val lines = arr.mapNotNull { el ->
                val obj = el.jsonObject
                val text = obj["text"]?.jsonPrimitive?.contentOrNull?.trim() ?: return@mapNotNull null
                val time = obj["time"]?.jsonPrimitive?.contentOrNull?.toLongOrNull() ?: 0L
                if (text.isEmpty()) null else LyricLine(startMs = time, text = text)
            }
            return if (lines.isNotEmpty()) {
                LyricsResult(lines, isSynced = lines.any { it.startMs > 0L }, source = "LyricsPlus")
            } else {
                null
            }
        }
    }

    // 3. SimpMusic (videoId exact match)
    private fun fetchFromSimpMusic(videoId: String): LyricsResult? {
        if (videoId.startsWith("content://") || videoId.startsWith("file://")) return null
        val req = Request.Builder()
            .url("https://api-lyrics.simpmusic.org/v1/$videoId")
            .header("User-Agent", "VibeNova/1.0.0")
            .build()
        okHttp.newCall(req).execute().use { resp ->
            if (!resp.isSuccessful) return null
            val raw = resp.body?.string() ?: return null
            val root = json.parseToJsonElement(raw).jsonObject
            val data = root["data"]?.jsonArray?.firstOrNull()?.jsonObject ?: return null
            val synced = data["syncedLyrics"]?.jsonPrimitive?.contentOrNull
            if (!synced.isNullOrBlank()) {
                val parsed = parseLrc(synced)
                if (parsed.isNotEmpty()) return LyricsResult(parsed, isSynced = true, source = "SimpMusic")
            }
            val plain = data["plainLyric"]?.jsonPrimitive?.contentOrNull
            if (!plain.isNullOrBlank()) {
                val lines = plain.lines().filter { it.isNotBlank() }.map { LyricLine(0L, it.trim()) }
                if (lines.isNotEmpty()) return LyricsResult(lines, isSynced = false, source = "SimpMusic")
            }
            return null
        }
    }

    // 4. LRCLIB (track+artist search, then broad `q=` title-only fallback!)
    private fun fetchFromLrcLib(title: String, artist: String, durationSec: Int?): LyricsResult? {
        fun queryLrcLib(url: okhttp3.HttpUrl): LyricsResult? {
            val req = Request.Builder().url(url).header("User-Agent", "VibeNova/1.0.0").build()
            okHttp.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) return null
                val raw = resp.body?.string() ?: return null
                val arr = json.parseToJsonElement(raw).jsonArray
                for (item in arr) {
                    val synced = item.jsonObject["syncedLyrics"]?.jsonPrimitive?.contentOrNull
                    if (!synced.isNullOrBlank()) {
                        val parsed = parseLrc(synced)
                        if (parsed.isNotEmpty()) return LyricsResult(parsed, isSynced = true, source = "LRCLIB")
                    }
                }
                val plain = arr.firstOrNull()?.jsonObject?.get("plainLyrics")?.jsonPrimitive?.contentOrNull
                if (!plain.isNullOrBlank()) {
                    val lines = plain.lines().filter { it.isNotBlank() }.map { LyricLine(0L, it.trim()) }
                    if (lines.isNotEmpty()) return LyricsResult(lines, isSynced = false, source = "LRCLIB")
                }
                return null
            }
        }

        // First try structured track_name + artist_name
        val structured = "https://lrclib.net/api/search".toHttpUrl().newBuilder()
            .addQueryParameter("track_name", title)
            .apply { if (artist.isNotEmpty()) addQueryParameter("artist_name", artist) }
            .build()
        queryLrcLib(structured)?.let { return it }

        // Fallback: broad `q=` search (critical when YT channel name != real artist name!)
        val broad = "https://lrclib.net/api/search".toHttpUrl().newBuilder()
            .addQueryParameter("q", title)
            .build()
        return queryLrcLib(broad)
    }

    // 5. KuGou (great coverage for Asian, Hindi, Sinhala & global pop tracks!)
    private fun fetchFromKuGou(title: String, artist: String, durationMs: Long): LyricsResult? {
        val keyword = if (artist.isNotEmpty()) "$title - $artist" else title
        val searchUrl = "https://krcs.kugou.com/search".toHttpUrl().newBuilder()
            .addQueryParameter("ver", "1")
            .addQueryParameter("man", "yes")
            .addQueryParameter("client", "mobi")
            .addQueryParameter("keyword", keyword)
            .apply { if (durationMs > 0L) addQueryParameter("duration", durationMs.toString()) }
            .build()
        val searchReq = Request.Builder().url(searchUrl).header("User-Agent", "VibeNova/1.0.0").build()
        val (candId, accessKey) = okHttp.newCall(searchReq).execute().use { resp ->
            if (!resp.isSuccessful) return null
            val raw = resp.body?.string() ?: return null
            val cands = json.parseToJsonElement(raw).jsonObject["candidates"]?.jsonArray ?: return null
            val first = cands.firstOrNull()?.jsonObject ?: return null
            val id = first["id"]?.jsonPrimitive?.contentOrNull ?: return null
            val key = first["accesskey"]?.jsonPrimitive?.contentOrNull ?: return null
            id to key
        }

        val dlUrl = "https://lyrics.kugou.com/download".toHttpUrl().newBuilder()
            .addQueryParameter("ver", "1")
            .addQueryParameter("client", "pc")
            .addQueryParameter("id", candId)
            .addQueryParameter("accesskey", accessKey)
            .addQueryParameter("fmt", "lrc")
            .addQueryParameter("charset", "utf8")
            .build()
        val dlReq = Request.Builder().url(dlUrl).header("User-Agent", "VibeNova/1.0.0").build()
        okHttp.newCall(dlReq).execute().use { resp ->
            if (!resp.isSuccessful) return null
            val raw = resp.body?.string() ?: return null
            val b64 = json.parseToJsonElement(raw).jsonObject["content"]?.jsonPrimitive?.contentOrNull ?: return null
            val decoded = String(Base64.decode(b64, Base64.DEFAULT), Charsets.UTF_8)
            val parsed = parseLrc(decoded)
            return if (parsed.isNotEmpty()) LyricsResult(parsed, isSynced = true, source = "KuGou") else null
        }
    }

    // 6. YouTube Music Native InnerTube Lyrics (`/next` -> `MPLYt_` -> `/browse`)
    private fun fetchFromYouTubeMusic(videoId: String): LyricsResult? {
        if (videoId.startsWith("content://") || videoId.startsWith("file://")) return null
        val ctx = """{"client":{"clientName":"WEB_REMIX","clientVersion":"1.20250301.01.00","hl":"en","gl":"US"}}"""
        val nextReq = Request.Builder()
            .url("https://music.youtube.com/youtubei/v1/next?prettyPrint=false")
            .post("""{"context":$ctx,"videoId":"$videoId","isAudioOnly":true}""".toRequestBody(jsonMediaType))
            .header("Origin", "https://music.youtube.com")
            .header("X-YouTube-Client-Name", "67")
            .header("X-YouTube-Client-Version", "1.20250301.01.00")
            .build()

        var lyricsBrowseId: String? = null
        okHttp.newCall(nextReq).execute().use { resp ->
            if (!resp.isSuccessful) return null
            val raw = resp.body?.string() ?: return null
            val root = json.parseToJsonElement(raw)
            walkJson(root) { obj ->
                if (lyricsBrowseId != null) return@walkJson
                val bid = obj["browseEndpoint"]?.jsonObject?.get("browseId")?.jsonPrimitive?.contentOrNull
                if (bid != null && bid.startsWith("MPLYt")) {
                    lyricsBrowseId = bid
                }
            }
        }
        val browseId = lyricsBrowseId ?: return null

        val browseReq = Request.Builder()
            .url("https://music.youtube.com/youtubei/v1/browse?prettyPrint=false")
            .post("""{"context":$ctx,"browseId":"$browseId"}""".toRequestBody(jsonMediaType))
            .header("Origin", "https://music.youtube.com")
            .header("X-YouTube-Client-Name", "67")
            .header("X-YouTube-Client-Version", "1.20250301.01.00")
            .build()

        okHttp.newCall(browseReq).execute().use { resp ->
            if (!resp.isSuccessful) return null
            val raw = resp.body?.string() ?: return null
            val root = json.parseToJsonElement(raw)
            var lyricText: String? = null
            walkJson(root) { obj ->
                if (lyricText != null) return@walkJson
                val shelf = obj["musicDescriptionShelfRenderer"]?.jsonObject ?: return@walkJson
                val runs = shelf["description"]?.jsonObject?.get("runs")?.jsonArray ?: return@walkJson
                val text = runs.mapNotNull { it.jsonObject["text"]?.jsonPrimitive?.contentOrNull }.joinToString("")
                if (text.isNotBlank()) lyricText = text
            }
            val finalText = lyricText ?: return null
            val lines = finalText.lines().map { it.trim() }.filter { it.isNotEmpty() }.map { LyricLine(0L, it) }
            return if (lines.isNotEmpty()) LyricsResult(lines, isSynced = false, source = "YouTube Music") else null
        }
    }

    private fun walkJson(el: JsonElement, visitor: (JsonObject) -> Unit) {
        when (el) {
            is JsonObject -> {
                visitor(el)
                for (v in el.values) walkJson(v, visitor)
            }
            is JsonArray -> for (item in el) walkJson(item, visitor)
            else -> Unit
        }
    }

    suspend fun translateLine(text: String, targetLang: String = "si"): String? = withContext(Dispatchers.IO) {
        if (targetLang == "off" || text.isBlank()) return@withContext null
        val key = "${targetLang}_$text"
        translationCache[key]?.let { return@withContext it }
        runCatching {
            val url = "https://translate.googleapis.com/translate_a/single".toHttpUrl().newBuilder()
                .addQueryParameter("client", "gtx")
                .addQueryParameter("sl", "auto")
                .addQueryParameter("tl", targetLang)
                .addQueryParameter("dt", "t")
                .addQueryParameter("q", text)
                .build()
            val req = Request.Builder()
                .url(url)
                .header("User-Agent", "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36")
                .build()
            okHttp.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) return@withContext null
                val raw = resp.body?.string() ?: return@withContext null
                val outer = json.parseToJsonElement(raw).jsonArray
                val segs = outer.firstOrNull()?.jsonArray ?: return@withContext null
                val translated = segs.mapNotNull { it.jsonArray.firstOrNull()?.jsonPrimitive?.contentOrNull }
                    .joinToString("").trim()
                if (translated.isNotEmpty() && !translated.equals(text.trim(), ignoreCase = true)) {
                    translationCache[key] = translated
                    translated
                } else {
                    null
                }
            }
        }.getOrNull()
    }

    /**
     * Fast batched lyrics translation with full Unicode support (Sinhala, Tamil,
     * Hindi, Japanese, Korean, Arabic, etc.) — translates up to 14 lines per
     * request and falls back per-line if line count mismatches.
     */
    suspend fun translateBatch(
        lines: List<LyricLine>,
        targetLang: LyricsLanguage,
    ): Map<Int, String> = withContext(Dispatchers.IO) {
        if (targetLang == LyricsLanguage.OFF || lines.isEmpty()) return@withContext emptyMap()
        val code = targetLang.code
        val result = mutableMapOf<Int, String>()
        val missing = mutableListOf<Pair<Int, String>>()

        lines.forEachIndexed { idx, line ->
            val t = line.text.trim()
            if (t.isNotEmpty()) {
                val cached = translationCache["${code}_$t"]
                if (cached != null) result[idx] = cached else missing.add(idx to t)
            }
        }

        for (chunk in missing.chunked(14)) {
            val joined = chunk.joinToString("\n") { it.second }
            val batchTranslated = runCatching {
                val url = "https://translate.googleapis.com/translate_a/single".toHttpUrl().newBuilder()
                    .addQueryParameter("client", "gtx")
                    .addQueryParameter("sl", "auto")
                    .addQueryParameter("tl", code)
                    .addQueryParameter("dt", "t")
                    .addQueryParameter("q", joined)
                    .build()
                val req = Request.Builder()
                    .url(url)
                    .header("User-Agent", "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36")
                    .build()
                okHttp.newCall(req).execute().use { resp ->
                    if (!resp.isSuccessful) return@use null
                    val raw = resp.body?.string() ?: return@use null
                    val outer = json.parseToJsonElement(raw).jsonArray
                    val segs = outer.firstOrNull()?.jsonArray ?: return@use null
                    segs.mapNotNull { it.jsonArray.firstOrNull()?.jsonPrimitive?.contentOrNull }
                        .joinToString("")
                }
            }.getOrNull()

            val splitLines = batchTranslated?.split("\n")?.map { it.trim() }
            if (splitLines != null && splitLines.size == chunk.size) {
                chunk.forEachIndexed { i, (origIdx, origText) ->
                    val tr = splitLines[i]
                    if (tr.isNotEmpty() && !tr.equals(origText, ignoreCase = true)) {
                        translationCache["${code}_$origText"] = tr
                        result[origIdx] = tr
                    }
                }
            } else {
                // Safe per-line fallback
                for ((origIdx, origText) in chunk) {
                    translateLine(origText, code)?.let { result[origIdx] = it }
                }
            }
        }
        result
    }

    /**
     * Converts any non-Latin lyrics (Tamil, Hindi, Sinhala, Korean, Japanese,
     * Arabic, Russian, Chinese, etc.) into phonetic Latin pronunciation using
     * Google Translate `dt=rm` with offline Sinhala fallback.
     */
    suspend fun romaniseLine(text: String): String? = withContext(Dispatchers.IO) {
        val clean = text.trim()
        if (clean.isEmpty()) return@withContext null
        // Already purely Latin/ASCII
        if (clean.none { it.code > 0x024F }) return@withContext clean
        romaniseCache[clean]?.let { return@withContext it }

        val remote = runCatching {
            val url = "https://translate.googleapis.com/translate_a/single".toHttpUrl().newBuilder()
                .addQueryParameter("client", "gtx")
                .addQueryParameter("sl", "auto")
                .addQueryParameter("tl", "en")
                .addQueryParameter("dt", "rm")
                .addQueryParameter("q", clean)
                .build()
            val req = Request.Builder()
                .url(url)
                .header("User-Agent", "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36")
                .build()
            okHttp.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) return@use null
                val raw = resp.body?.string() ?: return@use null
                val outer = json.parseToJsonElement(raw).jsonArray
                val segs = outer.firstOrNull()?.jsonArray ?: return@use null
                // Source transliteration is at index 3 of the last segment in `dt=rm`
                val rm = segs.mapNotNull { seg ->
                    val arr = seg as? JsonArray ?: return@mapNotNull null
                    arr.getOrNull(3)?.jsonPrimitive?.contentOrNull
                        ?: arr.getOrNull(2)?.jsonPrimitive?.contentOrNull
                }.joinToString(" ").trim()
                rm.takeIf { it.isNotEmpty() }
            }
        }.getOrNull()

        val finalRm = remote ?: romaniseIfNonLatin(clean)
        if (!finalRm.isNullOrBlank()) {
            romaniseCache[clean] = finalRm
        }
        finalRm
    }

    /**
     * Requirement 8: Phonetic pronunciation transliteration!
     * Takes lyrics in ANY language (e.g. Tamil, Hindi, Korean, Japanese, English)
     * and rewrites HOW IT SOUNDS into the user's chosen script (e.g. Sinhala,
     * English/Latin, Tamil, Hindi, etc.) — NOT meaning translation, pure pronunciation!
     */
    suspend fun pronounceLine(text: String, targetLang: LyricsLanguage): String? = withContext(Dispatchers.IO) {
        if (targetLang == LyricsLanguage.OFF || text.isBlank()) return@withContext null
        val clean = text.trim()
        val cacheKey = "${targetLang.code}_$clean"
        pronounceCache[cacheKey]?.let { return@withContext it }

        // Step 1: Get phonetic Latin pronunciation of the source line
        val phoneticLatin = if (clean.none { it.code > 0x024F }) {
            clean
        } else {
            romaniseLine(clean) ?: return@withContext null
        }

        // Step 2: If target is Latin-script (English/Spanish/etc.), phonetic Latin IS the pronunciation!
        val itc = targetLang.inputToolCode
        if (itc == null) {
            val out = phoneticLatin.takeIf { !it.equals(clean, ignoreCase = true) }
            if (out != null) pronounceCache[cacheKey] = out
            return@withContext out
        }

        // Step 3: Transliterate phonetic Latin word-by-word into target script via Google Input Tools
        val transliterated = transliterateLatinToScript(phoneticLatin, itc)
        if (!transliterated.isNullOrBlank() && !transliterated.equals(clean, ignoreCase = true)) {
            pronounceCache[cacheKey] = transliterated
            return@withContext transliterated
        }
        null
    }

    /**
     * Processes 100% of a song's lyric lines for phonetic pronunciation in fast
     * parallel chunks (6 concurrent per wave) so every line from start to finish
     * gets pronunciation reliably without being cancelled by active-line ticks!
     */
    suspend fun pronounceBatch(
        lines: List<LyricLine>,
        targetLang: LyricsLanguage,
        onChunkReady: (Map<Int, String>) -> Unit,
    ) = withContext(Dispatchers.IO) {
        if (targetLang == LyricsLanguage.OFF || lines.isEmpty()) return@withContext
        val indexed = lines.mapIndexed { idx, line -> idx to line.text.trim() }
            .filter { it.second.isNotEmpty() }
        for (chunk in indexed.chunked(6)) {
            val chunkMap = coroutineScope {
                chunk.map { (idx, text) ->
                    async {
                        val p = runCatching { pronounceLine(text, targetLang) }.getOrNull()
                        if (!p.isNullOrBlank()) idx to p else null
                    }
                }.awaitAll().filterNotNull().toMap()
            }
            if (chunkMap.isNotEmpty()) {
                withContext(Dispatchers.Main) {
                    onChunkReady(chunkMap)
                }
            }
        }
    }

    private fun transliterateLatinToScript(latinText: String, itc: String): String? {
        return runCatching {
            // Google Input Tools accepts space-separated words in a single request when comma/space joined
            val words = latinText.split(Regex("\\s+")).filter { it.isNotBlank() }
            if (words.isEmpty()) return@runCatching null
            val outWords = ArrayList<String>(words.size)
            // Send in small groups joined by spaces (Input Tools transliterates phrase directly!)
            val phrase = words.joinToString(" ")
            val url = "https://inputtools.google.com/request".toHttpUrl().newBuilder()
                .addQueryParameter("text", phrase)
                .addQueryParameter("itc", itc)
                .addQueryParameter("num", "1")
                .addQueryParameter("cp", "0")
                .addQueryParameter("cs", "1")
                .addQueryParameter("ie", "utf-8")
                .addQueryParameter("oe", "utf-8")
                .addQueryParameter("app", "demopage")
                .build()
            val req = Request.Builder()
                .url(url)
                .header("User-Agent", "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36")
                .build()
            okHttp.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) return@use null
                val raw = resp.body?.string() ?: return@use null
                val arr = json.parseToJsonElement(raw).jsonArray
                if (arr.firstOrNull()?.jsonPrimitive?.contentOrNull != "SUCCESS") return@use null
                val segments = arr.getOrNull(1)?.jsonArray ?: return@use null
                for (seg in segments) {
                    val segArr = seg as? JsonArray ?: continue
                    val candidates = segArr.getOrNull(1) as? JsonArray
                    val best = candidates?.firstOrNull()?.jsonPrimitive?.contentOrNull
                        ?: segArr.firstOrNull()?.jsonPrimitive?.contentOrNull
                    if (!best.isNullOrBlank()) outWords.add(best)
                }
                outWords.joinToString(" ").trim().ifEmpty { null }
            }
        }.getOrNull()
    }

    fun parseLrc(raw: String): List<LyricLine> {
        val out = mutableListOf<LyricLine>()
        for (line in raw.lines()) {
            val match = lrcLineRegex.find(line.trim()) ?: continue
            val min = match.groupValues[1].toLongOrNull() ?: continue
            val sec = match.groupValues[2].toLongOrNull() ?: continue
            val fracStr = match.groupValues[3]
            val fracMs = when (fracStr.length) {
                0 -> 0L
                1 -> (fracStr.toLongOrNull() ?: 0L) * 100L
                2 -> (fracStr.toLongOrNull() ?: 0L) * 10L
                else -> (fracStr.take(3).toLongOrNull() ?: 0L)
            }
            val text = match.groupValues[4].trim()
            if (text.isNotEmpty()) {
                out.add(LyricLine(startMs = (min * 60L + sec) * 1000L + fracMs, text = text))
            }
        }
        return out.sortedBy { it.startMs }
    }

    companion object {
        fun activeIndexAt(lines: List<LyricLine>, positionMs: Long): Int {
            var idx = -1
            for (i in lines.indices) {
                if (lines[i].startMs <= positionMs + 120L) idx = i else break
            }
            return idx
        }

        fun estimateBestPartMs(lyrics: LyricsResult?): Long? {
            if (lyrics == null || !lyrics.isSynced || lyrics.lines.size < 6) return null
            val counts = mutableMapOf<String, Int>()
            val firstMs = mutableMapOf<String, Long>()
            for (l in lyrics.lines) {
                val norm = l.text.lowercase().replace(Regex("[^a-z0-9 ]"), "").trim()
                if (norm.length < 8) continue
                counts[norm] = (counts[norm] ?: 0) + 1
                if (norm !in firstMs && l.startMs > 15_000L) firstMs[norm] = l.startMs
            }
            val top = counts.entries.maxByOrNull { it.value } ?: return null
            return if (top.value >= 2) firstMs[top.key] else null
        }

        private val sinhalaConsonants = mapOf(
            'ක' to "k", 'ඛ' to "kh", 'ග' to "g", 'ඝ' to "gh", 'ඟ' to "ng",
            'ච' to "ch", 'ඡ' to "chh", 'ජ' to "j", 'ඣ' to "jh", 'ඤ' to "ny",
            'ට' to "t", 'ඨ' to "th", 'ඩ' to "d", 'ඪ' to "dh", 'ණ' to "n", 'ඬ' to "nd",
            'ත' to "th", 'ථ' to "th", 'ද' to "d", 'ධ' to "dh", 'න' to "n", 'ඳ' to "nd",
            'ප' to "p", 'ඵ' to "ph", 'බ' to "b", 'භ' to "bh", 'ම' to "m", 'ඹ' to "mb",
            'ය' to "y", 'ර' to "r", 'ල' to "l", 'ව' to "v",
            'ශ' to "sh", 'ෂ' to "sh", 'ස' to "s", 'හ' to "h", 'ළ' to "l", 'ෆ' to "f",
        )
        private val sinhalaVowels = mapOf(
            'අ' to "a", 'ආ' to "aa", 'ඇ' to "ae", 'ඈ' to "aae", 'ඉ' to "i", 'ඊ' to "ee",
            'උ' to "u", 'ඌ' to "oo", 'එ' to "e", 'ඒ' to "ee", 'ඔ' to "o", 'ඕ' to "oo",
        )
        private val sinhalaPillam = mapOf(
            '්' to "", 'ා' to "aa", 'ැ' to "ae", 'ෑ' to "aae", 'ි' to "i", 'ී' to "ee",
            'ු' to "u", 'ූ' to "oo", 'ෙ' to "e", 'ේ' to "ee", 'ො' to "o", 'ෝ' to "oo",
            'ං' to "ng", 'ඃ' to "h",
        )

        fun romaniseIfNonLatin(text: String): String? {
            if (text.none { it in '\u0D80'..'\u0DFF' }) return null
            val sb = StringBuilder()
            var i = 0
            while (i < text.length) {
                val ch = text[i]
                val cons = sinhalaConsonants[ch]
                if (cons != null) {
                    val next = text.getOrNull(i + 1)
                    val p = if (next != null) sinhalaPillam[next] else null
                    if (p != null) {
                        sb.append(cons).append(p)
                        i += 2
                    } else {
                        sb.append(cons).append('a')
                        i++
                    }
                } else {
                    sb.append(sinhalaVowels[ch] ?: sinhalaPillam[ch] ?: ch)
                    i++
                }
            }
            return sb.toString().trim().ifEmpty { null }
        }
    }
}
