package com.vibenova.app.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.BarChart
import androidx.compose.material.icons.rounded.ChevronLeft
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.DeleteOutline
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.History
import androidx.compose.material.icons.rounded.LibraryMusic
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Shuffle
import androidx.compose.material.icons.rounded.SystemUpdate
import androidx.compose.material.icons.rounded.Timer
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import com.vibenova.app.R
import com.vibenova.app.data.AccentSwatch
import com.vibenova.app.data.AppUpdateInfo
import com.vibenova.app.data.AudioQualityTier
import com.vibenova.app.data.CoverStyle
import com.vibenova.app.data.ExploreCategoryTile
import com.vibenova.app.data.ExternalTools
import com.vibenova.app.data.HomeShelf
import com.vibenova.app.data.InnerTubeClient
import com.vibenova.app.data.LibraryAndSettingsState
import com.vibenova.app.data.LocalLibraryStore
import com.vibenova.app.data.MoodsAndGenresData
import com.vibenova.app.data.MusicTrack
import com.vibenova.app.data.ShelfItem
import com.vibenova.app.data.ShelfItemKind
import com.vibenova.app.data.formatDuration
import kotlinx.coroutines.launch
import kotlin.math.sin

private val MoodPalette = listOf(
    Color(0xFF1F4B99),
    Color(0xFF7B6318),
    Color(0xFF1E7E34),
    Color(0xFF6B363C),
    Color(0xFF4B2B8C),
    Color(0xFF8C2424),
    Color(0xFF8E4D1F),
    Color(0xFF1D6E82),
    Color(0xFF8A227D),
)

// ══════════════════════════════════════════════════════════════════════════════
// EXPLORE SCREEN (One-shot scroll-in pattern cards matching ss/cards.jpg)
// ══════════════════════════════════════════════════════════════════════════════

@Composable
fun ExploreScreen(
    innerTube: InnerTubeClient,
    accent: Color,
    listState: LazyListState,
    onShelfItemClick: (HomeShelf, ShelfItem, Int) -> Unit,
    onOpenCategory: (title: String, browseId: String, params: String?, tint: Color) -> Unit,
) {
    var shelves by remember { mutableStateOf<List<HomeShelf>>(emptyList()) }
    var moodsGenres by remember { mutableStateOf(MoodsAndGenresData()) }
    var loading by remember { mutableStateOf(true) }

    val collapsed by remember {
        androidx.compose.runtime.derivedStateOf {
            listState.firstVisibleItemIndex > 0 || listState.firstVisibleItemScrollOffset > 36
        }
    }

    LaunchedEffect(Unit) {
        loading = true
        val f1 = runCatching { innerTube.getExploreFeed() }.getOrDefault(emptyList())
        val f2 = runCatching { innerTube.getMoodsAndGenres() }.getOrDefault(MoodsAndGenresData())
        shelves = f1
        moodsGenres = f2
        loading = false
    }

    Box(modifier = Modifier.fillMaxSize().background(VibeColors.Background)) {
        LazyColumn(
            state = listState,
            contentPadding = PaddingValues(top = 74.dp, bottom = 185.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp),
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding(),
        ) {
            // Quick Pills: New releases & Charts
            item {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 20.dp),
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    ExploreQuickPill(
                        icon = Icons.Rounded.AutoAwesome,
                        accent = accent,
                        label = "New releases",
                        modifier = Modifier.weight(1f),
                        onClick = { onOpenCategory("New releases", "FEmusic_new_releases", null, accent) },
                    )
                    ExploreQuickPill(
                        icon = Icons.Rounded.BarChart,
                        accent = Color(0xFF4EA8FF),
                        label = "Charts",
                        modifier = Modifier.weight(1f),
                        onClick = { onOpenCategory("Charts", "FEmusic_charts", null, Color(0xFF4EA8FF)) },
                    )
                }
            }

            if (loading) {
                item {
                    Box(
                        modifier = Modifier.fillMaxWidth().padding(vertical = 36.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        CircularProgressIndicator(color = accent)
                    }
                }
            } else {
                items(shelves) { shelf ->
                    Column {
                        Text(
                            text = shelf.title,
                            color = Color.White,
                            fontSize = 20.sp,
                            fontWeight = FontWeight.Bold,
                            modifier = Modifier.padding(horizontal = 20.dp),
                        )
                        Spacer(Modifier.height(10.dp))
                        if (shelf.isTrackList) {
                            TrackColumnsShelf(
                                items = shelf.items,
                                onItemClick = { item, idx -> onShelfItemClick(shelf, item, idx) },
                            )
                        } else {
                            LazyRow(
                                contentPadding = PaddingValues(horizontal = 20.dp),
                                horizontalArrangement = Arrangement.spacedBy(12.dp),
                            ) {
                                itemsIndexed(shelf.items) { idx, item ->
                                    ShelfItemCard(
                                        item = item,
                                        onClick = { onShelfItemClick(shelf, item, idx) },
                                    )
                                }
                            }
                        }
                    }
                }

                if (moodsGenres.moods.isNotEmpty()) {
                    item {
                        Text(
                            text = "Moods & moments",
                            color = Color.White,
                            fontSize = 20.sp,
                            fontWeight = FontWeight.Bold,
                            modifier = Modifier.padding(horizontal = 20.dp),
                        )
                    }
                    val rows = moodsGenres.moods.chunked(2)
                    itemsIndexed(rows) { rowIdx, pair ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 20.dp),
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            for ((colIdx, tile) in pair.withIndex()) {
                                val idx = rowIdx * 2 + colIdx
                                val bg = MoodPalette[idx % MoodPalette.size]
                                OneShotPatternMoodCard(
                                    tile = tile,
                                    background = bg,
                                    patternIndex = idx % 4,
                                    modifier = Modifier.weight(1f),
                                    onClick = { onOpenCategory(tile.title, tile.browseId, tile.params, bg) },
                                )
                            }
                            if (pair.size == 1) Spacer(Modifier.weight(1f))
                        }
                    }
                }

                if (moodsGenres.genres.isNotEmpty()) {
                    item {
                        Text(
                            text = "Genres",
                            color = Color.White,
                            fontSize = 20.sp,
                            fontWeight = FontWeight.Bold,
                            modifier = Modifier.padding(start = 20.dp, end = 20.dp, top = 8.dp),
                        )
                    }
                    val rows = moodsGenres.genres.chunked(2)
                    itemsIndexed(rows) { rowIdx, pair ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 20.dp),
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            for ((colIdx, tile) in pair.withIndex()) {
                                val idx = rowIdx * 2 + colIdx + 2
                                val bg = MoodPalette[idx % MoodPalette.size]
                                OneShotPatternMoodCard(
                                    tile = tile,
                                    background = bg,
                                    patternIndex = idx % 4,
                                    modifier = Modifier.weight(1f),
                                    onClick = { onOpenCategory(tile.title, tile.browseId, tile.params, bg) },
                                )
                            }
                            if (pair.size == 1) Spacer(Modifier.weight(1f))
                        }
                    }
                }
            }
        }
        CollapsingPageHeader(title = "Explore", collapsed = collapsed)
    }
}

@Composable
private fun ExploreQuickPill(
    icon: ImageVector,
    accent: Color,
    label: String,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    Row(
        modifier = modifier
            .clip(RoundedCornerShape(18.dp))
            .background(VibeColors.Surface)
            .border(1.dp, VibeColors.GlassBorder, RoundedCornerShape(18.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(icon, contentDescription = null, tint = accent, modifier = Modifier.size(20.dp))
        Spacer(Modifier.width(10.dp))
        Text(
            text = label,
            color = Color.White,
            fontSize = 14.5.sp,
            fontWeight = FontWeight.Bold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

/**
 * Moods & Genres card matching `ss/cards.jpg`: animates its geometric line
 * pattern ONCE (`0f -> 1f` over 620ms) when entering the viewport, then rests
 * completely still (0% idle CPU/GPU!). Replays automatically when scrolled back.
 */
@Composable
fun OneShotPatternMoodCard(
    tile: ExploreCategoryTile,
    background: Color,
    patternIndex: Int,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    val progress = remember { Animatable(0f) }
    LaunchedEffect(tile.browseId, tile.params) {
        progress.animateTo(1f, tween(620, easing = FastOutSlowInEasing))
    }

    Box(
        modifier = modifier
            .aspectRatio(1.75f)
            .clip(RoundedCornerShape(16.dp))
            .background(background)
            .clickable(onClick = onClick),
    ) {
        Canvas(modifier = Modifier.fillMaxSize()) {
            val p = progress.value
            if (p <= 0.01f) return@Canvas
            val strokeColor = Color.White.copy(alpha = 0.24f * p)
            val stroke = Stroke(width = 5f, cap = StrokeCap.Round)
            when (patternIndex) {
                0 -> {
                    val center = Offset(size.width * 0.82f, size.height * 0.16f)
                    for (r in 1..3) {
                        val rp = ((p - (r - 1) * 0.14f) / 0.72f).coerceIn(0f, 1f)
                        if (rp > 0f) {
                            drawCircle(strokeColor, radius = r * 42f * rp, center = center, style = stroke)
                        }
                    }
                }
                1 -> {
                    val baseX = size.width * 0.56f
                    val heights = listOf(46f, 102f, 80f, 58f)
                    for (b in heights.indices) {
                        val bp = ((p - b * 0.10f) / 0.70f).coerceIn(0f, 1f)
                        if (bp > 0f) {
                            drawRoundRect(
                                color = strokeColor,
                                topLeft = Offset(baseX + b * 30f, -8f),
                                size = Size(16f, (heights[b] * bp).coerceAtLeast(8f)),
                                cornerRadius = CornerRadius(8f, 8f),
                                style = stroke,
                            )
                        }
                    }
                }
                2 -> {
                    drawArc(
                        color = strokeColor,
                        startAngle = 115f,
                        sweepAngle = 135f * p,
                        useCenter = false,
                        topLeft = Offset(size.width * 0.52f, -size.height * 0.35f),
                        size = Size(size.height * 1.15f, size.height * 1.15f),
                        style = stroke,
                    )
                }
                else -> {
                    val path = Path()
                    val startX = size.width * 0.44f
                    val endX = startX + (size.width - startX + 8f) * p
                    val baseY = size.height * 0.28f
                    var x = startX
                    var first = true
                    while (x <= endX) {
                        val y = baseY + sin((x - startX) * 0.045f) * 18f
                        if (first) {
                            path.moveTo(x, y)
                            first = false
                        } else {
                            path.lineTo(x, y)
                        }
                        x += 8f
                    }
                    drawPath(path, color = strokeColor, style = stroke)
                }
            }
        }
        Text(
            text = tile.title,
            color = Color.White,
            fontSize = 15.sp,
            fontWeight = FontWeight.Bold,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier
                .align(Alignment.BottomStart)
                .padding(horizontal = 14.dp, vertical = 12.dp),
        )
    }
}

// ══════════════════════════════════════════════════════════════════════════════
// EXPLORE CATEGORY FULL PAGE (ss/page.jpg)
// ══════════════════════════════════════════════════════════════════════════════

@Composable
fun ExploreCategoryOverlay(
    title: String,
    browseId: String,
    params: String?,
    headerTint: Color,
    innerTube: InnerTubeClient,
    onBack: () -> Unit,
    onShelfItemClick: (HomeShelf, ShelfItem, Int) -> Unit,
) {
    var shelves by remember { mutableStateOf<List<HomeShelf>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }

    LaunchedEffect(browseId, params) {
        loading = true
        shelves = runCatching { innerTube.browseCategoryShelves(browseId, params) }.getOrDefault(emptyList())
        loading = false
    }

    Box(modifier = Modifier.fillMaxSize().background(VibeColors.Background)) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(220.dp)
                .background(
                    Brush.verticalGradient(
                        listOf(headerTint.copy(alpha = 0.55f), Color.Transparent),
                    ),
                ),
        )
        LazyColumn(
            contentPadding = PaddingValues(top = 12.dp, bottom = 185.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp),
            modifier = Modifier.fillMaxSize().statusBarsPadding(),
        ) {
            item {
                Column(modifier = Modifier.padding(horizontal = 20.dp)) {
                    FrostedCircleButton(size = 42.dp, onClick = onBack) {
                        Icon(Icons.Rounded.ChevronLeft, contentDescription = "Back", tint = Color.White)
                    }
                    Spacer(Modifier.height(14.dp))
                    Text(
                        text = title,
                        color = Color.White,
                        fontSize = 28.sp,
                        fontWeight = FontWeight.ExtraBold,
                    )
                }
            }
            if (loading) {
                item {
                    Box(Modifier.fillMaxWidth().padding(vertical = 48.dp), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(color = headerTint)
                    }
                }
            } else if (shelves.isEmpty()) {
                item {
                    Text(
                        text = "No playlists or tracks returned for $title right now.",
                        color = VibeColors.TextSecondary,
                        modifier = Modifier.padding(horizontal = 20.dp),
                    )
                }
            } else {
                items(shelves) { shelf ->
                    Column {
                        Text(
                            text = shelf.title,
                            color = Color.White,
                            fontSize = 19.sp,
                            fontWeight = FontWeight.Bold,
                            modifier = Modifier.padding(horizontal = 20.dp),
                        )
                        Spacer(Modifier.height(10.dp))
                        if (shelf.isTrackList) {
                            Column(modifier = Modifier.padding(horizontal = 16.dp)) {
                                shelf.items.take(30).forEachIndexed { idx, item ->
                                    val t = item.track
                                    if (t != null) {
                                        TrackListRow(
                                            track = t,
                                            onClick = { onShelfItemClick(shelf, item, idx) },
                                        )
                                    }
                                }
                            }
                        } else {
                            LazyRow(
                                contentPadding = PaddingValues(horizontal = 20.dp),
                                horizontalArrangement = Arrangement.spacedBy(12.dp),
                            ) {
                                itemsIndexed(shelf.items) { idx, item ->
                                    ShelfItemCard(
                                        item = item,
                                        onClick = { onShelfItemClick(shelf, item, idx) },
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

// ══════════════════════════════════════════════════════════════════════════════
// LIBRARY SCREEN + COLLECTION PAGE (ss/Screenshot_20261214_182216_hidara.jpg)
// ══════════════════════════════════════════════════════════════════════════════

@Composable
fun LibraryScreen(
    libState: LibraryAndSettingsState,
    libraryStore: LocalLibraryStore,
    innerTube: InnerTubeClient,
    listState: LazyListState,
    onOpenCollection: (title: String, tracks: List<MusicTrack>) -> Unit,
) {
    val accent = libState.accent.color
    val scope = rememberCoroutineScope()
    var showCreateDialog by remember { mutableStateOf(false) }
    var showImportDialog by remember { mutableStateOf(false) }
    var inputText by remember { mutableStateOf("") }

    if (showCreateDialog) {
        AlertDialog(
            onDismissRequest = { showCreateDialog = false },
            containerColor = VibeColors.Surface,
            title = { Text("New playlist", color = Color.White) },
            text = {
                OutlinedTextField(
                    value = inputText,
                    onValueChange = { inputText = it },
                    placeholder = { Text("Playlist name") },
                    singleLine = true,
                )
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        libraryStore.createPlaylist(inputText)
                        inputText = ""
                        showCreateDialog = false
                    },
                ) { Text("Create", color = accent) }
            },
            dismissButton = {
                TextButton(onClick = { showCreateDialog = false }) { Text("Cancel", color = VibeColors.TextSecondary) }
            },
        )
    }

    if (showImportDialog) {
        AlertDialog(
            onDismissRequest = { showImportDialog = false },
            containerColor = VibeColors.Surface,
            title = { Text("Import YouTube Music playlist", color = Color.White) },
            text = {
                OutlinedTextField(
                    value = inputText,
                    onValueChange = { inputText = it },
                    placeholder = { Text("Paste playlist URL (?list=...)") },
                    singleLine = true,
                )
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        val url = inputText.trim()
                        val listId = Regex("[?&]list=([a-zA-Z0-9_-]+)").find(url)?.groupValues?.getOrNull(1)
                        inputText = ""
                        showImportDialog = false
                        if (listId != null) {
                            scope.launch {
                                val tracks = innerTube.getPlaylistTracks(listId)
                                if (tracks.isNotEmpty()) {
                                    libraryStore.createPlaylist("Imported Playlist", tracks)
                                }
                            }
                        }
                    },
                ) { Text("Import", color = accent) }
            },
            dismissButton = {
                TextButton(onClick = { showImportDialog = false }) { Text("Cancel", color = VibeColors.TextSecondary) }
            },
        )
    }

    LazyColumn(
        state = listState,
        contentPadding = PaddingValues(horizontal = 20.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
        modifier = Modifier.fillMaxSize().statusBarsPadding(),
    ) {
        item {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = "Library",
                    color = Color.White,
                    fontSize = 28.sp,
                    fontWeight = FontWeight.ExtraBold,
                    modifier = Modifier.weight(1f),
                )
                IconButton(onClick = { inputText = ""; showCreateDialog = true }) {
                    Icon(Icons.Rounded.Add, contentDescription = "New playlist", tint = accent)
                }
            }
        }

        item {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(22.dp))
                    .background(VibeColors.Surface),
            ) {
                LibraryRowItem(
                    icon = Icons.Rounded.Favorite,
                    iconBg = Color(0xFFFF4E78),
                    title = "Liked songs",
                    subtitle = "${libState.likedTracks.size} tracks · Saved locally",
                    onClick = { onOpenCollection("Liked songs", libState.likedTracks) },
                )
                HorizontalDivider(color = VibeColors.GlassBorder)
                LibraryRowItem(
                    icon = Icons.Rounded.History,
                    iconBg = Color(0xFF4EA8FF),
                    title = "Recently played",
                    subtitle = "${libState.recentTracks.size} tracks",
                    onClick = { onOpenCollection("Recently played", libState.recentTracks) },
                )
                HorizontalDivider(color = VibeColors.GlassBorder)
                LibraryRowItem(
                    icon = Icons.Rounded.LibraryMusic,
                    iconBg = accent,
                    title = "Import playlist from link",
                    subtitle = "Paste a YouTube Music playlist URL",
                    onClick = { inputText = ""; showImportDialog = true },
                )
            }
        }

        item {
            Text(
                text = "Your playlists",
                color = Color.White,
                fontSize = 19.sp,
                fontWeight = FontWeight.Bold,
            )
        }

        if (libState.playlists.isEmpty()) {
            item {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(20.dp))
                        .background(VibeColors.Surface)
                        .padding(18.dp),
                ) {
                    Text(
                        text = "No playlists yet. Tap + above to create one or import a YouTube Music playlist link.",
                        color = VibeColors.TextSecondary,
                        fontSize = 13.sp,
                    )
                }
            }
        } else {
            items(libState.playlists) { pl ->
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(18.dp))
                        .background(VibeColors.Surface)
                        .clickable { onOpenCollection(pl.name, pl.tracks) }
                        .padding(horizontal = 14.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box(
                        modifier = Modifier
                            .size(46.dp)
                            .clip(RoundedCornerShape(10.dp))
                            .background(accent.copy(alpha = 0.22f)),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(Icons.Rounded.LibraryMusic, contentDescription = null, tint = accent)
                    }
                    Spacer(Modifier.width(12.dp))
                    Column(modifier = Modifier.weight(1f)) {
                        Text(pl.name, color = Color.White, fontWeight = FontWeight.Bold, fontSize = 15.sp)
                        Text("${pl.tracks.size} songs", color = VibeColors.TextSecondary, fontSize = 12.sp)
                    }
                    IconButton(onClick = { libraryStore.deletePlaylist(pl.id) }) {
                        Icon(Icons.Rounded.DeleteOutline, contentDescription = "Delete", tint = VibeColors.TextMuted)
                    }
                }
            }
        }

        item { Spacer(Modifier.height(175.dp)) }
    }
}

@Composable
fun LibraryCollectionOverlay(
    title: String,
    tracks: List<MusicTrack>,
    accent: Color,
    onBack: () -> Unit,
    onPlayList: (List<MusicTrack>, Int, String) -> Unit,
) {
    val thumbs = remember(tracks) {
        tracks.mapNotNull { it.highResThumbUrl }.distinct().take(4)
    }
    val artistSummary = remember(tracks) {
        tracks.map { it.artist }.filter { it.isNotBlank() }.distinct().take(3).joinToString(", ")
    }

    LazyColumn(
        modifier = Modifier
            .fillMaxSize()
            .background(VibeColors.Background),
    ) {
        // Full-bleed normal Playlist hero header matching `CollectionDetailOverlay`
        item {
            Box(modifier = Modifier.fillMaxWidth()) {
                if (thumbs.size >= 4) {
                    Column(modifier = Modifier.fillMaxWidth().height(340.dp)) {
                        Row(modifier = Modifier.weight(1f).fillMaxWidth()) {
                            HdCoverImage(url = thumbs[0], contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.weight(1f).fillMaxSize())
                            HdCoverImage(url = thumbs[1], contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.weight(1f).fillMaxSize())
                        }
                        Row(modifier = Modifier.weight(1f).fillMaxWidth()) {
                            HdCoverImage(url = thumbs[2], contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.weight(1f).fillMaxSize())
                            HdCoverImage(url = thumbs[3], contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.weight(1f).fillMaxSize())
                        }
                    }
                } else if (thumbs.isNotEmpty()) {
                    HdCoverImage(
                        url = thumbs.first(),
                        contentDescription = title,
                        contentScale = ContentScale.Crop,
                        modifier = Modifier.fillMaxWidth().height(340.dp),
                    )
                } else {
                    Box(modifier = Modifier.fillMaxWidth().height(240.dp).background(VibeColors.SurfaceElevated))
                }
                Box(
                    modifier = Modifier
                        .matchParentSize()
                        .background(
                            Brush.verticalGradient(
                                0.0f to Color.Black.copy(alpha = 0.35f),
                                0.45f to Color.Transparent,
                                0.85f to Color.Black.copy(alpha = 0.88f),
                                1.0f to VibeColors.Background,
                            ),
                        ),
                )
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .statusBarsPadding()
                        .padding(horizontal = 16.dp, vertical = 10.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    Row(modifier = Modifier.fillMaxWidth()) {
                        FrostedCircleButton(size = 44.dp, onClick = onBack) {
                            Icon(Icons.Rounded.ChevronLeft, contentDescription = "Back", tint = Color.White, modifier = Modifier.size(26.dp))
                        }
                    }
                    Spacer(Modifier.height(170.dp))
                    Text(
                        text = title,
                        color = Color.White,
                        fontSize = 28.sp,
                        fontWeight = FontWeight.ExtraBold,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                    if (artistSummary.isNotBlank()) {
                        Spacer(Modifier.height(4.dp))
                        Text(
                            text = artistSummary,
                            color = accent,
                            fontSize = 13.5.sp,
                            fontWeight = FontWeight.SemiBold,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    Spacer(Modifier.height(4.dp))
                    Text(
                        text = "${tracks.size} SONGS",
                        color = VibeColors.TextMuted,
                        fontSize = 11.5.sp,
                        fontWeight = FontWeight.Bold,
                        letterSpacing = 1.sp,
                    )
                    Spacer(Modifier.height(16.dp))
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(14.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        FrostedCircleButton(
                            size = 50.dp,
                            onClick = { if (tracks.isNotEmpty()) onPlayList(tracks.shuffled(), 0, title) },
                        ) {
                            Icon(Icons.Rounded.Shuffle, contentDescription = "Shuffle", tint = Color.White, modifier = Modifier.size(22.dp))
                        }
                        Row(
                            modifier = Modifier
                                .clip(RoundedCornerShape(28.dp))
                                .background(Color.White)
                                .clickable { if (tracks.isNotEmpty()) onPlayList(tracks, 0, title) }
                                .padding(horizontal = 34.dp, vertical = 13.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Icon(Icons.Rounded.PlayArrow, contentDescription = null, tint = Color.Black, modifier = Modifier.size(24.dp))
                            Spacer(Modifier.width(6.dp))
                            Text("Play", color = Color.Black, fontSize = 16.sp, fontWeight = FontWeight.ExtraBold)
                        }
                    }
                    Spacer(Modifier.height(14.dp))
                }
            }
        }
        if (tracks.isEmpty()) {
            item {
                Text(
                    text = "No tracks here yet.",
                    color = VibeColors.TextSecondary,
                    modifier = Modifier.padding(horizontal = 20.dp, vertical = 24.dp),
                )
            }
        } else {
            itemsIndexed(tracks) { idx, track ->
                Box(modifier = Modifier.padding(horizontal = 16.dp, vertical = 5.dp)) {
                    TrackListRow(
                        track = track,
                        onClick = { onPlayList(tracks, idx, title) },
                    )
                }
            }
        }
        item { Spacer(Modifier.height(175.dp)) }
    }
}

// ══════════════════════════════════════════════════════════════════════════════
// RANKS SCREEN (100% Local Listening Stats)
// ══════════════════════════════════════════════════════════════════════════════

@Composable
fun RanksScreen(
    libState: LibraryAndSettingsState,
    listState: LazyListState,
    onPlayTrack: (List<MusicTrack>, Int) -> Unit,
) {
    val accent = libState.accent.color
    LazyColumn(
        state = listState,
        contentPadding = PaddingValues(horizontal = 20.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
        modifier = Modifier.fillMaxSize().statusBarsPadding(),
    ) {
        item {
            Column {
                Text("Ranks", color = Color.White, fontSize = 28.sp, fontWeight = FontWeight.ExtraBold)
                Text(
                    "Your personal listening stats — computed 100% locally on this device.",
                    color = VibeColors.TextSecondary,
                    fontSize = 13.sp,
                )
            }
        }
        item {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp), modifier = Modifier.fillMaxWidth()) {
                StatTile(
                    icon = Icons.Rounded.Timer,
                    label = "Minutes listened",
                    value = "${libState.totalListeningMinutes}",
                    accent = accent,
                    modifier = Modifier.weight(1f),
                )
                StatTile(
                    icon = Icons.Rounded.PlayArrow,
                    label = "Total plays",
                    value = "${libState.totalPlays}",
                    accent = accent,
                    modifier = Modifier.weight(1f),
                )
            }
        }
        item {
            Text("Top artists", color = Color.White, fontSize = 19.sp, fontWeight = FontWeight.Bold)
        }
        if (libState.topArtists.isEmpty()) {
            item {
                Text(
                    "Play a few songs to build your personal Top Artists & Daily Mix seeds.",
                    color = VibeColors.TextSecondary,
                    fontSize = 13.sp,
                )
            }
        } else {
            item {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(22.dp))
                        .background(VibeColors.Surface),
                ) {
                    libState.topArtists.forEachIndexed { idx, (artist, plays) ->
                        if (idx > 0) HorizontalDivider(color = VibeColors.GlassBorder)
                        Row(
                            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(34.dp)
                                    .clip(CircleShape)
                                    .background(accent.copy(alpha = 0.2f)),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text("${idx + 1}", color = accent, fontWeight = FontWeight.ExtraBold)
                            }
                            Spacer(Modifier.width(12.dp))
                            Text(artist, color = Color.White, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                            Text("$plays plays", color = VibeColors.TextSecondary, fontSize = 12.5.sp)
                        }
                    }
                }
            }
        }
        if (libState.topTracks.isNotEmpty()) {
            item {
                Text("Top tracks", color = Color.White, fontSize = 19.sp, fontWeight = FontWeight.Bold)
            }
            val topList = libState.topTracks.map { it.first }
            itemsIndexed(libState.topTracks) { idx, (track, plays) ->
                TrackListRow(
                    track = track,
                    trailingText = "$plays×",
                    onClick = { onPlayTrack(topList, idx) },
                )
            }
        }
        item { Spacer(Modifier.height(175.dp)) }
    }
}

// ══════════════════════════════════════════════════════════════════════════════
// SETTINGS OVERLAY (Quality, Cover Style, Accent, Updates & About ss/about.jpg)
// ══════════════════════════════════════════════════════════════════════════════

@Composable
fun SettingsOverlay(
    libState: LibraryAndSettingsState,
    libraryStore: LocalLibraryStore,
    innerTube: InnerTubeClient,
    onSelectQuality: (AudioQualityTier) -> Unit,
    onOpenSoundFx: () -> Unit,
    onBack: () -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val accent = libState.accent.color
    var checkingUpdate by remember { mutableStateOf(false) }
    var updateInfo by remember { mutableStateOf<AppUpdateInfo?>(null) }
    var updateMsg by remember { mutableStateOf<String?>(null) }

    LazyColumn(
        contentPadding = PaddingValues(horizontal = 20.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
        modifier = Modifier
            .fillMaxSize()
            .background(VibeColors.Background)
            .statusBarsPadding(),
    ) {
        item {
            Row(verticalAlignment = Alignment.CenterVertically) {
                FrostedCircleButton(size = 42.dp, onClick = onBack) {
                    Icon(Icons.Rounded.ChevronLeft, contentDescription = "Back", tint = Color.White)
                }
                Spacer(Modifier.width(14.dp))
                Text("Settings", color = Color.White, fontSize = 26.sp, fontWeight = FontWeight.ExtraBold)
            }
        }

        // Audio Quality & Sound FX
        item {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(22.dp))
                    .background(VibeColors.Surface)
                    .padding(16.dp),
            ) {
                Text("Audio quality", color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.height(10.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    for (tier in AudioQualityTier.entries) {
                        val sel = tier == libState.quality
                        Box(
                            modifier = Modifier
                                .clip(RoundedCornerShape(20.dp))
                                .background(if (sel) Color.White else VibeColors.SurfaceElevated)
                                .clickable {
                                    libraryStore.setQuality(tier)
                                    onSelectQuality(tier)
                                }
                                .padding(horizontal = 18.dp, vertical = 9.dp),
                        ) {
                            Text(
                                tier.label,
                                color = if (sel) Color.Black else Color.White,
                                fontWeight = FontWeight.Bold,
                                fontSize = 13.5.sp,
                            )
                        }
                    }
                }
                Spacer(Modifier.height(14.dp))
                HorizontalDivider(color = VibeColors.GlassBorder)
                Spacer(Modifier.height(12.dp))
                Row(
                    modifier = Modifier.fillMaxWidth().clickable { onOpenSoundFx() },
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(Icons.Rounded.Tune, contentDescription = null, tint = accent)
                    Spacer(Modifier.width(12.dp))
                    Column(modifier = Modifier.weight(1f)) {
                        Text("Sound effects & Equalizer", color = Color.White, fontWeight = FontWeight.SemiBold)
                        Text("8D, Tune (7 sliders), Bass boost, Equalizer", color = VibeColors.TextSecondary, fontSize = 12.sp)
                    }
                    Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = VibeColors.TextMuted)
                }
            }
        }

        // Now Playing Look: Cover Style & Accent Swatches
        item {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(22.dp))
                    .background(VibeColors.Surface)
                    .padding(16.dp),
            ) {
                Text("Cover style", color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.height(10.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    for (style in CoverStyle.entries) {
                        val sel = style == libState.coverStyle
                        Box(
                            modifier = Modifier
                                .clip(RoundedCornerShape(20.dp))
                                .background(if (sel) Color.White else VibeColors.SurfaceElevated)
                                .clickable { libraryStore.setCoverStyle(style) }
                                .padding(horizontal = 18.dp, vertical = 9.dp),
                        ) {
                            Text(
                                style.label,
                                color = if (sel) Color.Black else Color.White,
                                fontWeight = FontWeight.Bold,
                                fontSize = 13.5.sp,
                            )
                        }
                    }
                }
                Spacer(Modifier.height(14.dp))
                Text("Accent colour", color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.height(10.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    for (swatch in AccentSwatch.entries) {
                        Box(
                            modifier = Modifier
                                .size(34.dp)
                                .clip(CircleShape)
                                .background(swatch.color)
                                .border(
                                    width = if (swatch == libState.accent) 2.5.dp else 0.dp,
                                    color = if (swatch == libState.accent) Color.White else Color.Transparent,
                                    shape = CircleShape,
                                )
                                .clickable { libraryStore.setAccent(swatch) },
                        )
                    }
                }
            }
        }

        // Updates section (above About)
        item {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(22.dp))
                    .background(VibeColors.Surface)
                    .padding(16.dp),
            ) {
                Text("Updates", color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.height(10.dp))
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                    Icon(Icons.Rounded.SystemUpdate, contentDescription = null, tint = accent)
                    Spacer(Modifier.width(12.dp))
                    Column(modifier = Modifier.weight(1f)) {
                        Text("Check for updates", color = Color.White, fontWeight = FontWeight.SemiBold)
                        Text(
                            updateMsg ?: "Current version: v${ExternalTools.APP_VERSION}",
                            color = VibeColors.TextSecondary,
                            fontSize = 12.sp,
                        )
                    }
                    if (checkingUpdate) {
                        CircularProgressIndicator(color = accent, strokeWidth = 2.dp, modifier = Modifier.size(20.dp))
                    } else {
                        OutlinedButton(
                            onClick = {
                                scope.launch {
                                    checkingUpdate = true
                                    val info = ExternalTools.checkForUpdate(innerTube.okHttp)
                                    checkingUpdate = false
                                    updateInfo = info
                                    updateMsg = if (info != null) {
                                        "Update v${info.latestVersion} available!"
                                    } else {
                                        "You are on the latest version (v${ExternalTools.APP_VERSION})."
                                    }
                                }
                            },
                        ) { Text("Check", color = Color.White) }
                    }
                }
                if (updateInfo != null) {
                    Spacer(Modifier.height(8.dp))
                    OutlinedButton(onClick = { ExternalTools.openUrl(context, updateInfo!!.releaseUrl) }) {
                        Text("Download v${updateInfo!!.latestVersion}", color = accent)
                    }
                }
                Spacer(Modifier.height(8.dp))
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                    Text("Update automatically", color = Color.White, modifier = Modifier.weight(1f))
                    Switch(
                        checked = libState.autoUpdate,
                        onCheckedChange = { libraryStore.setAutoUpdate(it) },
                        colors = SwitchDefaults.colors(checkedThumbColor = Color.White, checkedTrackColor = accent),
                    )
                }
            }
        }

        // About section matching ss/about.jpg (ONLY Version kept!)
        item {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(22.dp))
                    .background(VibeColors.Surface)
                    .padding(18.dp),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Image(
                        painter = painterResource(R.drawable.vibenova_logo),
                        contentDescription = "VibeNova",
                        modifier = Modifier.size(36.dp).clip(RoundedCornerShape(10.dp)),
                    )
                    Spacer(Modifier.width(10.dp))
                    Text("VibeNova", color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.ExtraBold)
                }
                Spacer(Modifier.height(14.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    AsyncImage(
                        model = ExternalTools.GITHUB_AVATAR_URL,
                        contentDescription = "Tharusha Akash",
                        contentScale = ContentScale.Crop,
                        modifier = Modifier
                            .size(46.dp)
                            .clip(CircleShape)
                            .background(VibeColors.SurfaceElevated),
                    )
                    Spacer(Modifier.width(12.dp))
                    Column {
                        Text("Made by Tharusha Akash", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 15.sp)
                        Text("@TharushaAkash", color = VibeColors.TextSecondary, fontSize = 12.5.sp)
                    }
                }
                Spacer(Modifier.height(12.dp))
                Text(
                    "Made in Sri Lanka, for music lovers everywhere.",
                    color = VibeColors.TextSecondary,
                    fontSize = 13.sp,
                )
                Spacer(Modifier.height(12.dp))
                HorizontalDivider(color = VibeColors.GlassBorder)
                Spacer(Modifier.height(12.dp))
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Text("Version", color = Color.White, fontWeight = FontWeight.SemiBold)
                    Text(ExternalTools.APP_VERSION, color = VibeColors.TextSecondary, fontWeight = FontWeight.SemiBold)
                }
            }
        }

        item { Spacer(Modifier.height(48.dp)) }
    }
}

// ── Shared UI Helpers ────────────────────────────────────────────────────────

@Composable
fun TrackSquareCard(
    track: MusicTrack,
    onClick: () -> Unit,
) {
    Column(
        modifier = Modifier
            .width(146.dp)
            .clickable(onClick = onClick),
    ) {
        AsyncImage(
            model = track.highResThumbUrl,
            contentDescription = track.title,
            contentScale = ContentScale.Crop,
            modifier = Modifier
                .size(146.dp)
                .clip(RoundedCornerShape(16.dp))
                .background(VibeColors.SurfaceElevated),
        )
        Spacer(Modifier.height(8.dp))
        Text(
            text = track.title,
            color = Color.White,
            fontSize = 13.5.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        Text(
            text = track.artist,
            color = VibeColors.TextSecondary,
            fontSize = 12.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
fun TrackListRow(
    track: MusicTrack,
    trailingText: String? = null,
    onClick: () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .clickable(onClick = onClick)
            .padding(vertical = 6.dp, horizontal = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        AsyncImage(
            model = track.highResThumbUrl,
            contentDescription = track.title,
            contentScale = ContentScale.Crop,
            modifier = Modifier
                .size(50.dp)
                .clip(RoundedCornerShape(10.dp))
                .background(VibeColors.SurfaceElevated),
        )
        Spacer(Modifier.width(12.dp))
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = track.title,
                color = Color.White,
                fontSize = 14.5.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                text = buildString {
                    append(track.artist)
                    if (track.durationMs > 0L) append(" · ${formatDuration(track.durationMs)}")
                },
                color = VibeColors.TextSecondary,
                fontSize = 12.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        if (trailingText != null) {
            Text(trailingText, color = VibeColors.TextSecondary, fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold)
        }
    }
}

@Composable
private fun LibraryRowItem(
    icon: ImageVector,
    iconBg: Color,
    title: String,
    subtitle: String,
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
            modifier = Modifier
                .size(38.dp)
                .clip(RoundedCornerShape(11.dp))
                .background(iconBg.copy(alpha = 0.22f)),
            contentAlignment = Alignment.Center,
        ) {
            Icon(icon, contentDescription = null, tint = iconBg, modifier = Modifier.size(20.dp))
        }
        Spacer(Modifier.width(14.dp))
        Column(modifier = Modifier.weight(1f)) {
            Text(title, color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 15.sp)
            Text(subtitle, color = VibeColors.TextSecondary, fontSize = 12.sp)
        }
        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = VibeColors.TextMuted)
    }
}

@Composable
private fun StatTile(
    icon: ImageVector,
    label: String,
    value: String,
    accent: Color,
    modifier: Modifier = Modifier,
) {
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(22.dp))
            .background(VibeColors.Surface)
            .padding(16.dp),
    ) {
        Icon(icon, contentDescription = null, tint = accent, modifier = Modifier.size(22.dp))
        Spacer(Modifier.height(10.dp))
        Text(value, color = Color.White, fontSize = 26.sp, fontWeight = FontWeight.ExtraBold)
        Text(label, color = VibeColors.TextSecondary, fontSize = 12.5.sp)
    }
}
