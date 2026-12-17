package com.vibenova.app.data

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.nfc.NdefMessage
import android.nfc.NdefRecord
import android.nfc.NfcAdapter
import android.nfc.Tag
import android.nfc.tech.Ndef
import android.nfc.tech.NdefFormatable
import android.os.Build
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

sealed class NfcDeepLink {
    data class Jam(val hostAddress: String, val code: String) : NfcDeepLink()
    data class Playlist(val title: String, val videoIds: List<String>) : NfcDeepLink()
}

/**
 * Android NFC tap-to-share manager for VibeNova:
 * - Share a **VibeJam** (`vibenova://jam/<hostIp>:<port>/<code>`) via NFC tap
 * - Share a **Playlist** (`vibenova://playlist/<title>/<vid1,vid2,...>`) via NFC tap
 * - Receives incoming `ACTION_NDEF_DISCOVERED` / `ACTION_VIEW` intents in `MainActivity`
 *   and dispatches them to the UI to auto-join the Jam or open the Playlist!
 */
object NfcShareManager {
    private val _pendingLink = MutableStateFlow<NfcDeepLink?>(null)
    val pendingLink: StateFlow<NfcDeepLink?> = _pendingLink.asStateFlow()

    fun isNfcAvailable(context: Context): Boolean =
        runCatching { NfcAdapter.getDefaultAdapter(context) != null }.getOrDefault(false)

    fun isNfcEnabled(context: Context): Boolean =
        runCatching { NfcAdapter.getDefaultAdapter(context)?.isEnabled == true }.getOrDefault(false)

    fun buildJamUri(hostAddress: String, code: String): String =
        "vibenova://jam/$hostAddress/$code"

    fun buildPlaylistUri(title: String, tracks: List<MusicTrack>): String {
        val safeTitle = Uri.encode(title.take(40))
        val ids = tracks.map { it.videoId }
            .filter { !it.startsWith("content://") && !it.startsWith("file://") }
            .take(20)
            .joinToString(",")
        return "vibenova://playlist/$safeTitle/$ids"
    }

    fun handleIncomingIntent(intent: Intent?) {
        if (intent == null) return
        val uriStr = when (intent.action) {
            NfcAdapter.ACTION_NDEF_DISCOVERED -> {
                @Suppress("DEPRECATION")
                val msgs = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableArrayExtra(NfcAdapter.EXTRA_NDEF_MESSAGES, NdefMessage::class.java)
                } else {
                    intent.getParcelableArrayExtra(NfcAdapter.EXTRA_NDEF_MESSAGES)?.mapNotNull { it as? NdefMessage }?.toTypedArray()
                }
                msgs?.firstOrNull()?.records?.firstOrNull()?.toUri()?.toString() ?: intent.dataString
            }
            Intent.ACTION_VIEW -> intent.dataString
            else -> null
        } ?: return

        parseUri(uriStr)?.let { _pendingLink.value = it }
    }

    fun consumePendingLink() {
        _pendingLink.value = null
    }

    fun parseUri(raw: String): NfcDeepLink? {
        val uri = runCatching { Uri.parse(raw) }.getOrNull() ?: return null
        if (!uri.scheme.equals("vibenova", ignoreCase = true)) return null
        val host = uri.host ?: return null
        val segs = uri.pathSegments.orEmpty()
        return when (host.lowercase()) {
            "jam" -> {
                val addr = segs.getOrNull(0) ?: return null
                val code = segs.getOrNull(1).orEmpty()
                NfcDeepLink.Jam(hostAddress = addr, code = code)
            }
            "playlist" -> {
                val title = Uri.decode(segs.getOrNull(0) ?: "Shared Playlist")
                val ids = segs.getOrNull(1).orEmpty().split(",").filter { it.length >= 6 }
                if (ids.isEmpty()) null else NfcDeepLink.Playlist(title = title, videoIds = ids)
            }
            else -> null
        }
    }

    /**
     * Enables NFC Reader/Write mode on [activity] to write [uriString] to an NFC
     * tag or peer device when tapped together.
     */
    fun startNfcTapSession(
        activity: Activity,
        uriString: String,
        onStatus: (String) -> Unit,
    ) {
        val adapter = NfcAdapter.getDefaultAdapter(activity)
        if (adapter == null) {
            onStatus("NFC hardware not available on this phone")
            return
        }
        if (!adapter.isEnabled) {
            onStatus("Turn on NFC in phone Settings to tap & share")
            return
        }
        val message = NdefMessage(arrayOf(NdefRecord.createUri(uriString)))
        val flags = NfcAdapter.FLAG_READER_NFC_A or
            NfcAdapter.FLAG_READER_NFC_B or
            NfcAdapter.FLAG_READER_NFC_F or
            NfcAdapter.FLAG_READER_NFC_V
        runCatching {
            adapter.enableReaderMode(
                activity,
                { tag: Tag ->
                    val written = writeNdefToTag(tag, message)
                    activity.runOnUiThread {
                        if (written) {
                            onStatus("Shared via NFC! Tap complete.")
                            stopNfcTapSession(activity)
                        } else {
                            // Also try reading if peer is presenting a VibeNova NDEF tag
                            readNdefFromTag(tag)?.let { parsed ->
                                _pendingLink.value = parsed
                                onStatus("Received VibeNova NFC link!")
                                stopNfcTapSession(activity)
                            } ?: onStatus("Hold phones/tag steady and try again")
                        }
                    }
                },
                flags,
                null,
            )
            onStatus("Ready! Hold phones or NFC tag back-to-back...")
        }.onFailure {
            onStatus("NFC error: ${it.message}")
        }
    }

    fun stopNfcTapSession(activity: Activity) {
        runCatching {
            NfcAdapter.getDefaultAdapter(activity)?.disableReaderMode(activity)
        }
    }

    private fun writeNdefToTag(tag: Tag, message: NdefMessage): Boolean {
        return runCatching {
            val ndef = Ndef.get(tag)
            if (ndef != null) {
                ndef.connect()
                val ok = if (ndef.isWritable) {
                    ndef.writeNdefMessage(message)
                    true
                } else {
                    false
                }
                ndef.close()
                ok
            } else {
                val fmt = NdefFormatable.get(tag) ?: return@runCatching false
                fmt.connect()
                fmt.format(message)
                fmt.close()
                true
            }
        }.getOrDefault(false)
    }

    private fun readNdefFromTag(tag: Tag): NfcDeepLink? {
        return runCatching {
            val ndef = Ndef.get(tag) ?: return@runCatching null
            ndef.connect()
            val msg = ndef.ndefMessage ?: ndef.cachedNdefMessage
            ndef.close()
            val uri = msg?.records?.firstOrNull()?.toUri()?.toString() ?: return@runCatching null
            parseUri(uri)
        }.getOrNull()
    }
}
