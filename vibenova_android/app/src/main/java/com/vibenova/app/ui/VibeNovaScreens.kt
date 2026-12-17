package com.vibenova.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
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
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.EmojiEvents
import androidx.compose.material.icons.rounded.FastForward
import androidx.compose.material.icons.rounded.GridView
import androidx.compose.material.icons.rounded.Groups
import androidx.compose.material.icons.rounded.Home
import androidx.compose.material.icons.rounded.LibraryMusic
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.SystemUpdate
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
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
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import coil.compose.AsyncImage
import com.vibenova.app.R
import com.vibenova.app.data.AppUpdateInfo
import com.vibenova.app.data.DailyMixCard
import com.vibenova.app.data.ExternalTools
import com.vibenova.app.data.HomeShelf
import com.vibenova.app.data.InnerTubeClient
import com.vibenova.app.data.LocalLibraryStore
import com.vibenova.app.data.LyricsRepository
import com.vibenova.app.data.MusicTrack
import com.vibenova.app.data.NfcDeepLink
import com.vibenova.app.data.NfcShareManager
import com.vibenova.app.data.ShelfItem
import com.vibenova.app.data.ShelfItemKind
import com.vibenova.app.data.VibeJamManager
import com.vibenova.app.player.PlayerManager
import dev.chrisbanes.haze.HazeState
import dev.chrisbanes.haze.HazeStyle
import dev.chrisbanes.haze.HazeTint
import dev.chrisbanes.haze.hazeEffect
import dev.chrisbanes.haze.hazeSource
import kotlinx.coroutines.launch
import java.util.Calendar

private enum class MainTab { HOME, EXPLORE, LIBRARY, RANKS, SEARCH }

private data class CategoryNavArg(
    val title: String,
    val browseId: String,
    val params: String?,
    val tint: Color,
)

private data class LocalCollectionNavArg(
    val title: String,
    val tracks: List<MusicTrack>,
)

private data class RemoteCollectionNavArg(
    val browseId: String,
    val title: String,
    val subtitle: String,
    val thumbUrl: String?,
)

@Composable
fun VibeNovaRoot(
    innerTube: InnerTubeClient,
    libraryStore: LocalLibraryStore,
    lyricsRepo: LyricsRepository,
    playerManager: PlayerManager,
) {
    val playbackState by playerManager.state.collectAsStateWithLifecycle()
    val libState by libraryStore.state.collectAsStateWithLifecycle()
    val accent = libState.accent.color

    var activeTab by remember { mutableStateOf(MainTab.HOME) }
    var nowPlayingOpen by remember { mutableStateOf(false) }
    var settingsOpen by remember { mutableStateOf(false) }
    var soundFxOpen by remember { mutableStateOf(false) }
    var connectSheetOpen by remember { mutableStateOf(false) }
    var jamSheetOpen by remember { mutableStateOf(false) }
    var songSearchOpen by remember { mutableStateOf(false) }
    var homeMoreTrack by remember { mutableStateOf<MusicTrack?>(null) }
    var activeCategory by remember { mutableStateOf<CategoryNavArg?>(null) }
    var activeLocalCollection by remember { mutableStateOf<LocalCollectionNavArg?>(null) }
    var activeRemoteCollection by remember { mutableStateOf<RemoteCollectionNavArg?>(null) }
    var navCollapsed by remember { mutableStateOf(false) }
    val hazeState = remember { HazeState() }

    val homeListState = rememberLazyListState()
    val exploreListState = rememberLazyListState()
    val libraryListState = rememberLazyListState()
    val ranksListState = rememberLazyListState()

    // Directional scroll listener: collapses on slight downward scroll,
    // expands IMMEDIATELY on ANY slight upward scroll (no need to scroll to top!)
    val directionalNavScroll = remember {
        object : NestedScrollConnection {
            override fun onPreScroll(available: Offset, source: NestedScrollSource): Offset {
                val dy = available.y
                if (dy < -10f && !navCollapsed) {
                    navCollapsed = true
                } else if (dy > 10f && navCollapsed) {
                    navCollapsed = false
                }
                return Offset.Zero
            }
        }
    }
    LaunchedEffect(activeTab) {
        if (activeTab == MainTab.SEARCH) navCollapsed = false
    }

    fun handleShelfItemClick(shelf: HomeShelf, item: ShelfItem, idx: Int) {
        libraryStore.recordShelfInteraction(shelf.title)
        if (item.kind == ShelfItemKind.TRACK && item.track != null) {
            val tracks = shelf.items.mapNotNull { it.track }
            val start = tracks.indexOfFirst { it.videoId == item.track.videoId }.coerceAtLeast(0)
            playerManager.playTrackList(tracks, start, shelf.title)
        } else if (!item.browseId.isNullOrBlank()) {
            activeRemoteCollection = RemoteCollectionNavArg(
                browseId = item.browseId,
                title = item.title,
                subtitle = item.subtitle,
                thumbUrl = item.thumbnailUrl,
            )
        }
    }

    BackHandler(
        enabled = songSearchOpen || jamSheetOpen || connectSheetOpen || soundFxOpen ||
            nowPlayingOpen || settingsOpen ||
            activeRemoteCollection != null || activeLocalCollection != null ||
            activeCategory != null || activeTab != MainTab.HOME,
    ) {
        when {
            songSearchOpen -> songSearchOpen = false
            jamSheetOpen -> jamSheetOpen = false
            connectSheetOpen -> connectSheetOpen = false
            soundFxOpen -> soundFxOpen = false
            nowPlayingOpen -> nowPlayingOpen = false
            settingsOpen -> settingsOpen = false
            activeRemoteCollection != null -> activeRemoteCollection = null
            activeLocalCollection != null -> activeLocalCollection = null
            activeCategory != null -> activeCategory = null
            activeTab != MainTab.HOME -> activeTab = MainTab.HOME
        }
    }

    val snackbarHostState = remember { SnackbarHostState() }
    val pendingNfc by NfcShareManager.pendingLink.collectAsStateWithLifecycle()
    LaunchedEffect(pendingNfc) {
        when (val link = pendingNfc) {
            is NfcDeepLink.Jam -> {
                NfcShareManager.consumePendingLink()
                VibeJamManager.joinJam(link.hostAddress, android.os.Build.MODEL ?: "Guest", playerManager)
                jamSheetOpen = true
                snackbarHostState.showSnackbar("Connecting to VibeJam ${link.code} via NFC...")
            }
            is NfcDeepLink.Playlist -> {
                NfcShareManager.consumePendingLink()
                val tracks = link.videoIds.map { vid ->
                    MusicTrack(
                        id = vid,
                        videoId = vid,
                        title = "Shared Track ($vid)",
                        artist = link.title,
                        thumbnailUrl = "https://i.ytimg.com/vi/$vid/maxresdefault.jpg",
                    )
                }
                if (tracks.isNotEmpty()) {
                    libraryStore.createPlaylist(link.title, tracks)
                    activeLocalCollection = LocalCollectionNavArg(link.title, tracks)
                    snackbarHostState.showSnackbar("Imported \"${link.title}\" via NFC!")
                }
            }
            null -> Unit
        }
    }
    LaunchedEffect(playbackState.errorMessage) {
        val msg = playbackState.errorMessage
        if (!msg.isNullOrBlank()) {
            snackbarHostState.showSnackbar(msg)
            playerManager.clearError()
        }
    }

    VibeNovaTheme(accent = accent) {
        Scaffold(
            containerColor = VibeColors.Background,
            snackbarHost = { SnackbarHost(snackbarHostState) },
        ) { _ ->
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .background(VibeColors.Background)
                    .nestedScroll(directionalNavScroll),
            ) {
                Box(modifier = Modifier.fillMaxSize().hazeSource(state = hazeState)) {
                AnimatedContent(
                    targetState = activeTab,
                    transitionSpec = { fadeIn(tween(220)) togetherWith fadeOut(tween(160)) },
                    label = "main_tab",
                ) { tab ->
                    when (tab) {
                        MainTab.HOME -> HomeScreen(
                            innerTube = innerTube,
                            accent = accent,
                            autoUpdate = libState.autoUpdate,
                            recentTracks = libState.recentTracks,
                            likedTracks = libState.likedTracks,
                            shelfInteractionCounts = libState.shelfInteractionCounts,
                            listState = homeListState,
                            onOpenSettings = { settingsOpen = true },
                            onOpenJam = { jamSheetOpen = true },
                            onShelfItemClick = ::handleShelfItemClick,
                            onPlayTrack = { track ->
                                playerManager.playTrackList(listOf(track), 0, "Speed dial")
                            },
                            onPlayMix = { mix ->
                                playerManager.playTrackList(mix.tracks, 0, mix.title)
                            },
                            onOpenMix = { mix ->
                                activeLocalCollection = LocalCollectionNavArg(mix.title, mix.tracks)
                            },
                            onTrackMoreClick = { tr -> homeMoreTrack = tr },
                        )
                        MainTab.EXPLORE -> ExploreScreen(
                            innerTube = innerTube,
                            accent = accent,
                            listState = exploreListState,
                            onShelfItemClick = ::handleShelfItemClick,
                            onOpenCategory = { t, b, p, c ->
                                activeCategory = CategoryNavArg(t, b, p, c)
                            },
                        )
                        MainTab.LIBRARY -> HidaraLibraryScreen(
                            libState = libState,
                            libraryStore = libraryStore,
                            innerTube = innerTube,
                            listState = libraryListState,
                            onOpenSettings = { settingsOpen = true },
                            onOpenCollection = { title, tracks ->
                                activeLocalCollection = LocalCollectionNavArg(title, tracks)
                            },
                            onOpenArtist = { artist ->
                                activeRemoteCollection = RemoteCollectionNavArg(
                                    browseId = artist.browseId,
                                    title = artist.name,
                                    subtitle = artist.subtitle,
                                    thumbUrl = artist.thumbnailUrl,
                                )
                            },
                        )
                        MainTab.RANKS -> RanksScreen(
                            libState = libState,
                            listState = ranksListState,
                            onPlayTrack = { list, idx ->
                                playerManager.playTrackList(list, idx, "Top Tracks")
                            },
                        )
                        MainTab.SEARCH -> HidaraSearchScreen(
                            innerTube = innerTube,
                            libState = libState,
                            libraryStore = libraryStore,
                            accent = accent,
                            onOpenSettings = { settingsOpen = true },
                            onOpenSongSearch = { songSearchOpen = true },
                            onOpenCategory = { t, b, p, c ->
                                activeCategory = CategoryNavArg(t, b, p, c)
                            },
                            onItemClick = { allItems, item ->
                                if (item.kind == ShelfItemKind.TRACK && item.track != null) {
                                    val tracks = allItems.mapNotNull { it.track }
                                    val start = tracks.indexOfFirst { it.videoId == item.track.videoId }.coerceAtLeast(0)
                                    playerManager.playTrackList(tracks, start, "Search")
                                } else if (!item.browseId.isNullOrBlank()) {
                                    activeRemoteCollection = RemoteCollectionNavArg(
                                        browseId = item.browseId,
                                        title = item.title,
                                        subtitle = item.subtitle,
                                        thumbUrl = item.thumbnailUrl,
                                    )
                                }
                            },
                        )
                    }
                }

                // Crossfade Explore Category Page (`ss/page.jpg`)
                AnimatedVisibility(
                    visible = activeCategory != null,
                    enter = fadeIn(tween(220)) + scaleIn(initialScale = 0.97f, animationSpec = tween(220)),
                    exit = fadeOut(tween(180)),
                ) {
                    activeCategory?.let { arg ->
                        ExploreCategoryOverlay(
                            title = arg.title,
                            browseId = arg.browseId,
                            params = arg.params,
                            headerTint = arg.tint,
                            innerTube = innerTube,
                            onBack = { activeCategory = null },
                            onShelfItemClick = ::handleShelfItemClick,
                        )
                    }
                }

                // Crossfade Remote Playlist / Album / Artist Detail Page (`ss/playlist.jpg`)
                AnimatedVisibility(
                    visible = activeRemoteCollection != null,
                    enter = fadeIn(tween(220)) + scaleIn(initialScale = 0.97f, animationSpec = tween(220)),
                    exit = fadeOut(tween(180)),
                ) {
                    activeRemoteCollection?.let { arg ->
                        CollectionDetailOverlay(
                            browseId = arg.browseId,
                            initialTitle = arg.title,
                            initialSubtitle = arg.subtitle,
                            initialThumb = arg.thumbUrl,
                            innerTube = innerTube,
                            accent = accent,
                            currentPlayingVideoId = playbackState.currentTrack?.videoId,
                            isPlaying = playbackState.isPlaying,
                            isTrackLiked = { vid -> libState.isLiked(vid) },
                            isArtistFollowed = { bid -> libState.isFollowing(bid) },
                            onToggleFollowArtist = { libraryStore.toggleFollowArtist(it) },
                            onToggleLike = { libraryStore.toggleLike(it) },
                            onPlayNext = { playerManager.playNext(it) },
                            onAddToQueue = { playerManager.addToQueue(it) },
                            onStartRadio = { playerManager.startRadioFrom(it) },
                            onSavePlaylist = { name, tracks -> libraryStore.createPlaylist(name, tracks) },
                            onPlayList = { list, idx, label -> playerManager.playTrackList(list, idx, label) },
                            onOpenAlbum = { alb ->
                                if (!alb.browseId.isNullOrBlank()) {
                                    activeRemoteCollection = RemoteCollectionNavArg(
                                        browseId = alb.browseId,
                                        title = alb.title,
                                        subtitle = alb.subtitle,
                                        thumbUrl = alb.thumbnailUrl,
                                    )
                                }
                            },
                            onBack = { activeRemoteCollection = null },
                        )
                    }
                }

                // Crossfade Local Library / Daily Mix Collection Page
                AnimatedVisibility(
                    visible = activeLocalCollection != null,
                    enter = fadeIn(tween(220)) + scaleIn(initialScale = 0.97f, animationSpec = tween(220)),
                    exit = fadeOut(tween(180)),
                ) {
                    activeLocalCollection?.let { arg ->
                        LibraryCollectionOverlay(
                            title = arg.title,
                            tracks = arg.tracks,
                            accent = accent,
                            onBack = { activeLocalCollection = null },
                            onPlayList = { list, idx, label -> playerManager.playTrackList(list, idx, label) },
                        )
                    }
                }

                // Close hazeSource wrapper right before the floating Liquid Glass nav bar
                }

                // Sleek Frosted Glass Chrome (real GPU background blur, NOT milky white!)
                val liquidGlassStyle = remember {
                    HazeStyle(
                        backgroundColor = Color(0xFF16161B),
                        tint = HazeTint(Color(0xFF1A1A20).copy(alpha = 0.44f)),
                        blurRadius = 24.dp,
                        noiseFactor = 0.03f,
                    )
                }
                val navGlassHighlight = Brush.verticalGradient(
                    0.0f to Color.White.copy(alpha = 0.11f),
                    0.35f to Color.Transparent,
                    1.0f to Color.White.copy(alpha = 0.04f),
                )
                val navGlassBorder = Brush.verticalGradient(
                    listOf(
                        Color.White.copy(alpha = 0.28f),
                        Color.White.copy(alpha = 0.10f),
                    ),
                )

                Box(
                    modifier = Modifier
                        .align(Alignment.BottomCenter)
                        .fillMaxWidth(),
                ) {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .navigationBarsPadding()
                            .padding(horizontal = 12.dp, vertical = 10.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        AnimatedContent(
                            targetState = navCollapsed,
                            transitionSpec = { fadeIn(tween(200)) togetherWith fadeOut(tween(160)) },
                            label = "nav_collapse",
                        ) { collapsed ->
                            val activeTabIcon = when (activeTab) {
                                MainTab.HOME -> Icons.Rounded.Home
                                MainTab.EXPLORE -> Icons.Rounded.GridView
                                MainTab.LIBRARY -> Icons.Rounded.LibraryMusic
                                MainTab.RANKS -> Icons.Rounded.EmojiEvents
                                MainTab.SEARCH -> Icons.Rounded.Search
                            }

                            if (collapsed) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .size(56.dp)
                                            .clip(CircleShape)
                                            .hazeEffect(state = hazeState, style = liquidGlassStyle)
                                            .background(navGlassHighlight)
                                            .border(1.1.dp, navGlassBorder, CircleShape)
                                            .clickable { navCollapsed = false },
                                        contentAlignment = Alignment.Center,
                                    ) {
                                        Icon(
                                            activeTabIcon,
                                            contentDescription = "Expand nav",
                                            tint = accent,
                                            modifier = Modifier.size(24.dp),
                                        )
                                    }
                                    Box(modifier = Modifier.weight(1f)) {
                                        playbackState.currentTrack?.let { current ->
                                            MiniPlayerBar(
                                                track = current,
                                                isPlaying = playbackState.isPlaying,
                                                isBuffering = playbackState.isBuffering,
                                                accent = accent,
                                                compact = true,
                                                hazeState = hazeState,
                                                liquidGlassStyle = liquidGlassStyle,
                                                onOpen = { nowPlayingOpen = true },
                                                onTogglePlay = { playerManager.togglePlayPause() },
                                                onSkipNext = { playerManager.skipNext() },
                                            )
                                        }
                                    }
                                    Box(
                                        modifier = Modifier
                                            .size(56.dp)
                                            .clip(CircleShape)
                                            .hazeEffect(state = hazeState, style = liquidGlassStyle)
                                            .background(navGlassHighlight)
                                            .border(1.1.dp, navGlassBorder, CircleShape)
                                            .clickable {
                                                activeCategory = null
                                                activeLocalCollection = null
                                                activeRemoteCollection = null
                                                activeTab = MainTab.SEARCH
                                            },
                                        contentAlignment = Alignment.Center,
                                    ) {
                                        Icon(
                                            Icons.Rounded.Search,
                                            contentDescription = "Search",
                                            tint = Color.White,
                                            modifier = Modifier.size(26.dp),
                                        )
                                    }
                                }
                            } else {
                                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                    playbackState.currentTrack?.let { current ->
                                        MiniPlayerBar(
                                            track = current,
                                            isPlaying = playbackState.isPlaying,
                                            isBuffering = playbackState.isBuffering,
                                            accent = accent,
                                            compact = false,
                                            hazeState = hazeState,
                                            liquidGlassStyle = liquidGlassStyle,
                                            onOpen = { nowPlayingOpen = true },
                                            onTogglePlay = { playerManager.togglePlayPause() },
                                            onSkipNext = { playerManager.skipNext() },
                                        )
                                    }
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                                    ) {
                                        Row(
                                            modifier = Modifier
                                                .weight(1f)
                                                .height(56.dp)
                                                .clip(RoundedCornerShape(28.dp))
                                                .hazeEffect(state = hazeState, style = liquidGlassStyle)
                                                .background(navGlassHighlight)
                                                .border(0.9.dp, navGlassBorder, RoundedCornerShape(28.dp))
                                                .padding(horizontal = 5.dp, vertical = 4.dp),
                                            horizontalArrangement = Arrangement.SpaceEvenly,
                                            verticalAlignment = Alignment.CenterVertically,
                                        ) {
                                            val tabs = listOf(
                                                Triple(MainTab.HOME, Icons.Rounded.Home, "Home"),
                                                Triple(MainTab.EXPLORE, Icons.Rounded.GridView, "Explore"),
                                                Triple(MainTab.LIBRARY, Icons.Rounded.LibraryMusic, "Library"),
                                                Triple(MainTab.RANKS, Icons.Rounded.EmojiEvents, "Ranks"),
                                            )
                                            for ((tab, icon, label) in tabs) {
                                                val sel = activeTab == tab &&
                                                    activeCategory == null &&
                                                    activeLocalCollection == null &&
                                                    activeRemoteCollection == null
                                                Column(
                                                    modifier = Modifier
                                                        .weight(1f)
                                                        .fillMaxHeight()
                                                        .clip(RoundedCornerShape(24.dp))
                                                        .background(
                                                            if (sel) Color.White.copy(alpha = 0.14f) else Color.Transparent,
                                                        )
                                                        .clickable {
                                                            activeCategory = null
                                                            activeLocalCollection = null
                                                            activeRemoteCollection = null
                                                            activeTab = tab
                                                        },
                                                    horizontalAlignment = Alignment.CenterHorizontally,
                                                    verticalArrangement = Arrangement.Center,
                                                ) {
                                                    Icon(
                                                        icon,
                                                        contentDescription = label,
                                                        tint = if (sel) accent else Color.White.copy(alpha = 0.92f),
                                                        modifier = Modifier.size(25.dp),
                                                    )
                                                    Text(
                                                        label,
                                                        color = if (sel) accent else Color.White.copy(alpha = 0.92f),
                                                        fontSize = 10.5.sp,
                                                        lineHeight = 12.sp,
                                                        fontWeight = if (sel) FontWeight.Bold else FontWeight.Medium,
                                                        maxLines = 1,
                                                    )
                                                }
                                            }
                                        }
                                        // Detached Frosted Glass Search Circle
                                        Box(
                                            modifier = Modifier
                                                .size(56.dp)
                                                .clip(CircleShape)
                                                .hazeEffect(state = hazeState, style = liquidGlassStyle)
                                                .background(navGlassHighlight)
                                                .border(0.9.dp, navGlassBorder, CircleShape)
                                                .clickable {
                                                    activeCategory = null
                                                    activeLocalCollection = null
                                                    activeRemoteCollection = null
                                                    activeTab = MainTab.SEARCH
                                                },
                                            contentAlignment = Alignment.Center,
                                        ) {
                                            Icon(
                                                Icons.Rounded.Search,
                                                contentDescription = "Search",
                                                tint = if (activeTab == MainTab.SEARCH) accent else Color.White,
                                                modifier = Modifier.size(26.dp),
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Full Settings Screen Crossfade Overlay
                AnimatedVisibility(
                    visible = settingsOpen,
                    enter = fadeIn(tween(220)),
                    exit = fadeOut(tween(180)),
                ) {
                    FullSettingsOverlay(
                        libState = libState,
                        libraryStore = libraryStore,
                        innerTube = innerTube,
                        onQualityChanged = { playerManager.setQualityTier(it) },
                        onLyricsSourceChanged = { playerManager.reloadLyricsForCurrent() },
                        onOpenSoundFx = { soundFxOpen = true },
                        onBack = { settingsOpen = false },
                    )
                }

                // Full-Screen Now Playing Overlay
                AnimatedVisibility(
                    visible = nowPlayingOpen && playbackState.currentTrack != null,
                    enter = slideInVertically { it },
                    exit = slideOutVertically { it },
                ) {
                    NowPlayingOverlay(
                        state = playbackState,
                        libState = libState,
                        libraryStore = libraryStore,
                        lyricsRepo = lyricsRepo,
                        playerManager = playerManager,
                        innerTube = innerTube,
                        onOpenSoundFx = { soundFxOpen = true },
                        onOpenConnect = { connectSheetOpen = true },
                        onOpenCollection = { browseId, title, subtitle, thumb ->
                            nowPlayingOpen = false
                            activeRemoteCollection = RemoteCollectionNavArg(browseId, title, subtitle, thumb)
                        },
                        onDismiss = { nowPlayingOpen = false },
                    )
                }

                homeMoreTrack?.let { tr ->
                    TrackMoreOptionsModalSheet(
                        track = tr,
                        libState = libState,
                        libraryStore = libraryStore,
                        playerManager = playerManager,
                        innerTube = innerTube,
                        onOpenSoundFx = { soundFxOpen = true },
                        onOpenCollection = { browseId, title, subtitle, thumb ->
                            activeRemoteCollection = RemoteCollectionNavArg(browseId, title, subtitle, thumb)
                        },
                        onDismiss = { homeMoreTrack = null },
                    )
                }

                if (soundFxOpen) {
                    SoundEffectsBottomSheet(
                        accent = accent,
                        playerManager = playerManager,
                        onDismiss = { soundFxOpen = false },
                    )
                }

                if (connectSheetOpen) {
                    VibeConnectBottomSheet(
                        accent = accent,
                        onOpenJam = { jamSheetOpen = true },
                        onDismiss = { connectSheetOpen = false },
                    )
                }

                if (jamSheetOpen) {
                    VibeJamBottomSheet(
                        accent = accent,
                        playerManager = playerManager,
                        onDismiss = { jamSheetOpen = false },
                    )
                }

                AnimatedVisibility(
                    visible = songSearchOpen,
                    enter = fadeIn(tween(220)),
                    exit = fadeOut(tween(180)),
                ) {
                    SongSearchOverlay(
                        accent = accent,
                        innerTube = innerTube,
                        lyricsRepo = lyricsRepo,
                        onPlayTrack = { tr ->
                            playerManager.playTrackList(listOf(tr), 0, "Song Search")
                            nowPlayingOpen = true
                        },
                        onDismiss = { songSearchOpen = false },
                    )
                }
            }
        }
    }
}

@Composable
private fun MiniPlayerBar(
    track: MusicTrack,
    isPlaying: Boolean,
    isBuffering: Boolean,
    accent: Color,
    compact: Boolean,
    hazeState: HazeState,
    liquidGlassStyle: HazeStyle,
    onOpen: () -> Unit,
    onTogglePlay: () -> Unit,
    onSkipNext: () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(if (compact) 56.dp else 62.dp)
            .clip(RoundedCornerShape(if (compact) 28.dp else 31.dp))
            .hazeEffect(state = hazeState, style = liquidGlassStyle)
            .background(
                Brush.verticalGradient(
                    0.0f to Color.White.copy(alpha = 0.11f),
                    0.35f to Color.Transparent,
                    1.0f to Color.White.copy(alpha = 0.04f),
                ),
            )
            .border(
                0.9.dp,
                Brush.verticalGradient(
                    listOf(
                        Color.White.copy(alpha = 0.28f),
                        Color.White.copy(alpha = 0.10f),
                    ),
                ),
                RoundedCornerShape(if (compact) 28.dp else 31.dp),
            )
            .clickable(onClick = onOpen)
            .padding(horizontal = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        HdCoverImage(
            url = track.thumbnailUrl,
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier
                .size(if (compact) 40.dp else 44.dp)
                .clip(if (compact) CircleShape else RoundedCornerShape(12.dp))
                .background(VibeColors.SurfaceElevated),
        )
        Spacer(Modifier.width(10.dp))
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = track.title,
                color = Color.White,
                fontSize = 14.sp,
                fontWeight = FontWeight.Bold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (!compact) {
                Text(
                    text = track.artist,
                    color = VibeColors.TextSecondary,
                    fontSize = 12.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        IconButton(onClick = onTogglePlay) {
            if (isBuffering) {
                CircularProgressIndicator(color = accent, strokeWidth = 2.dp, modifier = Modifier.size(20.dp))
            } else {
                Icon(
                    if (isPlaying) Icons.Rounded.Pause else Icons.Rounded.PlayArrow,
                    contentDescription = "Play/Pause",
                    tint = Color.White,
                    modifier = Modifier.size(26.dp),
                )
            }
        }
        if (!compact) {
            IconButton(onClick = onSkipNext) {
                Icon(
                    Icons.Rounded.FastForward,
                    contentDescription = "Next",
                    tint = Color.White,
                    modifier = Modifier.size(24.dp),
                )
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun HomeScreen(
    innerTube: InnerTubeClient,
    accent: Color,
    autoUpdate: Boolean,
    recentTracks: List<MusicTrack>,
    likedTracks: List<MusicTrack>,
    shelfInteractionCounts: Map<String, Int>,
    listState: LazyListState,
    onOpenSettings: () -> Unit,
    onOpenJam: () -> Unit,
    onShelfItemClick: (HomeShelf, ShelfItem, Int) -> Unit,
    onPlayTrack: (MusicTrack) -> Unit,
    onPlayMix: (DailyMixCard) -> Unit,
    onOpenMix: (DailyMixCard) -> Unit,
    onTrackMoreClick: (MusicTrack) -> Unit,
) {
    val context = LocalContext.current
    var shelves by remember { mutableStateOf<List<HomeShelf>>(emptyList()) }
    var continuation by remember { mutableStateOf<String?>(null) }
    var continuationCount by remember { mutableIntStateOf(0) }
    var loadingMore by remember { mutableStateOf(false) }
    var dailyMixes by remember { mutableStateOf<List<DailyMixCard>>(emptyList()) }
    var speedDialTracks by remember { mutableStateOf<List<MusicTrack>>(emptyList()) }
    var updateInfo by remember { mutableStateOf<AppUpdateInfo?>(null) }
    var loading by remember { mutableStateOf(true) }
    var refreshing by remember { mutableStateOf(false) }
    var refreshNonce by remember { mutableIntStateOf(0) }

    val collapsed by remember {
        derivedStateOf {
            listState.firstVisibleItemIndex > 0 || listState.firstVisibleItemScrollOffset > 36
        }
    }

    // Safe bounded pagination (fixes Requirement 4: never loops or sticks spinning at bottom!)
    val shouldLoadMore by remember {
        derivedStateOf {
            val total = listState.layoutInfo.totalItemsCount
            val lastVisible = listState.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0
            total > 4 && lastVisible >= total - 3 && !continuation.isNullOrBlank() && !loadingMore && continuationCount < 3
        }
    }
    LaunchedEffect(shouldLoadMore) {
        if (shouldLoadMore) {
            val tok = continuation ?: return@LaunchedEffect
            loadingMore = true
            val page = runCatching { innerTube.getHomeFeedPage(tok) }.getOrNull()
            if (page != null && page.shelves.isNotEmpty() && page.continuation != tok) {
                val existingTitles = shelves.map { it.title }.toSet()
                val newShelves = page.shelves.filterNot { it.title in existingTitles }
                shelves = shelves + newShelves
                continuation = if (newShelves.isEmpty()) null else page.continuation
                continuationCount++
            } else {
                continuation = null
            }
            loadingMore = false
        }
    }

    LaunchedEffect(refreshNonce) {
        if (refreshNonce == 0) loading = true else refreshing = true
        continuationCount = 0
        val page1 = runCatching { innerTube.getHomeFeedPage() }.getOrNull()
        val initialShelves = page1?.shelves.orEmpty().toMutableList()
        var nextCont = page1?.continuation
        if (!nextCont.isNullOrBlank() && initialShelves.size < 8) {
            val page2 = runCatching { innerTube.getHomeFeedPage(nextCont) }.getOrNull()
            if (page2 != null && page2.shelves.isNotEmpty() && page2.continuation != nextCont) {
                initialShelves.addAll(page2.shelves)
                nextCont = page2.continuation
            } else {
                nextCont = null
            }
        }
        val baseDistinct = initialShelves.distinctBy { it.title }
        shelves = baseDistinct
        continuation = nextCont
        loading = false
        refreshing = false

        // Build Speed Dial (9 quick-tap songs) + 6 Daily Mixes
        val trackPool = (recentTracks + likedTracks + baseDistinct.flatMap { s -> s.items.mapNotNull { it.track } })
            .distinctBy { it.videoId }
        speedDialTracks = trackPool.take(9)
        if (trackPool.isNotEmpty()) {
            val mixColors = listOf(0xFFFF6B4A, 0xFF9C7CFF, 0xFF2ED8C3, 0xFF4EA8FF, 0xFFFF4E78, 0xFFF7B93E)
            dailyMixes = (0 until 6).map { i ->
                val slice = trackPool.drop(i * 4).take(12).ifEmpty { trackPool.shuffled().take(10) }
                val artists = slice.map { it.artist }.distinct().take(3).joinToString(", ")
                DailyMixCard(
                    id = "daily_mix_${i + 1}",
                    title = "Daily Mix ${i + 1}",
                    subtitle = artists.ifEmpty { "Personalized mix" },
                    tracks = slice,
                    accentHex = mixColors[i % mixColors.size],
                )
            }
        }

        // Load signature YouTube Music shelves (Quick picks, Trending songs for you,
        // Forgotten favourites, Long listens, From the community, Covers and remixes, This year in music)
        val supplemental = runCatching {
            innerTube.getSupplementalHomeShelves(
                existingTitles = baseDistinct.map { it.title }.toSet(),
                recentTracks = recentTracks,
                likedTracks = likedTracks,
            )
        }.getOrDefault(emptyList())
        if (supplemental.isNotEmpty()) {
            shelves = (shelves + supplemental).distinctBy { it.title }
            if (speedDialTracks.size < 9) {
                speedDialTracks = (speedDialTracks + supplemental.flatMap { s -> s.items.mapNotNull { it.track } })
                    .distinctBy { it.videoId }
                    .take(9)
            }
        }

        if (autoUpdate && refreshNonce == 0) {
            updateInfo = ExternalTools.checkForUpdate(innerTube.okHttp)
        }
    }

    val greeting = remember {
        when (Calendar.getInstance().get(Calendar.HOUR_OF_DAY)) {
            in 5..11 -> "Good morning"
            in 12..16 -> "Good afternoon"
            in 17..20 -> "Good evening"
            else -> "Late night"
        }
    }

    Box(modifier = Modifier.fillMaxSize().background(VibeColors.Background)) {
        PullToRefreshBox(
            isRefreshing = refreshing,
            onRefresh = { refreshNonce++ },
            modifier = Modifier.fillMaxSize().statusBarsPadding(),
        ) {
            LazyColumn(
                state = listState,
                contentPadding = PaddingValues(top = 12.dp, bottom = 185.dp),
                verticalArrangement = Arrangement.spacedBy(22.dp),
                modifier = Modifier.fillMaxSize(),
            ) {
                // Home Brand + Greeting Header (`ss/nav 2.jpg`) + VibeJam + Settings
                item {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 20.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Image(
                                    painter = painterResource(R.drawable.vibenova_logo),
                                    contentDescription = "VibeNova",
                                    modifier = Modifier.size(22.dp).clip(RoundedCornerShape(6.dp)),
                                )
                                Spacer(Modifier.width(8.dp))
                                Text(
                                    text = "vibenova",
                                    color = VibeColors.TextSecondary,
                                    fontSize = 15.sp,
                                    fontWeight = FontWeight.Bold,
                                )
                            }
                            Spacer(Modifier.height(4.dp))
                            Text(
                                text = greeting,
                                color = Color.White,
                                fontSize = 29.sp,
                                fontWeight = FontWeight.ExtraBold,
                            )
                        }
                        FrostedCircleButton(size = 42.dp, onClick = onOpenJam) {
                            Icon(Icons.Rounded.Groups, contentDescription = "VibeJam", tint = accent, modifier = Modifier.size(21.dp))
                        }
                        Spacer(Modifier.width(8.dp))
                        FrostedCircleButton(size = 42.dp, onClick = onOpenSettings) {
                            Icon(Icons.Rounded.Person, contentDescription = "Settings", tint = Color.White, modifier = Modifier.size(21.dp))
                        }
                    }
                }

            // GitHub Release Update Banner
            updateInfo?.let { info ->
                item {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 20.dp)
                            .clip(RoundedCornerShape(22.dp))
                            .background(Brush.horizontalGradient(listOf(accent.copy(alpha = 0.28f), VibeColors.Surface)))
                            .border(1.dp, accent.copy(alpha = 0.45f), RoundedCornerShape(22.dp))
                            .padding(14.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Icon(Icons.Rounded.SystemUpdate, contentDescription = null, tint = accent)
                        Spacer(Modifier.width(12.dp))
                        Column(modifier = Modifier.weight(1f)) {
                            Text("Update v${info.latestVersion} ready", color = Color.White, fontWeight = FontWeight.Bold)
                            Text("New features & fixes available", color = VibeColors.TextSecondary, fontSize = 12.sp)
                        }
                        Button(
                            onClick = { ExternalTools.openUrl(context, info.releaseUrl) },
                            colors = ButtonDefaults.buttonColors(containerColor = accent, contentColor = Color.Black),
                        ) { Text("Update now", fontWeight = FontWeight.Bold) }
                    }
                }
            }

            // 6 Daily Mixes Hero Carousel (matching Flutter Home UI!)
            if (dailyMixes.isNotEmpty()) {
                item {
                    Column {
                        Text(
                            text = "Top picks for you",
                            color = Color.White,
                            fontSize = 20.sp,
                            fontWeight = FontWeight.Bold,
                            modifier = Modifier.padding(horizontal = 20.dp),
                        )
                        Spacer(Modifier.height(12.dp))
                        LazyRow(
                            contentPadding = PaddingValues(horizontal = 20.dp),
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            items(dailyMixes) { mix ->
                                val mixColor = Color(mix.accentHex)
                                val thumbs = mix.tracks.mapNotNull { it.highResThumbUrl }.distinct().take(4)
                                Column(
                                    modifier = Modifier
                                        .width(214.dp)
                                        .clip(RoundedCornerShape(22.dp))
                                        .background(VibeColors.SurfaceElevated)
                                        .clickable { onOpenMix(mix) },
                                ) {
                                    // Top 2x2 square cover collage matching `SS/daily mix.jpg` 1:1
                                    Box(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .height(196.dp)
                                            .background(VibeColors.SurfaceElevated),
                                    ) {
                                        if (thumbs.size >= 4) {
                                            Column(modifier = Modifier.fillMaxSize()) {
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
                                                contentDescription = mix.title,
                                                contentScale = ContentScale.Crop,
                                                modifier = Modifier.fillMaxSize(),
                                            )
                                        }
                                    }
                                    // Bottom rich tinted gradient footer matching `SS/daily mix.jpg`
                                    Column(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .background(
                                                Brush.verticalGradient(
                                                    listOf(
                                                        mixColor.copy(alpha = 0.42f),
                                                        Color(0xFF120C14),
                                                    ),
                                                ),
                                            )
                                            .padding(horizontal = 14.dp, vertical = 12.dp),
                                    ) {
                                        Text(
                                            text = "MADE FOR YOU",
                                            color = Color.White.copy(alpha = 0.72f),
                                            fontSize = 10.5.sp,
                                            fontWeight = FontWeight.Bold,
                                            letterSpacing = 0.8.sp,
                                        )
                                        Spacer(Modifier.height(2.dp))
                                        Text(
                                            text = mix.title,
                                            color = Color.White,
                                            fontSize = 19.sp,
                                            fontWeight = FontWeight.ExtraBold,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                        )
                                        Spacer(Modifier.height(3.dp))
                                        Text(
                                            text = mix.subtitle,
                                            color = Color.White.copy(alpha = 0.78f),
                                            fontSize = 12.sp,
                                            maxLines = 2,
                                            overflow = TextOverflow.Ellipsis,
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }

            if (loading) {
                item {
                    Box(Modifier.fillMaxWidth().padding(vertical = 48.dp), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(color = accent)
                    }
                }
            } else {
                // Auto-rank shelves below Daily Mixes based on user interaction count!
                val rankedShelves = shelves
                    .withIndex()
                    .sortedWith(
                        compareByDescending<IndexedValue<HomeShelf>> {
                            shelfInteractionCounts[it.value.title] ?: 0
                        }.thenBy { it.index },
                    )
                    .map { it.value }

                val speedDialInsertIdx = (rankedShelves.size / 2).coerceIn(1, 2).coerceAtMost(rankedShelves.size)

                rankedShelves.forEachIndexed { sIdx, shelf ->
                    // Insert Speed dial in the MIDDLE of Home below Daily Mixes!
                    if (sIdx == speedDialInsertIdx && speedDialTracks.size >= 3) {
                        item(key = "home_speed_dial") {
                            Column(modifier = Modifier.padding(horizontal = 20.dp)) {
                                Text(
                                    text = "SPEED DIAL",
                                    color = VibeColors.TextMuted,
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                    letterSpacing = 0.8.sp,
                                )
                                Text(
                                    text = "Speed dial",
                                    color = Color.White,
                                    fontSize = 20.sp,
                                    fontWeight = FontWeight.Bold,
                                )
                                Spacer(Modifier.height(10.dp))
                                val rows = speedDialTracks.take(9).chunked(3)
                                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                    for (rowTracks in rows) {
                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                                        ) {
                                            for (tr in rowTracks) {
                                                Box(
                                                    modifier = Modifier
                                                        .weight(1f)
                                                        .height(104.dp)
                                                        .clip(RoundedCornerShape(14.dp))
                                                        .background(VibeColors.SurfaceElevated)
                                                        .clickable { onPlayTrack(tr) },
                                                ) {
                                                    HdCoverImage(
                                                        url = tr.thumbnailUrl,
                                                        contentDescription = tr.title,
                                                        contentScale = ContentScale.Crop,
                                                        modifier = Modifier.fillMaxSize(),
                                                    )
                                                    Box(
                                                        modifier = Modifier
                                                            .fillMaxSize()
                                                            .background(
                                                                Brush.verticalGradient(
                                                                    listOf(Color.Transparent, Color.Black.copy(alpha = 0.82f)),
                                                                ),
                                                            ),
                                                    )
                                                    Text(
                                                        text = tr.title,
                                                        color = Color.White,
                                                        fontSize = 11.5.sp,
                                                        fontWeight = FontWeight.Bold,
                                                        maxLines = 2,
                                                        overflow = TextOverflow.Ellipsis,
                                                        modifier = Modifier
                                                            .align(Alignment.BottomStart)
                                                            .padding(8.dp),
                                                    )
                                                }
                                            }
                                            repeat(3 - rowTracks.size) { Spacer(Modifier.weight(1f)) }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    item(key = "shelf_${shelf.title}_$sIdx") {
                        Column {
                            Column(modifier = Modifier.padding(horizontal = 20.dp)) {
                                if (!shelf.strapline.isNullOrBlank()) {
                                    Text(
                                        text = shelf.strapline.uppercase(),
                                        color = VibeColors.TextMuted,
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold,
                                        letterSpacing = 0.8.sp,
                                    )
                                }
                                Text(
                                    text = shelf.title,
                                    color = Color.White,
                                    fontSize = 20.sp,
                                    fontWeight = FontWeight.Bold,
                                )
                            }
                            Spacer(Modifier.height(12.dp))
                            if (shelf.isTrackList) {
                                TrackColumnsShelf(
                                    items = shelf.items,
                                    onItemClick = { item, idx -> onShelfItemClick(shelf, item, idx) },
                                    onTrackMoreClick = onTrackMoreClick,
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
                }

                if (loadingMore) {
                    item {
                        Box(Modifier.fillMaxWidth().padding(vertical = 18.dp), contentAlignment = Alignment.Center) {
                            CircularProgressIndicator(color = accent, strokeWidth = 2.dp, modifier = Modifier.size(22.dp))
                        }
                    }
                }
            }
        }
        }

        // Floating Collapsing Header appears smoothly when user scrolls past the Home greeting!
        AnimatedVisibility(
            visible = collapsed,
            enter = fadeIn(tween(200)),
            exit = fadeOut(tween(160)),
        ) {
            CollapsingPageHeader(
                title = greeting,
                collapsed = true,
                trailing = {
                    FrostedCircleButton(size = 38.dp, onClick = onOpenSettings) {
                        Icon(Icons.Rounded.Person, contentDescription = "Settings", tint = Color.White, modifier = Modifier.size(19.dp))
                    }
                },
            )
        }
    }
}

@Composable
private fun SearchScreen(
    innerTube: InnerTubeClient,
    accent: Color,
    onItemClick: (List<ShelfItem>, ShelfItem) -> Unit,
) {
    var query by remember { mutableStateOf("") }
    var results by remember { mutableStateOf<List<ShelfItem>>(emptyList()) }
    var searching by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    fun runSearch() {
        val q = query.trim()
        if (q.isEmpty()) return
        scope.launch {
            searching = true
            results = runCatching { innerTube.searchAll(q) }.getOrDefault(emptyList())
            searching = false
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .statusBarsPadding()
            .padding(horizontal = 20.dp, vertical = 12.dp),
    ) {
        Text("Search", color = Color.White, fontSize = 28.sp, fontWeight = FontWeight.ExtraBold)
        Spacer(Modifier.height(12.dp))
        OutlinedTextField(
            value = query,
            onValueChange = { query = it },
            placeholder = { Text("Songs, artists, albums, playlists...", color = VibeColors.TextMuted) },
            singleLine = true,
            leadingIcon = { Icon(Icons.Rounded.Search, contentDescription = null, tint = VibeColors.TextSecondary) },
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
            keyboardActions = KeyboardActions(onSearch = { runSearch() }),
            shape = RoundedCornerShape(24.dp),
            colors = OutlinedTextFieldDefaults.colors(
                focusedContainerColor = VibeColors.Surface,
                unfocusedContainerColor = VibeColors.Surface,
                focusedBorderColor = accent,
                unfocusedBorderColor = VibeColors.GlassBorder,
                focusedTextColor = Color.White,
                unfocusedTextColor = Color.White,
            ),
            modifier = Modifier.fillMaxWidth(),
        )
        Spacer(Modifier.height(14.dp))

        if (searching) {
            Box(Modifier.fillMaxWidth().padding(top = 36.dp), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = accent)
            }
        } else {
            LazyColumn(
                contentPadding = PaddingValues(bottom = 185.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                items(results) { item ->
                    val isArtist = item.kind == ShelfItemKind.ARTIST
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .clickable { onItemClick(results, item) }
                            .padding(vertical = 6.dp, horizontal = 4.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        AsyncImage(
                            model = item.highResThumbUrl,
                            contentDescription = item.title,
                            contentScale = ContentScale.Crop,
                            modifier = Modifier
                                .size(52.dp)
                                .clip(if (isArtist) CircleShape else RoundedCornerShape(10.dp))
                                .background(VibeColors.SurfaceElevated),
                        )
                        Spacer(Modifier.width(12.dp))
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = item.title,
                                color = Color.White,
                                fontSize = 14.5.sp,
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
                    }
                }
            }
        }
    }
}
