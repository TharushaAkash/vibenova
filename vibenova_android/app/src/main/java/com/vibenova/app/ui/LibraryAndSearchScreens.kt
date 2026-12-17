package com.vibenova.app.ui

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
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
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.PlaylistPlay
import androidx.compose.material.icons.rounded.Album
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.GraphicEq
import androidx.compose.material.icons.rounded.History
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.MusicNote
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.PhoneAndroid
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import coil.compose.AsyncImage
import com.vibenova.app.data.ExploreCategoryTile
import com.vibenova.app.data.ExternalTools
import com.vibenova.app.data.FollowedArtist
import com.vibenova.app.data.InnerTubeClient
import com.vibenova.app.data.LibraryAndSettingsState
import com.vibenova.app.data.LocalAudioScanner
import com.vibenova.app.data.LocalLibraryStore
import com.vibenova.app.data.MoodsAndGenresData
import com.vibenova.app.data.MusicTrack
import com.vibenova.app.data.SearchFilter
import com.vibenova.app.data.SearchResultsPage
import com.vibenova.app.data.ShelfItem
import com.vibenova.app.data.ShelfItemKind
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * Library screen matching `ss/library.jpg` pixel-for-pixel:
 * - Clean OLED black list with accent icons (`Playlists`, `Artists`, `Albums`,
 *   `Liked songs`, `Downloads`, `On this phone` real MediaStore scanner,
 *   `History`, `Import from link`)
 * - Bottom `Your playlists >` horizontal gradient cards (`Liked songs` + user playlists)
 */
@Composable
fun HidaraLibraryScreen(
    libState: LibraryAndSettingsState,
    libraryStore: LocalLibraryStore,
    innerTube: InnerTubeClient,
    listState: LazyListState,
    onOpenSettings: () -> Unit,
    onOpenCollection: (title: String, tracks: List<MusicTrack>) -> Unit,
    onOpenArtist: (FollowedArtist) -> Unit = {},
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val accent = libState.accent.color
    val collapsed by remember {
        derivedStateOf {
            listState.firstVisibleItemIndex > 0 || listState.firstVisibleItemScrollOffset > 36
        }
    }

    var showImportDialog by remember { mutableStateOf(false) }
    var showCreateDialog by remember { mutableStateOf(false) }
    var inputText by remember { mutableStateOf("") }
    var scanningPhone by remember { mutableStateOf(false) }

    val audioPerm = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
        Manifest.permission.READ_MEDIA_AUDIO
    } else {
        Manifest.permission.READ_EXTERNAL_STORAGE
    }

    fun scanAndOpenPhoneAudio() {
        scope.launch {
            scanningPhone = true
            val localTracks = LocalAudioScanner.scanDeviceAudio(context)
            scanningPhone = false
            onOpenCollection("On this phone", localTracks)
        }
    }

    val permLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission(),
    ) { granted ->
        if (granted) scanAndOpenPhoneAudio()
    }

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
            title = { Text("Import playlist from link", color = Color.White) },
            text = {
                OutlinedTextField(
                    value = inputText,
                    onValueChange = { inputText = it },
                    placeholder = { Text("https://music.youtube.com/playlist?list=...") },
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

    Box(modifier = Modifier.fillMaxSize().background(VibeColors.Background)) {
        LazyColumn(
            state = listState,
            contentPadding = PaddingValues(top = 74.dp, bottom = 185.dp),
            modifier = Modifier.fillMaxSize().statusBarsPadding(),
        ) {
            item {
                Column(modifier = Modifier.padding(horizontal = 20.dp)) {
                    HidaraLibRow(Icons.AutoMirrored.Rounded.PlaylistPlay, accent, "Playlists") {
                        inputText = ""; showCreateDialog = true
                    }
                    HidaraLibRow(Icons.Rounded.Mic, accent, "Artists") {
                        onOpenCollection("Artists", libState.recentTracks.distinctBy { it.artist })
                    }
                    HidaraLibRow(Icons.Rounded.Album, accent, "Albums") {
                        onOpenCollection("Albums", libState.recentTracks)
                    }
                    HidaraLibRow(Icons.Rounded.MusicNote, accent, "Liked songs") {
                        onOpenCollection("Liked songs", libState.likedTracks)
                    }
                    HidaraLibRow(Icons.Rounded.Download, accent, "Downloads") {
                        ExternalTools.openUrl(context, ExternalTools.DOWNLOADER_RELEASES_URL)
                    }
                    HidaraLibRow(
                        icon = Icons.Rounded.PhoneAndroid,
                        accent = accent,
                        title = if (scanningPhone) "Scanning phone audio..." else "On this phone",
                    ) {
                        val hasPerm = ContextCompat.checkSelfPermission(context, audioPerm) ==
                            PackageManager.PERMISSION_GRANTED
                        if (hasPerm) {
                            scanAndOpenPhoneAudio()
                        } else {
                            permLauncher.launch(audioPerm)
                        }
                    }
                    HidaraLibRow(Icons.Rounded.History, accent, "History") {
                        onOpenCollection("History", libState.recentTracks)
                    }
                    HidaraLibRow(Icons.Rounded.AutoAwesome, accent, "Import from link", showDivider = false) {
                        inputText = ""; showImportDialog = true
                    }
                }
            }

            if (libState.followedArtists.isNotEmpty()) {
                item { Spacer(Modifier.height(22.dp)) }
                item {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 20.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text("Followed artists", color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold)
                        Spacer(Modifier.width(4.dp))
                        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = VibeColors.TextSecondary)
                    }
                }
                item {
                    LazyRow(
                        contentPadding = PaddingValues(horizontal = 20.dp),
                        horizontalArrangement = Arrangement.spacedBy(14.dp),
                    ) {
                        items(libState.followedArtists) { artist ->
                            Column(
                                modifier = Modifier
                                    .width(116.dp)
                                    .clickable { onOpenArtist(artist) },
                                horizontalAlignment = Alignment.CenterHorizontally,
                            ) {
                                HdCoverImage(
                                    url = artist.thumbnailUrl,
                                    contentDescription = artist.name,
                                    contentScale = ContentScale.Crop,
                                    modifier = Modifier
                                        .size(116.dp)
                                        .clip(CircleShape)
                                        .background(VibeColors.SurfaceElevated),
                                )
                                Spacer(Modifier.height(8.dp))
                                Text(
                                    artist.name,
                                    color = Color.White,
                                    fontWeight = FontWeight.Bold,
                                    fontSize = 13.5.sp,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                        }
                    }
                }
            }

            item { Spacer(Modifier.height(22.dp)) }

            // "Your playlists >" gradient cards matching `ss/library.jpg`
            item {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 20.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text("Your playlists", color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold)
                    Spacer(Modifier.width(4.dp))
                    Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = VibeColors.TextSecondary)
                }
            }

            item {
                LazyRow(
                    contentPadding = PaddingValues(horizontal = 20.dp),
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    // Liked songs vibrant gradient card (`ss/library.jpg`)
                    item {
                        Column(
                            modifier = Modifier
                                .width(152.dp)
                                .clickable { onOpenCollection("Liked songs", libState.likedTracks) },
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(152.dp)
                                    .clip(RoundedCornerShape(18.dp))
                                    .background(
                                        Brush.linearGradient(
                                            listOf(Color(0xFFFF7A45), Color(0xFFFF3E78), Color(0xFF9C4DFF)),
                                        ),
                                    ),
                                contentAlignment = Alignment.Center,
                            ) {
                                Icon(Icons.Rounded.MusicNote, contentDescription = null, tint = Color.White, modifier = Modifier.size(44.dp))
                            }
                            Spacer(Modifier.height(8.dp))
                            Text("Liked songs", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 14.sp)
                            Text("${libState.likedTracks.size} songs", color = VibeColors.TextSecondary, fontSize = 12.sp)
                        }
                    }

                    items(libState.playlists) { pl ->
                        Column(
                            modifier = Modifier
                                .width(152.dp)
                                .clickable { onOpenCollection(pl.name, pl.tracks) },
                        ) {
                            val cover = pl.tracks.firstOrNull()?.highResThumbUrl
                            if (cover != null) {
                                AsyncImage(
                                    model = cover,
                                    contentDescription = pl.name,
                                    contentScale = ContentScale.Crop,
                                    modifier = Modifier.size(152.dp).clip(RoundedCornerShape(18.dp)),
                                )
                            } else {
                                Box(
                                    modifier = Modifier
                                        .size(152.dp)
                                        .clip(RoundedCornerShape(18.dp))
                                        .background(VibeColors.SurfaceElevated),
                                    contentAlignment = Alignment.Center,
                                ) {
                                    Icon(Icons.AutoMirrored.Rounded.PlaylistPlay, contentDescription = null, tint = accent, modifier = Modifier.size(44.dp))
                                }
                            }
                            Spacer(Modifier.height(8.dp))
                            Text(pl.name, color = Color.White, fontWeight = FontWeight.Bold, fontSize = 14.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text("${pl.tracks.size} songs", color = VibeColors.TextSecondary, fontSize = 12.sp)
                        }
                    }
                }
            }
        }

        CollapsingPageHeader(
            title = "Library",
            collapsed = collapsed,
            trailing = {
                FrostedCircleButton(size = 40.dp, onClick = onOpenSettings) {
                    Icon(Icons.Rounded.Person, contentDescription = "Settings", tint = Color.White, modifier = Modifier.size(20.dp))
                }
            },
        )
    }
}

@Composable
private fun HidaraLibRow(
    icon: ImageVector,
    accent: Color,
    title: String,
    showDivider: Boolean = true,
    onClick: () -> Unit,
) {
    Column {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clickable(onClick = onClick)
                .padding(vertical = 15.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(icon, contentDescription = null, tint = accent, modifier = Modifier.size(22.dp))
            Spacer(Modifier.width(18.dp))
            Text(title, color = Color.White, fontSize = 16.5.sp, fontWeight = FontWeight.Medium, modifier = Modifier.weight(1f))
            Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = VibeColors.TextMuted, modifier = Modifier.size(20.dp))
        }
        if (showDivider) {
            HorizontalDivider(
                color = Color.White.copy(alpha = 0.08f),
                modifier = Modifier.padding(start = 40.dp),
            )
        }
    }
}

/**
 * Full YouTube Music–style Search screen:
 * - Empty state: Recent searches + `Browse categories` 2-col pattern cards (`ss/search.jpg`)
 * - While typing (`submitted == false`): Live autocomplete suggestions + top instant matches (`ss/search 2.jpg`)
 * - On Enter / Search submit (`submitted == true`): Full YouTube Music results with
 *   filter chips (`All`, `Songs`, `Videos`, `Artists`, `Albums`, `Playlists`),
 *   highlighted `Top result` card, categorized sections, and interactive Artist `Follow` buttons!
 */
@Composable
fun HidaraSearchScreen(
    innerTube: InnerTubeClient,
    libState: LibraryAndSettingsState,
    libraryStore: LocalLibraryStore,
    accent: Color,
    onOpenSettings: () -> Unit,
    onOpenSongSearch: () -> Unit = {},
    onOpenCategory: (title: String, browseId: String, params: String?, tint: Color) -> Unit,
    onItemClick: (List<ShelfItem>, ShelfItem) -> Unit,
) {
    val keyboard = LocalSoftwareKeyboardController.current
    val scope = rememberCoroutineScope()
    var query by remember { mutableStateOf("") }
    var submitted by remember { mutableStateOf(false) }
    var activeFilter by remember { mutableStateOf(SearchFilter.ALL) }
    var liveItems by remember { mutableStateOf<List<ShelfItem>>(emptyList()) }
    var suggestions by remember { mutableStateOf<List<String>>(emptyList()) }
    var structuredPage by remember { mutableStateOf(SearchResultsPage()) }
    var categories by remember { mutableStateOf<List<ExploreCategoryTile>>(emptyList()) }
    var searching by remember { mutableStateOf(false) }

    val browsePalette = remember {
        listOf(
            Color(0xFF1F4B99), Color(0xFF7B6318), Color(0xFF1E7E34),
            Color(0xFF6B363C), Color(0xFF4B2B8C), Color(0xFF8C2424),
            Color(0xFF8E4D1F), Color(0xFF1D6E82), Color(0xFF8A227D),
        )
    }

    fun executeSubmittedSearch(qText: String, filter: SearchFilter = activeFilter) {
        val clean = qText.trim()
        if (clean.isEmpty()) return
        query = clean
        submitted = true
        activeFilter = filter
        keyboard?.hide()
        libraryStore.addSearchHistory(clean)
        scope.launch {
            searching = true
            structuredPage = runCatching { innerTube.searchStructured(clean, filter) }
                .getOrDefault(SearchResultsPage())
            searching = false
        }
    }

    LaunchedEffect(Unit) {
        val data = runCatching { innerTube.getMoodsAndGenres() }.getOrDefault(MoodsAndGenresData())
        categories = (data.moods + data.genres).take(16)
    }

    // Live autocomplete while typing (debounced 280ms)
    LaunchedEffect(query, submitted) {
        if (submitted) return@LaunchedEffect
        val q = query.trim()
        if (q.isEmpty()) {
            liveItems = emptyList()
            suggestions = emptyList()
            searching = false
            return@LaunchedEffect
        }
        delay(280L)
        searching = true
        val sugs = runCatching { innerTube.getSearchSuggestions(q) }.getOrDefault(emptyList())
        val res = runCatching { innerTube.searchAll(q) }.getOrDefault(emptyList())
        suggestions = sugs
        liveItems = res
        searching = false
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(VibeColors.Background)
            .statusBarsPadding()
            .padding(horizontal = 20.dp, vertical = 12.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
            Text(
                text = "Search",
                color = Color.White,
                fontSize = 28.sp,
                fontWeight = FontWeight.ExtraBold,
                modifier = Modifier.weight(1f),
            )
            FrostedCircleButton(size = 40.dp, onClick = onOpenSettings) {
                Icon(Icons.Rounded.Person, contentDescription = "Settings", tint = Color.White, modifier = Modifier.size(20.dp))
            }
        }
        Spacer(Modifier.height(12.dp))
        OutlinedTextField(
            value = query,
            onValueChange = {
                query = it
                submitted = false
                if (it.isBlank()) {
                    activeFilter = SearchFilter.ALL
                    structuredPage = SearchResultsPage()
                }
            },
            placeholder = { Text("Songs, artists, albums, playlists", color = VibeColors.TextMuted) },
            singleLine = true,
            leadingIcon = { Icon(Icons.Rounded.Search, contentDescription = null, tint = VibeColors.TextSecondary) },
            trailingIcon = {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    if (query.isNotEmpty()) {
                        IconButton(
                            onClick = {
                                query = ""
                                submitted = false
                                activeFilter = SearchFilter.ALL
                                structuredPage = SearchResultsPage()
                            },
                        ) {
                            Icon(Icons.Rounded.Close, contentDescription = "Clear", tint = VibeColors.TextSecondary, modifier = Modifier.size(18.dp))
                        }
                    }
                    // Samsung-style Song Search button right inside Search bar!
                    IconButton(onClick = onOpenSongSearch) {
                        Icon(
                            Icons.Rounded.GraphicEq,
                            contentDescription = "Song Search",
                            tint = accent,
                            modifier = Modifier.size(22.dp),
                        )
                    }
                }
            },
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
            keyboardActions = KeyboardActions(
                onSearch = { executeSubmittedSearch(query, SearchFilter.ALL) },
            ),
            shape = RoundedCornerShape(16.dp),
            colors = OutlinedTextFieldDefaults.colors(
                focusedContainerColor = Color(0xFF18181C),
                unfocusedContainerColor = Color(0xFF18181C),
                focusedBorderColor = accent.copy(alpha = 0.55f),
                unfocusedBorderColor = Color.Transparent,
                focusedTextColor = Color.White,
                unfocusedTextColor = Color.White,
            ),
            modifier = Modifier.fillMaxWidth(),
        )
        Spacer(Modifier.height(12.dp))

        if (query.isBlank()) {
            // Empty state: Recent searches + Browse categories (`ss/search.jpg`)
            LazyColumn(
                contentPadding = PaddingValues(bottom = 185.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                if (libState.searchHistory.isNotEmpty()) {
                    item {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(
                                "Recent searches",
                                color = Color.White,
                                fontSize = 18.sp,
                                fontWeight = FontWeight.ExtraBold,
                                modifier = Modifier.weight(1f),
                            )
                            Text(
                                "Clear",
                                color = accent,
                                fontSize = 13.sp,
                                fontWeight = FontWeight.SemiBold,
                                modifier = Modifier
                                    .clickable { libraryStore.clearSearchHistory() }
                                    .padding(horizontal = 6.dp, vertical = 4.dp),
                            )
                        }
                    }
                    items(libState.searchHistory.take(6)) { hist ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { executeSubmittedSearch(hist, SearchFilter.ALL) }
                                .padding(vertical = 8.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Icon(Icons.Rounded.History, contentDescription = null, tint = VibeColors.TextMuted, modifier = Modifier.size(20.dp))
                            Spacer(Modifier.width(14.dp))
                            Text(hist, color = Color.White, fontSize = 15.sp, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                            IconButton(
                                onClick = { libraryStore.removeSearchHistory(hist) },
                                modifier = Modifier.size(28.dp),
                            ) {
                                Icon(Icons.Rounded.Close, contentDescription = "Remove", tint = VibeColors.TextMuted, modifier = Modifier.size(16.dp))
                            }
                        }
                    }
                    item { Spacer(Modifier.height(6.dp)) }
                }

                item {
                    Text("Browse categories", color = Color.White, fontSize = 19.sp, fontWeight = FontWeight.ExtraBold)
                    Spacer(Modifier.height(4.dp))
                }
                val rows = categories.chunked(2)
                itemsIndexed(rows) { rIdx, pair ->
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.fillMaxWidth()) {
                        for ((cIdx, tile) in pair.withIndex()) {
                            val idx = rIdx * 2 + cIdx
                            val bg = browsePalette[idx % browsePalette.size]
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
        } else if (submitted) {
            // FULL YOUTUBE MUSIC RESULTS MODE (after pressing Enter / tapping suggestion!)
            LazyRow(
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                modifier = Modifier.fillMaxWidth().padding(bottom = 12.dp),
            ) {
                items(SearchFilter.entries) { filter ->
                    val selected = filter == activeFilter
                    Box(
                        modifier = Modifier
                            .clip(RoundedCornerShape(20.dp))
                            .background(if (selected) Color.White else Color(0xFF1C1C22))
                            .border(
                                1.dp,
                                if (selected) Color.White else Color.White.copy(alpha = 0.12f),
                                RoundedCornerShape(20.dp),
                            )
                            .clickable {
                                if (!selected) executeSubmittedSearch(query, filter)
                            }
                            .padding(horizontal = 16.dp, vertical = 7.dp),
                    ) {
                        Text(
                            text = filter.label,
                            color = if (selected) Color.Black else Color.White,
                            fontSize = 13.sp,
                            fontWeight = FontWeight.SemiBold,
                        )
                    }
                }
            }

            if (searching) {
                Box(Modifier.fillMaxWidth().padding(top = 48.dp), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = accent)
                }
            } else if (structuredPage.topResult == null && structuredPage.sections.isEmpty()) {
                Box(Modifier.fillMaxWidth().padding(top = 48.dp), contentAlignment = Alignment.Center) {
                    Text("No results found for \"$query\"", color = VibeColors.TextSecondary, fontSize = 15.sp)
                }
            } else {
                LazyColumn(
                    contentPadding = PaddingValues(bottom = 185.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    // Top Result Highlighted Card (YouTube Music style!)
                    structuredPage.topResult?.let { top ->
                        item {
                            Text(
                                "Top result",
                                color = Color.White,
                                fontSize = 19.sp,
                                fontWeight = FontWeight.ExtraBold,
                                modifier = Modifier.padding(bottom = 8.dp),
                            )
                            val isArtist = top.kind == ShelfItemKind.ARTIST
                            val following = isArtist && top.browseId != null && libState.isFollowing(top.browseId)
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(20.dp))
                                    .background(Color(0xFF1A1A20))
                                    .border(1.dp, Color.White.copy(alpha = 0.10f), RoundedCornerShape(20.dp))
                                    .clickable { onItemClick(structuredPage.flatItems, top) }
                                    .padding(14.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                HdCoverImage(
                                    url = top.thumbnailUrl,
                                    contentDescription = top.title,
                                    contentScale = ContentScale.Crop,
                                    modifier = Modifier
                                        .size(68.dp)
                                        .clip(if (isArtist) CircleShape else RoundedCornerShape(14.dp))
                                        .background(VibeColors.SurfaceElevated),
                                )
                                Spacer(Modifier.width(14.dp))
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(
                                        top.title,
                                        color = Color.White,
                                        fontSize = 17.sp,
                                        fontWeight = FontWeight.ExtraBold,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                    )
                                    Spacer(Modifier.height(2.dp))
                                    Text(
                                        top.subtitle,
                                        color = VibeColors.TextSecondary,
                                        fontSize = 13.sp,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                    )
                                }
                                if (isArtist && top.browseId != null) {
                                    Spacer(Modifier.width(8.dp))
                                    FollowArtistPill(
                                        following = following,
                                        onClick = {
                                            libraryStore.toggleFollowArtist(
                                                FollowedArtist(
                                                    browseId = top.browseId,
                                                    name = top.title,
                                                    thumbnailUrl = top.thumbnailUrl,
                                                    subtitle = top.subtitle,
                                                ),
                                            )
                                        },
                                    )
                                } else {
                                    Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = VibeColors.TextMuted)
                                }
                            }
                            Spacer(Modifier.height(14.dp))
                        }
                    }

                    // Categorized Sections: Songs, Artists, Albums, Playlists, Videos
                    for (section in structuredPage.sections) {
                        item {
                            Text(
                                text = section.title,
                                color = Color.White,
                                fontSize = 19.sp,
                                fontWeight = FontWeight.ExtraBold,
                                modifier = Modifier.padding(top = 10.dp, bottom = 6.dp),
                            )
                        }
                        items(section.items) { item ->
                            SearchResultItemRow(
                                item = item,
                                isFollowing = item.browseId != null && libState.isFollowing(item.browseId),
                                onToggleFollow = {
                                    if (item.browseId != null) {
                                        libraryStore.toggleFollowArtist(
                                            FollowedArtist(
                                                browseId = item.browseId,
                                                name = item.title,
                                                thumbnailUrl = item.thumbnailUrl,
                                                subtitle = item.subtitle,
                                            ),
                                        )
                                    }
                                },
                                onClick = { onItemClick(section.items, item) },
                            )
                            HorizontalDivider(color = Color.White.copy(alpha = 0.06f), modifier = Modifier.padding(start = 68.dp))
                        }
                    }
                }
            }
        } else if (searching && liveItems.isEmpty() && suggestions.isEmpty()) {
            Box(Modifier.fillMaxWidth().padding(top = 36.dp), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = accent)
            }
        } else {
            // Live typing suggestions + instant top matches (`ss/search 2.jpg`)
            LazyColumn(
                contentPadding = PaddingValues(bottom = 185.dp),
            ) {
                items(liveItems.take(4)) { item ->
                    SearchResultItemRow(
                        item = item,
                        isFollowing = item.browseId != null && libState.isFollowing(item.browseId),
                        onToggleFollow = {
                            if (item.browseId != null) {
                                libraryStore.toggleFollowArtist(
                                    FollowedArtist(
                                        browseId = item.browseId,
                                        name = item.title,
                                        thumbnailUrl = item.thumbnailUrl,
                                        subtitle = item.subtitle,
                                    ),
                                )
                            }
                        },
                        onClick = { onItemClick(liveItems, item) },
                    )
                    HorizontalDivider(color = Color.White.copy(alpha = 0.06f), modifier = Modifier.padding(start = 66.dp))
                }

                // Clickable suggestions -> immediately run full submitted search!
                items(suggestions) { sug ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { executeSubmittedSearch(sug, SearchFilter.ALL) }
                            .padding(vertical = 13.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Icon(Icons.Rounded.Search, contentDescription = null, tint = VibeColors.TextMuted, modifier = Modifier.size(20.dp))
                        Spacer(Modifier.width(16.dp))
                        Text(sug, color = Color.White, fontSize = 15.5.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    HorizontalDivider(color = Color.White.copy(alpha = 0.06f), modifier = Modifier.padding(start = 36.dp))
                }
            }
        }
    }
}

@Composable
private fun SearchResultItemRow(
    item: ShelfItem,
    isFollowing: Boolean,
    onToggleFollow: () -> Unit,
    onClick: () -> Unit,
) {
    val isArtist = item.kind == ShelfItemKind.ARTIST
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        HdCoverImage(
            url = item.thumbnailUrl,
            contentDescription = item.title,
            contentScale = ContentScale.Crop,
            modifier = Modifier
                .size(54.dp)
                .clip(if (isArtist) CircleShape else RoundedCornerShape(10.dp))
                .background(VibeColors.SurfaceElevated),
        )
        Spacer(Modifier.width(12.dp))
        Column(modifier = Modifier.weight(1f)) {
            Text(
                item.title,
                color = Color.White,
                fontSize = 15.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                item.subtitle,
                color = VibeColors.TextSecondary,
                fontSize = 12.5.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        if (isArtist && item.browseId != null) {
            Spacer(Modifier.width(8.dp))
            FollowArtistPill(following = isFollowing, onClick = onToggleFollow)
        } else {
            Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = VibeColors.TextMuted, modifier = Modifier.size(18.dp))
        }
    }
}

@Composable
private fun FollowArtistPill(
    following: Boolean,
    onClick: () -> Unit,
) {
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(18.dp))
            .background(if (following) Color.White.copy(alpha = 0.14f) else Color.White)
            .border(1.dp, Color.White.copy(alpha = 0.28f), RoundedCornerShape(18.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 6.dp),
    ) {
        Text(
            text = if (following) "Following" else "Follow",
            color = if (following) Color.White else Color.Black,
            fontSize = 12.5.sp,
            fontWeight = FontWeight.Bold,
        )
    }
}
