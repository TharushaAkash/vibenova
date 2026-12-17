package com.vibenova.app.player

import android.content.ComponentName
import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import androidx.core.content.ContextCompat
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.session.MediaController
import androidx.media3.session.SessionToken
import com.vibenova.app.data.AudioQualityTier
import com.vibenova.app.data.InnerTubeClient
import com.vibenova.app.data.LocalLibraryStore
import com.vibenova.app.data.LyricsRepository
import com.vibenova.app.data.LyricsResult
import com.vibenova.app.data.MusicTrack
import com.vibenova.app.data.ResolvedStream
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

enum class RepeatMode { OFF, ALL, ONE }

data class PlaybackUiState(
    val queue: List<MusicTrack> = emptyList(),
    val currentIndex: Int = -1,
    val currentStream: ResolvedStream? = null,
    val isPlaying: Boolean = false,
    val isBuffering: Boolean = false,
    val positionMs: Long = 0L,
    val durationMs: Long = 0L,
    val shuffleEnabled: Boolean = false,
    val repeatMode: RepeatMode = RepeatMode.OFF,
    val lyrics: LyricsResult? = null,
    val lyricsLoading: Boolean = false,
    val bestPartMs: Long? = null,
    val sleepTimerRemainingMs: Long? = null,
    val sleepAtEndOfTrack: Boolean = false,
    val qualityTier: AudioQualityTier = AudioQualityTier.HIGH,
    val errorMessage: String? = null,
    val sourceLabel: String = "Up Next",
) {
    val currentTrack: MusicTrack?
        get() = queue.getOrNull(currentIndex)
    val hasSleepTimer: Boolean
        get() = sleepAtEndOfTrack || (sleepTimerRemainingMs != null && sleepTimerRemainingMs > 0L)
}

class PlayerManager(
    private val context: Context,
    private val innerTube: InnerTubeClient,
    private val lyricsRepo: LyricsRepository,
    private val libraryStore: LocalLibraryStore,
) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val _state = MutableStateFlow(PlaybackUiState())
    val state: StateFlow<PlaybackUiState> = _state.asStateFlow()

    private var controller: MediaController? = null
    private var positionTickerJob: Job? = null
    private var resolveJob: Job? = null
    private var lyricsJob: Job? = null
    private var sleepTimerJob: Job? = null
    private val failedClientsForTrack = mutableSetOf<String>()

    fun connect() {
        if (controller != null) return
        val token = SessionToken(context, ComponentName(context, VibeNovaPlaybackService::class.java))
        val future = MediaController.Builder(context, token).buildAsync()
        future.addListener(
            {
                runCatching {
                    val c = future.get()
                    controller = c
                    attachListener(c)
                    startPositionTicker()
                }
            },
            ContextCompat.getMainExecutor(context),
        )
    }

    private fun attachListener(c: MediaController) {
        c.addListener(
            object : Player.Listener {
                override fun onIsPlayingChanged(isPlaying: Boolean) {
                    _state.update { it.copy(isPlaying = isPlaying) }
                }

                override fun onPlaybackStateChanged(playbackState: Int) {
                    val buffering = playbackState == Player.STATE_BUFFERING
                    val dur = c.duration.takeIf { it > 0L } ?: _state.value.durationMs
                    _state.update { it.copy(isBuffering = buffering, durationMs = dur) }
                    if (playbackState == Player.STATE_ENDED) {
                        onTrackEnded()
                    }
                }

                override fun onPlayerError(error: PlaybackException) {
                    val failedClient = _state.value.currentStream?.clientUsed
                    val curIdx = _state.value.currentIndex
                    if (failedClient != null && failedClient != "LOCAL" && failedClientsForTrack.size < 3 && curIdx >= 0) {
                        failedClientsForTrack.add(failedClient)
                        innerTube.clearStreamCache()
                        playIndex(curIdx, resetFailedClients = false)
                        return
                    }
                    _state.update {
                        it.copy(
                            isBuffering = false,
                            errorMessage = "Playback error: ${error.localizedMessage ?: "stream unavailable"}",
                        )
                    }
                }
            },
        )
    }

    private fun startPositionTicker() {
        positionTickerJob?.cancel()
        positionTickerJob = scope.launch {
            while (isActive) {
                val c = controller
                if (c != null && (c.isPlaying || c.playbackState == Player.STATE_BUFFERING)) {
                    val pos = c.currentPosition.coerceAtLeast(0L)
                    val dur = c.duration.takeIf { it > 0L } ?: _state.value.durationMs
                    _state.update { it.copy(positionMs = pos, durationMs = dur) }
                }
                delay(150L)
            }
        }
    }

    fun playTrackList(
        tracks: List<MusicTrack>,
        startIndex: Int = 0,
        sourceLabel: String = "Up Next",
    ) {
        if (tracks.isEmpty()) return
        val safeIdx = startIndex.coerceIn(0, tracks.lastIndex)
        _state.update {
            it.copy(
                queue = tracks,
                currentIndex = safeIdx,
                sourceLabel = sourceLabel,
                errorMessage = null,
            )
        }
        playIndex(safeIdx)
        // Auto-seed radio tracks if user tapped a single remote YouTube song
        if (tracks.size == 1) {
            val vid = tracks.first().videoId
            if (!vid.startsWith("content://") && !vid.startsWith("file://")) {
                seedRadioFor(vid)
            }
        }
    }

    fun playIndex(index: Int, resetFailedClients: Boolean = true) {
        val q = _state.value.queue
        if (index !in q.indices) return
        if (resetFailedClients) failedClientsForTrack.clear()
        val track = q[index]
        _state.update {
            it.copy(
                currentIndex = index,
                isBuffering = true,
                positionMs = 0L,
                durationMs = track.durationMs,
                errorMessage = null,
                lyrics = null,
                lyricsLoading = true,
            )
        }

        resolveJob?.cancel()
        resolveJob = scope.launch {
            try {
                val isLocalContent = track.videoId.startsWith("content://") || track.videoId.startsWith("file://")
                val streamUrl: String
                val streamObj: ResolvedStream?
                if (isLocalContent) {
                    streamUrl = track.videoId
                    streamObj = ResolvedStream(
                        videoId = track.videoId,
                        url = track.videoId,
                        mimeType = "audio/local",
                        bitrateBps = 320_000,
                        sampleRateHz = 48_000,
                        durationMs = track.durationMs,
                        expiresAtEpochSec = null,
                        clientUsed = "LOCAL",
                        userAgent = "",
                    )
                } else {
                    val effectiveTier = resolveActiveQualityTier()
                    val resolved = innerTube.resolveStream(
                        videoId = track.videoId,
                        quality = effectiveTier,
                        skipClients = failedClientsForTrack.toSet(),
                    )
                    streamUrl = resolved.url
                    streamObj = resolved
                }
                val c = controller
                val metadata = MediaMetadata.Builder()
                    .setTitle(track.title)
                    .setArtist(track.artist)
                    .apply {
                        track.highResThumbUrl?.let { setArtworkUri(Uri.parse(it)) }
                    }
                    .build()
                val mediaItem = MediaItem.Builder()
                    .setMediaId(track.videoId)
                    .setUri(streamUrl)
                    .setMediaMetadata(metadata)
                    .build()

                _state.update {
                    it.copy(
                        currentStream = streamObj,
                        durationMs = streamObj.durationMs.takeIf { d -> d > 0L } ?: track.durationMs,
                    )
                }

                if (c != null) {
                    c.setMediaItem(mediaItem)
                    c.prepare()
                    c.play()
                }
                libraryStore.recordPlay(track)
            } catch (e: Exception) {
                _state.update {
                    it.copy(
                        isBuffering = false,
                        errorMessage = "Could not play \"${track.title}\": ${e.message}",
                    )
                }
            }
        }

        lyricsJob?.cancel()
        lyricsJob = scope.launch {
            val sourcePref = libraryStore.state.value.lyricsSource
            val result = lyricsRepo.fetchLyrics(track, sourcePref)
            if (_state.value.currentTrack?.videoId == track.videoId) {
                val bestMs = LyricsRepository.estimateBestPartMs(result)
                _state.update { it.copy(lyrics = result, lyricsLoading = false, bestPartMs = bestMs) }
            }
        }
    }

    fun reloadLyricsForCurrent() {
        val track = _state.value.currentTrack ?: return
        _state.update { it.copy(lyrics = null, lyricsLoading = true) }
        lyricsJob?.cancel()
        lyricsJob = scope.launch {
            val result = lyricsRepo.fetchLyrics(track, libraryStore.state.value.lyricsSource)
            if (_state.value.currentTrack?.videoId == track.videoId) {
                val bestMs = LyricsRepository.estimateBestPartMs(result)
                _state.update { it.copy(lyrics = result, lyricsLoading = false, bestPartMs = bestMs) }
            }
        }
    }

    fun jumpToBestPart() {
        val best = _state.value.bestPartMs ?: return
        if (best > 5000L) seekTo(best)
    }

    fun playNext(track: MusicTrack) {
        _state.update { s ->
            val list = s.queue.toMutableList()
            val insertAt = (s.currentIndex + 1).coerceIn(0, list.size)
            list.add(insertAt, track)
            s.copy(queue = list)
        }
    }

    fun addToQueue(track: MusicTrack) {
        _state.update { s -> s.copy(queue = s.queue + track) }
    }

    fun startRadioFrom(track: MusicTrack) {
        playTrackList(listOf(track), startIndex = 0, sourceLabel = "Radio · ${track.title}")
    }

    fun setSleepTimer(durationMs: Long?, endOfTrack: Boolean = false) {
        sleepTimerJob?.cancel()
        if (endOfTrack) {
            _state.update { it.copy(sleepAtEndOfTrack = true, sleepTimerRemainingMs = null) }
            return
        }
        if (durationMs == null || durationMs <= 0L) {
            cancelSleepTimer()
            return
        }
        val totalDurationMs: Long = durationMs
        _state.update { it.copy(sleepAtEndOfTrack = false, sleepTimerRemainingMs = totalDurationMs) }
        sleepTimerJob = scope.launch {
            var rem: Long = totalDurationMs
            while (rem > 0L) {
                delay(1000L)
                rem = (rem - 1000L).coerceAtLeast(0L)
                _state.update { it.copy(sleepTimerRemainingMs = rem) }
            }
            controller?.pause()
            _state.update { it.copy(sleepTimerRemainingMs = null) }
        }
    }

    fun cancelSleepTimer() {
        sleepTimerJob?.cancel()
        _state.update { it.copy(sleepAtEndOfTrack = false, sleepTimerRemainingMs = null) }
    }

    private fun seedRadioFor(videoId: String) {
        scope.launch {
            runCatching {
                val radio = innerTube.getRadioTracks(videoId)
                val existingIds = _state.value.queue.map { it.videoId }.toSet()
                val additions = radio.filter { it.videoId !in existingIds }
                if (additions.isNotEmpty()) {
                    _state.update { it.copy(queue = it.queue + additions) }
                }
            }
        }
    }

    fun togglePlayPause() {
        val c = controller ?: return
        if (c.isPlaying) c.pause() else c.play()
    }

    fun seekTo(ms: Long) {
        val c = controller ?: return
        c.seekTo(ms.coerceAtLeast(0L))
        _state.update { it.copy(positionMs = ms.coerceAtLeast(0L)) }
    }

    fun skipNext() {
        val s = _state.value
        if (s.queue.isEmpty()) return
        val next = when {
            s.shuffleEnabled && s.queue.size > 1 -> (s.queue.indices - s.currentIndex).random()
            s.currentIndex + 1 < s.queue.size -> s.currentIndex + 1
            s.repeatMode == RepeatMode.ALL -> 0
            else -> return
        }
        playIndex(next)
    }

    fun skipPrevious() {
        val c = controller
        if (c != null && c.currentPosition > 3500L) {
            seekTo(0L)
            return
        }
        val s = _state.value
        if (s.currentIndex > 0) {
            playIndex(s.currentIndex - 1)
        } else {
            seekTo(0L)
        }
    }

    private fun onTrackEnded() {
        val s = _state.value
        if (s.sleepAtEndOfTrack) {
            cancelSleepTimer()
            controller?.pause()
            return
        }
        if (s.repeatMode == RepeatMode.ONE) {
            seekTo(0L)
            controller?.play()
        } else {
            skipNext()
        }
    }

    fun toggleShuffle() {
        _state.update { it.copy(shuffleEnabled = !it.shuffleEnabled) }
    }

    fun cycleRepeat() {
        _state.update {
            val next = when (it.repeatMode) {
                RepeatMode.OFF -> RepeatMode.ALL
                RepeatMode.ALL -> RepeatMode.ONE
                RepeatMode.ONE -> RepeatMode.OFF
            }
            it.copy(repeatMode = next)
        }
    }

    fun setSpeedAndPitch(speed: Float, pitch: Float) {
        controller?.setPlaybackParameters(
            PlaybackParameters(speed.coerceIn(0.5f, 2.0f), pitch.coerceIn(0.5f, 2.0f)),
        )
    }

    fun setQualityTier(tier: AudioQualityTier) {
        innerTube.clearStreamCache()
        _state.update { it.copy(qualityTier = tier) }
    }

    fun removeFromQueue(index: Int) {
        _state.update { s ->
            if (index !in s.queue.indices || index == s.currentIndex) return@update s
            val updated = s.queue.toMutableList().apply { removeAt(index) }
            val newCurrent = if (index < s.currentIndex) s.currentIndex - 1 else s.currentIndex
            s.copy(queue = updated, currentIndex = newCurrent)
        }
    }

    private fun resolveActiveQualityTier(): AudioQualityTier {
        val lib = libraryStore.state.value
        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
        val caps = cm?.getNetworkCapabilities(cm.activeNetwork)
        val isWifi = caps?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true ||
            caps?.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) == true
        return if (isWifi) lib.wifiQuality else lib.mobileQuality
    }

    fun clearError() {
        _state.update { it.copy(errorMessage = null) }
    }
}
