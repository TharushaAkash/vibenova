package com.vibenova.app.ui

import android.app.Activity
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.widget.Toast
import androidx.compose.material.icons.rounded.Nfc
import androidx.compose.material.icons.rounded.Tune
import com.vibenova.app.data.NfcShareManager
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode as AnimRepeatMode
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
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
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.PlaylistPlay
import androidx.compose.material.icons.automirrored.rounded.QueueMusic
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.AddCircleOutline
import androidx.compose.material.icons.rounded.ChevronLeft
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.FavoriteBorder
import androidx.compose.material.icons.rounded.MoreHoriz
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Radio
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material.icons.rounded.Shuffle
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import coil.request.ImageRequest
import coil.size.Size
import com.vibenova.app.data.CollectionDetail
import com.vibenova.app.data.ExternalTools
import com.vibenova.app.data.FollowedArtist
import com.vibenova.app.data.InnerTubeClient
import com.vibenova.app.data.MusicTrack
import com.vibenova.app.data.ShelfItem
import com.vibenova.app.data.ShelfItemKind
import com.vibenova.app.data.fallbackCoverUrl
import com.vibenova.app.data.upgradeCoverUrl
import kotlin.math.abs
import kotlin.math.sin

/**
 * High-resolution cover image loader that requests `maxresdefault.jpg` / `w1200`
 * at original crispness and automatically falls back to `sddefault.jpg` -> `hqdefault.jpg`
 * if an older YouTube upload lacks `maxresdefault.jpg`. Zero blur, zero broken covers!
 */
@Composable
fun HdCoverImage(
    url: String?,
    contentDescription: String?,
    modifier: Modifier = Modifier,
    contentScale: ContentScale = ContentScale.Crop,
) {
    val context = LocalContext.current
    val upgraded = remember(url) { upgradeCoverUrl(url) }
    var activeUrl by remember(upgraded) { mutableStateOf(upgraded) }
    val request = remember(activeUrl) {
        ImageRequest.Builder(context)
            .data(activeUrl)
            .size(Size.ORIGINAL)
            .crossfade(180)
            .build()
    }
    AsyncImage(
        model = request,
        contentDescription = contentDescription,
        contentScale = contentScale,
        onError = {
            val nextFallback = fallbackCoverUrl(activeUrl)
            if (nextFallback != null && nextFallback != activeUrl) {
                activeUrl = nextFallback
            }
        },
        modifier = modifier,
    )
}

/**
 * Reusable collapsing header that starts large and left-aligned on a solid
 * OLED background, then smoothly **shrinks**, **centers**, and becomes
 * **translucent** as the user scrolls down.
 */
@Composable
fun CollapsingPageHeader(
    title: String,
    collapsed: Boolean,
    leading: (@Composable () -> Unit)? = null,
    trailing: (@Composable () -> Unit)? = null,
) {
    val bg by animateColorAsState(
        targetValue = if (collapsed) Color.Black.copy(alpha = 0.68f) else VibeColors.Background,
        animationSpec = tween(220),
        label = "hdr_bg",
    )
    val fontSize by animateFloatAsState(
        targetValue = if (collapsed) 18f else 27f,
        animationSpec = tween(220),
        label = "hdr_fs",
    )
    val vertPad by animateDpAsState(
        targetValue = if (collapsed) 10.dp else 14.dp,
        animationSpec = tween(220),
        label = "hdr_pad",
    )

    Box(
        modifier = Modifier
            .fillMaxWidth()
            .background(bg)
            .statusBarsPadding()
            .padding(horizontal = 20.dp, vertical = vertPad),
    ) {
        if (leading != null) {
            Box(modifier = Modifier.align(Alignment.CenterStart)) { leading() }
        }
        Text(
            text = title,
            color = Color.White,
            fontSize = fontSize.sp,
            fontWeight = FontWeight.ExtraBold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier
                .align(if (collapsed) Alignment.Center else Alignment.CenterStart)
                .padding(
                    start = if (!collapsed && leading != null) 52.dp else 0.dp,
                    end = if (!collapsed && trailing != null) 52.dp else 0.dp,
                ),
        )
        if (trailing != null) {
            Box(modifier = Modifier.align(Alignment.CenterEnd)) { trailing() }
        }
    }
}

/**
 * Full-bleed Playlist / Album / Artist detail page matching `ss/playlist.jpg`:
 * - Hero cover image fading into OLED black
 * - Circular glass Back button
 * - Centered bold title, subtitle & song count
 * - `[Shuffle] [White Play Pill] [Save]` bar
 * - Full interactive tracklist
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CollectionDetailOverlay(
    browseId: String,
    initialTitle: String,
    initialSubtitle: String,
    initialThumb: String?,
    innerTube: InnerTubeClient,
    accent: Color,
    currentPlayingVideoId: String?,
    isPlaying: Boolean,
    isTrackLiked: (String) -> Boolean,
    isArtistFollowed: (String) -> Boolean = { false },
    onToggleFollowArtist: (FollowedArtist) -> Unit = {},
    onToggleLike: (MusicTrack) -> Unit,
    onPlayNext: (MusicTrack) -> Unit,
    onAddToQueue: (MusicTrack) -> Unit,
    onStartRadio: (MusicTrack) -> Unit,
    onSavePlaylist: (String, List<MusicTrack>) -> Unit,
    onPlayList: (List<MusicTrack>, Int, String) -> Unit,
    onOpenAlbum: (ShelfItem) -> Unit = {},
    onBack: () -> Unit,
) {
    val context = LocalContext.current
    var detail by remember {
        mutableStateOf(
            CollectionDetail(
                browseId = browseId,
                title = initialTitle,
                subtitle = initialSubtitle,
                thumbnailUrl = initialThumb,
            ),
        )
    }
    var loading by remember { mutableStateOf(true) }
    var saved by remember { mutableStateOf(false) }
    var optionsTrack by remember { mutableStateOf<MusicTrack?>(null) }
    var showAllArtistSongs by remember { mutableStateOf(false) }
    var aboutExpanded by remember { mutableStateOf(false) }

    LaunchedEffect(browseId) {
        loading = true
        detail = innerTube.getCollectionDetail(
            rawBrowseId = browseId,
            fallbackTitle = initialTitle,
            fallbackSubtitle = initialSubtitle,
            fallbackThumb = initialThumb,
        )
        loading = false
    }

    Box(modifier = Modifier.fillMaxSize().background(VibeColors.Background)) {
        LazyColumn(
            contentPadding = PaddingValues(bottom = 185.dp),
            modifier = Modifier.fillMaxSize(),
        ) {
            // Full-bleed Hero Artwork Header (`ss/playlist.jpg`)
            item {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(340.dp),
                ) {
                    if (detail.highResThumbUrl != null) {
                        HdCoverImage(
                            url = detail.thumbnailUrl,
                            contentDescription = detail.title,
                            contentScale = ContentScale.Crop,
                            modifier = Modifier.fillMaxSize(),
                        )
                    } else {
                        Box(Modifier.fillMaxSize().background(VibeColors.SurfaceElevated))
                    }
                    Box(
                        modifier = Modifier
                            .fillMaxSize()
                            .background(
                                Brush.verticalGradient(
                                    0.0f to Color.Black.copy(alpha = 0.25f),
                                    0.55f to Color.Black.copy(alpha = 0.55f),
                                    1.0f to VibeColors.Background,
                                ),
                            ),
                    )
                    // Top Bar: < Back on left, + and ... on right (`ss/playlist.jpg`)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .statusBarsPadding()
                            .padding(horizontal = 20.dp, vertical = 12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        FrostedCircleButton(size = 42.dp, onClick = onBack) {
                            Icon(Icons.Rounded.ChevronLeft, contentDescription = "Back", tint = Color.White)
                        }
                        Spacer(Modifier.weight(1f))
                        FrostedCircleButton(
                            size = 42.dp,
                            onClick = {
                                if (!saved && detail.tracks.isNotEmpty()) {
                                    onSavePlaylist(detail.title, detail.tracks)
                                    saved = true
                                }
                            },
                        ) {
                            Icon(Icons.Rounded.Add, contentDescription = "Save", tint = if (saved) accent else Color.White)
                        }
                        Spacer(Modifier.width(8.dp))
                        if (NfcShareManager.isNfcAvailable(context) && detail.tracks.isNotEmpty()) {
                            FrostedCircleButton(
                                size = 42.dp,
                                onClick = {
                                    val act = context as? Activity ?: return@FrostedCircleButton
                                    val uri = NfcShareManager.buildPlaylistUri(detail.title, detail.tracks)
                                    NfcShareManager.startNfcTapSession(act, uri) { msg ->
                                        Toast.makeText(context, msg, Toast.LENGTH_SHORT).show()
                                    }
                                },
                            ) {
                                Icon(Icons.Rounded.Nfc, contentDescription = "Share via NFC", tint = accent)
                            }
                            Spacer(Modifier.width(8.dp))
                        }
                        FrostedCircleButton(
                            size = 42.dp,
                            onClick = { optionsTrack = detail.tracks.firstOrNull() },
                        ) {
                            Icon(Icons.Rounded.MoreHoriz, contentDescription = "More", tint = Color.White)
                        }
                    }

                    // Centered Title + Accent Artist + Metadata (`ss/playlist.jpg`)
                    Column(
                        modifier = Modifier
                            .align(Alignment.BottomCenter)
                            .fillMaxWidth()
                            .padding(horizontal = 24.dp, vertical = 10.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        Text(
                            text = detail.title,
                            color = Color.White,
                            fontSize = 23.sp,
                            fontWeight = FontWeight.ExtraBold,
                            textAlign = TextAlign.Center,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                        )
                        if (detail.subtitle.isNotBlank()) {
                            Spacer(Modifier.height(4.dp))
                            Text(
                                text = detail.subtitle,
                                color = accent,
                                fontSize = 14.5.sp,
                                fontWeight = FontWeight.SemiBold,
                                textAlign = TextAlign.Center,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                        if (detail.isArtist) {
                            Spacer(Modifier.height(10.dp))
                            val following = isArtistFollowed(detail.browseId)
                            Box(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(22.dp))
                                    .background(if (following) Color.White.copy(alpha = 0.16f) else Color.White)
                                    .border(1.dp, Color.White.copy(alpha = 0.35f), RoundedCornerShape(22.dp))
                                    .clickable {
                                        onToggleFollowArtist(
                                            FollowedArtist(
                                                browseId = detail.browseId,
                                                name = detail.title,
                                                thumbnailUrl = detail.thumbnailUrl,
                                                subtitle = detail.subtitle.ifBlank { "Artist" },
                                            ),
                                        )
                                    }
                                    .padding(horizontal = 22.dp, vertical = 8.dp),
                            ) {
                                Text(
                                    text = if (following) "Following" else "Follow",
                                    color = if (following) Color.White else Color.Black,
                                    fontSize = 13.5.sp,
                                    fontWeight = FontWeight.Bold,
                                )
                            }
                        } else if (detail.tracks.isNotEmpty()) {
                            Spacer(Modifier.height(2.dp))
                            Text(
                                text = "PLAYLIST · ${detail.tracks.size} SONGS",
                                color = VibeColors.TextMuted,
                                fontSize = 11.5.sp,
                                fontWeight = FontWeight.Bold,
                                letterSpacing = 0.8.sp,
                            )
                        }
                    }
                }
            }

            // `[Shuffle] [White Play Pill] [Download]` Action Row (`ss/playlist.jpg`)
            item {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 24.dp, vertical = 12.dp),
                    horizontalArrangement = Arrangement.Center,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    FrostedCircleButton(
                        size = 48.dp,
                        onClick = {
                            if (detail.tracks.isNotEmpty()) {
                                onPlayList(detail.tracks.shuffled(), 0, detail.title)
                            }
                        },
                    ) {
                        Icon(Icons.Rounded.Shuffle, contentDescription = "Shuffle", tint = Color.White)
                    }
                    Spacer(Modifier.width(16.dp))
                    Row(
                        modifier = Modifier
                            .clip(RoundedCornerShape(28.dp))
                            .background(Color.White)
                            .clickable {
                                if (detail.tracks.isNotEmpty()) {
                                    onPlayList(detail.tracks, 0, detail.title)
                                }
                            }
                            .padding(horizontal = 36.dp, vertical = 13.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Icon(Icons.Rounded.PlayArrow, contentDescription = null, tint = Color.Black, modifier = Modifier.size(24.dp))
                        Spacer(Modifier.width(6.dp))
                        Text("Play", color = Color.Black, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                    }
                    Spacer(Modifier.width(16.dp))
                    FrostedCircleButton(
                        size = 48.dp,
                        onClick = {
                            detail.tracks.firstOrNull()?.let { first ->
                                if (!ExternalTools.launchExternalDownloader(context, first)) {
                                    ExternalTools.openUrl(context, ExternalTools.DOWNLOADER_RELEASES_URL)
                                }
                            }
                        },
                    ) {
                        Icon(Icons.Rounded.Download, contentDescription = "Download", tint = Color.White)
                    }
                }
            }

            if (loading) {
                item {
                    Box(Modifier.fillMaxWidth().padding(vertical = 48.dp), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(color = accent)
                    }
                }
            } else if (detail.tracks.isEmpty()) {
                item {
                    Text(
                        text = "No playable tracks found in this collection.",
                        color = VibeColors.TextSecondary,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.fillMaxWidth().padding(24.dp),
                    )
                }
            } else {
                // Artist "Top songs" header with Show all toggle (YouTube Music Artist page!)
                if (detail.isArtist) {
                    item {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 20.dp, vertical = 8.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(
                                text = "Top songs",
                                color = Color.White,
                                fontSize = 20.sp,
                                fontWeight = FontWeight.ExtraBold,
                                modifier = Modifier.weight(1f),
                            )
                            if (detail.tracks.size > 5) {
                                Text(
                                    text = if (showAllArtistSongs) "Show less" else "Show all",
                                    color = accent,
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Bold,
                                    modifier = Modifier
                                        .clickable { showAllArtistSongs = !showAllArtistSongs }
                                        .padding(horizontal = 6.dp, vertical = 4.dp),
                                )
                            }
                        }
                    }
                }

                val visibleTracks = if (detail.isArtist && !showAllArtistSongs) {
                    detail.tracks.take(5)
                } else {
                    detail.tracks
                }

                // Tracklist with 48x48 Rounded Artwork Thumbnails + Active EQ Overlay + `...` Button (`ss/playlist 2.jpg`)
                itemsIndexed(visibleTracks) { idx, track ->
                    val isCurrent = track.videoId == currentPlayingVideoId
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { onPlayList(detail.tracks, idx, detail.title) }
                            .padding(start = 18.dp, end = 8.dp, top = 8.dp, bottom = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(
                            modifier = Modifier
                                .size(50.dp)
                                .clip(RoundedCornerShape(10.dp))
                                .background(VibeColors.SurfaceElevated),
                            contentAlignment = Alignment.Center,
                        ) {
                            AsyncImage(
                                model = track.highResThumbUrl ?: detail.highResThumbUrl,
                                contentDescription = track.title,
                                contentScale = ContentScale.Crop,
                                modifier = Modifier.fillMaxSize(),
                            )
                            if (isCurrent) {
                                Box(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .background(Color.Black.copy(alpha = 0.50f)),
                                    contentAlignment = Alignment.Center,
                                ) {
                                    AccentMiniEqBars(accent = Color.White, isPlaying = isPlaying)
                                }
                            }
                        }
                        Spacer(Modifier.width(14.dp))
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = track.title,
                                color = if (isCurrent) accent else Color.White,
                                fontSize = 15.sp,
                                fontWeight = FontWeight.SemiBold,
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
                        IconButton(onClick = { optionsTrack = track }) {
                            Icon(Icons.Rounded.MoreHoriz, contentDescription = "Track options", tint = Color.White.copy(alpha = 0.78f))
                        }
                    }
                }
                if (detail.isArtist) {
                    if (detail.artistShelves.isNotEmpty()) {
                        for (shelf in detail.artistShelves) {
                            item {
                                Spacer(Modifier.height(18.dp))
                                Text(
                                    text = shelf.title,
                                    color = Color.White,
                                    fontSize = 19.sp,
                                    fontWeight = FontWeight.ExtraBold,
                                    modifier = Modifier.padding(horizontal = 20.dp, vertical = 8.dp),
                                )
                                LazyRow(
                                    contentPadding = PaddingValues(horizontal = 20.dp),
                                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                                ) {
                                    items(shelf.items) { shelfItem ->
                                        ShelfItemCard(
                                            item = shelfItem,
                                            onClick = {
                                                if (shelfItem.kind == ShelfItemKind.TRACK && shelfItem.track != null) {
                                                    val tracks = shelf.items.mapNotNull { it.track }
                                                    val start = tracks.indexOfFirst { it.videoId == shelfItem.track.videoId }.coerceAtLeast(0)
                                                    onPlayList(tracks, start, "${detail.title} · ${shelf.title}")
                                                } else {
                                                    onOpenAlbum(shelfItem)
                                                }
                                            },
                                        )
                                    }
                                }
                            }
                        }
                    } else if (detail.albums.isNotEmpty()) {
                        item {
                            Spacer(Modifier.height(18.dp))
                            Text(
                                text = "Albums & Singles",
                                color = Color.White,
                                fontSize = 19.sp,
                                fontWeight = FontWeight.ExtraBold,
                                modifier = Modifier.padding(horizontal = 20.dp, vertical = 8.dp),
                            )
                            LazyRow(
                                contentPadding = PaddingValues(horizontal = 20.dp),
                                horizontalArrangement = Arrangement.spacedBy(12.dp),
                            ) {
                                items(detail.albums) { alb ->
                                    ShelfItemCard(item = alb, onClick = { onOpenAlbum(alb) })
                                }
                            }
                        }
                    }

                    // Artist About section (matching YouTube Music Artist page!)
                    if (!detail.aboutText.isNullOrBlank() || !detail.monthlyAudience.isNullOrBlank()) {
                        item {
                            Spacer(Modifier.height(22.dp))
                            Column(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = 20.dp)
                                    .clip(RoundedCornerShape(20.dp))
                                    .background(Color(0xFF15151A))
                                    .border(1.dp, Color.White.copy(alpha = 0.08f), RoundedCornerShape(20.dp))
                                    .clickable { aboutExpanded = !aboutExpanded }
                                    .padding(16.dp),
                            ) {
                                Text(
                                    text = "About",
                                    color = Color.White,
                                    fontSize = 19.sp,
                                    fontWeight = FontWeight.ExtraBold,
                                )
                                if (!detail.monthlyAudience.isNullOrBlank()) {
                                    Spacer(Modifier.height(6.dp))
                                    Text(
                                        text = detail.monthlyAudience!!,
                                        color = accent,
                                        fontSize = 13.sp,
                                        fontWeight = FontWeight.SemiBold,
                                    )
                                }
                                if (!detail.aboutText.isNullOrBlank()) {
                                    Spacer(Modifier.height(8.dp))
                                    Text(
                                        text = detail.aboutText!!,
                                        color = VibeColors.TextSecondary,
                                        fontSize = 13.5.sp,
                                        lineHeight = 20.sp,
                                        maxLines = if (aboutExpanded) Int.MAX_VALUE else 4,
                                        overflow = TextOverflow.Ellipsis,
                                    )
                                    Spacer(Modifier.height(6.dp))
                                    Text(
                                        text = if (aboutExpanded) "Show less" else "Read more",
                                        color = Color.White,
                                        fontSize = 12.5.sp,
                                        fontWeight = FontWeight.Bold,
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Track `...` More Sheet matching `ss/playlist 3.jpg`!
    optionsTrack?.let { tr ->
        val liked = isTrackLiked(tr.videoId)
        ModalBottomSheet(
            onDismissRequest = { optionsTrack = null },
            containerColor = Color.Transparent,
            dragHandle = null,
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 12.dp, vertical = 8.dp)
                    .navigationBarsPadding(),
            ) {
                // Top Artwork Card (`ss/playlist 3.jpg`)
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(26.dp))
                        .background(Color(0xE61A1A22))
                        .border(1.dp, VibeColors.GlassBorder, RoundedCornerShape(26.dp))
                        .padding(20.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    AsyncImage(
                        model = tr.highResThumbUrl ?: detail.highResThumbUrl,
                        contentDescription = tr.title,
                        contentScale = ContentScale.Crop,
                        modifier = Modifier.size(138.dp).clip(RoundedCornerShape(16.dp)).background(VibeColors.SurfaceElevated),
                    )
                    Spacer(Modifier.height(12.dp))
                    Text(tr.title, color = Color.White, fontWeight = FontWeight.Bold, fontSize = 17.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(tr.artist, color = VibeColors.TextSecondary, fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }

                Spacer(Modifier.height(10.dp))

                // 4 Quick Action Cards: Like | Download | Playlist | Share (`ss/playlist 3.jpg`)
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    PlaylistMoreCard(
                        icon = if (liked) Icons.Rounded.Favorite else Icons.Rounded.FavoriteBorder,
                        label = "Like",
                        tint = if (liked) accent else Color.White,
                        modifier = Modifier.weight(1f),
                        onClick = { optionsTrack = null; onToggleLike(tr) },
                    )
                    PlaylistMoreCard(
                        icon = Icons.Rounded.Download,
                        label = "Download",
                        modifier = Modifier.weight(1f),
                        onClick = {
                            optionsTrack = null
                            if (!ExternalTools.launchExternalDownloader(context, tr)) {
                                ExternalTools.openUrl(context, ExternalTools.DOWNLOADER_RELEASES_URL)
                            }
                        },
                    )
                    PlaylistMoreCard(
                        icon = Icons.Rounded.AddCircleOutline,
                        label = "Playlist",
                        modifier = Modifier.weight(1f),
                        onClick = {
                            optionsTrack = null
                            onSavePlaylist(tr.title, listOf(tr))
                        },
                    )
                    PlaylistMoreCard(
                        icon = Icons.Rounded.Share,
                        label = "Share",
                        modifier = Modifier.weight(1f),
                        onClick = {
                            optionsTrack = null
                            ExternalTools.shareTrack(context, tr)
                        },
                    )
                }

                Spacer(Modifier.height(10.dp))

                // Action Rows (`ss/playlist 3.jpg`)
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(22.dp))
                        .background(Color(0xE6181820))
                        .border(1.dp, VibeColors.GlassBorder, RoundedCornerShape(22.dp)),
                ) {
                    PlaylistMoreRow("Play next", Icons.AutoMirrored.Rounded.PlaylistPlay) {
                        optionsTrack = null; onPlayNext(tr)
                    }
                    HorizontalDivider(color = VibeColors.GlassBorder)
                    PlaylistMoreRow("Add to queue", Icons.AutoMirrored.Rounded.QueueMusic) {
                        optionsTrack = null; onAddToQueue(tr)
                    }
                    HorizontalDivider(color = VibeColors.GlassBorder)
                    PlaylistMoreRow("Start radio", Icons.Rounded.Radio) {
                        optionsTrack = null; onStartRadio(tr)
                    }
                }
            }
        }
    }
}

@Composable
private fun AccentMiniEqBars(accent: Color, isPlaying: Boolean) {
    val infinite = rememberInfiniteTransition(label = "pl_eq")
    val phase by infinite.animateFloat(
        initialValue = 0f,
        targetValue = (2 * Math.PI).toFloat(),
        animationSpec = infiniteRepeatable(tween(850, easing = LinearEasing), AnimRepeatMode.Restart),
        label = "pl_eq_phase",
    )
    val h1 = if (isPlaying) 5f + 10f * abs(sin(phase)) else 6f
    val h2 = if (isPlaying) 6f + 12f * abs(sin(phase + 1.4f)) else 10f
    val h3 = if (isPlaying) 5f + 9f * abs(sin(phase + 2.7f)) else 7f
    Row(horizontalArrangement = Arrangement.spacedBy(2.5.dp), verticalAlignment = Alignment.Bottom) {
        Box(Modifier.width(3.dp).height(h1.dp).clip(RoundedCornerShape(2.dp)).background(accent))
        Box(Modifier.width(3.dp).height(h2.dp).clip(RoundedCornerShape(2.dp)).background(accent))
        Box(Modifier.width(3.dp).height(h3.dp).clip(RoundedCornerShape(2.dp)).background(accent))
    }
}

@Composable
private fun PlaylistMoreCard(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    label: String,
    tint: Color = Color.White,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(18.dp))
            .background(Color(0xE61A1A22))
            .border(1.dp, VibeColors.GlassBorder, RoundedCornerShape(18.dp))
            .clickable(onClick = onClick)
            .padding(vertical = 14.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Icon(icon, contentDescription = label, tint = tint, modifier = Modifier.size(22.dp))
        Spacer(Modifier.height(6.dp))
        Text(label, color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.Medium)
    }
}

@Composable
private fun PlaylistMoreRow(
    label: String,
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    onClick: () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(horizontal = 18.dp, vertical = 15.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, color = Color.White, fontSize = 15.5.sp, modifier = Modifier.weight(1f))
        Icon(icon, contentDescription = null, tint = Color.White.copy(alpha = 0.8f), modifier = Modifier.size(20.dp))
    }
}

/**
 * Renders any [ShelfItem] (Song, Playlist, Album, or circular Artist card) with
 * crisp 1080p HD cover art matching our Flutter mobile UI.
 */
@Composable
fun ShelfItemCard(
    item: ShelfItem,
    onClick: () -> Unit,
) {
    val isArtist = item.kind == ShelfItemKind.ARTIST
    Column(
        modifier = Modifier
            .width(148.dp)
            .clickable(onClick = onClick),
        horizontalAlignment = if (isArtist) Alignment.CenterHorizontally else Alignment.Start,
    ) {
        HdCoverImage(
            url = item.thumbnailUrl,
            contentDescription = item.title,
            contentScale = ContentScale.Crop,
            modifier = Modifier
                .size(148.dp)
                .clip(if (isArtist) CircleShape else RoundedCornerShape(16.dp))
                .background(VibeColors.SurfaceElevated)
                .border(0.5.dp, VibeColors.GlassBorder, if (isArtist) CircleShape else RoundedCornerShape(16.dp)),
        )
        Spacer(Modifier.height(8.dp))
        Text(
            text = item.title,
            color = Color.White,
            fontSize = 13.5.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            textAlign = if (isArtist) TextAlign.Center else TextAlign.Start,
        )
        Text(
            text = item.subtitle,
            color = VibeColors.TextSecondary,
            fontSize = 12.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            textAlign = if (isArtist) TextAlign.Center else TextAlign.Start,
        )
    }
}

/**
 * 4-row horizontal track-list columns matching YouTube Music & our Flutter
 * `Quick picks` / `Listen again` shelves!
 */
@Composable
fun TrackColumnsShelf(
    items: List<ShelfItem>,
    onItemClick: (ShelfItem, Int) -> Unit,
    onTrackMoreClick: ((MusicTrack) -> Unit)? = null,
) {
    val columns = remember(items) { items.chunked(4) }
    LazyRow(
        contentPadding = PaddingValues(horizontal = 20.dp),
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        itemsIndexed(columns) { colIdx, colItems ->
            Column(
                modifier = Modifier.width(314.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                colItems.forEachIndexed { rowIdx, item ->
                    val globalIdx = colIdx * 4 + rowIdx
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .clickable { onItemClick(item, globalIdx) }
                            .padding(vertical = 4.dp, horizontal = 4.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        HdCoverImage(
                            url = item.thumbnailUrl,
                            contentDescription = item.title,
                            contentScale = ContentScale.Crop,
                            modifier = Modifier
                                .size(50.dp)
                                .clip(RoundedCornerShape(10.dp))
                                .background(VibeColors.SurfaceElevated),
                        )
                        Spacer(Modifier.width(12.dp))
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = item.title,
                                color = Color.White,
                                fontSize = 14.sp,
                                fontWeight = FontWeight.SemiBold,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Text(
                                text = item.subtitle,
                                color = VibeColors.TextSecondary,
                                fontSize = 12.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                        if (item.track != null && onTrackMoreClick != null) {
                            Spacer(Modifier.width(8.dp))
                            Box(
                                modifier = Modifier
                                    .size(32.dp)
                                    .clip(CircleShape)
                                    .background(Color.White.copy(alpha = 0.08f))
                                    .border(1.dp, Color.White.copy(alpha = 0.14f), CircleShape)
                                    .clickable { onTrackMoreClick(item.track) },
                                contentAlignment = Alignment.Center,
                            ) {
                                Icon(
                                    imageVector = Icons.Rounded.Tune,
                                    contentDescription = "Track options",
                                    tint = Color.White.copy(alpha = 0.85f),
                                    modifier = Modifier.size(16.dp),
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}
