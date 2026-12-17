package com.vibenova.app.data

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import okhttp3.OkHttpClient
import okhttp3.Request

object ExternalTools {
    const val APP_VERSION = "1.0.0"
    const val GITHUB_AVATAR_URL = "https://github.com/TharushaAkash.png"
    const val DOWNLOADER_RELEASES_URL =
        "https://github.com/TharushaAkash/MP3-MP4-downloader/releases"
    private const val UPDATE_API_URL =
        "https://api.github.com/repos/TharushaAkash/VibeNova/releases/latest"

    private val json = Json { ignoreUnknownKeys = true; isLenient = true }

    private val candidateDownloaderPackages = listOf(
        "com.tharusha.mediadownloader",
        "com.velograb.app",
        "com.tharusha.velograb",
        "com.tharushaakash.velograb",
        "com.example.velograb",
        "com.velograb.downloader",
        "com.tharusha.mp3mp4downloader",
        "com.tharushaakash.mp3mp4downloader",
        "com.example.mp3_mp4_downloader",
        "com.mp3mp4.downloader",
    )

    suspend fun checkForUpdate(okHttp: OkHttpClient): AppUpdateInfo? = withContext(Dispatchers.IO) {
        runCatching {
            val req = Request.Builder()
                .url(UPDATE_API_URL)
                .header("Accept", "application/vnd.github+json")
                .header("User-Agent", "VibeNova/$APP_VERSION")
                .build()
            okHttp.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) return@withContext null
                val raw = resp.body?.string() ?: return@withContext null
                val obj = json.parseToJsonElement(raw).jsonObject
                val tag = obj["tag_name"]?.jsonPrimitive?.contentOrNull?.trimStart('v') ?: return@withContext null
                val htmlUrl = obj["html_url"]?.jsonPrimitive?.contentOrNull ?: return@withContext null
                val notes = obj["body"]?.jsonPrimitive?.contentOrNull.orEmpty()
                if (isNewerVersion(tag, APP_VERSION)) {
                    AppUpdateInfo(latestVersion = tag, releaseUrl = htmlUrl, notes = notes)
                } else {
                    null
                }
            }
        }.getOrNull()
    }

    private fun isNewerVersion(remote: String, local: String): Boolean {
        val r = remote.split(".").map { it.toIntOrNull() ?: 0 }
        val l = local.split(".").map { it.toIntOrNull() ?: 0 }
        for (i in 0 until maxOf(r.size, l.size)) {
            val rv = r.getOrElse(i) { 0 }
            val lv = l.getOrElse(i) { 0 }
            if (rv != lv) return rv > lv
        }
        return false
    }

    /**
     * Copies the song's YouTube Music URL to clipboard and tries to launch
     * VeloGrab (or companion MP3/MP4 downloader). Works on Android 11+ by
     * checking known package names AND dynamically querying installed launcher /
     * share targets whose label or package contains "velograb" or "mp3mp4".
     */
    fun launchExternalDownloader(context: Context, track: MusicTrack): Boolean {
        val songUrl = "https://music.youtube.com/watch?v=${track.videoId}"
        val clipboard = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
        clipboard?.setPrimaryClip(ClipData.newPlainText("VibeNova Song Link", songUrl))

        val pm = context.packageManager

        // 1. Find installed VeloGrab package (explicit candidates first, then dynamic launcher/share scan)
        val matchedPkg = findVeloGrabPackage(pm) ?: return false

        // 2. Prefer direct ACTION_SEND text/plain to VeloGrab if it handles share intents
        val shareIntent = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            `package` = matchedPkg
            putExtra(Intent.EXTRA_TEXT, songUrl)
            putExtra(Intent.EXTRA_SUBJECT, track.title)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        val canHandleShare = pm.queryIntentActivities(shareIntent, 0).isNotEmpty()
        if (canHandleShare) {
            runCatching {
                context.startActivity(shareIntent)
                return true
            }
        }

        // 3. Fallback: launch VeloGrab's main launcher activity (link is already copied to clipboard!)
        val launch = pm.getLaunchIntentForPackage(matchedPkg)
        if (launch != null) {
            launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            launch.putExtra(Intent.EXTRA_TEXT, songUrl)
            launch.putExtra("url", songUrl)
            runCatching {
                context.startActivity(launch)
                return true
            }
        }
        return false
    }

    private fun findVeloGrabPackage(pm: android.content.pm.PackageManager): String? {
        for (pkg in candidateDownloaderPackages) {
            if (pm.getLaunchIntentForPackage(pkg) != null) return pkg
        }
        val launcherIntent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val activities = runCatching { pm.queryIntentActivities(launcherIntent, 0) }.getOrDefault(emptyList())
        for (ri in activities) {
            val pkg = ri.activityInfo?.packageName ?: continue
            val label = runCatching { ri.loadLabel(pm).toString() }.getOrDefault("")
            if (pkg.contains("velograb", ignoreCase = true) ||
                label.contains("velograb", ignoreCase = true) ||
                pkg.contains("mp3mp4", ignoreCase = true) ||
                pkg.contains("mp3_mp4", ignoreCase = true)
            ) {
                return pkg
            }
        }
        val sendIntent = Intent(Intent.ACTION_SEND).setType("text/plain")
        val senders = runCatching { pm.queryIntentActivities(sendIntent, 0) }.getOrDefault(emptyList())
        for (ri in senders) {
            val pkg = ri.activityInfo?.packageName ?: continue
            val label = runCatching { ri.loadLabel(pm).toString() }.getOrDefault("")
            if (pkg.contains("velograb", ignoreCase = true) ||
                label.contains("velograb", ignoreCase = true)
            ) {
                return pkg
            }
        }
        return null
    }

    fun shareTrack(context: Context, track: MusicTrack) {
        val songUrl = "https://music.youtube.com/watch?v=${track.videoId}"
        val clipboard = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
        clipboard?.setPrimaryClip(ClipData.newPlainText("VibeNova Song Link", songUrl))
        shareText(context, "${track.title} – ${track.artist}\n$songUrl", "Share song")
    }

    fun shareText(context: Context, text: String, chooserTitle: String = "Share") {
        runCatching {
            val send = Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_TEXT, text)
            }
            val chooser = Intent.createChooser(send, chooserTitle).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(chooser)
        }
    }

    fun openUrl(context: Context, url: String) {
        runCatching {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
        }
    }
}
