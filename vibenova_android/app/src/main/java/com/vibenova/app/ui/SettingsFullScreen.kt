package com.vibenova.app.ui

import android.content.Intent
import android.net.Uri
import android.provider.Settings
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
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.PlaylistAdd
import androidx.compose.material.icons.rounded.Abc
import androidx.compose.material.icons.rounded.Album
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.BatteryChargingFull
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.ChevronLeft
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.ColorLens
import androidx.compose.material.icons.rounded.FormatQuote
import androidx.compose.material.icons.rounded.GraphicEq
import androidx.compose.material.icons.rounded.MotionPhotosOn
import androidx.compose.material.icons.rounded.OndemandVideo
import androidx.compose.material.icons.rounded.SignalCellularAlt
import androidx.compose.material.icons.rounded.SystemUpdate
import androidx.compose.material.icons.rounded.Translate
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material.icons.rounded.Wifi
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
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
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import com.vibenova.app.R
import com.vibenova.app.data.AccentSwatch
import com.vibenova.app.data.AppUpdateInfo
import com.vibenova.app.data.AudioQualityTier
import com.vibenova.app.data.CoverStyle
import com.vibenova.app.data.ExternalTools
import com.vibenova.app.data.InnerTubeClient
import com.vibenova.app.data.LibraryAndSettingsState
import com.vibenova.app.data.LiteModePref
import com.vibenova.app.data.LocalLibraryStore
import com.vibenova.app.data.LyricsLanguage
import com.vibenova.app.data.LyricsSourcePref
import com.vibenova.app.data.LyricsVisualStyle
import com.vibenova.app.data.MusicVideoMode
import kotlinx.coroutines.launch

private enum class SettingsPickerKind {
    WIFI_QUALITY,
    MOBILE_QUALITY,
    MUSIC_VIDEOS,
    LYRICS_SOURCE,
    LYRICS_STYLE,
    TRANSLATE_LANGUAGE,
    PRONOUNCE_LANGUAGE,
    COVER_STYLE,
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun FullSettingsOverlay(
    libState: LibraryAndSettingsState,
    libraryStore: LocalLibraryStore,
    innerTube: InnerTubeClient,
    onQualityChanged: (AudioQualityTier) -> Unit,
    onLyricsSourceChanged: () -> Unit,
    onOpenSoundFx: () -> Unit,
    onBack: () -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val accent = libState.accent.color
    val listState = rememberLazyListState()

    val isCollapsed by remember {
        derivedStateOf {
            listState.firstVisibleItemIndex > 0 || listState.firstVisibleItemScrollOffset > 36
        }
    }

    var activePicker by remember { mutableStateOf<SettingsPickerKind?>(null) }
    var showImportDialog by remember { mutableStateOf(false) }
    var importInput by remember { mutableStateOf("") }
    var checkingUpdate by remember { mutableStateOf(false) }
    var updateInfo by remember { mutableStateOf<AppUpdateInfo?>(null) }
    var updateMsg by remember { mutableStateOf<String?>(null) }

    if (showImportDialog) {
        AlertDialog(
            onDismissRequest = { showImportDialog = false },
            containerColor = VibeColors.Surface,
            title = { Text("Add a playlist from a link", color = Color.White) },
            text = {
                OutlinedTextField(
                    value = importInput,
                    onValueChange = { importInput = it },
                    placeholder = { Text("https://music.youtube.com/playlist?list=...") },
                    singleLine = true,
                )
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        val url = importInput.trim()
                        val listId = Regex("[?&]list=([a-zA-Z0-9_-]+)").find(url)?.groupValues?.getOrNull(1)
                        importInput = ""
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
            contentPadding = PaddingValues(start = 20.dp, end = 20.dp, top = 12.dp, bottom = 56.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
            modifier = Modifier.fillMaxSize().statusBarsPadding(),
        ) {
            // Top Back Circle ABOVE Big Bold "Settings" Headline matching `ss/Settings.jpg`!
            item {
                Column(modifier = Modifier.padding(bottom = 6.dp)) {
                    FrostedCircleButton(size = 42.dp, onClick = onBack) {
                        Icon(Icons.Rounded.ChevronLeft, contentDescription = "Back", tint = Color.White)
                    }
                    Spacer(Modifier.height(14.dp))
                    Text(
                        text = "Settings",
                        color = Color.White,
                        fontSize = 32.sp,
                        fontWeight = FontWeight.ExtraBold,
                    )
                }
            }
            // 1. YOUTUBE MUSIC (`ss/Settings.jpg`)
            item { SettingsSectionHeader("YOUTUBE MUSIC") }
            item {
                SettingsCard {
                    SettingsNavTile(
                        icon = Icons.AutoMirrored.Rounded.PlaylistAdd,
                        iconColor = Color(0xFFFF3366),
                        title = "Add a playlist from a link",
                        subtitle = "Paste a YouTube Music playlist URL",
                        onClick = { importInput = ""; showImportDialog = true },
                    )
                    SettingsIndentedDivider()
                    SettingsNavTile(
                        icon = Icons.AutoMirrored.Rounded.PlaylistAdd,
                        iconColor = Color(0xFF33B5E5),
                        title = "Import from Spotify",
                        subtitle = "Bring in a public playlist link",
                        onClick = { importInput = ""; showImportDialog = true },
                    )
                }
            }

            // 2. PERFORMANCE (`ss/Settings.jpg`: clean single Switch row!)
            item { SettingsSectionHeader("PERFORMANCE") }
            item {
                SettingsCard {
                    SettingsSwitchTile(
                        icon = Icons.Rounded.Bolt,
                        iconColor = Color(0xFFF59E0B),
                        title = "Lite mode",
                        subtitle = "For phones that lag. Plain backgrounds",
                        checked = libState.effectiveLiteMode,
                        accent = accent,
                        onCheckedChange = { on ->
                            libraryStore.setLiteModePref(if (on) LiteModePref.ON else LiteModePref.OFF)
                        },
                    )
                }
            }

            // 3. PLAYBACK (`ss/Settings.jpg`)
            item { SettingsSectionHeader("PLAYBACK") }
            item {
                SettingsCard {
                    SettingsNavTile(
                        icon = Icons.Rounded.Wifi,
                        iconColor = Color(0xFF3B82F6),
                        title = "On Wi-Fi",
                        subtitle = "${libState.wifiQuality.label} · Best available stream",
                        onClick = { activePicker = SettingsPickerKind.WIFI_QUALITY },
                    )
                    SettingsIndentedDivider()
                    SettingsNavTile(
                        icon = Icons.Rounded.SignalCellularAlt,
                        iconColor = Color(0xFF14B8A6),
                        title = "On mobile data",
                        subtitle = "${libState.mobileQuality.label} · Data-aware quality",
                        onClick = { activePicker = SettingsPickerKind.MOBILE_QUALITY },
                    )
                    SettingsIndentedDivider()
                    SettingsNavTile(
                        icon = Icons.Rounded.OndemandVideo,
                        iconColor = Color(0xFFEC4899),
                        title = "Music videos",
                        subtitle = "Official video in Now Playing · ${libState.musicVideoMode.label}",
                        onClick = { activePicker = SettingsPickerKind.MUSIC_VIDEOS },
                    )
                    SettingsIndentedDivider()
                    SettingsNavTile(
                        icon = Icons.Rounded.Tune,
                        iconColor = accent,
                        title = "Sound effects",
                        subtitle = "8D Spatial, Tune (7 sliders), Bass boost & Equalizer",
                        onClick = onOpenSoundFx,
                    )
                }
            }

            // 4. LYRICS & NOW PLAYING
            item { SettingsSectionHeader("LYRICS & NOW PLAYING") }
            item {
                SettingsCard {
                    SettingsNavTile(
                        icon = Icons.Rounded.FormatQuote,
                        iconColor = Color(0xFF8B5CF6),
                        title = "Lyrics source",
                        subtitle = libState.lyricsSource.label,
                        onClick = { activePicker = SettingsPickerKind.LYRICS_SOURCE },
                    )
                    SettingsIndentedDivider()
                    SettingsNavTile(
                        icon = Icons.Rounded.AutoAwesome,
                        iconColor = Color(0xFFF97316),
                        title = "Lyrics style",
                        subtitle = "${libState.lyricsStyle.label} · ${libState.lyricsStyle.subtitle}",
                        onClick = { activePicker = SettingsPickerKind.LYRICS_STYLE },
                    )
                    SettingsIndentedDivider()
                    SettingsNavTile(
                        icon = Icons.Rounded.Translate,
                        iconColor = Color(0xFF3B82F6),
                        title = "Translate",
                        subtitle = if (libState.translateLyrics && libState.translateLanguage != LyricsLanguage.OFF) {
                            "${libState.translateLanguage.label} · Translation under each line"
                        } else {
                            "Off · A translation under each line"
                        },
                        onClick = { activePicker = SettingsPickerKind.TRANSLATE_LANGUAGE },
                    )
                    SettingsIndentedDivider()
                    SettingsNavTile(
                        icon = Icons.Rounded.GraphicEq,
                        iconColor = Color(0xFF9C7CFF),
                        title = "Pronunciation (Sing-along)",
                        subtitle = if (libState.pronounceLyrics && libState.pronounceLanguage != LyricsLanguage.OFF) {
                            "Pronounce in ${libState.pronounceLanguage.label}"
                        } else {
                            "Off · Read foreign lyrics phonetically in your language"
                        },
                        onClick = { activePicker = SettingsPickerKind.PRONOUNCE_LANGUAGE },
                    )
                    SettingsIndentedDivider()
                    SettingsSwitchTile(
                        icon = Icons.Rounded.Abc,
                        iconColor = Color(0xFF06B6D4),
                        title = "Romanise",
                        subtitle = "Lines in other scripts also in Latin letters, to sing along",
                        checked = libState.romaniseLyrics,
                        accent = accent,
                        onCheckedChange = { libraryStore.setRomaniseLyrics(it) },
                    )
                    SettingsIndentedDivider()
                    SettingsNavTile(
                        icon = Icons.Rounded.Album,
                        iconColor = Color(0xFF64748B),
                        title = "Cover style",
                        subtitle = "${libState.coverStyle.label} · ${libState.coverStyle.subtitle}",
                        onClick = { activePicker = SettingsPickerKind.COVER_STYLE },
                    )
                    SettingsIndentedDivider()
                    SettingsSwitchTile(
                        icon = Icons.Rounded.GraphicEq,
                        iconColor = accent,
                        title = "Cover moves with the bass",
                        subtitle = "Speaker-cone vibration synced to the beat",
                        checked = libState.coverMovesWithBass,
                        accent = accent,
                        onCheckedChange = { libraryStore.setCoverMovesWithBass(it) },
                    )
                    SettingsIndentedDivider()
                    SettingsSwitchTile(
                        icon = Icons.Rounded.MotionPhotosOn,
                        iconColor = Color(0xFF8B5CF6),
                        title = "Moving covers",
                        subtitle = "Albums with looping animated covers play in Now Playing & Home",
                        checked = libState.movingCovers,
                        accent = accent,
                        onCheckedChange = { libraryStore.setMovingCovers(it) },
                    )
                    SettingsIndentedDivider()
                    SettingsSwitchTile(
                        icon = Icons.Rounded.ColorLens,
                        iconColor = Color(0xFFF59E0B),
                        title = "Colours from the cover",
                        subtitle = "Now Playing takes its colours from each song's artwork",
                        checked = libState.colorsFromCover,
                        accent = accent,
                        onCheckedChange = { libraryStore.setColorsFromCover(it) },
                    )
                }
            }

            // 5. APPEARANCE (7 Accent Swatches)
            item { SettingsSectionHeader("Appearance") }
            item {
                SettingsCard {
                    Column(modifier = Modifier.padding(16.dp)) {
                        Text("Accent colour", color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 15.5.sp)
                        Spacer(Modifier.height(12.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            for (swatch in AccentSwatch.entries) {
                                Box(
                                    modifier = Modifier
                                        .size(36.dp)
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
            }

            // 6. ANDROID BACKGROUND PLAYBACK
            item { SettingsSectionHeader("Background Playback") }
            item {
                SettingsCard {
                    SettingsNavTile(
                        icon = Icons.Rounded.BatteryChargingFull,
                        iconColor = Color(0xFF8CD943),
                        title = "Unrestricted background battery",
                        subtitle = "Exclude VibeNova from battery optimisation so music never stops",
                        onClick = {
                            runCatching {
                                val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                                    data = Uri.parse("package:${context.packageName}")
                                }
                                context.startActivity(intent)
                            }
                        },
                    )
                }
            }

            // 7. UPDATES
            item { SettingsSectionHeader("Updates") }
            item {
                SettingsCard {
                    Column(modifier = Modifier.padding(16.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            SettingsIconPill(Icons.Rounded.SystemUpdate, accent)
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
                        Spacer(Modifier.height(10.dp))
                        HorizontalDivider(color = VibeColors.GlassBorder)
                        Spacer(Modifier.height(8.dp))
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text("Update automatically", color = Color.White, modifier = Modifier.weight(1f))
                            Switch(
                                checked = libState.autoUpdate,
                                onCheckedChange = { libraryStore.setAutoUpdate(it) },
                                colors = SwitchDefaults.colors(checkedThumbColor = Color.White, checkedTrackColor = accent),
                            )
                        }
                    }
                }
            }

            // 8. ABOUT (`ss/about.jpg` — ONLY Version kept!)
            item { SettingsSectionHeader("About") }
            item {
                SettingsCard {
                    Column(modifier = Modifier.padding(18.dp)) {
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
                                modifier = Modifier.size(46.dp).clip(CircleShape).background(VibeColors.SurfaceElevated),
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
            }
        }

        // Floating Collapsing Header appears smoothly when user scrolls past the big Settings title!
        if (isCollapsed) {
            CollapsingPageHeader(
                title = "Settings",
                collapsed = true,
                leading = {
                    FrostedCircleButton(size = 38.dp, onClick = onBack) {
                        Icon(Icons.Rounded.ChevronLeft, contentDescription = "Back", tint = Color.White)
                    }
                },
            )
        }
    }

    // Translucent Glassmorphic Picker Sheet for all Settings options
    activePicker?.let { kind ->
        ModalBottomSheet(
            onDismissRequest = { activePicker = null },
            containerColor = Color.Transparent,
            dragHandle = null,
        ) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 10.dp, vertical = 8.dp)
                    .clip(RoundedCornerShape(28.dp))
                    .background(
                        Brush.verticalGradient(
                            listOf(Color(0xD92A2A36), Color(0xE614141C)),
                        ),
                    )
                    .border(1.dp, Color.White.copy(alpha = 0.22f), RoundedCornerShape(28.dp))
                    .navigationBarsPadding()
                    .padding(20.dp),
            ) {
                Column(modifier = Modifier.fillMaxWidth()) {
                    val title = when (kind) {
                        SettingsPickerKind.WIFI_QUALITY -> "On Wi-Fi"
                        SettingsPickerKind.MOBILE_QUALITY -> "On mobile data"
                        SettingsPickerKind.MUSIC_VIDEOS -> "Music videos"
                        SettingsPickerKind.LYRICS_SOURCE -> "Lyrics source"
                        SettingsPickerKind.LYRICS_STYLE -> "Lyrics style"
                        SettingsPickerKind.TRANSLATE_LANGUAGE -> "Translate"
                        SettingsPickerKind.PRONOUNCE_LANGUAGE -> "Pronounce in"
                        SettingsPickerKind.COVER_STYLE -> "Cover style"
                    }
                    Text(title, color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.Bold)
                    Spacer(Modifier.height(12.dp))

                    when (kind) {
                        SettingsPickerKind.WIFI_QUALITY -> {
                            for (tier in AudioQualityTier.entries) {
                                GlassPickerRow(tier.label, tier == libState.wifiQuality, accent) {
                                    libraryStore.setWifiQuality(tier)
                                    onQualityChanged(tier)
                                    activePicker = null
                                }
                            }
                        }
                        SettingsPickerKind.MOBILE_QUALITY -> {
                            for (tier in AudioQualityTier.entries) {
                                GlassPickerRow(tier.label, tier == libState.mobileQuality, accent) {
                                    libraryStore.setMobileQuality(tier)
                                    onQualityChanged(tier)
                                    activePicker = null
                                }
                            }
                        }
                        SettingsPickerKind.MUSIC_VIDEOS -> {
                            for (mode in MusicVideoMode.entries) {
                                GlassPickerRow(mode.label, mode == libState.musicVideoMode, accent) {
                                    libraryStore.setMusicVideoMode(mode)
                                    activePicker = null
                                }
                            }
                        }
                        SettingsPickerKind.LYRICS_SOURCE -> {
                            for (src in LyricsSourcePref.entries) {
                                GlassPickerRow(src.label, src == libState.lyricsSource, accent) {
                                    libraryStore.setLyricsSource(src)
                                    onLyricsSourceChanged()
                                    activePicker = null
                                }
                            }
                        }
                        SettingsPickerKind.LYRICS_STYLE -> {
                            for (st in LyricsVisualStyle.entries) {
                                GlassPickerRow("${st.label} · ${st.subtitle}", st == libState.lyricsStyle, accent) {
                                    libraryStore.setLyricsStyle(st)
                                    activePicker = null
                                }
                            }
                        }
                        SettingsPickerKind.TRANSLATE_LANGUAGE -> {
                            LazyColumn(modifier = Modifier.fillMaxWidth().height(420.dp)) {
                                items(LyricsLanguage.entries.size) { idx ->
                                    val lang = LyricsLanguage.entries[idx]
                                    val isSel = if (lang == LyricsLanguage.OFF) {
                                        !libState.translateLyrics || libState.translateLanguage == LyricsLanguage.OFF
                                    } else {
                                        libState.translateLyrics && libState.translateLanguage == lang
                                    }
                                    GlassPickerRow(lang.label, isSel, accent) {
                                        libraryStore.setTranslateLanguage(lang)
                                        activePicker = null
                                    }
                                }
                            }
                        }
                        SettingsPickerKind.PRONOUNCE_LANGUAGE -> {
                            LazyColumn(modifier = Modifier.fillMaxWidth().height(420.dp)) {
                                items(LyricsLanguage.entries.size) { idx ->
                                    val lang = LyricsLanguage.entries[idx]
                                    val isSel = if (lang == LyricsLanguage.OFF) {
                                        !libState.pronounceLyrics || libState.pronounceLanguage == LyricsLanguage.OFF
                                    } else {
                                        libState.pronounceLyrics && libState.pronounceLanguage == lang
                                    }
                                    GlassPickerRow(lang.label, isSel, accent) {
                                        libraryStore.setPronounceLanguage(lang)
                                        activePicker = null
                                    }
                                }
                            }
                        }
                        SettingsPickerKind.COVER_STYLE -> {
                            for (cs in CoverStyle.entries) {
                                GlassPickerRow("${cs.label} · ${cs.subtitle}", cs == libState.coverStyle, accent) {
                                    libraryStore.setCoverStyle(cs)
                                    activePicker = null
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun SettingsSectionHeader(title: String) {
    Text(
        text = title.uppercase(),
        color = VibeColors.TextMuted,
        fontSize = 11.5.sp,
        fontWeight = FontWeight.Bold,
        letterSpacing = 0.8.sp,
        modifier = Modifier.padding(start = 6.dp, top = 6.dp),
    )
}

@Composable
private fun SettingsCard(content: @Composable () -> Unit) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(22.dp))
            .background(Color(0xFF141416)),
    ) {
        content()
    }
}

@Composable
private fun SettingsIndentedDivider() {
    HorizontalDivider(
        color = Color.White.copy(alpha = 0.06f),
        modifier = Modifier.padding(start = 68.dp),
    )
}

/**
 * Solid vibrant rounded-square icon badge with crisp white icon matching
 * `ss/Settings.jpg` pixel-for-pixel!
 */
@Composable
private fun SettingsIconPill(icon: ImageVector, color: Color) {
    Box(
        modifier = Modifier
            .size(38.dp)
            .clip(RoundedCornerShape(10.dp))
            .background(color),
        contentAlignment = Alignment.Center,
    ) {
        Icon(icon, contentDescription = null, tint = Color.White, modifier = Modifier.size(21.dp))
    }
}

@Composable
private fun SettingsNavTile(
    icon: ImageVector,
    iconColor: Color,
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
        SettingsIconPill(icon, iconColor)
        Spacer(Modifier.width(14.dp))
        Column(modifier = Modifier.weight(1f)) {
            Text(title, color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 15.sp)
            Text(subtitle, color = VibeColors.TextSecondary, fontSize = 12.sp)
        }
        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = VibeColors.TextMuted)
    }
}

@Composable
private fun SettingsSwitchTile(
    icon: ImageVector,
    iconColor: Color,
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
            .padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        SettingsIconPill(icon, iconColor)
        Spacer(Modifier.width(14.dp))
        Column(modifier = Modifier.weight(1f)) {
            Text(title, color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 15.sp)
            Text(subtitle, color = VibeColors.TextSecondary, fontSize = 12.sp)
        }
        Spacer(Modifier.width(8.dp))
        Switch(
            checked = checked,
            onCheckedChange = onCheckedChange,
            colors = SwitchDefaults.colors(checkedThumbColor = Color.White, checkedTrackColor = accent),
        )
    }
}

@Composable
private fun GlassPickerRow(
    label: String,
    selected: Boolean,
    accent: Color,
    onClick: () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .clickable(onClick = onClick)
            .padding(vertical = 13.dp, horizontal = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = label,
            color = Color.White,
            fontSize = 15.sp,
            fontWeight = if (selected) FontWeight.Bold else FontWeight.Normal,
            modifier = Modifier.weight(1f),
        )
        if (selected) {
            Icon(Icons.Rounded.Check, contentDescription = null, tint = accent)
        }
    }
}
