package com.vibenova.app.ui

import android.media.audiofx.BassBoost
import android.media.audiofx.Equalizer
import android.media.audiofx.LoudnessEnhancer
import android.media.audiofx.Virtualizer
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode as AnimRepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.media3.common.util.UnstableApi
import com.vibenova.app.player.PlayerManager
import com.vibenova.app.player.VibeNovaAudioProcessor
import kotlin.math.cos
import kotlin.math.pow
import kotlin.math.sin

enum class SoundFxPreset(val label: String) {
    FLAT("Flat"),
    BASS_BOOST("Bass boost"),
    SLOWED_REVERB("Slowed + reverb"),
    NIGHTCORE("Nightcore"),
    SPATIAL_8D("8D Spatial"),
    VOCAL("Vocal boost"),
    CONCERT_HALL("Concert Hall"),
    LOFI_CHILL("Lo-Fi Chill"),
    CLUB_EDM("Club / EDM"),
    STUDIO_CRISP("Studio Crisp"),
}

private enum class FxTab(val label: String) {
    SPATIAL_8D("8D"),
    TUNE("Tune"),
    EFFECTS("Effects"),
    EQUALIZER("EQ"),
}

/**
 * In-memory persisted Sound FX state so closing & reopening the Sound Effects
 * sheet remembers all active sliders, presets, 8D settings, and effects!
 */
private object SoundFxStore {
    var enabled by mutableStateOf(false)
    var activePreset by mutableStateOf(SoundFxPreset.FLAT)
    var linkedRate by mutableFloatStateOf(1.0f)
    var speed by mutableFloatStateOf(1.0f)
    var pitchSemitones by mutableFloatStateOf(0.0f)
    var reverb by mutableFloatStateOf(0.0f)
    var bassBoostDb by mutableFloatStateOf(0.0f)
    var trebleDb by mutableFloatStateOf(0.0f)
    var drive by mutableFloatStateOf(0.0f)
    var stereoWidth by mutableFloatStateOf(0.0f)
    var spatial8d by mutableFloatStateOf(0.0f)
    var turnSeconds by mutableFloatStateOf(10.0f)
    var earToEarPath by mutableStateOf(false)
    var riseAndFall by mutableFloatStateOf(0.0f)
    var roomSize by mutableFloatStateOf(0.45f)
    var bassInMiddle by mutableStateOf(true)
    var vocalBoost by mutableStateOf(false)
    var karaokeMode by mutableStateOf(false)
    var loFiMode by mutableStateOf(false)
    var nightCompressor by mutableStateOf(false)
    var concertHall by mutableStateOf(false)
    var surround3d by mutableStateOf(false)
    val eqBands = mutableStateListOf(0f, 0f, 0f, 0f, 0f)
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SoundEffectsBottomSheet(
    accent: Color,
    playerManager: PlayerManager,
    onDismiss: () -> Unit,
) {
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    var activeTab by remember { mutableStateOf(FxTab.TUNE) }

    val bassFx = remember { runCatching { BassBoost(0, 0) }.getOrNull() }
    val loudnessFx = remember { runCatching { LoudnessEnhancer(0) }.getOrNull() }
    val eqFx = remember { runCatching { Equalizer(0, 0) }.getOrNull() }
    @Suppress("DEPRECATION")
    val virtualizerFx = remember { runCatching { Virtualizer(0, 0) }.getOrNull() }

    @androidx.annotation.OptIn(UnstableApi::class)
    fun applyLiveDsp() {
        val en = SoundFxStore.enabled
        VibeNovaAudioProcessor.dspEnabled = en
        VibeNovaAudioProcessor.spatial8dEnabled = en && SoundFxStore.spatial8d > 0.01f
        VibeNovaAudioProcessor.spatial8dDepth = SoundFxStore.spatial8d
        VibeNovaAudioProcessor.spatial8dTurnSeconds = SoundFxStore.turnSeconds
        VibeNovaAudioProcessor.earToEarPath = SoundFxStore.earToEarPath
        VibeNovaAudioProcessor.roomSize = SoundFxStore.roomSize
        VibeNovaAudioProcessor.riseAndFall = SoundFxStore.riseAndFall
        VibeNovaAudioProcessor.bassInMiddle = SoundFxStore.bassInMiddle
        VibeNovaAudioProcessor.pcmBassBoostDb = SoundFxStore.bassBoostDb
        VibeNovaAudioProcessor.pcmTrebleDb = SoundFxStore.trebleDb
        VibeNovaAudioProcessor.pcmReverb = SoundFxStore.reverb
        VibeNovaAudioProcessor.pcmDrive = SoundFxStore.drive
        VibeNovaAudioProcessor.pcmStereoWidth = SoundFxStore.stereoWidth
        VibeNovaAudioProcessor.vocalBoost = SoundFxStore.vocalBoost
        VibeNovaAudioProcessor.karaokeMode = SoundFxStore.karaokeMode
        VibeNovaAudioProcessor.loFiMode = SoundFxStore.loFiMode
        VibeNovaAudioProcessor.nightCompressor = SoundFxStore.nightCompressor
        VibeNovaAudioProcessor.concertHall = SoundFxStore.concertHall
        VibeNovaAudioProcessor.surround3d = SoundFxStore.surround3d

        if (!en) {
            playerManager.setSpeedAndPitch(1.0f, 1.0f)
            runCatching { bassFx?.enabled = false }
            runCatching { loudnessFx?.enabled = false }
            runCatching { eqFx?.enabled = false }
            runCatching {
                @Suppress("DEPRECATION")
                virtualizerFx?.apply { this.enabled = false }
            }
            return
        }
        val useLinked = kotlin.math.abs(SoundFxStore.linkedRate - 1.0f) > 0.01f
        if (useLinked) {
            playerManager.setSpeedAndPitch(SoundFxStore.linkedRate, SoundFxStore.linkedRate)
        } else {
            val pitchRatio = 2.0.pow(SoundFxStore.pitchSemitones / 12.0).toFloat()
            playerManager.setSpeedAndPitch(SoundFxStore.speed, pitchRatio)
        }
        runCatching {
            bassFx?.apply {
                this.enabled = SoundFxStore.bassBoostDb > 0.2f
                val strength = ((SoundFxStore.bassBoostDb / 12f) * 800f).toInt().coerceIn(0, 1000).toShort()
                setStrength(strength)
            }
        }
        runCatching {
            loudnessFx?.apply {
                this.enabled = SoundFxStore.drive > 0.02f
                setTargetGain((SoundFxStore.drive * 450f).toInt())
            }
        }
        runCatching {
            eqFx?.apply {
                this.enabled = SoundFxStore.eqBands.any { kotlin.math.abs(it) > 0.2f }
                val n = numberOfBands.toInt().coerceAtMost(SoundFxStore.eqBands.size)
                for (i in 0 until n) {
                    setBandLevel(i.toShort(), (SoundFxStore.eqBands[i] * 100f).toInt().toShort())
                }
            }
        }
        runCatching {
            @Suppress("DEPRECATION")
            virtualizerFx?.apply {
                this.enabled = en && (SoundFxStore.spatial8d > 0.02f || SoundFxStore.stereoWidth > 0.02f || SoundFxStore.surround3d)
                val strength = (maxOf(SoundFxStore.spatial8d, SoundFxStore.stereoWidth, if (SoundFxStore.surround3d) 0.7f else 0f) * 1000f)
                    .toInt().coerceIn(0, 1000).toShort()
                setStrength(strength)
            }
        }
    }

    fun applyPreset(preset: SoundFxPreset) {
        SoundFxStore.activePreset = preset
        SoundFxStore.enabled = preset != SoundFxPreset.FLAT
        SoundFxStore.linkedRate = 1.0f
        SoundFxStore.speed = 1.0f
        SoundFxStore.pitchSemitones = 0.0f
        SoundFxStore.reverb = 0.0f
        SoundFxStore.bassBoostDb = 0.0f
        SoundFxStore.trebleDb = 0.0f
        SoundFxStore.drive = 0.0f
        SoundFxStore.stereoWidth = 0.0f
        SoundFxStore.spatial8d = 0.0f
        SoundFxStore.vocalBoost = false
        SoundFxStore.karaokeMode = false
        SoundFxStore.loFiMode = false
        SoundFxStore.nightCompressor = false
        SoundFxStore.concertHall = false
        SoundFxStore.surround3d = false
        for (i in SoundFxStore.eqBands.indices) SoundFxStore.eqBands[i] = 0f

        when (preset) {
            SoundFxPreset.FLAT -> Unit
            SoundFxPreset.BASS_BOOST -> {
                SoundFxStore.bassBoostDb = 7.5f
                SoundFxStore.eqBands[0] = 6f
                SoundFxStore.eqBands[1] = 4f
            }
            SoundFxPreset.SLOWED_REVERB -> {
                SoundFxStore.linkedRate = 0.85f
                SoundFxStore.reverb = 0.62f
                SoundFxStore.stereoWidth = 0.35f
            }
            SoundFxPreset.NIGHTCORE -> {
                SoundFxStore.linkedRate = 1.22f
                SoundFxStore.trebleDb = 3.0f
            }
            SoundFxPreset.SPATIAL_8D -> {
                SoundFxStore.spatial8d = 0.85f
                SoundFxStore.roomSize = 0.45f
                SoundFxStore.stereoWidth = 0.45f
            }
            SoundFxPreset.VOCAL -> {
                SoundFxStore.vocalBoost = true
                SoundFxStore.trebleDb = 2.5f
                SoundFxStore.eqBands[2] = 4.5f
                SoundFxStore.eqBands[3] = 4.0f
            }
            SoundFxPreset.CONCERT_HALL -> {
                SoundFxStore.concertHall = true
                SoundFxStore.surround3d = true
                SoundFxStore.reverb = 0.65f
                SoundFxStore.bassBoostDb = 2.5f
            }
            SoundFxPreset.LOFI_CHILL -> {
                SoundFxStore.loFiMode = true
                SoundFxStore.linkedRate = 0.94f
                SoundFxStore.reverb = 0.38f
                SoundFxStore.drive = 0.22f
            }
            SoundFxPreset.CLUB_EDM -> {
                SoundFxStore.bassBoostDb = 8.5f
                SoundFxStore.trebleDb = 4.0f
                SoundFxStore.drive = 0.25f
                SoundFxStore.surround3d = true
                SoundFxStore.eqBands[0] = 7f
                SoundFxStore.eqBands[4] = 5f
            }
            SoundFxPreset.STUDIO_CRISP -> {
                SoundFxStore.trebleDb = 4.5f
                SoundFxStore.bassBoostDb = 2.0f
                SoundFxStore.stereoWidth = 0.30f
                SoundFxStore.nightCompressor = true
            }
        }
        applyLiveDsp()
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = Color(0xFF0E0E12),
        dragHandle = {
            Box(
                modifier = Modifier
                    .padding(top = 10.dp, bottom = 6.dp)
                    .size(width = 40.dp, height = 4.dp)
                    .clip(RoundedCornerShape(4.dp))
                    .background(Color.White.copy(alpha = 0.24f)),
            )
        },
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .navigationBarsPadding()
                .padding(horizontal = 20.dp, vertical = 6.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Column(modifier = Modifier.weight(1f)) {
                    Text("Sound effects", color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.Bold)
                    Text(
                        text = if (SoundFxStore.enabled) SoundFxStore.activePreset.label else "Off",
                        color = VibeColors.TextSecondary,
                        fontSize = 13.sp,
                    )
                }
                TextButton(onClick = { applyPreset(SoundFxPreset.FLAT) }) {
                    Text("Reset to flat", color = VibeColors.TextSecondary)
                }
                Switch(
                    checked = SoundFxStore.enabled,
                    onCheckedChange = {
                        SoundFxStore.enabled = it
                        applyLiveDsp()
                    },
                    colors = SwitchDefaults.colors(checkedThumbColor = Color.White, checkedTrackColor = accent),
                )
            }

            Spacer(Modifier.height(12.dp))

            // Preset Pills Row
            LazyRow(
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                contentPadding = PaddingValues(vertical = 2.dp),
            ) {
                items(SoundFxPreset.entries) { preset ->
                    val selected = SoundFxStore.activePreset == preset &&
                        (preset == SoundFxPreset.FLAT && !SoundFxStore.enabled || preset != SoundFxPreset.FLAT && SoundFxStore.enabled)
                    Box(
                        modifier = Modifier
                            .clip(RoundedCornerShape(22.dp))
                            .background(if (selected) Color.White else VibeColors.SurfaceElevated)
                            .clickable { applyPreset(preset) }
                            .padding(horizontal = 16.dp, vertical = 9.dp),
                    ) {
                        Text(
                            text = preset.label,
                            color = if (selected) Color.Black else Color.White,
                            fontSize = 13.sp,
                            fontWeight = FontWeight.Bold,
                        )
                    }
                }
            }

            Spacer(Modifier.height(16.dp))

            // 4-way Tab Bar: 8D | Tune | Effects | EQ
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(VibeColors.Surface)
                    .padding(4.dp),
            ) {
                for (tab in FxTab.entries) {
                    val sel = activeTab == tab
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(10.dp))
                            .background(if (sel) Color(0xFF2B2B32) else Color.Transparent)
                            .clickable { activeTab = tab }
                            .padding(vertical = 10.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            text = tab.label,
                            color = if (sel) Color.White else VibeColors.TextSecondary,
                            fontSize = 13.5.sp,
                            fontWeight = if (sel) FontWeight.Bold else FontWeight.Medium,
                        )
                    }
                }
            }

            Spacer(Modifier.height(18.dp))

            when (activeTab) {
                FxTab.TUNE -> {
                    FxSliderRow(
                        label = "Slowed / sped up",
                        valueText = "${"%.2f".format(SoundFxStore.linkedRate)}×",
                        value = SoundFxStore.linkedRate,
                        range = 0.5f..1.5f,
                        accent = accent,
                        onChange = { SoundFxStore.enabled = true; SoundFxStore.linkedRate = it; applyLiveDsp() },
                    )
                    FxSliderRow(
                        label = "Speed",
                        valueText = "${"%.2f".format(SoundFxStore.speed)}×, same pitch",
                        value = SoundFxStore.speed,
                        range = 0.5f..2.0f,
                        accent = accent,
                        onChange = { SoundFxStore.enabled = true; SoundFxStore.linkedRate = 1.0f; SoundFxStore.speed = it; applyLiveDsp() },
                    )
                    FxSliderRow(
                        label = "Pitch",
                        valueText = "${if (SoundFxStore.pitchSemitones > 0) "+" else ""}${SoundFxStore.pitchSemitones.toInt()} semitones",
                        value = SoundFxStore.pitchSemitones,
                        range = -12f..12f,
                        accent = accent,
                        onChange = { SoundFxStore.enabled = true; SoundFxStore.linkedRate = 1.0f; SoundFxStore.pitchSemitones = it; applyLiveDsp() },
                    )
                    FxSliderRow(
                        label = "Reverb",
                        valueText = "${(SoundFxStore.reverb * 100).toInt()}%",
                        value = SoundFxStore.reverb,
                        range = 0f..1f,
                        accent = accent,
                        onChange = { SoundFxStore.enabled = true; SoundFxStore.reverb = it; applyLiveDsp() },
                    )
                    FxSliderRow(
                        label = "Bass boost",
                        valueText = "${if (SoundFxStore.bassBoostDb > 0) "+" else ""}${"%.1f".format(SoundFxStore.bassBoostDb)} dB",
                        value = SoundFxStore.bassBoostDb,
                        range = 0f..12f,
                        accent = accent,
                        onChange = { SoundFxStore.enabled = true; SoundFxStore.bassBoostDb = it; applyLiveDsp() },
                    )
                    FxSliderRow(
                        label = "Treble & Clarity",
                        valueText = "${if (SoundFxStore.trebleDb > 0) "+" else ""}${"%.1f".format(SoundFxStore.trebleDb)} dB",
                        value = SoundFxStore.trebleDb,
                        range = -6f..12f,
                        accent = accent,
                        onChange = { SoundFxStore.enabled = true; SoundFxStore.trebleDb = it; applyLiveDsp() },
                    )
                    FxSliderRow(
                        label = "Warmth / Drive",
                        valueText = "${(SoundFxStore.drive * 100).toInt()}%",
                        value = SoundFxStore.drive,
                        range = 0f..1f,
                        accent = accent,
                        onChange = { SoundFxStore.enabled = true; SoundFxStore.drive = it; applyLiveDsp() },
                    )
                    FxSliderRow(
                        label = "Stereo width",
                        valueText = "${(SoundFxStore.stereoWidth * 100).toInt()}%",
                        value = SoundFxStore.stereoWidth,
                        range = 0f..1f,
                        accent = accent,
                        onChange = { SoundFxStore.enabled = true; SoundFxStore.stereoWidth = it; applyLiveDsp() },
                    )
                }

                FxTab.EFFECTS -> {
                    FxToggleRow(
                        title = "Concert Hall",
                        subtitle = "Deep wide hall acoustics with natural stereo reflections",
                        checked = SoundFxStore.concertHall,
                        accent = accent,
                        onCheckedChange = { SoundFxStore.enabled = true; SoundFxStore.concertHall = it; applyLiveDsp() },
                    )
                    HorizontalDivider(color = Color.White.copy(alpha = 0.06f))
                    FxToggleRow(
                        title = "3D Surround",
                        subtitle = "Expanded stereo soundstage for headphones & speakers",
                        checked = SoundFxStore.surround3d,
                        accent = accent,
                        onCheckedChange = { SoundFxStore.enabled = true; SoundFxStore.surround3d = it; applyLiveDsp() },
                    )
                    HorizontalDivider(color = Color.White.copy(alpha = 0.06f))
                    FxToggleRow(
                        title = "Vocal Boost",
                        subtitle = "Brings lead vocals forward clearly over instruments",
                        checked = SoundFxStore.vocalBoost,
                        accent = accent,
                        onCheckedChange = {
                            SoundFxStore.enabled = true
                            SoundFxStore.vocalBoost = it
                            if (it) SoundFxStore.karaokeMode = false
                            applyLiveDsp()
                        },
                    )
                    HorizontalDivider(color = Color.White.copy(alpha = 0.06f))
                    FxToggleRow(
                        title = "Karaoke (Vocal Reducer)",
                        subtitle = "Reduces center vocals while keeping beat & instruments",
                        checked = SoundFxStore.karaokeMode,
                        accent = accent,
                        onCheckedChange = {
                            SoundFxStore.enabled = true
                            SoundFxStore.karaokeMode = it
                            if (it) SoundFxStore.vocalBoost = false
                            applyLiveDsp()
                        },
                    )
                    HorizontalDivider(color = Color.White.copy(alpha = 0.06f))
                    FxToggleRow(
                        title = "Lo-Fi Vinyl Filter",
                        subtitle = "Warm vintage analog roll-off for late-night chill vibes",
                        checked = SoundFxStore.loFiMode,
                        accent = accent,
                        onCheckedChange = { SoundFxStore.enabled = true; SoundFxStore.loFiMode = it; applyLiveDsp() },
                    )
                    HorizontalDivider(color = Color.White.copy(alpha = 0.06f))
                    FxToggleRow(
                        title = "Night Normalizer",
                        subtitle = "Smooth dynamic compression so quiet & loud parts balance",
                        checked = SoundFxStore.nightCompressor,
                        accent = accent,
                        onCheckedChange = { SoundFxStore.enabled = true; SoundFxStore.nightCompressor = it; applyLiveDsp() },
                    )
                }

                FxTab.SPATIAL_8D -> {
                    val is8dActive = SoundFxStore.enabled && SoundFxStore.spatial8d > 0.01f
                    val turnMs = (SoundFxStore.turnSeconds * 1000f).toInt().coerceIn(2000, 20000)
                    val infinite = rememberInfiniteTransition(label = "8d_orbit")
                    val orbitPhase by infinite.animateFloat(
                        initialValue = 0f,
                        targetValue = 1f,
                        animationSpec = infiniteRepeatable(
                            animation = tween(turnMs, easing = LinearEasing),
                            repeatMode = if (SoundFxStore.earToEarPath) AnimRepeatMode.Reverse else AnimRepeatMode.Restart,
                        ),
                        label = "orbit_phase",
                    )

                    Box(
                        modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        Canvas(
                            modifier = Modifier
                                .size(210.dp)
                                .clickable {
                                    if (is8dActive) {
                                        SoundFxStore.spatial8d = 0f
                                    } else {
                                        SoundFxStore.enabled = true
                                        SoundFxStore.spatial8d = 0.85f
                                    }
                                    applyLiveDsp()
                                },
                        ) {
                            val cx = size.width / 2f
                            val cy = if (SoundFxStore.earToEarPath) size.height * 0.62f else size.height / 2f
                            val r = size.minDimension * 0.40f
                            val trackColor = if (is8dActive) accent.copy(alpha = 0.55f) else Color.White.copy(alpha = 0.22f)

                            if (SoundFxStore.earToEarPath) {
                                drawArc(
                                    color = trackColor,
                                    startAngle = 180f,
                                    sweepAngle = 180f,
                                    useCenter = false,
                                    topLeft = Offset(cx - r, cy - r),
                                    size = Size(r * 2f, r * 2f),
                                    style = Stroke(width = 4.5f, cap = StrokeCap.Round),
                                )
                            } else {
                                drawCircle(
                                    color = trackColor,
                                    radius = r,
                                    center = Offset(cx, cy),
                                    style = Stroke(width = 4.5f),
                                )
                            }

                            val headR = 34f
                            drawCircle(Color.White.copy(alpha = 0.14f), radius = headR, center = Offset(cx, cy))
                            val nose = Path().apply {
                                moveTo(cx - 10f, cy - headR + 4f)
                                lineTo(cx, cy - headR - 12f)
                                lineTo(cx + 10f, cy - headR + 4f)
                                close()
                            }
                            drawPath(nose, color = Color.White.copy(alpha = 0.14f))
                            drawCircle(Color.White.copy(alpha = 0.72f), radius = 6.5f, center = Offset(cx - headR, cy))
                            drawCircle(Color.White.copy(alpha = 0.72f), radius = 6.5f, center = Offset(cx + headR, cy))

                            val angleRad = if (SoundFxStore.earToEarPath) {
                                Math.PI + (if (is8dActive) orbitPhase else 0.5f) * Math.PI
                            } else {
                                -Math.PI / 2.0 + (if (is8dActive) orbitPhase else 0f) * 2.0 * Math.PI
                            }
                            val dotX = cx + (r * cos(angleRad)).toFloat()
                            val dotY = cy + (r * sin(angleRad)).toFloat()
                            if (is8dActive) {
                                drawCircle(accent.copy(alpha = 0.30f), radius = 24f, center = Offset(dotX, dotY))
                            }
                            drawCircle(
                                color = if (is8dActive) accent else Color.White.copy(alpha = 0.45f),
                                radius = 14f,
                                center = Offset(dotX, dotY),
                            )
                        }
                    }

                    Text(
                        text = "Studio binaural 8D with head-shadow & ITD. Tap the circle to toggle.",
                        color = VibeColors.TextSecondary,
                        fontSize = 12.5.sp,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.fillMaxWidth().padding(bottom = 16.dp),
                    )

                    FxSliderRow(
                        label = "8D Depth",
                        valueText = if (SoundFxStore.spatial8d <= 0.01f) "Off" else "${(SoundFxStore.spatial8d * 100).toInt()}%",
                        value = SoundFxStore.spatial8d,
                        range = 0f..1f,
                        accent = accent,
                        onChange = { SoundFxStore.enabled = true; SoundFxStore.spatial8d = it; applyLiveDsp() },
                    )
                    FxSliderRow(
                        label = "Speed of the turn",
                        valueText = "${SoundFxStore.turnSeconds.toInt()} s a turn",
                        value = SoundFxStore.turnSeconds,
                        range = 2f..20f,
                        accent = accent,
                        onChange = { SoundFxStore.turnSeconds = it; applyLiveDsp() },
                    )

                    Text("Path", color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                    Spacer(Modifier.height(8.dp))
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(14.dp))
                            .background(VibeColors.Surface)
                            .padding(4.dp),
                    ) {
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .clip(RoundedCornerShape(10.dp))
                                .background(if (!SoundFxStore.earToEarPath) Color(0xFF2B2B32) else Color.Transparent)
                                .clickable { SoundFxStore.earToEarPath = false; applyLiveDsp() }
                                .padding(vertical = 10.dp),
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(
                                "Round your head",
                                color = if (!SoundFxStore.earToEarPath) Color.White else VibeColors.TextSecondary,
                                fontWeight = if (!SoundFxStore.earToEarPath) FontWeight.Bold else FontWeight.Medium,
                                fontSize = 13.5.sp,
                            )
                        }
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .clip(RoundedCornerShape(10.dp))
                                .background(if (SoundFxStore.earToEarPath) Color(0xFF2B2B32) else Color.Transparent)
                                .clickable { SoundFxStore.earToEarPath = true; applyLiveDsp() }
                                .padding(vertical = 10.dp),
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(
                                "Ear to ear",
                                color = if (SoundFxStore.earToEarPath) Color.White else VibeColors.TextSecondary,
                                fontWeight = if (SoundFxStore.earToEarPath) FontWeight.Bold else FontWeight.Medium,
                                fontSize = 13.5.sp,
                            )
                        }
                    }

                    Spacer(Modifier.height(14.dp))
                    FxSliderRow(
                        label = "Rise and fall",
                        valueText = if (SoundFxStore.riseAndFall <= 0.02f) "Level" else "${(SoundFxStore.riseAndFall * 100).toInt()}%",
                        value = SoundFxStore.riseAndFall,
                        range = 0f..1f,
                        accent = accent,
                        onChange = { SoundFxStore.riseAndFall = it; applyLiveDsp() },
                    )
                    FxSliderRow(
                        label = "Room",
                        valueText = "${(SoundFxStore.roomSize * 100).toInt()}%",
                        value = SoundFxStore.roomSize,
                        range = 0f..1f,
                        accent = accent,
                        onChange = { SoundFxStore.roomSize = it; applyLiveDsp() },
                    )

                    FxToggleRow(
                        title = "Bass in the middle",
                        subtitle = "The beat keeps its weight while the rest orbits",
                        checked = SoundFxStore.bassInMiddle,
                        accent = accent,
                        onCheckedChange = { SoundFxStore.bassInMiddle = it; applyLiveDsp() },
                    )
                }

                FxTab.EQUALIZER -> {
                    val labels = listOf("60 Hz", "230 Hz", "910 Hz", "3.6 kHz", "14 kHz")
                    for (i in SoundFxStore.eqBands.indices) {
                        FxSliderRow(
                            label = labels[i],
                            valueText = "${if (SoundFxStore.eqBands[i] > 0) "+" else ""}${"%.1f".format(SoundFxStore.eqBands[i])} dB",
                            value = SoundFxStore.eqBands[i],
                            range = -12f..12f,
                            accent = accent,
                            onChange = { SoundFxStore.enabled = true; SoundFxStore.eqBands[i] = it; applyLiveDsp() },
                        )
                    }
                }
            }

            Spacer(Modifier.height(16.dp))
        }
    }
}

@Composable
private fun FxToggleRow(
    title: String,
    subtitle: String,
    checked: Boolean,
    accent: Color,
    onCheckedChange: (Boolean) -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onCheckedChange(!checked) }
            .padding(vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Text(title, color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
            Text(subtitle, color = VibeColors.TextSecondary, fontSize = 12.sp)
        }
        Switch(
            checked = checked,
            onCheckedChange = onCheckedChange,
            colors = SwitchDefaults.colors(checkedThumbColor = Color.White, checkedTrackColor = accent),
        )
    }
}

@Composable
private fun FxSliderRow(
    label: String,
    valueText: String,
    value: Float,
    range: ClosedFloatingPointRange<Float>,
    accent: Color,
    onChange: (Float) -> Unit,
) {
    Column(modifier = Modifier.fillMaxWidth().padding(bottom = 8.dp)) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Text(label, color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
            Text(valueText, color = VibeColors.TextSecondary, fontSize = 13.sp)
        }
        Slider(
            value = value.coerceIn(range.start, range.endInclusive),
            valueRange = range,
            onValueChange = onChange,
            colors = SliderDefaults.colors(
                thumbColor = Color.White,
                activeTrackColor = accent,
                inactiveTrackColor = Color.White.copy(alpha = 0.16f),
            ),
        )
    }
}
