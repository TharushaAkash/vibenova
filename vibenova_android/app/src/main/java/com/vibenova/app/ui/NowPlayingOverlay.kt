package com.vibenova.app.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.graphics.drawable.BitmapDrawable
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode as AnimRepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.PlaylistPlay
import androidx.compose.material.icons.automirrored.rounded.QueueMusic
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.AddCircleOutline
import androidx.compose.material.icons.rounded.Album
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Devices
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.FastForward
import androidx.compose.material.icons.rounded.FastRewind
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.FavoriteBorder
import androidx.compose.material.icons.rounded.FormatQuote
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.MoreHoriz
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Radio
import androidx.compose.material.icons.rounded.RecordVoiceOver
import androidx.compose.material.icons.rounded.Repeat
import androidx.compose.material.icons.rounded.RepeatOne
import androidx.compose.material.icons.rounded.Sensors
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material.icons.rounded.Shuffle
import androidx.compose.material.icons.rounded.Translate
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.palette.graphics.Palette
import coil.ImageLoader
import coil.compose.AsyncImage
import coil.request.ImageRequest
import coil.request.SuccessResult
import com.vibenova.app.data.CoverStyle
import com.vibenova.app.data.ExternalTools
import com.vibenova.app.data.InnerTubeClient
import com.vibenova.app.data.LibraryAndSettingsState
import com.vibenova.app.data.LocalLibraryStore
import com.vibenova.app.data.LyricLine
import com.vibenova.app.data.LyricsLanguage
import com.vibenova.app.data.LyricsRepository
import com.vibenova.app.data.LyricsSourcePref
import com.vibenova.app.data.LyricsVisualStyle
import com.vibenova.app.data.MusicTrack
import com.vibenova.app.data.MusicVideoMode
import com.vibenova.app.data.SearchFilter
import com.vibenova.app.data.formatDuration
import androidx.media3.common.util.UnstableApi
import com.vibenova.app.player.PlaybackUiState
import com.vibenova.app.player.PlayerManager
import com.vibenova.app.player.RepeatMode
import com.vibenova.app.player.VibeNovaAudioProcessor
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.pow
import kotlin.math.sin

private enum class NowPlayingViewMode { COVER, LYRICS, QUEUE }
private enum class LangPickerTarget { TRANSLATE, PRONOUNCE }

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun NowPlayingOverlay(
    state: PlaybackUiState,
    libState: LibraryAndSettingsState,
    libraryStore: LocalLibraryStore,
    lyricsRepo: LyricsRepository,
    playerManager: PlayerManager,
    innerTube: InnerTubeClient,
    onOpenSoundFx: () -> Unit,
    onOpenConnect: () -> Unit = {},
    onOpenCollection: (browseId: String, title: String, subtitle: String, thumbUrl: String?) -> Unit,
    onDismiss: () -> Unit,
) {
    val track = state.currentTrack ?: return
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val accent = libState.accent.color
    val liteMode = libState.effectiveLiteMode
    val isLiked = libState.isLiked(track.videoId)

    var viewMode by remember { mutableStateOf(NowPlayingViewMode.COVER) }
    var controlsHidden by remember { mutableStateOf(false) }
    var touchNonce by remember { mutableLongStateOf(0L) }
    var dominantColor by remember { mutableStateOf(Color(0xFF1A1216)) }
    var dragSeek by remember { mutableStateOf<Float?>(null) }
    var videoMode by remember(libState.musicVideoMode) {
        mutableStateOf(libState.musicVideoMode == MusicVideoMode.ALWAYS)
    }
    var showTrackOptions by remember { mutableStateOf(false) }
    var showLyricsMenu by remember { mutableStateOf(false) }
    var langPickerTarget by remember { mutableStateOf<LangPickerTarget?>(null) }
    var showLyricsSourceSheet by remember { mutableStateOf(false) }
    var showPlaylistPickerSheet by remember { mutableStateOf(false) }
    var newPlaylistName by remember { mutableStateOf("") }
    var showSleepTimerSheet by remember { mutableStateOf(false) }
    var showDownloaderInstallDialog by remember { mutableStateOf(false) }
    var dragOffsetY by remember { mutableFloatStateOf(0f) }

    // Async cover palette extraction off main thread (respects `Colours from the cover` & Lite Mode)
    LaunchedEffect(track.highResThumbUrl, libState.colorsFromCover, liteMode) {
        if (!libState.colorsFromCover || liteMode) {
            dominantColor = Color(0xFF111116)
            return@LaunchedEffect
        }
        val url = track.highResThumbUrl ?: return@LaunchedEffect
        val color = withContext(Dispatchers.IO) {
            runCatching {
                val loader = ImageLoader(context)
                val req = ImageRequest.Builder(context)
                    .data(url)
                    .allowHardware(false)
                    .size(96)
                    .build()
                val res = loader.execute(req) as? SuccessResult
                val bmp = (res?.drawable as? BitmapDrawable)?.bitmap ?: return@runCatching null
                val palette = Palette.from(bmp).generate()
                val argb = palette.getDarkVibrantColor(
                    palette.getDarkMutedColor(
                        palette.getDominantColor(0xFF1A1216.toInt()),
                    ),
                )
                Color(argb)
            }.getOrNull()
        }
        if (color != null) dominantColor = color
    }

    // 5-second auto-hide for Song Controls + Bottom Pill in Lyrics view
    LaunchedEffect(viewMode, touchNonce) {
        if (viewMode == NowPlayingViewMode.LYRICS) {
            controlsHidden = false
            delay(5000L)
            controlsHidden = true
        } else {
            controlsHidden = false
        }
    }

    // 60-120fps smooth playback clock interpolation + hardware-accelerated speaker-cone bass pulse!
    var livePosMs by remember { mutableLongStateOf(state.positionMs) }
    var bassScale by remember { mutableFloatStateOf(1.0f) }
    val bassEnabled = libState.coverMovesWithBass && !liteMode && state.isPlaying && viewMode == NowPlayingViewMode.COVER

    LaunchedEffect(state.positionMs, state.isPlaying, track.videoId, bassEnabled) {
        if (abs(state.positionMs - livePosMs) > 350L || !state.isPlaying) {
            livePosMs = state.positionMs
        }
        if (!state.isPlaying) {
            bassScale = 1.0f
            return@LaunchedEffect
        }
        val anchorPos = state.positionMs
        val startNs = withFrameNanos { it }
        while (true) {
            val nowNs = withFrameNanos { it }
            val elapsedMs = ((nowNs - startNs) / 1_000_000L).coerceIn(0L, 600L)
            val currentPos = anchorPos + elapsedMs
            livePosMs = currentPos
            if (bassEnabled) {
                // REAL audio-reactive speaker-cone bass thump directly from live Media3 PCM audio!
                @androidx.annotation.OptIn(UnstableApi::class)
                val punch = VibeNovaAudioProcessor.liveBassPunch.get()
                bassScale = 1.0f + punch * 0.09f
            } else {
                bassScale = 1.0f
            }
        }
    }

    val lyrics = state.lyrics
    val activeLyricIdx = remember(lyrics, livePosMs / 80L) {
        if (lyrics != null && lyrics.isSynced) {
            LyricsRepository.activeIndexAt(lyrics.lines, livePosMs)
        } else {
            -1
        }
    }

    val maxMs = state.durationMs.coerceAtLeast(1L)
    val displayPosMs = dragSeek?.toLong() ?: livePosMs.coerceIn(0L, maxMs)
    val remainingMs = (maxMs - displayPosMs).coerceAtLeast(0L)
    val showBestPart = state.bestPartMs != null && state.bestPartMs > 5000L

    if (showDownloaderInstallDialog) {
        AlertDialog(
            onDismissRequest = { showDownloaderInstallDialog = false },
            containerColor = VibeColors.Surface,
            title = { Text("VeloGrab app not installed", color = Color.White) },
            text = {
                Text(
                    "Song link has been copied to your clipboard!\n\nDownload and install VeloGrab (MP3/MP4 Downloader) to download songs directly.",
                    color = VibeColors.TextSecondary,
                    fontSize = 13.5.sp,
                )
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        showDownloaderInstallDialog = false
                        ExternalTools.openUrl(context, ExternalTools.DOWNLOADER_RELEASES_URL)
                    },
                ) { Text("Download VeloGrab", color = accent) }
            },
            dismissButton = {
                TextButton(onClick = { showDownloaderInstallDialog = false }) {
                    Text("Close", color = VibeColors.TextSecondary)
                }
            },
        )
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .graphicsLayer {
                translationY = dragOffsetY.coerceAtLeast(0f)
            }
            .background(Color.Black)
            .pointerInput(viewMode) {
                detectTapGestures {
                    if (viewMode == NowPlayingViewMode.LYRICS) touchNonce++
                }
            },
    ) {
        // Full-bleed HD Cover Art (`ss/cover.jpg`, `ss/player.jpg`, `ss/video.mp4`)
        // with GPU-only real PCM bass-beat speaker-cone vibration!
        if (viewMode == NowPlayingViewMode.COVER &&
            libState.coverStyle == CoverStyle.FULL &&
            !videoMode &&
            track.highResThumbUrl != null
        ) {
            val isYtLetterbox = track.highResThumbUrl?.contains("i.ytimg.com") == true
            val baseZoom = if (isYtLetterbox) 1.08f else 1.0f
            HdCoverImage(
                url = track.thumbnailUrl,
                contentDescription = track.title,
                contentScale = ContentScale.Crop,
                modifier = Modifier
                    .fillMaxWidth()
                    .fillMaxHeight(0.55f)
                    .align(Alignment.TopCenter)
                    .graphicsLayer {
                        val s = baseZoom * bassScale
                        scaleX = s
                        scaleY = s
                    },
            )
        }

        // 100% CRYSTAL-CLEAR cover from 0.00..0.41 (ZERO fade/haze!) with a tight,
        // silky feather ONLY at the very bottom edge (0.41..0.54) into rich cover color
        // — matches `ss/cover.jpg`, `ss/player.jpg`, and `ss/video.mp4`!
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(
                    if (viewMode == NowPlayingViewMode.COVER && libState.coverStyle == CoverStyle.FULL && !videoMode) {
                        Brush.verticalGradient(
                            0.00f to Color.Transparent,
                            0.41f to Color.Transparent,
                            0.48f to dominantColor.copy(alpha = 0.62f),
                            0.54f to dominantColor,
                            0.78f to dominantColor,
                            1.00f to Color(
                                red = dominantColor.red * 0.42f,
                                green = dominantColor.green * 0.42f,
                                blue = dominantColor.blue * 0.42f,
                                alpha = 1f,
                            ),
                        )
                    } else {
                        Brush.verticalGradient(
                            0.0f to dominantColor.copy(alpha = 0.88f),
                            0.6f to dominantColor.copy(alpha = 0.96f),
                            1.0f to Color.Black,
                        )
                    },
                ),
        )

        Column(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .navigationBarsPadding()
                .padding(horizontal = 20.dp, vertical = 10.dp),
        ) {
            // Centered top drag handle pill (swipe down to dismiss Now Playing — ss/cover.jpg)
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .pointerInput(Unit) {
                        detectVerticalDragGestures(
                            onDragEnd = {
                                if (dragOffsetY > 140f) {
                                    onDismiss()
                                }
                                dragOffsetY = 0f
                            },
                            onDragCancel = { dragOffsetY = 0f },
                            onVerticalDrag = { _, dragAmount ->
                                dragOffsetY = (dragOffsetY + dragAmount).coerceAtLeast(0f)
                            },
                        )
                    }
                    .padding(top = 2.dp, bottom = 10.dp),
                contentAlignment = Alignment.Center,
            ) {
                Box(
                    modifier = Modifier
                        .size(width = 42.dp, height = 4.5.dp)
                        .clip(RoundedCornerShape(4.dp))
                        .background(Color.White.copy(alpha = 0.42f)),
                )
            }

            // Top Bar: clean unobstructed cover + subtle Translate button in top-right,
            // OR compact track header in Lyrics/Queue views
            if (viewMode == NowPlayingViewMode.COVER) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Spacer(Modifier.width(38.dp))
                    Box(
                        modifier = Modifier.weight(1f),
                        contentAlignment = Alignment.Center,
                    ) {
                        if (libState.musicVideoMode == MusicVideoMode.ALWAYS) {
                            Row(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(22.dp))
                                    .background(VibeColors.GlassFill)
                                    .border(1.dp, VibeColors.GlassBorder, RoundedCornerShape(22.dp))
                                    .padding(3.dp),
                            ) {
                                ModeToggleChip(
                                    label = "Audio",
                                    selected = !videoMode,
                                    accent = accent,
                                    onClick = { videoMode = false },
                                )
                                ModeToggleChip(
                                    label = "Video",
                                    selected = videoMode,
                                    accent = accent,
                                    onClick = { videoMode = true },
                                )
                            }
                        }
                    }
                    // Top Translate icon in Player UI -> opens `SS/lyrics.jpg` Lyrics & Translation menu!
                    FrostedCircleButton(
                        size = 38.dp,
                        onClick = { showLyricsMenu = true },
                    ) {
                        Icon(
                            Icons.Rounded.Translate,
                            contentDescription = "Lyrics & Translate",
                            tint = if (libState.translateLyrics || libState.pronounceLyrics) accent else Color.White,
                            modifier = Modifier.size(18.dp),
                        )
                    }
                }
            } else {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .pointerInput(Unit) {
                            detectVerticalDragGestures(
                                onDragEnd = {
                                    if (dragOffsetY > 130f) onDismiss()
                                    dragOffsetY = 0f
                                },
                                onDragCancel = { dragOffsetY = 0f },
                                onVerticalDrag = { _, dragAmount ->
                                    dragOffsetY = (dragOffsetY + dragAmount).coerceAtLeast(0f)
                                },
                            )
                        },
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    HdCoverImage(
                        url = track.thumbnailUrl,
                        contentDescription = null,
                        contentScale = ContentScale.Crop,
                        modifier = Modifier
                            .size(44.dp)
                            .clip(RoundedCornerShape(10.dp))
                            .background(VibeColors.SurfaceElevated),
                    )
                    Spacer(Modifier.width(12.dp))
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = track.title,
                            color = Color.White,
                            fontSize = 15.5.sp,
                            fontWeight = FontWeight.Bold,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            text = track.artist,
                            color = VibeColors.TextSecondary,
                            fontSize = 12.5.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    // Translate icon (`SS/translate.jpg`, `SS/lyrics.jpg`) -> opens Lyrics menu!
                    FrostedCircleButton(
                        size = 38.dp,
                        onClick = {
                            showLyricsMenu = true
                            touchNonce++
                        },
                    ) {
                        Icon(
                            Icons.Rounded.Translate,
                            contentDescription = "Translate & Pronunciation",
                            tint = if (libState.translateLyrics || libState.pronounceLyrics) accent else Color.White,
                            modifier = Modifier.size(18.dp),
                        )
                    }
                    Spacer(Modifier.width(6.dp))
                    FrostedCircleButton(size = 38.dp, onClick = { libraryStore.toggleLike(track) }) {
                        Icon(
                            if (isLiked) Icons.Rounded.Favorite else Icons.Rounded.FavoriteBorder,
                            contentDescription = "Like",
                            tint = if (isLiked) accent else Color.White,
                            modifier = Modifier.size(18.dp),
                        )
                    }
                    Spacer(Modifier.width(6.dp))
                    FrostedCircleButton(size = 38.dp, onClick = { showTrackOptions = true }) {
                        Icon(Icons.Rounded.MoreHoriz, contentDescription = "More", tint = Color.White, modifier = Modifier.size(18.dp))
                    }
                }
            }

            // Center Stage: Cover (Full / Card / Spinning Vinyl + Bass Pulse) | Lyrics | Up Next
            // In COVER mode, dragging down ANYWHERE in the upper/middle area dismisses the player!
            Box(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth()
                    .then(
                        if (viewMode == NowPlayingViewMode.COVER) {
                            Modifier.pointerInput(Unit) {
                                detectVerticalDragGestures(
                                    onDragEnd = {
                                        if (dragOffsetY > 130f) onDismiss()
                                        dragOffsetY = 0f
                                    },
                                    onDragCancel = { dragOffsetY = 0f },
                                    onVerticalDrag = { _, dragAmount ->
                                        dragOffsetY = (dragOffsetY + dragAmount).coerceAtLeast(0f)
                                    },
                                )
                            }
                        } else {
                            Modifier
                        },
                    ),
            ) {
                when (viewMode) {
                    NowPlayingViewMode.COVER -> {
                        if (videoMode) {
                            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                                Box(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .aspectRatio(16f / 9f)
                                        .graphicsLayer {
                                            scaleX = bassScale
                                            scaleY = bassScale
                                        }
                                        .clip(RoundedCornerShape(20.dp))
                                        .background(VibeColors.SurfaceElevated),
                                ) {
                                    HdCoverImage(
                                        url = track.thumbnailUrl,
                                        contentDescription = track.title,
                                        contentScale = ContentScale.Crop,
                                        modifier = Modifier.fillMaxSize(),
                                    )
                                    Box(
                                        modifier = Modifier
                                            .align(Alignment.TopEnd)
                                            .padding(10.dp)
                                            .clip(RoundedCornerShape(10.dp))
                                            .background(Color.Black.copy(alpha = 0.65f))
                                            .padding(horizontal = 8.dp, vertical = 4.dp),
                                    ) {
                                        Text("VIDEO SYNC", color = accent, fontSize = 10.sp, fontWeight = FontWeight.Bold)
                                    }
                                }
                            }
                        } else if (libState.coverStyle == CoverStyle.CARD && track.highResThumbUrl != null) {
                            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                                HdCoverImage(
                                    url = track.thumbnailUrl,
                                    contentDescription = track.title,
                                    contentScale = ContentScale.Crop,
                                    modifier = Modifier
                                        .size(285.dp)
                                        .graphicsLayer {
                                            scaleX = bassScale
                                            scaleY = bassScale
                                        }
                                        .clip(RoundedCornerShape(24.dp))
                                        .border(1.dp, VibeColors.GlassBorder, RoundedCornerShape(24.dp)),
                                )
                            }
                        } else if (libState.coverStyle == CoverStyle.VINYL && track.highResThumbUrl != null) {
                            val spin = rememberInfiniteTransition(label = "vinyl")
                            val angle by spin.animateFloat(
                                initialValue = 0f,
                                targetValue = 360f,
                                animationSpec = infiniteRepeatable(tween(12000, easing = LinearEasing)),
                                label = "angle",
                            )
                            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                                Box(
                                    modifier = Modifier
                                        .size(280.dp)
                                        .graphicsLayer {
                                            scaleX = bassScale
                                            scaleY = bassScale
                                        }
                                        .rotate(if (state.isPlaying && !liteMode) angle else 0f)
                                        .clip(CircleShape)
                                        .background(Color(0xFF111114))
                                        .border(3.dp, Color.White.copy(alpha = 0.22f), CircleShape),
                                    contentAlignment = Alignment.Center,
                                ) {
                                    HdCoverImage(
                                        url = track.thumbnailUrl,
                                        contentDescription = track.title,
                                        contentScale = ContentScale.Crop,
                                        modifier = Modifier.size(248.dp).clip(CircleShape),
                                    )
                                    Box(
                                        modifier = Modifier
                                            .size(42.dp)
                                            .clip(CircleShape)
                                            .background(Color.Black)
                                            .border(2.dp, Color.White.copy(alpha = 0.35f), CircleShape),
                                    )
                                }
                            }
                        } else {
                            Spacer(Modifier.fillMaxSize())
                        }
                    }

                    NowPlayingViewMode.LYRICS -> {
                        SyncedLyricsView(
                            state = state,
                            libState = libState,
                            lyricsRepo = lyricsRepo,
                            livePosMs = livePosMs,
                            activeIdx = activeLyricIdx,
                            accent = accent,
                            onSeek = {
                                playerManager.seekTo(it)
                                touchNonce++
                            },
                        )
                    }

                    NowPlayingViewMode.QUEUE -> {
                        UpNextQueueView(
                            state = state,
                            onSelectTrack = { playerManager.playIndex(it) },
                            onRemoveTrack = { playerManager.removeFromQueue(it) },
                        )
                    }
                }
            }

            // Track Info Pill + Inline 60fps Karaoke Lyric Line (in Cover mode)
            if (viewMode == NowPlayingViewMode.COVER) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .pointerInput(Unit) {
                            detectVerticalDragGestures(
                                onDragEnd = {
                                    if (dragOffsetY > 130f) onDismiss()
                                    dragOffsetY = 0f
                                },
                                onDragCancel = { dragOffsetY = 0f },
                                onVerticalDrag = { _, dragAmount ->
                                    dragOffsetY = (dragOffsetY + dragAmount).coerceAtLeast(0f)
                                },
                            )
                        }
                        .clip(RoundedCornerShape(26.dp))
                        .background(VibeColors.GlassFill)
                        .border(1.dp, VibeColors.GlassBorder, RoundedCornerShape(26.dp))
                        .padding(start = 18.dp, end = 10.dp, top = 10.dp, bottom = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = track.title,
                            color = Color.White,
                            fontSize = 18.sp,
                            fontWeight = FontWeight.Bold,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            text = track.artist,
                            color = VibeColors.TextSecondary,
                            fontSize = 13.5.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    Spacer(Modifier.width(8.dp))
                    FrostedCircleButton(size = 38.dp, onClick = { libraryStore.toggleLike(track) }) {
                        Icon(
                            if (isLiked) Icons.Rounded.Favorite else Icons.Rounded.FavoriteBorder,
                            contentDescription = "Like",
                            tint = if (isLiked) accent else Color.White,
                            modifier = Modifier.size(19.dp),
                        )
                    }
                    Spacer(Modifier.width(6.dp))
                    FrostedCircleButton(
                        size = 38.dp,
                        onClick = { showTrackOptions = true },
                    ) {
                        Icon(Icons.Rounded.MoreHoriz, contentDescription = "More options", tint = Color.White, modifier = Modifier.size(20.dp))
                    }
                }

                // Inline 60fps Karaoke Sweep Lyric Line
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { viewMode = NowPlayingViewMode.LYRICS }
                        .padding(vertical = 12.dp, horizontal = 4.dp),
                ) {
                    val activeLine = lyrics?.lines?.getOrNull(activeLyricIdx)
                    if (activeLine != null) {
                        val nextStart = lyrics.lines.getOrNull(activeLyricIdx + 1)?.startMs
                        KaraokeSweepLine(
                            line = activeLine,
                            nextLineStartMs = nextStart,
                            livePosMs = livePosMs,
                            fontSize = 16.5.sp,
                        )
                    } else {
                        Text(
                            text = when {
                                state.lyricsLoading -> "Syncing lyrics..."
                                lyrics != null && !lyrics.isEmpty -> "Tap to view lyrics (${lyrics.source})"
                                else -> ""
                            },
                            color = Color.White.copy(alpha = 0.45f),
                            fontSize = 14.sp,
                        )
                    }
                }
            }

            // Song Control Panel + Compact 4-Icon Bottom Pill (auto-hides after 5s in Lyrics!)
            AnimatedVisibility(
                visible = !controlsHidden,
                enter = fadeIn(tween(220)),
                exit = fadeOut(tween(260)),
            ) {
                Column(modifier = Modifier.fillMaxWidth()) {
                    Slider(
                        value = displayPosMs.toFloat(),
                        valueRange = 0f..maxMs.toFloat(),
                        onValueChange = {
                            dragSeek = it
                            if (viewMode == NowPlayingViewMode.LYRICS) touchNonce++
                        },
                        onValueChangeFinished = {
                            dragSeek?.let { playerManager.seekTo(it.toLong()) }
                            dragSeek = null
                        },
                        colors = SliderDefaults.colors(
                            thumbColor = Color.White,
                            activeTrackColor = Color.White,
                            inactiveTrackColor = Color.White.copy(alpha = 0.22f),
                        ),
                    )

                    // Time | Codec Quality Badge | ✨ Best | Remaining
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 4.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(formatDuration(displayPosMs), color = VibeColors.TextSecondary, fontSize = 12.sp)
                        Spacer(Modifier.weight(1f))
                        state.currentStream?.let { stream ->
                            Box(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(10.dp))
                                    .background(Color.White.copy(alpha = 0.09f))
                                    .border(1.dp, Color.White.copy(alpha = 0.16f), RoundedCornerShape(10.dp))
                                    .padding(horizontal = 9.dp, vertical = 3.dp),
                            ) {
                                Text(
                                    text = stream.qualityBadge,
                                    color = Color.White.copy(alpha = 0.85f),
                                    fontSize = 10.5.sp,
                                    fontWeight = FontWeight.SemiBold,
                                )
                            }
                        }
                        if (showBestPart) {
                            Spacer(Modifier.width(6.dp))
                            Row(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(10.dp))
                                    .background(Color.White.copy(alpha = 0.11f))
                                    .border(1.dp, Color.White.copy(alpha = 0.22f), RoundedCornerShape(10.dp))
                                    .clickable { playerManager.jumpToBestPart() }
                                    .padding(horizontal = 8.dp, vertical = 3.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Icon(Icons.Rounded.AutoAwesome, contentDescription = null, tint = Color.White, modifier = Modifier.size(12.dp))
                                Spacer(Modifier.width(4.dp))
                                Text("Best", color = Color.White, fontSize = 10.5.sp, fontWeight = FontWeight.Bold)
                            }
                        }
                        Spacer(Modifier.weight(1f))
                        Text("-${formatDuration(remainingMs)}", color = VibeColors.TextSecondary, fontSize = 12.sp)
                    }

                    Spacer(Modifier.height(14.dp))

                    // Transport Controls
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        IconButton(onClick = { playerManager.toggleShuffle() }) {
                            Icon(
                                Icons.Rounded.Shuffle,
                                contentDescription = "Shuffle",
                                tint = if (state.shuffleEnabled) accent else Color.White.copy(alpha = 0.72f),
                            )
                        }
                        FrostedCircleButton(size = 54.dp, onClick = { playerManager.skipPrevious() }) {
                            Icon(Icons.Rounded.FastRewind, contentDescription = "Previous", tint = Color.White, modifier = Modifier.size(28.dp))
                        }
                        FrostedCircleButton(size = 72.dp, onClick = { playerManager.togglePlayPause() }) {
                            if (state.isBuffering) {
                                CircularProgressIndicator(color = Color.White, strokeWidth = 2.5.dp, modifier = Modifier.size(26.dp))
                            } else {
                                Icon(
                                    if (state.isPlaying) Icons.Rounded.Pause else Icons.Rounded.PlayArrow,
                                    contentDescription = "Play/Pause",
                                    tint = Color.White,
                                    modifier = Modifier.size(36.dp),
                                )
                            }
                        }
                        FrostedCircleButton(size = 54.dp, onClick = { playerManager.skipNext() }) {
                            Icon(Icons.Rounded.FastForward, contentDescription = "Next", tint = Color.White, modifier = Modifier.size(28.dp))
                        }
                        IconButton(onClick = { playerManager.cycleRepeat() }) {
                            Icon(
                                if (state.repeatMode == RepeatMode.ONE) Icons.Rounded.RepeatOne else Icons.Rounded.Repeat,
                                contentDescription = "Repeat",
                                tint = if (state.repeatMode != RepeatMode.OFF) accent else Color.White.copy(alpha = 0.72f),
                            )
                        }
                    }

                    Spacer(Modifier.height(12.dp))

                    // Compact Centered 4-Icon Bottom Pill (Lyrics | Sound FX | VibeConnect | Up Next)
                    // Sleep timer lives in the More (...) menu per Requirement 7!
                    Box(modifier = Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                        Row(
                            modifier = Modifier
                                .clip(RoundedCornerShape(28.dp))
                                .background(VibeColors.GlassFill)
                                .border(1.dp, VibeColors.GlassBorder, RoundedCornerShape(28.dp))
                                .padding(horizontal = 8.dp, vertical = 2.dp),
                            horizontalArrangement = Arrangement.spacedBy(4.dp),
                        ) {
                            IconButton(
                                onClick = {
                                    viewMode = if (viewMode == NowPlayingViewMode.LYRICS) NowPlayingViewMode.COVER else NowPlayingViewMode.LYRICS
                                },
                            ) {
                                Icon(
                                    Icons.Rounded.FormatQuote,
                                    contentDescription = "Lyrics",
                                    tint = if (viewMode == NowPlayingViewMode.LYRICS) accent else Color.White.copy(alpha = 0.85f),
                                )
                            }
                            IconButton(onClick = onOpenSoundFx) {
                                Icon(Icons.Rounded.Tune, contentDescription = "Sound Effects", tint = Color.White.copy(alpha = 0.85f))
                            }
                            IconButton(onClick = onOpenConnect) {
                                Icon(
                                    Icons.Rounded.Devices,
                                    contentDescription = "Connect to a device",
                                    tint = Color.White.copy(alpha = 0.85f),
                                )
                            }
                            IconButton(
                                onClick = {
                                    viewMode = if (viewMode == NowPlayingViewMode.QUEUE) NowPlayingViewMode.COVER else NowPlayingViewMode.QUEUE
                                },
                            ) {
                                Icon(
                                    Icons.AutoMirrored.Rounded.QueueMusic,
                                    contentDescription = "Up Next",
                                    tint = if (viewMode == NowPlayingViewMode.QUEUE) accent else Color.White.copy(alpha = 0.85f),
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    // Track Options Single-Screen Frosted Gray Translucent Sheet matching `SS/more.jpg` 1:1!
    if (showTrackOptions) {
        val primaryArtist = remember(track.artist) {
            track.artist.split(",", "&", "•", "·", "feat.").firstOrNull()?.trim().orEmpty().ifEmpty { track.artist }
        }
        val moreSheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
        val moreCardBg = Color(0xCC222226)
        val moreCardBorder = Color.White.copy(alpha = 0.14f)
        ModalBottomSheet(
            onDismissRequest = { showTrackOptions = false },
            sheetState = moreSheetState,
            containerColor = Color.Transparent,
            scrimColor = Color.Black.copy(alpha = 0.56f),
            dragHandle = null,
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .navigationBarsPadding()
                    .padding(horizontal = 12.dp, vertical = 6.dp),
            ) {
                // Top Artwork Translucent Gray Glass Card (`SS/more.jpg`)
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(24.dp))
                        .background(moreCardBg)
                        .border(1.dp, moreCardBorder, RoundedCornerShape(24.dp))
                        .padding(vertical = 12.dp, horizontal = 18.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    HdCoverImage(
                        url = track.thumbnailUrl,
                        contentDescription = null,
                        contentScale = ContentScale.Crop,
                        modifier = Modifier.size(116.dp).clip(RoundedCornerShape(16.dp)).background(VibeColors.SurfaceElevated),
                    )
                    Spacer(Modifier.height(8.dp))
                    Text(track.title, color = Color.White, fontWeight = FontWeight.Bold, fontSize = 16.5.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(track.artist, color = Color.White.copy(alpha = 0.65f), fontSize = 12.5.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }

                Spacer(Modifier.height(8.dp))

                // 4 Quick Action Cards: Like | Download | Playlist | Share (`SS/more.jpg`)
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    QuickOptionTile(
                        icon = if (isLiked) Icons.Rounded.Favorite else Icons.Rounded.FavoriteBorder,
                        label = "Like",
                        tint = if (isLiked) accent else Color.White,
                        bgColor = moreCardBg,
                        borderColor = moreCardBorder,
                        modifier = Modifier.weight(1f),
                        onClick = { showTrackOptions = false; libraryStore.toggleLike(track) },
                    )
                    QuickOptionTile(
                        icon = Icons.Rounded.Download,
                        label = "Download",
                        bgColor = moreCardBg,
                        borderColor = moreCardBorder,
                        modifier = Modifier.weight(1f),
                        onClick = {
                            showTrackOptions = false
                            if (!ExternalTools.launchExternalDownloader(context, track)) {
                                showDownloaderInstallDialog = true
                            }
                        },
                    )
                    QuickOptionTile(
                        icon = Icons.Rounded.AddCircleOutline,
                        label = "Playlist",
                        bgColor = moreCardBg,
                        borderColor = moreCardBorder,
                        modifier = Modifier.weight(1f),
                        onClick = {
                            showTrackOptions = false
                            showPlaylistPickerSheet = true
                        },
                    )
                    QuickOptionTile(
                        icon = Icons.Rounded.Share,
                        label = "Share",
                        bgColor = moreCardBg,
                        borderColor = moreCardBorder,
                        modifier = Modifier.weight(1f),
                        onClick = {
                            showTrackOptions = false
                            ExternalTools.shareTrack(context, track)
                        },
                    )
                }

                Spacer(Modifier.height(8.dp))

                // Group 1: Play next / Add to queue (`SS/more.jpg`)
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(18.dp))
                        .background(moreCardBg)
                        .border(1.dp, moreCardBorder, RoundedCornerShape(18.dp)),
                ) {
                    OptionActionRow("Play next", Icons.AutoMirrored.Rounded.PlaylistPlay, compact = true) {
                        showTrackOptions = false; playerManager.playNext(track)
                    }
                    HorizontalDivider(color = Color.White.copy(alpha = 0.08f))
                    OptionActionRow("Add to queue", Icons.AutoMirrored.Rounded.QueueMusic, compact = true) {
                        showTrackOptions = false; playerManager.addToQueue(track)
                    }
                }

                Spacer(Modifier.height(7.dp))

                // Group 2: Start radio / Go to album / Go to <Artist> (`SS/more.jpg`)
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(18.dp))
                        .background(moreCardBg)
                        .border(1.dp, moreCardBorder, RoundedCornerShape(18.dp)),
                ) {
                    OptionActionRow("Start radio", Icons.Rounded.Radio, compact = true) {
                        showTrackOptions = false; playerManager.startRadioFrom(track)
                    }
                    HorizontalDivider(color = Color.White.copy(alpha = 0.08f))
                    OptionActionRow("Go to album", Icons.Rounded.Album, compact = true) {
                        showTrackOptions = false
                        scope.launch {
                            val res = runCatching {
                                innerTube.searchStructured("${track.title} $primaryArtist", SearchFilter.ALBUMS)
                            }.getOrNull()
                            val alb = res?.flatItems?.firstOrNull { !it.browseId.isNullOrBlank() }
                            if (alb != null && !alb.browseId.isNullOrBlank()) {
                                onOpenCollection(alb.browseId, alb.title, alb.subtitle, alb.thumbnailUrl)
                            }
                        }
                    }
                    HorizontalDivider(color = Color.White.copy(alpha = 0.08f))
                    OptionActionRow("Go to $primaryArtist", Icons.Rounded.Mic, compact = true) {
                        showTrackOptions = false
                        scope.launch {
                            val res = runCatching {
                                innerTube.searchStructured(primaryArtist, SearchFilter.ARTISTS)
                            }.getOrNull()
                            val art = res?.flatItems?.firstOrNull { !it.browseId.isNullOrBlank() }
                            if (art != null && !art.browseId.isNullOrBlank()) {
                                onOpenCollection(art.browseId, art.title, art.subtitle, art.thumbnailUrl)
                            }
                        }
                    }
                }

                Spacer(Modifier.height(7.dp))

                // Group 3: Stop playing in / Sound effects / Lyrics source (`SS/more.jpg`)
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(18.dp))
                        .background(moreCardBg)
                        .border(1.dp, moreCardBorder, RoundedCornerShape(18.dp)),
                ) {
                    OptionActionRow("Stop playing in", Icons.Rounded.Bedtime, compact = true) {
                        showTrackOptions = false; showSleepTimerSheet = true
                    }
                    HorizontalDivider(color = Color.White.copy(alpha = 0.08f))
                    OptionActionRow("Sound effects", Icons.Rounded.Tune, compact = true) {
                        showTrackOptions = false; onOpenSoundFx()
                    }
                    HorizontalDivider(color = Color.White.copy(alpha = 0.08f))
                    OptionActionRow(
                        label = "Lyrics source",
                        icon = Icons.Rounded.FormatQuote,
                        trailingSubtitle = state.lyrics?.source ?: libState.lyricsSource.label,
                        compact = true,
                    ) {
                        showTrackOptions = false
                        showLyricsSourceSheet = true
                    }
                }
                Spacer(Modifier.height(4.dp))
            }
        }
    }

    // Lyrics & Translation Menu matching `SS/lyrics.jpg` + Requirement 8 Pronunciation!
    if (showLyricsMenu) {
        ModalBottomSheet(
            onDismissRequest = { showLyricsMenu = false },
            containerColor = Color(0xF50C0C10),
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .navigationBarsPadding()
                    .padding(horizontal = 16.dp, vertical = 4.dp),
            ) {
                Text(
                    text = "Lyrics",
                    color = Color.White,
                    fontSize = 20.sp,
                    fontWeight = FontWeight.ExtraBold,
                    modifier = Modifier.align(Alignment.CenterHorizontally),
                )
                Spacer(Modifier.height(14.dp))
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(22.dp))
                        .background(Color(0xFF17171C))
                        .border(1.dp, Color.White.copy(alpha = 0.08f), RoundedCornerShape(22.dp)),
                ) {
                    // 1. Translate toggle (`SS/lyrics.jpg`)
                    LyricsMenuSwitchRow(
                        icon = Icons.Rounded.Translate,
                        badgeColor = Color(0xFF2196F3),
                        title = "Translate",
                        subtitle = "A translation under each line, when the song is in another language.",
                        checked = libState.translateLyrics && libState.translateLanguage != LyricsLanguage.OFF,
                        accent = accent,
                        onCheckedChange = { enabled ->
                            if (enabled && libState.translateLanguage == LyricsLanguage.OFF) {
                                libraryStore.setTranslateLanguage(LyricsLanguage.SINHALA)
                            } else {
                                libraryStore.setTranslateLyrics(enabled)
                            }
                            if (enabled) viewMode = NowPlayingViewMode.LYRICS
                        },
                    )
                    HorizontalDivider(color = Color.White.copy(alpha = 0.07f), modifier = Modifier.padding(start = 66.dp))

                    // 2. Translate into (`SS/lyrics.jpg` -> opens `SS/languages.jpg`)
                    LyricsMenuNavRow(
                        icon = Icons.Rounded.Translate,
                        badgeColor = Color(0xFF26A69A),
                        title = "Translate into",
                        valueLabel = if (libState.translateLanguage == LyricsLanguage.OFF) "Off" else libState.translateLanguage.label,
                        onClick = { langPickerTarget = LangPickerTarget.TRANSLATE },
                    )
                    HorizontalDivider(color = Color.White.copy(alpha = 0.07f), modifier = Modifier.padding(start = 66.dp))

                    // 3. Pronunciation / Sing-along (Requirement 8!)
                    LyricsMenuSwitchRow(
                        icon = Icons.Rounded.RecordVoiceOver,
                        badgeColor = Color(0xFF8B5CF6),
                        title = "Pronunciation",
                        subtitle = "How foreign lyrics sound, written in your chosen language script.",
                        checked = libState.pronounceLyrics && libState.pronounceLanguage != LyricsLanguage.OFF,
                        accent = accent,
                        onCheckedChange = { enabled ->
                            if (enabled && libState.pronounceLanguage == LyricsLanguage.OFF) {
                                libraryStore.setPronounceLanguage(LyricsLanguage.SINHALA)
                            } else {
                                libraryStore.setPronounceLyrics(enabled)
                            }
                            if (enabled) viewMode = NowPlayingViewMode.LYRICS
                        },
                    )
                    HorizontalDivider(color = Color.White.copy(alpha = 0.07f), modifier = Modifier.padding(start = 66.dp))

                    // 4. Pronounce in (Language picker for phonetic pronunciation!)
                    LyricsMenuNavRow(
                        icon = Icons.Rounded.RecordVoiceOver,
                        badgeColor = Color(0xFF6366F1),
                        title = "Pronounce in",
                        valueLabel = if (libState.pronounceLanguage == LyricsLanguage.OFF) "Off" else libState.pronounceLanguage.label,
                        onClick = { langPickerTarget = LangPickerTarget.PRONOUNCE },
                    )
                    HorizontalDivider(color = Color.White.copy(alpha = 0.07f), modifier = Modifier.padding(start = 66.dp))

                    // 5. Romanise (`SS/lyrics.jpg`)
                    LyricsMenuSwitchRow(
                        icon = Icons.Rounded.FormatQuote,
                        badgeColor = Color(0xFFFFA000),
                        title = "Romanise",
                        subtitle = "Lines in other scripts also in Latin letters, to sing along.",
                        checked = libState.romaniseLyrics,
                        accent = accent,
                        onCheckedChange = {
                            libraryStore.setRomaniseLyrics(it)
                            if (it) viewMode = NowPlayingViewMode.LYRICS
                        },
                    )
                    HorizontalDivider(color = Color.White.copy(alpha = 0.07f), modifier = Modifier.padding(start = 66.dp))

                    // 6. Share lyrics (`SS/lyrics.jpg`)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable {
                                showLyricsMenu = false
                                val lyricText = state.lyrics?.lines?.joinToString("\n") { it.text }.orEmpty()
                                val payload = if (lyricText.isNotBlank()) {
                                    "${track.title} – ${track.artist}\n\n$lyricText"
                                } else {
                                    "${track.title} – ${track.artist}\nhttps://music.youtube.com/watch?v=${track.videoId}"
                                }
                                ExternalTools.shareText(context, payload, "Share lyrics")
                            }
                            .padding(horizontal = 16.dp, vertical = 14.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(
                            modifier = Modifier.size(36.dp).clip(RoundedCornerShape(10.dp)).background(Color(0xFFFF3366)),
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(Icons.Rounded.Share, contentDescription = null, tint = Color.White, modifier = Modifier.size(20.dp))
                        }
                        Spacer(Modifier.width(14.dp))
                        Column(modifier = Modifier.weight(1f)) {
                            Text("Share lyrics", color = Color.White, fontSize = 15.5.sp, fontWeight = FontWeight.SemiBold)
                            Text("Share the song's lyrics with friends.", color = VibeColors.TextSecondary, fontSize = 12.sp)
                        }
                        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = VibeColors.TextMuted)
                    }
                }
                Spacer(Modifier.height(14.dp))
            }
        }
    }

    // Language Picker Sheet matching `SS/languages.jpg`!
    langPickerTarget?.let { target ->
        ModalBottomSheet(
            onDismissRequest = { langPickerTarget = null },
            containerColor = Color(0xF5121216),
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .navigationBarsPadding()
                    .padding(horizontal = 16.dp, vertical = 4.dp),
            ) {
                Text(
                    text = if (target == LangPickerTarget.TRANSLATE) "Translate" else "Pronounce in",
                    color = Color.White,
                    fontSize = 20.sp,
                    fontWeight = FontWeight.ExtraBold,
                    modifier = Modifier.padding(horizontal = 6.dp, vertical = 8.dp),
                )
                LazyColumn(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(440.dp)
                        .clip(RoundedCornerShape(22.dp))
                        .background(Color(0xFF1A1A20)),
                ) {
                    itemsIndexed(LyricsLanguage.entries) { idx, lang ->
                        val selected = when (target) {
                            LangPickerTarget.TRANSLATE -> if (lang == LyricsLanguage.OFF) {
                                !libState.translateLyrics || libState.translateLanguage == LyricsLanguage.OFF
                            } else {
                                libState.translateLyrics && libState.translateLanguage == lang
                            }
                            LangPickerTarget.PRONOUNCE -> if (lang == LyricsLanguage.OFF) {
                                !libState.pronounceLyrics || libState.pronounceLanguage == LyricsLanguage.OFF
                            } else {
                                libState.pronounceLyrics && libState.pronounceLanguage == lang
                            }
                        }
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable {
                                    if (target == LangPickerTarget.TRANSLATE) {
                                        libraryStore.setTranslateLanguage(lang)
                                    } else {
                                        libraryStore.setPronounceLanguage(lang)
                                    }
                                    if (lang != LyricsLanguage.OFF) viewMode = NowPlayingViewMode.LYRICS
                                    langPickerTarget = null
                                }
                                .padding(horizontal = 18.dp, vertical = 15.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(
                                text = lang.label,
                                color = Color.White,
                                fontSize = 16.sp,
                                fontWeight = if (selected) FontWeight.Bold else FontWeight.Normal,
                                modifier = Modifier.weight(1f),
                            )
                            if (selected) {
                                Icon(Icons.Rounded.Check, contentDescription = null, tint = Color.White, modifier = Modifier.size(20.dp))
                            }
                        }
                        if (idx < LyricsLanguage.entries.lastIndex) {
                            HorizontalDivider(color = Color.White.copy(alpha = 0.07f), modifier = Modifier.padding(horizontal = 18.dp))
                        }
                    }
                }
                Spacer(Modifier.height(12.dp))
            }
        }
    }

    // Lyrics Source Picker Sheet (Requirement 9: shows currently active source + lets user switch!)
    if (showLyricsSourceSheet) {
        val activeSourceName = state.lyrics?.source
        ModalBottomSheet(
            onDismissRequest = { showLyricsSourceSheet = false },
            containerColor = Color(0xF50C0C10),
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .navigationBarsPadding()
                    .padding(horizontal = 16.dp, vertical = 4.dp),
            ) {
                Text(
                    text = "Lyrics source",
                    color = Color.White,
                    fontSize = 20.sp,
                    fontWeight = FontWeight.ExtraBold,
                    modifier = Modifier.align(Alignment.CenterHorizontally),
                )
                Spacer(Modifier.height(6.dp))
                Text(
                    text = when {
                        state.lyricsLoading -> "Loading lyrics..."
                        activeSourceName != null -> "Currently playing from: $activeSourceName (${if (state.lyrics.isSynced) "Synced" else "Plain"})"
                        else -> "No lyrics found for this song"
                    },
                    color = accent,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.align(Alignment.CenterHorizontally),
                )
                Spacer(Modifier.height(14.dp))
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(22.dp))
                        .background(Color(0xFF17171C))
                        .border(1.dp, Color.White.copy(alpha = 0.08f), RoundedCornerShape(22.dp)),
                ) {
                    LyricsSourcePref.entries.forEachIndexed { idx, src ->
                        val isPref = src == libState.lyricsSource
                        val isLive = activeSourceName != null && activeSourceName.equals(src.label, ignoreCase = true)
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable {
                                    libraryStore.setLyricsSource(src)
                                    playerManager.reloadLyricsForCurrent()
                                    viewMode = NowPlayingViewMode.LYRICS
                                    showLyricsSourceSheet = false
                                }
                                .padding(horizontal = 18.dp, vertical = 14.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(
                                text = src.label,
                                color = Color.White,
                                fontSize = 15.5.sp,
                                fontWeight = if (isPref) FontWeight.Bold else FontWeight.Normal,
                                modifier = Modifier.weight(1f),
                            )
                            if (isLive) {
                                Box(
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(10.dp))
                                        .background(accent.copy(alpha = 0.20f))
                                        .padding(horizontal = 8.dp, vertical = 3.dp),
                                ) {
                                    Text("Active", color = accent, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                                }
                                Spacer(Modifier.width(8.dp))
                            }
                            if (isPref) {
                                Icon(Icons.Rounded.Check, contentDescription = null, tint = accent, modifier = Modifier.size(20.dp))
                            }
                        }
                        if (idx < LyricsSourcePref.entries.lastIndex) {
                            HorizontalDivider(color = Color.White.copy(alpha = 0.07f), modifier = Modifier.padding(horizontal = 18.dp))
                        }
                    }
                }
                Spacer(Modifier.height(14.dp))
            }
        }
    }

    // Add to Playlist Picker Sheet (Requirement 10: pick any playlist or create a new one!)
    if (showPlaylistPickerSheet) {
        ModalBottomSheet(
            onDismissRequest = { showPlaylistPickerSheet = false },
            containerColor = Color(0xF5121216),
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .navigationBarsPadding()
                    .padding(horizontal = 18.dp, vertical = 6.dp),
            ) {
                Text("Add to playlist", color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold)
                Spacer(Modifier.height(12.dp))
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                    OutlinedTextField(
                        value = newPlaylistName,
                        onValueChange = { newPlaylistName = it },
                        placeholder = { Text("New playlist name", color = VibeColors.TextMuted) },
                        singleLine = true,
                        modifier = Modifier.weight(1f),
                    )
                    Spacer(Modifier.width(8.dp))
                    TextButton(
                        onClick = {
                            if (newPlaylistName.isNotBlank()) {
                                libraryStore.createPlaylist(newPlaylistName.trim(), listOf(track))
                                newPlaylistName = ""
                                showPlaylistPickerSheet = false
                            }
                        },
                    ) {
                        Text("Create", color = accent, fontWeight = FontWeight.Bold)
                    }
                }
                if (libState.playlists.isNotEmpty()) {
                    Spacer(Modifier.height(12.dp))
                    for (pl in libState.playlists) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .clickable {
                                    libraryStore.addTrackToPlaylist(pl.id, track)
                                    showPlaylistPickerSheet = false
                                }
                                .padding(vertical = 12.dp, horizontal = 8.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Icon(Icons.Rounded.Add, contentDescription = null, tint = accent, modifier = Modifier.size(20.dp))
                            Spacer(Modifier.width(12.dp))
                            Text(pl.name, color = Color.White, fontSize = 15.5.sp, modifier = Modifier.weight(1f))
                            Text("${pl.tracks.size} songs", color = VibeColors.TextSecondary, fontSize = 12.sp)
                        }
                    }
                }
                Spacer(Modifier.height(14.dp))
            }
        }
    }

    // Sleep Timer Picker Sheet
    if (showSleepTimerSheet) {
        val presets = listOf(
            "5 minutes" to 5 * 60_000L,
            "15 minutes" to 15 * 60_000L,
            "30 minutes" to 30 * 60_000L,
            "45 minutes" to 45 * 60_000L,
            "1 hour" to 60 * 60_000L,
        )
        ModalBottomSheet(
            onDismissRequest = { showSleepTimerSheet = false },
            containerColor = Color(0xEB15151C),
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .navigationBarsPadding()
                    .padding(horizontal = 20.dp, vertical = 10.dp),
            ) {
                Text("Sleep timer", color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.height(10.dp))
                for ((label, ms) in presets) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable {
                                playerManager.setSleepTimer(ms)
                                showSleepTimerSheet = false
                            }
                            .padding(vertical = 13.dp),
                    ) {
                        Text(label, color = Color.White, fontSize = 15.sp)
                    }
                }
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable {
                            playerManager.setSleepTimer(null, endOfTrack = true)
                            showSleepTimerSheet = false
                        }
                        .padding(vertical = 13.dp),
                ) {
                    Text("End of current track", color = Color.White, fontSize = 15.sp)
                }
                if (state.hasSleepTimer) {
                    HorizontalDivider(color = VibeColors.GlassBorder)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable {
                                playerManager.cancelSleepTimer()
                                showSleepTimerSheet = false
                            }
                            .padding(vertical = 13.dp),
                    ) {
                        Text("Turn off sleep timer", color = Color(0xFFFF5252), fontWeight = FontWeight.Bold)
                    }
                }
                Spacer(Modifier.height(12.dp))
            }
        }
    }
}

@Composable
private fun ModeToggleChip(
    label: String,
    selected: Boolean,
    accent: Color,
    onClick: () -> Unit,
) {
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(18.dp))
            .background(if (selected) accent else Color.Transparent)
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 5.dp),
    ) {
        Text(
            text = label,
            color = if (selected) Color.Black else Color.White.copy(alpha = 0.78f),
            fontSize = 12.sp,
            fontWeight = FontWeight.Bold,
        )
    }
}

@Composable
private fun QuickOptionTile(
    icon: ImageVector,
    label: String,
    tint: Color = Color.White,
    bgColor: Color = Color(0xCC222226),
    borderColor: Color = Color.White.copy(alpha = 0.14f),
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(16.dp))
            .background(bgColor)
            .border(1.dp, borderColor, RoundedCornerShape(16.dp))
            .clickable(onClick = onClick)
            .padding(vertical = 11.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Icon(icon, contentDescription = label, tint = tint, modifier = Modifier.size(20.dp))
        Spacer(Modifier.height(4.dp))
        Text(label, color = Color.White, fontSize = 11.5.sp, fontWeight = FontWeight.Medium)
    }
}

@Composable
private fun OptionActionRow(
    label: String,
    icon: ImageVector,
    trailingSubtitle: String? = null,
    compact: Boolean = false,
    onClick: () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = if (compact) 11.dp else 14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, color = Color.White, fontSize = if (compact) 14.5.sp else 15.sp, modifier = Modifier.weight(1f))
        if (!trailingSubtitle.isNullOrBlank()) {
            Text(
                text = trailingSubtitle,
                color = Color.White.copy(alpha = 0.62f),
                fontSize = 12.sp,
                modifier = Modifier.padding(end = 10.dp),
            )
        }
        Icon(icon, contentDescription = null, tint = Color.White.copy(alpha = 0.78f), modifier = Modifier.size(19.dp))
    }
}

@Composable
private fun LyricsMenuSwitchRow(
    icon: ImageVector,
    badgeColor: Color,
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
            .padding(horizontal = 16.dp, vertical = 13.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            modifier = Modifier.size(36.dp).clip(RoundedCornerShape(10.dp)).background(badgeColor),
            contentAlignment = Alignment.Center,
        ) {
            Icon(icon, contentDescription = null, tint = Color.White, modifier = Modifier.size(20.dp))
        }
        Spacer(Modifier.width(14.dp))
        Column(modifier = Modifier.weight(1f)) {
            Text(title, color = Color.White, fontSize = 15.5.sp, fontWeight = FontWeight.SemiBold)
            Text(subtitle, color = VibeColors.TextSecondary, fontSize = 12.sp, lineHeight = 16.sp)
        }
        Spacer(Modifier.width(10.dp))
        Switch(
            checked = checked,
            onCheckedChange = onCheckedChange,
            colors = SwitchDefaults.colors(
                checkedThumbColor = Color.White,
                checkedTrackColor = accent,
                uncheckedThumbColor = Color.White,
                uncheckedTrackColor = Color.White.copy(alpha = 0.22f),
            ),
        )
    }
}

@Composable
private fun LyricsMenuNavRow(
    icon: ImageVector,
    badgeColor: Color,
    title: String,
    valueLabel: String,
    onClick: () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            modifier = Modifier.size(36.dp).clip(RoundedCornerShape(10.dp)).background(badgeColor),
            contentAlignment = Alignment.Center,
        ) {
            Icon(icon, contentDescription = null, tint = Color.White, modifier = Modifier.size(20.dp))
        }
        Spacer(Modifier.width(14.dp))
        Text(title, color = Color.White, fontSize = 15.5.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
        Text(valueLabel, color = VibeColors.TextSecondary, fontSize = 14.5.sp)
        Spacer(Modifier.width(6.dp))
        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = VibeColors.TextMuted, modifier = Modifier.size(20.dp))
    }
}

@Composable
private fun SyncedLyricsView(
    state: PlaybackUiState,
    libState: LibraryAndSettingsState,
    lyricsRepo: LyricsRepository,
    livePosMs: Long,
    activeIdx: Int,
    accent: Color,
    onSeek: (Long) -> Unit,
) {
    val lyrics = state.lyrics
    val listState = rememberLazyListState()
    val translateLang = libState.translateLanguage
    val pronounceLang = libState.pronounceLanguage
    val translateActive = libState.translateLyrics && translateLang != LyricsLanguage.OFF
    val pronounceActive = libState.pronounceLyrics && pronounceLang != LyricsLanguage.OFF

    val translations = remember(state.currentTrack?.videoId, translateLang) { mutableStateMapOf<Int, String>() }
    val pronunciations = remember(state.currentTrack?.videoId, pronounceLang) { mutableStateMapOf<Int, String>() }
    val romanisations = remember(state.currentTrack?.videoId) { mutableStateMapOf<Int, String>() }

    LaunchedEffect(activeIdx) {
        if (activeIdx >= 0) {
            listState.animateScrollToItem((activeIdx - 1).coerceAtLeast(0))
        }
    }

    // Fast batched translation of ALL song lyrics in user's chosen language (Sinhala/Tamil/Hindi/etc. Unicode!)
    LaunchedEffect(translateActive, translateLang, lyrics) {
        if (!translateActive || lyrics == null || lyrics.isEmpty) return@LaunchedEffect
        val mapped = lyricsRepo.translateBatch(lyrics.lines, translateLang)
        translations.putAll(mapped)
    }

    // Phonetic pronunciation for 100% of the song's lines (NEVER cancelled on activeIdx ticks!)
    LaunchedEffect(pronounceActive, pronounceLang, lyrics) {
        if (!pronounceActive || lyrics == null || lyrics.isEmpty) return@LaunchedEffect
        lyricsRepo.pronounceBatch(lyrics.lines, pronounceLang) { chunkMap ->
            pronunciations.putAll(chunkMap)
        }
    }

    // Universal Romanisation for ALL non-Latin lyric lines
    LaunchedEffect(libState.romaniseLyrics, lyrics) {
        if (!libState.romaniseLyrics || lyrics == null || lyrics.isEmpty) return@LaunchedEffect
        for (i in lyrics.lines.indices) {
            if (i !in romanisations) {
                val rm = lyricsRepo.romaniseLine(lyrics.lines[i].text)
                if (!rm.isNullOrBlank() && !rm.equals(lyrics.lines[i].text.trim(), ignoreCase = true)) {
                    romanisations[i] = rm
                }
            }
        }
    }

    when {
        state.lyricsLoading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            CircularProgressIndicator(color = accent)
        }
        lyrics == null || lyrics.isEmpty -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            Text(
                "No synced lyrics found (${libState.lyricsSource.label}).",
                color = VibeColors.TextSecondary,
            )
        }
        else -> LazyColumn(
            state = listState,
            contentPadding = PaddingValues(vertical = 28.dp),
            verticalArrangement = Arrangement.spacedBy(20.dp),
            modifier = Modifier.fillMaxSize(),
        ) {
            itemsIndexed(lyrics.lines) { idx, line ->
                val isActive = idx == activeIdx
                val distance = if (activeIdx >= 0) abs(idx - activeIdx) else 0
                val nextStart = lyrics.lines.getOrNull(idx + 1)?.startMs
                val romanised = if (libState.romaniseLyrics) {
                    romanisations[idx] ?: LyricsRepository.romaniseIfNonLatin(line.text)
                } else {
                    null
                }
                val pronounced = if (pronounceActive) pronunciations[idx] else null
                val translated = if (translateActive) translations[idx] else null
                val useBlur = libState.lyricsStyle == LyricsVisualStyle.BLUR_FOCUS &&
                    !libState.effectiveLiteMode &&
                    !isActive &&
                    distance >= 2

                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(14.dp))
                        .background(
                            if (isActive && libState.lyricsStyle == LyricsVisualStyle.GLOW_BAR) {
                                accent.copy(alpha = 0.12f)
                            } else {
                                Color.Transparent
                            },
                        )
                        .clickable { if (lyrics.isSynced) onSeek(line.startMs) }
                        .padding(
                            horizontal = if (libState.lyricsStyle == LyricsVisualStyle.GLOW_BAR && isActive) 10.dp else 2.dp,
                            vertical = 4.dp,
                        ),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    if (libState.lyricsStyle == LyricsVisualStyle.GLOW_BAR && isActive) {
                        Box(
                            modifier = Modifier
                                .width(3.5.dp)
                                .height(26.dp)
                                .clip(RoundedCornerShape(4.dp))
                                .background(accent),
                        )
                        Spacer(Modifier.width(10.dp))
                    }
                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .then(if (useBlur) Modifier.blur((distance.coerceAtMost(3) * 1.4f).dp) else Modifier),
                    ) {
                        if (isActive) {
                            KaraokeSweepLine(
                                line = line,
                                nextLineStartMs = nextStart,
                                livePosMs = livePosMs,
                                fontSize = 24.sp,
                            )
                        } else {
                            Text(
                                text = line.text,
                                color = Color.White.copy(alpha = if (idx < activeIdx) 0.30f else 0.46f),
                                fontSize = 22.sp,
                                fontWeight = FontWeight.Bold,
                                lineHeight = 29.sp,
                            )
                        }
                        // Phonetic Pronunciation line (crisp White like lyrics so it is always clearly visible!)
                        if (pronounced != null) {
                            Spacer(Modifier.height(5.dp))
                            Text(
                                text = pronounced,
                                color = Color.White.copy(alpha = if (isActive) 0.90f else 0.42f),
                                fontSize = if (isActive) 16.sp else 14.5.sp,
                                fontWeight = if (isActive) FontWeight.Medium else FontWeight.Normal,
                                lineHeight = 22.sp,
                            )
                        }
                        // Latin Romanisation line
                        if (romanised != null) {
                            Spacer(Modifier.height(4.dp))
                            Text(
                                text = romanised,
                                color = Color.White.copy(alpha = if (isActive) 0.78f else 0.38f),
                                fontSize = 13.5.sp,
                                fontStyle = FontStyle.Italic,
                            )
                        }
                        // Meaning Translation line matching `SS/translate.jpg` (crisp Sinhala/Unicode!)
                        if (translated != null) {
                            Spacer(Modifier.height(6.dp))
                            Text(
                                text = translated,
                                color = Color.White.copy(alpha = if (isActive) 0.92f else 0.40f),
                                fontSize = if (isActive) 16.5.sp else 14.5.sp,
                                fontWeight = if (isActive) FontWeight.Medium else FontWeight.Normal,
                                lineHeight = 23.sp,
                            )
                        }
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun KaraokeSweepLine(
    line: LyricLine,
    nextLineStartMs: Long?,
    livePosMs: Long,
    fontSize: TextUnit,
) {
    val words = remember(line.text) {
        line.text.split(Regex("\\s+")).filter { it.isNotEmpty() }
    }
    val lineStart = line.startMs
    val rawSpan = if (nextLineStartMs != null && nextLineStartMs > lineStart) {
        ((nextLineStartMs - lineStart) * 0.88).toLong()
    } else {
        words.size * 320L
    }
    val totalDur = rawSpan.coerceIn(
        max(500L, words.size * 140L),
        max(1200L, words.size * 500L),
    )
    val totalWeight = remember(words) { words.sumOf { it.length + 1 }.coerceAtLeast(1) }

    FlowRow(
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalArrangement = Arrangement.spacedBy(3.dp),
    ) {
        var cursor = lineStart.toDouble()
        for (word in words) {
            val wDur = totalDur * ((word.length + 1).toDouble() / totalWeight)
            val start = cursor
            val end = cursor + max(90.0, wDur)
            val progress = ((livePosMs - start) / (end - start)).toFloat().coerceIn(0f, 1f)
            cursor += wDur

            val textStyle = when {
                progress <= 0.001f -> TextStyle(
                    color = Color.White.copy(alpha = 0.36f),
                    fontSize = fontSize,
                    fontWeight = FontWeight.ExtraBold,
                )
                progress >= 0.999f -> TextStyle(
                    color = Color.White,
                    fontSize = fontSize,
                    fontWeight = FontWeight.ExtraBold,
                )
                else -> {
                    val left = (progress - 0.14f).coerceIn(0f, 1f)
                    val right = (progress + 0.14f).coerceIn(0f, 1f)
                    TextStyle(
                        brush = Brush.horizontalGradient(
                            0f to Color.White,
                            left to Color.White,
                            right to Color.White.copy(alpha = 0.36f),
                            1f to Color.White.copy(alpha = 0.36f),
                        ),
                        fontSize = fontSize,
                        fontWeight = FontWeight.ExtraBold,
                    )
                }
            }
            Text(text = word, style = textStyle)
        }
    }
}

@Composable
private fun UpNextQueueView(
    state: PlaybackUiState,
    onSelectTrack: (Int) -> Unit,
    onRemoveTrack: (Int) -> Unit,
) {
    Column(modifier = Modifier.fillMaxSize().padding(top = 12.dp)) {
        Text("Playing next", color = Color.White, fontSize = 18.sp, fontWeight = FontWeight.Bold)
        Text("${state.sourceLabel} · ${state.queue.size} songs", color = VibeColors.TextSecondary, fontSize = 12.5.sp)
        Spacer(Modifier.height(10.dp))
        LazyColumn(verticalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.fillMaxSize()) {
            itemsIndexed(state.queue) { idx, item ->
                val isCurrent = idx == state.currentIndex
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(12.dp))
                        .clickable { onSelectTrack(idx) }
                        .padding(vertical = 6.dp, horizontal = 4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box(
                        modifier = Modifier
                            .size(46.dp)
                            .clip(RoundedCornerShape(8.dp))
                            .background(VibeColors.SurfaceElevated),
                    ) {
                        HdCoverImage(
                            url = item.thumbnailUrl,
                            contentDescription = null,
                            contentScale = ContentScale.Crop,
                            modifier = Modifier.fillMaxSize(),
                        )
                        if (isCurrent) PlayingEqBarsOverlay(isPlaying = state.isPlaying)
                    }
                    Spacer(Modifier.width(12.dp))
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = item.title,
                            color = Color.White,
                            fontSize = 14.5.sp,
                            fontWeight = if (isCurrent) FontWeight.Bold else FontWeight.Medium,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            text = item.artist,
                            color = VibeColors.TextSecondary,
                            fontSize = 12.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    if (!isCurrent) {
                        IconButton(
                            onClick = { onRemoveTrack(idx) },
                            modifier = Modifier.size(32.dp),
                        ) {
                            Icon(Icons.Rounded.Close, contentDescription = "Remove from queue", tint = VibeColors.TextMuted, modifier = Modifier.size(18.dp))
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun PlayingEqBarsOverlay(isPlaying: Boolean) {
    val infinite = rememberInfiniteTransition(label = "eq")
    val phase by infinite.animateFloat(
        initialValue = 0f,
        targetValue = (2 * Math.PI).toFloat(),
        animationSpec = infiniteRepeatable(tween(900, easing = LinearEasing), AnimRepeatMode.Restart),
        label = "phase",
    )
    val h1 = if (isPlaying) 6f + 11f * abs(sin(phase)) else 7f
    val h2 = if (isPlaying) 7f + 13f * abs(sin(phase + 1.3f)) else 11f
    val h3 = if (isPlaying) 5f + 11f * abs(sin(phase + 2.6f)) else 8f

    Box(
        modifier = Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.48f)),
        contentAlignment = Alignment.Center,
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(3.dp), verticalAlignment = Alignment.Bottom) {
            Box(Modifier.width(3.5.dp).height(h1.dp).clip(RoundedCornerShape(2.dp)).background(Color.White))
            Box(Modifier.width(3.5.dp).height(h2.dp).clip(RoundedCornerShape(2.dp)).background(Color.White))
            Box(Modifier.width(3.5.dp).height(h3.dp).clip(RoundedCornerShape(2.dp)).background(Color.White))
        }
    }
}

@Composable
fun FrostedCircleButton(
    size: androidx.compose.ui.unit.Dp,
    onClick: () -> Unit,
    content: @Composable () -> Unit,
) {
    Box(
        modifier = Modifier
            .size(size)
            .clip(CircleShape)
            .background(VibeColors.GlassFill)
            .border(1.dp, VibeColors.GlassBorder, CircleShape)
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        content()
    }
}

/**
 * Reusable frosted Player More menu UI (`SS/more.jpg`) for any track tapped
 * from Home shelves ("Song mixes", "Quick picks", "Trending songs for you").
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TrackMoreOptionsModalSheet(
    track: MusicTrack,
    libState: LibraryAndSettingsState,
    libraryStore: LocalLibraryStore,
    playerManager: PlayerManager,
    innerTube: InnerTubeClient,
    onOpenSoundFx: () -> Unit,
    onOpenCollection: (browseId: String, title: String, subtitle: String, thumbUrl: String?) -> Unit,
    onDismiss: () -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val accent = libState.accent.color
    val isLiked = libState.isLiked(track.videoId)
    val primaryArtist = remember(track.artist) {
        track.artist.split(",", "&", "•", "·", "feat.").firstOrNull()?.trim().orEmpty().ifEmpty { track.artist }
    }
    var showDownloaderDialog by remember { mutableStateOf(false) }
    var showPlaylistPicker by remember { mutableStateOf(false) }
    val moreSheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val moreCardBg = Color(0xCC222226)
    val moreCardBorder = Color.White.copy(alpha = 0.14f)

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = moreSheetState,
        containerColor = Color.Transparent,
        scrimColor = Color.Black.copy(alpha = 0.56f),
        dragHandle = null,
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(horizontal = 12.dp, vertical = 6.dp),
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(24.dp))
                    .background(moreCardBg)
                    .border(1.dp, moreCardBorder, RoundedCornerShape(24.dp))
                    .padding(vertical = 12.dp, horizontal = 18.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                HdCoverImage(
                    url = track.thumbnailUrl,
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.size(112.dp).clip(RoundedCornerShape(16.dp)).background(VibeColors.SurfaceElevated),
                )
                Spacer(Modifier.height(8.dp))
                Text(track.title, color = Color.White, fontWeight = FontWeight.Bold, fontSize = 16.5.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(track.artist, color = Color.White.copy(alpha = 0.65f), fontSize = 12.5.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }

            Spacer(Modifier.height(8.dp))

            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                QuickOptionTile(
                    icon = if (isLiked) Icons.Rounded.Favorite else Icons.Rounded.FavoriteBorder,
                    label = "Like",
                    tint = if (isLiked) accent else Color.White,
                    bgColor = moreCardBg,
                    borderColor = moreCardBorder,
                    modifier = Modifier.weight(1f),
                    onClick = { onDismiss(); libraryStore.toggleLike(track) },
                )
                QuickOptionTile(
                    icon = Icons.Rounded.Download,
                    label = "Download",
                    bgColor = moreCardBg,
                    borderColor = moreCardBorder,
                    modifier = Modifier.weight(1f),
                    onClick = {
                        if (!ExternalTools.launchExternalDownloader(context, track)) {
                            showDownloaderDialog = true
                        } else {
                            onDismiss()
                        }
                    },
                )
                QuickOptionTile(
                    icon = Icons.Rounded.AddCircleOutline,
                    label = "Playlist",
                    bgColor = moreCardBg,
                    borderColor = moreCardBorder,
                    modifier = Modifier.weight(1f),
                    onClick = { showPlaylistPicker = true },
                )
                QuickOptionTile(
                    icon = Icons.Rounded.Share,
                    label = "Share",
                    bgColor = moreCardBg,
                    borderColor = moreCardBorder,
                    modifier = Modifier.weight(1f),
                    onClick = { onDismiss(); ExternalTools.shareTrack(context, track) },
                )
            }

            Spacer(Modifier.height(8.dp))

            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(18.dp))
                    .background(moreCardBg)
                    .border(1.dp, moreCardBorder, RoundedCornerShape(18.dp)),
            ) {
                OptionActionRow("Play next", Icons.AutoMirrored.Rounded.PlaylistPlay, compact = true) {
                    onDismiss(); playerManager.playNext(track)
                }
                HorizontalDivider(color = Color.White.copy(alpha = 0.08f))
                OptionActionRow("Add to queue", Icons.AutoMirrored.Rounded.QueueMusic, compact = true) {
                    onDismiss(); playerManager.addToQueue(track)
                }
            }

            Spacer(Modifier.height(7.dp))

            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(18.dp))
                    .background(moreCardBg)
                    .border(1.dp, moreCardBorder, RoundedCornerShape(18.dp)),
            ) {
                OptionActionRow("Start radio", Icons.Rounded.Radio, compact = true) {
                    onDismiss(); playerManager.startRadioFrom(track)
                }
                HorizontalDivider(color = Color.White.copy(alpha = 0.08f))
                OptionActionRow("Go to album", Icons.Rounded.Album, compact = true) {
                    onDismiss()
                    scope.launch {
                        val res = runCatching {
                            innerTube.searchStructured("${track.title} $primaryArtist", SearchFilter.ALBUMS)
                        }.getOrNull()
                        val alb = res?.flatItems?.firstOrNull { !it.browseId.isNullOrBlank() }
                        if (alb != null && !alb.browseId.isNullOrBlank()) {
                            onOpenCollection(alb.browseId, alb.title, alb.subtitle, alb.thumbnailUrl)
                        }
                    }
                }
                HorizontalDivider(color = Color.White.copy(alpha = 0.08f))
                OptionActionRow("Go to $primaryArtist", Icons.Rounded.Mic, compact = true) {
                    onDismiss()
                    scope.launch {
                        val res = runCatching {
                            innerTube.searchStructured(primaryArtist, SearchFilter.ARTISTS)
                        }.getOrNull()
                        val art = res?.flatItems?.firstOrNull { !it.browseId.isNullOrBlank() }
                        if (art != null && !art.browseId.isNullOrBlank()) {
                            onOpenCollection(art.browseId, art.title, art.subtitle, art.thumbnailUrl)
                        }
                    }
                }
                HorizontalDivider(color = Color.White.copy(alpha = 0.08f))
                OptionActionRow("Sound effects", Icons.Rounded.Tune, compact = true) {
                    onDismiss(); onOpenSoundFx()
                }
            }
        }
    }

    if (showDownloaderDialog) {
        AlertDialog(
            onDismissRequest = { showDownloaderDialog = false; onDismiss() },
            containerColor = VibeColors.SurfaceElevated,
            title = { Text("VeloGrab app not installed", color = Color.White) },
            text = {
                Text(
                    "Song link has been copied to your clipboard!\n\nDownload and install VeloGrab (MP3/MP4 Downloader) to download audio & video.",
                    color = VibeColors.TextSecondary,
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    showDownloaderDialog = false
                    onDismiss()
                    ExternalTools.openUrl(context, ExternalTools.DOWNLOADER_RELEASES_URL)
                }) { Text("Download VeloGrab", color = accent) }
            },
            dismissButton = {
                TextButton(onClick = { showDownloaderDialog = false; onDismiss() }) {
                    Text("Close", color = VibeColors.TextSecondary)
                }
            },
        )
    }

    if (showPlaylistPicker) {
        AlertDialog(
            onDismissRequest = { showPlaylistPicker = false },
            containerColor = VibeColors.SurfaceElevated,
            title = { Text("Add to playlist", color = Color.White) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (libState.playlists.isEmpty()) {
                        Text("No playlists yet. Create one in Library.", color = VibeColors.TextSecondary)
                    } else {
                        for (pl in libState.playlists) {
                            TextButton(
                                onClick = {
                                    libraryStore.addTrackToPlaylist(pl.id, track)
                                    showPlaylistPicker = false
                                    onDismiss()
                                },
                                modifier = Modifier.fillMaxWidth(),
                            ) {
                                Text(pl.name, color = Color.White, modifier = Modifier.fillMaxWidth())
                            }
                        }
                    }
                }
            },
            confirmButton = {
                TextButton(onClick = { showPlaylistPicker = false }) {
                    Text("Close", color = accent)
                }
            },
        )
    }
}
