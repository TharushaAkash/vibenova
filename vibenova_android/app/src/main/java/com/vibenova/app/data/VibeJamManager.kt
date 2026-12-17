package com.vibenova.app.data

import com.vibenova.app.player.PlayerManager
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.Inet4Address
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.NetworkInterface
import java.net.ServerSocket
import java.net.Socket
import java.util.UUID
import java.util.concurrent.TimeUnit

@Serializable
data class JamParticipant(
    val id: String,
    val name: String,
    val isHost: Boolean = false,
)

@Serializable
data class JamTrackPayload(
    val videoId: String,
    val title: String,
    val artist: String,
    val thumbnailUrl: String? = null,
) {
    fun toMusicTrack() = MusicTrack(videoId, videoId, title, artist, 0L, thumbnailUrl)
    companion object {
        fun from(t: MusicTrack) = JamTrackPayload(t.videoId, t.title, t.artist, t.thumbnailUrl)
    }
}

@Serializable
data class JamStatePayload(
    val code: String,
    val hostAddress: String,
    val participants: List<JamParticipant>,
    val currentTrack: JamTrackPayload? = null,
    val isPlaying: Boolean = false,
    val positionMs: Long = 0L,
    val queueSize: Int = 0,
)

enum class JamRole { NONE, HOST, GUEST }

data class VibeJamUiState(
    val role: JamRole = JamRole.NONE,
    val code: String = "",
    val hostAddress: String = "",
    val participants: List<JamParticipant> = emptyList(),
    val myParticipantId: String = "",
    val syncedTrackTitle: String? = null,
    val statusMessage: String? = null,
    val errorMessage: String? = null,
) {
    val isActive: Boolean get() = role != JamRole.NONE
    val inviteText: String get() = "Join my VibeNova Jam! Code: $code\nHost: $hostAddress\nvibenova://jam/$hostAddress/$code"
}

/**
 * Spotify Jam–style collaborative listening session over local Wi-Fi/Hotspot,
 * strictly capped at [MAX_USERS] = 5 participants (1 Host + up to 4 Guests).
 */
object VibeJamManager {
    const val MAX_USERS = 5
    const val JAM_PORT = 47821
    const val DISCOVERY_PORT = 47822

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
    private val jsonMediaType = "application/json; charset=utf-8".toMediaType()
    private val http = OkHttpClient.Builder()
        .connectTimeout(4, TimeUnit.SECONDS)
        .readTimeout(5, TimeUnit.SECONDS)
        .build()

    private val _state = MutableStateFlow(VibeJamUiState())
    val state: StateFlow<VibeJamUiState> = _state.asStateFlow()

    private var serverSocket: ServerSocket? = null
    private var udpSocket: DatagramSocket? = null
    private var serverJob: Job? = null
    private var udpJob: Job? = null
    private var guestPollJob: Job? = null
    private var boundPlayer: PlayerManager? = null
    private var lastSyncedVideoId: String? = null
    private var lastSyncedIsPlaying: Boolean? = null
    private val guestLastSeenMs = java.util.concurrent.ConcurrentHashMap<String, Long>()
    private var reaperJob: Job? = null

    fun startHosting(hostName: String, playerManager: PlayerManager) {
        stopJam()
        boundPlayer = playerManager
        val cleanName = hostName.trim().take(24).ifEmpty { "Host" }
        val myId = UUID.randomUUID().toString().take(8)
        val ip = detectLocalIpv4() ?: "127.0.0.1"
        val hostAddr = "$ip:$JAM_PORT"
        val code = generateJamCode()

        _state.value = VibeJamUiState(
            role = JamRole.HOST,
            code = code,
            hostAddress = hostAddr,
            participants = listOf(JamParticipant(myId, cleanName, isHost = true)),
            myParticipantId = myId,
            statusMessage = "Jam live · Share code or Wi-Fi host address",
        )

        serverJob = scope.launch {
            runCatching {
                val ss = ServerSocket(JAM_PORT)
                serverSocket = ss
                while (isActive && !ss.isClosed) {
                    val client = runCatching { ss.accept() }.getOrNull() ?: break
                    launch { handleClientSocket(client) }
                }
            }.onFailure { err ->
                _state.update { it.copy(errorMessage = "Could not start Jam server: ${err.message}") }
            }
        }

        // Auto-prune disconnected guests (e.g. laptop closed app or left Wi-Fi) so Host UI refreshes live!
        guestLastSeenMs.clear()
        reaperJob?.cancel()
        reaperJob = scope.launch {
            while (isActive && _state.value.role == JamRole.HOST) {
                delay(3000L)
                val now = System.currentTimeMillis()
                val cur = _state.value.participants
                val alive = cur.filter { p ->
                    p.isHost || (now - (guestLastSeenMs[p.id] ?: now)) <= 8000L
                }
                if (alive.size != cur.size) {
                    _state.update { it.copy(participants = alive) }
                }
            }
        }

        // UDP LAN Discovery responder so guests can join using ONLY the 6-char Jam Code!
        udpJob = scope.launch {
            runCatching {
                val ds = DatagramSocket(DISCOVERY_PORT).apply {
                    broadcast = true
                    reuseAddress = true
                }
                udpSocket = ds
                val buf = ByteArray(512)
                while (isActive && !ds.isClosed) {
                    val pkt = DatagramPacket(buf, buf.size)
                    runCatching { ds.receive(pkt) }.onFailure { break }
                    val msg = String(pkt.data, 0, pkt.length, Charsets.UTF_8).trim()
                    if (msg.startsWith("VIBENOVA_FIND|")) {
                        val wanted = msg.removePrefix("VIBENOVA_FIND|").trim().uppercase()
                        if (wanted == "ANY" || wanted == code.uppercase()) {
                            val replyBytes = "VIBENOVA_HOST|$code|$ip|$JAM_PORT|$cleanName".toByteArray(Charsets.UTF_8)
                            val replyPkt = DatagramPacket(replyBytes, replyBytes.size, pkt.address, pkt.port)
                            runCatching { ds.send(replyPkt) }
                        }
                    }
                }
            }
        }
    }

    private suspend fun discoverHostByCode(code: String): String? {
        val upper = code.uppercase()
        // 1. Fast UDP broadcast try (700ms)
        val udpHit = runCatching {
            DatagramSocket().use { ds ->
                ds.broadcast = true
                ds.soTimeout = 600
                val payload = "VIBENOVA_FIND|$upper".toByteArray(Charsets.UTF_8)
                val targets = mutableListOf(InetAddress.getByName("255.255.255.255"))
                detectLocalIpv4()?.let { ip ->
                    val octs = ip.split(".")
                    if (octs.size == 4) {
                        runCatching { targets.add(InetAddress.getByName("${octs[0]}.${octs[1]}.${octs[2]}.255")) }
                    }
                }
                val buf = ByteArray(512)
                for (t in targets) {
                    runCatching { ds.send(DatagramPacket(payload, payload.size, t, DISCOVERY_PORT)) }
                }
                val respPkt = DatagramPacket(buf, buf.size)
                val got = runCatching { ds.receive(respPkt); true }.getOrDefault(false)
                if (got) {
                    val msg = String(respPkt.data, 0, respPkt.length, Charsets.UTF_8).trim()
                    if (msg.startsWith("VIBENOVA_HOST|")) {
                        val parts = msg.split("|")
                        if (parts.size >= 4 && parts[1].uppercase() == upper) {
                            val ip = parts[2].trim()
                            val port = parts[3].trim().ifEmpty { JAM_PORT.toString() }
                            if (ip.isNotEmpty()) return@use "$ip:$port"
                        }
                    }
                }
                null
            }
        }.getOrNull()
        if (udpHit != null) return udpHit

        // 2. Bulletproof parallel TCP /24 subnet scan on JAM_PORT (works even when UDP is blocked!)
        val localIp = detectLocalIpv4() ?: return null
        val octs = localIp.split(".")
        if (octs.size != 4) return null
        val prefix = "${octs[0]}.${octs[1]}.${octs[2]}"
        var found: String? = null
        kotlinx.coroutines.coroutineScope {
            for (start in 1..254 step 64) {
                if (found != null) break
                val end = minOf(254, start + 63)
                val jobs = (start..end).map { last ->
                    launch(Dispatchers.IO) {
                        if (found != null) return@launch
                        val ip = "$prefix.$last"
                        runCatching {
                            Socket().use { s ->
                                s.connect(InetSocketAddress(ip, JAM_PORT), 420)
                                s.soTimeout = 700
                                s.getOutputStream().write("GET /state HTTP/1.1\r\nHost: $ip\r\nConnection: close\r\n\r\n".toByteArray())
                                val raw = s.getInputStream().bufferedReader().readText()
                                val idx = raw.indexOf('{')
                                if (idx >= 0) {
                                    val st = json.decodeFromString<JamStatePayload>(raw.substring(idx))
                                    if (st.code.equals(upper, ignoreCase = true)) {
                                        found = "$ip:$JAM_PORT"
                                    }
                                }
                            }
                        }
                    }
                }
                jobs.forEach { it.join() }
            }
        }
        return found
    }

    fun joinJam(rawHostInput: String, guestName: String, playerManager: PlayerManager) {
        val cleaned = rawHostInput.trim()
            .removePrefix("vibenova://jam/")
            .substringBefore("/")
            .trim()
        if (cleaned.isEmpty()) {
            _state.update { it.copy(errorMessage = "Enter a 6-character Jam Code or Host IP (e.g. 192.168.1.10)") }
            return
        }
        val cleanName = guestName.trim().take(24).ifEmpty { "Guest" }
        val myId = UUID.randomUUID().toString().take(8)
        boundPlayer = playerManager

        scope.launch {
            val targetAddr = if (!cleaned.contains(".") && !cleaned.contains(":")) {
                discoverHostByCode(cleaned) ?: run {
                    _state.update {
                        it.copy(errorMessage = "Jam code \"$cleaned\" not found on this Wi-Fi. Check same Wi-Fi or enter Host IP.")
                    }
                    return@launch
                }
            } else {
                if (cleaned.contains(":")) cleaned else "$cleaned:$JAM_PORT"
            }

            val payload = json.encodeToString(JamParticipant(myId, cleanName, isHost = false))
            val req = Request.Builder()
                .url("http://$targetAddr/join")
                .header("Connection", "close")
                .post(payload.toRequestBody(jsonMediaType))
                .build()
            val joined = runCatching {
                http.newCall(req).execute().use { resp ->
                    val body = resp.body?.string().orEmpty()
                    if (resp.code == 409) {
                        _state.update { it.copy(errorMessage = "Jam is full ($MAX_USERS/$MAX_USERS users max)") }
                        return@use null
                    }
                    if (!resp.isSuccessful) {
                        _state.update { it.copy(errorMessage = "Unable to connect to Jam host") }
                        return@use null
                    }
                    json.decodeFromString<JamStatePayload>(body)
                }
            }.getOrNull()

            if (joined != null) {
                lastSyncedVideoId = null
                lastSyncedIsPlaying = null
                _state.value = VibeJamUiState(
                    role = JamRole.GUEST,
                    code = joined.code,
                    hostAddress = targetAddr,
                    participants = joined.participants,
                    myParticipantId = myId,
                    syncedTrackTitle = joined.currentTrack?.title,
                    statusMessage = "Connected to Jam (${joined.participants.size}/$MAX_USERS)",
                )
                applyHostSync(joined, playerManager)
                startGuestPolling(targetAddr, playerManager)
            }
        }
    }

    fun kickParticipant(participantId: String) {
        if (_state.value.role != JamRole.HOST) return
        _state.update { s ->
            s.copy(participants = s.participants.filterNot { it.id == participantId && !it.isHost })
        }
    }

    fun pushTrackToJam(track: MusicTrack) {
        val s = _state.value
        if (s.role == JamRole.HOST) {
            boundPlayer?.addToQueue(track)
            return
        }
        if (s.role != JamRole.GUEST) return
        scope.launch {
            runCatching {
                val body = json.encodeToString(JamTrackPayload.from(track))
                val req = Request.Builder()
                    .url("http://${s.hostAddress}/add")
                    .post(body.toRequestBody(jsonMediaType))
                    .build()
                http.newCall(req).execute().close()
            }
        }
    }

    fun stopJam(reason: String? = null) {
        val prev = _state.value
        if (prev.role == JamRole.GUEST && prev.hostAddress.isNotBlank() && reason == null) {
            scope.launch {
                runCatching {
                    val req = Request.Builder()
                        .url("http://${prev.hostAddress}/leave")
                        .header("Connection", "close")
                        .post(prev.myParticipantId.toRequestBody(jsonMediaType))
                        .build()
                    http.newCall(req).execute().close()
                }
            }
        }
        guestPollJob?.cancel()
        serverJob?.cancel()
        udpJob?.cancel()
        reaperJob?.cancel()
        guestLastSeenMs.clear()
        runCatching { serverSocket?.close() }
        runCatching { udpSocket?.close() }
        serverSocket = null
        udpSocket = null
        lastSyncedVideoId = null
        lastSyncedIsPlaying = null
        _state.value = VibeJamUiState(errorMessage = reason)
    }

    fun clearError() {
        _state.update { it.copy(errorMessage = null) }
    }

    private suspend fun applyHostSync(payload: JamStatePayload, playerManager: PlayerManager) {
        val hostTrack = payload.currentTrack ?: return
        if (hostTrack.videoId != lastSyncedVideoId) {
            lastSyncedVideoId = hostTrack.videoId
            lastSyncedIsPlaying = payload.isPlaying
            withContext(Dispatchers.Main) {
                playerManager.playTrackList(
                    listOf(hostTrack.toMusicTrack()),
                    0,
                    "VibeJam · ${payload.code}",
                )
            }
        } else if (lastSyncedIsPlaying != payload.isPlaying) {
            lastSyncedIsPlaying = payload.isPlaying
            withContext(Dispatchers.Main) {
                if (playerManager.state.value.isPlaying != payload.isPlaying) {
                    playerManager.togglePlayPause()
                }
            }
        }
    }

    private fun startGuestPolling(targetAddr: String, playerManager: PlayerManager) {
        guestPollJob?.cancel()
        guestPollJob = scope.launch {
            var failures = 0
            while (isActive && _state.value.role == JamRole.GUEST) {
                val ok = runCatching {
                    val req = Request.Builder()
                        .url("http://$targetAddr/state?id=${_state.value.myParticipantId}")
                        .header("Connection", "close")
                        .get()
                        .build()
                    http.newCall(req).execute().use { resp ->
                        if (!resp.isSuccessful) return@use false
                        val raw = resp.body?.string() ?: return@use false
                        val payload = json.decodeFromString<JamStatePayload>(raw)
                        if (payload.participants.none { it.id == _state.value.myParticipantId }) {
                            withContext(Dispatchers.Main) { stopJam("Removed from Jam by host") }
                            return@use true
                        }
                        _state.update {
                            it.copy(
                                participants = payload.participants,
                                syncedTrackTitle = payload.currentTrack?.title,
                                statusMessage = "Live Jam · ${payload.participants.size}/$MAX_USERS listening",
                            )
                        }
                        applyHostSync(payload, playerManager)
                        true
                    }
                }.getOrDefault(false)
                if (ok) {
                    failures = 0
                } else {
                    failures++
                    if (failures >= 2) {
                        withContext(Dispatchers.Main) { stopJam("Host ended the Jam session") }
                        break
                    }
                }
                delay(1500L)
            }
        }
    }

    private fun handleClientSocket(socket: Socket) {
        socket.use { sock ->
            sock.soTimeout = 4000
            val reader = BufferedReader(InputStreamReader(sock.getInputStream()))
            val requestLine = reader.readLine() ?: return
            val parts = requestLine.split(" ")
            if (parts.size < 2) return
            val method = parts[0]
            val path = parts[1]

            var contentLength = 0
            while (true) {
                val line = reader.readLine() ?: break
                if (line.isEmpty()) break
                if (line.startsWith("Content-Length:", ignoreCase = true)) {
                    contentLength = line.substringAfter(":").trim().toIntOrNull()?.coerceIn(0, 16_384) ?: 0
                }
            }

            val body = if (contentLength > 0) {
                val buf = CharArray(contentLength)
                val read = reader.read(buf, 0, contentLength)
                if (read > 0) String(buf, 0, read) else ""
            } else {
                ""
            }

            when {
                method == "GET" && path.startsWith("/state") -> {
                    val qId = path.substringAfter("id=", "").substringBefore("&").trim()
                    if (qId.isNotEmpty()) {
                        guestLastSeenMs[qId] = System.currentTimeMillis()
                    }
                    writeHttp(sock, 200, json.encodeToString(buildStatePayload()))
                }
                method == "POST" && path == "/join" -> {
                    val guest = runCatching { json.decodeFromString<JamParticipant>(body) }.getOrNull()
                    if (guest == null) {
                        writeHttp(sock, 400, """{"error":"invalid"}""")
                        return
                    }
                    val cur = _state.value.participants
                    if (cur.none { it.id == guest.id } && cur.size >= MAX_USERS) {
                        writeHttp(sock, 409, """{"error":"Jam is full ($MAX_USERS/$MAX_USERS)"}""")
                        return
                    }
                    guestLastSeenMs[guest.id] = System.currentTimeMillis()
                    if (cur.none { it.id == guest.id }) {
                        _state.update { s ->
                            s.copy(participants = (s.participants + guest.copy(isHost = false)).take(MAX_USERS))
                        }
                    }
                    writeHttp(sock, 200, json.encodeToString(buildStatePayload()))
                }
                method == "POST" && path == "/leave" -> {
                    val gid = body.trim()
                    _state.update { s -> s.copy(participants = s.participants.filterNot { it.id == gid && !it.isHost }) }
                    writeHttp(sock, 200, """{"ok":true}""")
                }
                method == "POST" && path == "/add" -> {
                    val tr = runCatching { json.decodeFromString<JamTrackPayload>(body) }.getOrNull()
                    if (tr != null) {
                        boundPlayer?.addToQueue(tr.toMusicTrack())
                        writeHttp(sock, 200, """{"ok":true}""")
                    } else {
                        writeHttp(sock, 400, """{"error":"bad track"}""")
                    }
                }
                else -> writeHttp(sock, 404, """{"error":"not found"}""")
            }
        }
    }

    private fun buildStatePayload(): JamStatePayload {
        val s = _state.value
        val pb = boundPlayer?.state?.value
        return JamStatePayload(
            code = s.code,
            hostAddress = s.hostAddress,
            participants = s.participants,
            currentTrack = pb?.currentTrack?.let { JamTrackPayload.from(it) },
            isPlaying = pb?.isPlaying ?: false,
            positionMs = pb?.positionMs ?: 0L,
            queueSize = pb?.queue?.size ?: 0,
        )
    }

    private fun writeHttp(sock: Socket, code: Int, jsonBody: String) {
        val statusText = when (code) {
            200 -> "OK"
            400 -> "Bad Request"
            404 -> "Not Found"
            409 -> "Conflict"
            else -> "Error"
        }
        val bytes = jsonBody.toByteArray(Charsets.UTF_8)
        val headers = "HTTP/1.1 $code $statusText\r\n" +
            "Content-Type: application/json; charset=utf-8\r\n" +
            "Content-Length: ${bytes.size}\r\n" +
            "Connection: close\r\n\r\n"
        val out = sock.getOutputStream()
        out.write(headers.toByteArray(Charsets.UTF_8))
        out.write(bytes)
        out.flush()
    }

    private fun generateJamCode(): String {
        val chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
        return (1..6).map { chars.random() }.joinToString("")
    }

    private fun detectLocalIpv4(): String? {
        return runCatching {
            val ifaces = NetworkInterface.getNetworkInterfaces()?.toList().orEmpty()
            for (iface in ifaces) {
                if (!iface.isUp || iface.isLoopback) continue
                for (addr in iface.inetAddresses.toList()) {
                    if (addr is Inet4Address && !addr.isLoopbackAddress) {
                        val ip = addr.hostAddress ?: continue
                        if (ip.startsWith("192.168.") || ip.startsWith("10.") || ip.startsWith("172.")) {
                            return@runCatching ip
                        }
                    }
                }
            }
            null
        }.getOrNull()
    }
}
