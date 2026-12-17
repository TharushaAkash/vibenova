package com.vibenova.app.ui

import android.Manifest
import android.annotation.SuppressLint
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.isActive
import kotlinx.coroutines.withContext
import kotlin.math.sqrt
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.GraphicEq
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import com.vibenova.app.data.InnerTubeClient
import com.vibenova.app.data.LyricsRepository
import com.vibenova.app.data.MusicTrack
import com.vibenova.app.data.SearchFilter
import kotlinx.coroutines.launch
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.sin

/**
 * Samsung-style Song Search overlay (Requirement 11):
 * - Multi-ring glowing sonar wave animation reacting LIVE to microphone RMS amplitude
 * - Captures sung/played lyrics via SpeechRecognizer -> identifies exact song via Gemini AI
 *   -> fetches instant playable YouTube Music match!
 */
@Composable
fun SongSearchOverlay(
    accent: Color,
    innerTube: InnerTubeClient,
    lyricsRepo: LyricsRepository,
    onPlayTrack: (MusicTrack) -> Unit,
    onDismiss: () -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    var hasPermission by remember {
        mutableStateOf(
            ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) ==
                PackageManager.PERMISSION_GRANTED,
        )
    }
    var isListening by remember { mutableStateOf(false) }
    var isIdentifying by remember { mutableStateOf(false) }
    var heardText by remember { mutableStateOf("") }
    var statusText by remember { mutableStateOf("Tap the orb to listen to music") }
    var rawRms by remember { mutableFloatStateOf(0f) }
    var matchedTrack by remember { mutableStateOf<MusicTrack?>(null) }
    var recordJob by remember { mutableStateOf<Job?>(null) }
    var stopEarlyRequested by remember { mutableStateOf(false) }

    val smoothRms by animateFloatAsState(
        targetValue = if (isListening) rawRms.coerceIn(0f, 1f) else 0f,
        animationSpec = tween(120),
        label = "rms",
    )

    fun buildWavBytes(pcmData: ByteArray, sampleRate: Int = 16000): ByteArray {
        val header = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN)
        header.put("RIFF".toByteArray(Charsets.US_ASCII))
        header.putInt(36 + pcmData.size)
        header.put("WAVE".toByteArray(Charsets.US_ASCII))
        header.put("fmt ".toByteArray(Charsets.US_ASCII))
        header.putInt(16) // PCM chunk size
        header.putShort(1) // PCM format
        header.putShort(1) // Mono
        header.putInt(sampleRate)
        header.putInt(sampleRate * 2)
        header.putShort(2)
        header.putShort(16)
        header.put("data".toByteArray(Charsets.US_ASCII))
        header.putInt(pcmData.size)
        return header.array() + pcmData
    }

    @SuppressLint("MissingPermission")
    fun startListening() {
        recordJob?.cancel()
        matchedTrack = null
        heardText = ""
        stopEarlyRequested = false
        isListening = true
        isIdentifying = false
        statusText = "Listening to music... (8s)"

        recordJob = scope.launch {
            val sampleRate = 16000
            val minBuf = AudioRecord.getMinBufferSize(
                sampleRate,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
            ).coerceAtLeast(4096)

            val pcmOut = ByteArrayOutputStream()
            val capturedBytes: ByteArray? = withContext(Dispatchers.IO) {
                val recorder = runCatching {
                    AudioRecord(
                        MediaRecorder.AudioSource.MIC,
                        sampleRate,
                        AudioFormat.CHANNEL_IN_MONO,
                        AudioFormat.ENCODING_PCM_16BIT,
                        minBuf * 2,
                    )
                }.getOrNull()
                if (recorder == null || recorder.state != AudioRecord.STATE_INITIALIZED) {
                    runCatching { recorder?.release() }
                    return@withContext null
                }
                try {
                    recorder.startRecording()
                    val shortBuf = ShortArray(1024)
                    val byteBuf = ByteArray(shortBuf.size * 2)
                    val startMs = System.currentTimeMillis()
                    val maxDurationMs = 8000L
                    while (isActive && !stopEarlyRequested) {
                        val elapsed = System.currentTimeMillis() - startMs
                        if (elapsed >= maxDurationMs) break
                        val remSec = ((maxDurationMs - elapsed) / 1000L + 1L).coerceIn(1L, 8L)
                        val read = recorder.read(shortBuf, 0, shortBuf.size)
                        if (read > 0) {
                            var sumSq = 0.0
                            for (i in 0 until read) {
                                val s = shortBuf[i]
                                sumSq += s.toDouble() * s.toDouble()
                                byteBuf[i * 2] = (s.toInt() and 0xFF).toByte()
                                byteBuf[i * 2 + 1] = ((s.toInt() shr 8) and 0xFF).toByte()
                            }
                            pcmOut.write(byteBuf, 0, read * 2)
                            val rms = (sqrt(sumSq / read) / 6500.0).toFloat().coerceIn(0f, 1f)
                            withContext(Dispatchers.Main) {
                                rawRms = rms
                                statusText = if (elapsed > 3000L) {
                                    "Listening to music... (${remSec}s · tap orb to identify now)"
                                } else {
                                    "Listening to music... (${remSec}s)"
                                }
                            }
                        }
                    }
                    runCatching { recorder.stop() }
                    pcmOut.toByteArray()
                } finally {
                    runCatching { recorder.release() }
                }
            }

            isListening = false
            rawRms = 0f

            if (capturedBytes == null || capturedBytes.size < 8000) {
                statusText = "Couldn't access microphone. Tap the orb to try again."
                return@launch
            }

            isIdentifying = true
            statusText = "Analyzing audio with Gemini AI..."
            val wavBytes = buildWavBytes(capturedBytes, sampleRate)
            val aiGuess = runCatching { lyricsRepo.identifySongFromAudioWav(wavBytes) }.getOrNull()
            if (aiGuess.isNullOrBlank()) {
                isIdentifying = false
                statusText = "Couldn't recognize that song. Hold closer to the speaker and tap to retry."
                return@launch
            }

            heardText = aiGuess
            statusText = "Matched: $aiGuess"
            val page = runCatching { innerTube.searchStructured(aiGuess, SearchFilter.SONGS) }.getOrNull()
            val found = page?.flatItems?.firstOrNull { it.track != null }?.track
            isIdentifying = false
            if (found != null) {
                matchedTrack = found
                statusText = "Match found!"
            } else {
                statusText = "Heard \"$aiGuess\", but no playable match found. Tap to retry."
            }
        }
    }

    val permLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission(),
    ) { granted ->
        hasPermission = granted
        if (granted) startListening() else statusText = "Microphone permission needed for Song Search"
    }

    LaunchedEffect(Unit) {
        if (hasPermission) {
            startListening()
        } else {
            permLauncher.launch(Manifest.permission.RECORD_AUDIO)
        }
    }

    DisposableEffect(Unit) {
        onDispose {
            stopEarlyRequested = true
            recordJob?.cancel()
        }
    }

    val infinite = rememberInfiniteTransition(label = "song_search_anim")
    val wavePhase by infinite.animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(tween(2400, easing = LinearEasing), RepeatMode.Restart),
        label = "wave",
    )
    val breath by infinite.animateFloat(
        initialValue = 0.94f,
        targetValue = 1.08f,
        animationSpec = infiniteRepeatable(tween(1100, easing = FastOutSlowInEasing), RepeatMode.Reverse),
        label = "breath",
    )

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(
                Brush.verticalGradient(
                    listOf(Color(0xFF0A0A12), accent.copy(alpha = 0.22f), Color(0xFF06060A)),
                ),
            )
            .statusBarsPadding()
            .navigationBarsPadding()
            .padding(20.dp),
    ) {
        // Top Close Button
        Row(
            modifier = Modifier.fillMaxWidth().align(Alignment.TopCenter),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text("Song Search", color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.ExtraBold, modifier = Modifier.weight(1f))
            FrostedCircleButton(size = 40.dp, onClick = onDismiss) {
                Icon(Icons.Rounded.Close, contentDescription = "Close", tint = Color.White)
            }
        }

        // Center Samsung-style Animated Sonar Orb + Live Reactive Wave Rings
        Column(
            modifier = Modifier.align(Alignment.Center).fillMaxWidth(),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Box(
                modifier = Modifier
                    .size(290.dp)
                    .clickable {
                        if (hasPermission) {
                            if (isListening) {
                                stopEarlyRequested = true
                            } else if (!isIdentifying) {
                                startListening()
                            }
                        } else {
                            permLauncher.launch(Manifest.permission.RECORD_AUDIO)
                        }
                    },
                contentAlignment = Alignment.Center,
            ) {
                Canvas(modifier = Modifier.fillMaxSize()) {
                    val center = Offset(size.width / 2f, size.height / 2f)
                    val maxR = size.minDimension * 0.49f
                    val baseR = size.minDimension * 0.20f

                    // 4 concentric expanding sonar ripples reacting to live RMS!
                    for (i in 0..3) {
                        val p = (wavePhase + i * 0.25f) % 1f
                        val radius = baseR + (maxR - baseR) * p + (smoothRms * 26f)
                        val alpha = ((1f - p) * (if (isListening) 0.55f + smoothRms * 0.35f else 0.18f)).coerceIn(0f, 0.9f)
                        drawCircle(
                            color = accent.copy(alpha = alpha),
                            radius = radius,
                            center = center,
                            style = Stroke(width = if (isListening) 3.5f + smoothRms * 4f else 2f),
                        )
                    }

                    // Soft radial aura glow
                    val glowR = baseR * (if (isListening) breath + smoothRms * 0.35f else 1.05f)
                    drawCircle(
                        brush = Brush.radialGradient(
                            colors = listOf(accent.copy(alpha = 0.45f), Color.Transparent),
                            center = center,
                            radius = glowR * 1.65f,
                        ),
                        radius = glowR * 1.65f,
                        center = center,
                    )
                }

                // Glowing Center Orb with Animated EQ Bars / Mic Icon
                Box(
                    modifier = Modifier
                        .size(106.dp)
                        .clip(CircleShape)
                        .background(
                            Brush.linearGradient(
                                listOf(accent, Color(0xFFFF4E78), Color(0xFF9C7CFF)),
                            ),
                        )
                        .border(2.dp, Color.White.copy(alpha = 0.45f), CircleShape),
                    contentAlignment = Alignment.Center,
                ) {
                    if (isIdentifying) {
                        CircularProgressIndicator(color = Color.White, strokeWidth = 3.dp, modifier = Modifier.size(36.dp))
                    } else if (isListening) {
                        Row(
                            horizontalArrangement = Arrangement.spacedBy(5.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            for (b in 0..4) {
                                val h = 14f + 26f * abs(sin((wavePhase * 2 * PI + b * 0.85).toFloat())) * (0.45f + smoothRms * 0.85f)
                                Box(
                                    modifier = Modifier
                                        .width(5.dp)
                                        .height(h.dp)
                                        .clip(RoundedCornerShape(4.dp))
                                        .background(Color.White),
                                )
                            }
                        }
                    } else {
                        Icon(Icons.Rounded.Mic, contentDescription = "Listen", tint = Color.White, modifier = Modifier.size(44.dp))
                    }
                }
            }

            Spacer(Modifier.height(18.dp))
            Text(
                text = statusText,
                color = Color.White,
                fontSize = 19.sp,
                fontWeight = FontWeight.Bold,
                textAlign = TextAlign.Center,
            )
            if (heardText.isNotBlank()) {
                Spacer(Modifier.height(8.dp))
                Text(
                    text = "\"$heardText\"",
                    color = VibeColors.TextSecondary,
                    fontSize = 14.sp,
                    textAlign = TextAlign.Center,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }

            // Matched Song Result Card with 1-tap Play Now!
            matchedTrack?.let { tr ->
                Spacer(Modifier.height(22.dp))
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(22.dp))
                        .background(Color(0xE6181820))
                        .border(1.dp, accent.copy(alpha = 0.55f), RoundedCornerShape(22.dp))
                        .clickable {
                            onPlayTrack(tr)
                            onDismiss()
                        }
                        .padding(14.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    HdCoverImage(
                        url = tr.thumbnailUrl,
                        contentDescription = tr.title,
                        contentScale = ContentScale.Crop,
                        modifier = Modifier.size(62.dp).clip(RoundedCornerShape(14.dp)).background(VibeColors.SurfaceElevated),
                    )
                    Spacer(Modifier.width(14.dp))
                    Column(modifier = Modifier.weight(1f)) {
                        Text(tr.title, color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.ExtraBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text(tr.artist, color = VibeColors.TextSecondary, fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    Button(
                        onClick = {
                            onPlayTrack(tr)
                            onDismiss()
                        },
                        colors = ButtonDefaults.buttonColors(containerColor = accent, contentColor = Color.Black),
                        shape = RoundedCornerShape(18.dp),
                    ) {
                        Icon(Icons.Rounded.PlayArrow, contentDescription = null, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(4.dp))
                        Text("Play", fontWeight = FontWeight.Bold)
                    }
                }
            }
        }

        // Bottom hint pill
        Row(
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .clip(RoundedCornerShape(20.dp))
                .background(Color.White.copy(alpha = 0.08f))
                .padding(horizontal = 16.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(Icons.Rounded.GraphicEq, contentDescription = null, tint = accent, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(8.dp))
            Text("Powered by VibeNova AI Song Recognition", color = VibeColors.TextSecondary, fontSize = 12.sp)
        }
    }
}
