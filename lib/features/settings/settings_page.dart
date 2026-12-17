import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/collapsing_header.dart';
import '../../app/glass_widgets.dart';
import '../../app/theme.dart';
import '../../core/providers/player_providers.dart';
import '../../core/settings/app_settings.dart';
import '../../services/downloads/external_downloader_service.dart';
import '../../services/import/playlist_importer_service.dart';
import '../../services/lyrics/lyrics_models.dart';
import '../../services/stream/stream_source.dart';
import '../../services/update/github_update_service.dart';
import '../sound_fx/sound_effects_sheet.dart';

/// Clean, organized Settings screen for both Mobile & Desktop (centered max-width
/// layout on Desktop), matching `ss/Screenshot_20261211_203903_hidara.jpg` &
/// `ss/about.jpg`.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  static const String _appVersion = '1.0.0';
  static const String _githubAvatarUrl = 'https://github.com/TharushaAkash.png';

  bool? _notificationsGranted;
  bool? _batteryIgnored;
  bool _checkingUpdate = false;
  AppUpdateInfo? _latestUpdate;
  String? _updateStatusMsg;

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) {
      _refreshAndroidPermissions();
    }
  }

  Future<void> _refreshAndroidPermissions() async {
    final svc = ref.read(androidPlatformServiceProvider);
    final notif = await svc.isNotificationPermissionGranted();
    final batt = await svc.isBatteryOptimizationIgnored();
    if (mounted) {
      setState(() {
        _notificationsGranted = notif;
        _batteryIgnored = batt;
      });
    }
  }

  Future<void> _checkForUpdates() async {
    if (_checkingUpdate) return;
    setState(() {
      _checkingUpdate = true;
      _updateStatusMsg = null;
    });
    final info = await GitHubUpdateService(
      currentVersion: _appVersion,
    ).checkForUpdate();
    if (!mounted) return;
    setState(() {
      _checkingUpdate = false;
      _latestUpdate = info;
      _updateStatusMsg = info != null
          ? 'Update ${info.latestVersion} is available!'
          : 'You are on the latest version (v$_appVersion).';
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final notifier = ref.read(appSettingsProvider.notifier);
    final accent = settings.accent.color;
    final liteMode = settings.effectiveLiteMode;
    final isDesktop = MediaQuery.sizeOf(context).width >= kDesktopBreakpoint;

    return Scaffold(
      backgroundColor: VibeColors.background,
      body: Container(
        decoration: isDesktop
            ? BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.0, -0.85),
                  radius: 1.15,
                  colors: [
                    accent.withValues(alpha: 0.14),
                    VibeColors.background,
                  ],
                ),
              )
            : null,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isDesktop ? 860 : double.infinity,
              ),
              child: CustomScrollView(
              slivers: [
                VibeNovaCollapsingHeader(
                  title: 'Settings',
                  liteMode: liteMode,
                  leading: GlassCircleButton(
                    icon: Icons.chevron_left_rounded,
                    iconSize: 28,
                    size: 40,
                    liteMode: liteMode,
                    onTap: () => context.pop(),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    8,
                    20,
                    isDesktop ? 48 : 48,
                  ),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([

                // 1. PLAYLISTS & IMPORT
                const OledSectionLabel('YouTube Music & Playlists'),
                OledSectionCard(
                  children: [
                    ListTile(
                      leading: const SettingsIconBadge(
                        icon: Icons.playlist_add_rounded,
                        color: Color(0xFFFF4E78),
                      ),
                      title: const Text('Add a playlist from a link'),
                      subtitle: const Text(
                        'Paste a YouTube Music or public Spotify playlist URL',
                        style: TextStyle(
                          color: VibeColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right_rounded,
                        color: VibeColors.textMuted,
                      ),
                      onTap: _showImportPlaylistDialog,
                    ),
                  ],
                ),

                // 2. PERFORMANCE (Lite Mode)
                const OledSectionLabel('Performance'),
                OledSectionCard(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const SettingsIconBadge(
                                icon: Icons.bolt_rounded,
                                color: Color(0xFFF7B93E),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Lite mode',
                                      style: TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      settings.autoLiteDetected &&
                                              settings.liteModePref ==
                                                  LiteModePreference.auto
                                          ? 'Auto-enabled (${settings.autoLiteReason ?? "low-end device"}). Plain backgrounds.'
                                          : 'For phones that lag. Disables glass blur, lyrics blur & bass cover animation.',
                                      style: const TextStyle(
                                        color: VibeColors.textSecondary,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<LiteModePreference>(
                              segments: const [
                                ButtonSegment(
                                  value: LiteModePreference.auto,
                                  label: Text('Auto'),
                                ),
                                ButtonSegment(
                                  value: LiteModePreference.off,
                                  label: Text('Off'),
                                ),
                                ButtonSegment(
                                  value: LiteModePreference.on,
                                  label: Text('On'),
                                ),
                              ],
                              selected: {settings.liteModePref},
                              onSelectionChanged: (s) =>
                                  notifier.setLiteModePreference(s.first),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                // 3. PLAYBACK & AUDIO QUALITY
                const OledSectionLabel('Playback & Audio'),
                OledSectionCard(
                  children: [
                    _qualityTile(
                      context: context,
                      icon: Icons.wifi_rounded,
                      iconColor: const Color(0xFF4EA8FF),
                      title: 'On Wi-Fi',
                      current: settings.wifiQuality,
                      onSelected: (tier) {
                        notifier.setWifiQuality(tier);
                        ref.read(playerCoreProvider)?.clearStreamCache();
                      },
                    ),
                    const Divider(),
                    _qualityTile(
                      context: context,
                      icon: Icons.signal_cellular_alt_rounded,
                      iconColor: const Color(0xFF2ED8C3),
                      title: 'On mobile data',
                      current: settings.mobileQuality,
                      onSelected: (tier) {
                        notifier.setMobileQuality(tier);
                        ref.read(playerCoreProvider)?.clearStreamCache();
                      },
                    ),
                    const Divider(),
                    ListTile(
                      leading: const SettingsIconBadge(
                        icon: Icons.ondemand_video_rounded,
                        color: Color(0xFFFF4E78),
                      ),
                      title: const Text('Music videos'),
                      subtitle: const Text(
                        'Official video in Now Playing, in step with the song. Falls back to cover if unavailable.',
                        style: TextStyle(
                          color: VibeColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            settings.musicVideoMode.label,
                            style: const TextStyle(
                              color: VibeColors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: VibeColors.textMuted,
                          ),
                        ],
                      ),
                      onTap: () => _showGlassOptionPicker<MusicVideoMode>(
                        context: context,
                        title: 'Music videos',
                        values: MusicVideoMode.values,
                        current: settings.musicVideoMode,
                        labelOf: (m) => m.label,
                        onSelected: notifier.setMusicVideoMode,
                      ),
                    ),
                    const Divider(),
                    ListTile(
                      leading: SettingsIconBadge(
                        icon: Icons.tune_rounded,
                        color: accent,
                      ),
                      title: const Text('Sound effects & Equalizer'),
                      subtitle: const Text(
                        '8D Spatial, Tune (Speed/Pitch), 10-band EQ & Presets',
                        style: TextStyle(
                          color: VibeColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right_rounded,
                        color: VibeColors.textMuted,
                      ),
                      onTap: () => showSoundEffectsSheet(context),
                    ),
                  ],
                ),

                // 4. LYRICS AND LOOK
                const OledSectionLabel('Lyrics & Now Playing'),
                OledSectionCard(
                  children: [
                    ListTile(
                      key: const Key('lyrics_source_tile'),
                      leading: const SettingsIconBadge(
                        icon: Icons.format_quote_rounded,
                        color: Color(0xFF9C7CFF),
                      ),
                      title: const Text('Lyrics source'),
                      subtitle: Text(
                        settings.lyricsSource.label,
                        style: const TextStyle(
                          color: VibeColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right_rounded,
                        color: VibeColors.textMuted,
                      ),
                      onTap: () => _showLyricsSourcePicker(
                        context,
                        settings.lyricsSource,
                        notifier.setLyricsSource,
                      ),
                    ),
                    const Divider(),
                    ListTile(
                      leading: const SettingsIconBadge(
                        icon: Icons.auto_awesome_rounded,
                        color: Color(0xFFF26E35),
                      ),
                      title: const Text('Lyrics style'),
                      subtitle: Text(
                        settings.lyricsStyle == LyricsVisualStyle.blurFocus
                            ? 'Blur focus (default) â€¢ Fluid scrolling blur'
                            : 'Glow bar â€¢ Accent indicator bar',
                        style: const TextStyle(
                          color: VibeColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            settings.lyricsStyle.label,
                            style: const TextStyle(
                              color: VibeColors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: VibeColors.textMuted,
                          ),
                        ],
                      ),
                      onTap: () => _showGlassOptionPicker<LyricsVisualStyle>(
                        context: context,
                        title: 'Lyrics style',
                        values: LyricsVisualStyle.values,
                        current: settings.lyricsStyle,
                        labelOf: (s) => s.label,
                        onSelected: notifier.setLyricsStyle,
                      ),
                    ),
                    const Divider(),
                    ListTile(
                      leading: const SettingsIconBadge(
                        icon: Icons.translate_rounded,
                        color: Color(0xFF4EA8FF),
                      ),
                      title: const Text('Translate'),
                      subtitle: Text(
                        settings.translateLyrics &&
                                settings.translateLanguage != LyricsLanguage.off
                            ? '${settings.translateLanguage.label} • Translation under each line'
                            : 'Off • Translation under each line',
                        style: const TextStyle(
                          color: VibeColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right_rounded,
                        color: VibeColors.textMuted,
                      ),
                      onTap: () => _showGlassOptionPicker<LyricsLanguage>(
                        context: context,
                        title: 'Translate',
                        values: LyricsLanguage.values,
                        current: settings.translateLyrics
                            ? settings.translateLanguage
                            : LyricsLanguage.off,
                        labelOf: (l) => l.label,
                        onSelected: notifier.setTranslateLanguage,
                      ),
                    ),
                    const Divider(),
                    ListTile(
                      leading: const SettingsIconBadge(
                        icon: Icons.record_voice_over_rounded,
                        color: Color(0xFF8B5CF6),
                      ),
                      title: const Text('Pronunciation (Sing-along)'),
                      subtitle: Text(
                        settings.pronounceLyrics &&
                                settings.pronounceLanguage != LyricsLanguage.off
                            ? 'Pronounce in ${settings.pronounceLanguage.label}'
                            : 'Off • Read foreign lyrics phonetically in your language',
                        style: const TextStyle(
                          color: VibeColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right_rounded,
                        color: VibeColors.textMuted,
                      ),
                      onTap: () => _showGlassOptionPicker<LyricsLanguage>(
                        context: context,
                        title: 'Pronounce in',
                        values: LyricsLanguage.values,
                        current: settings.pronounceLyrics
                            ? settings.pronounceLanguage
                            : LyricsLanguage.off,
                        labelOf: (l) => l.label,
                        onSelected: notifier.setPronounceLanguage,
                      ),
                    ),
                    const Divider(),
                    SwitchListTile(
                      secondary: const SettingsIconBadge(
                        icon: Icons.abc_rounded,
                        color: Color(0xFF2ED8C3),
                      ),
                      title: const Text('Romanise'),
                      subtitle: const Text(
                        'Show Latin script (Sinhala, Hindi, Korean, Japanese) to sing along',
                        style: TextStyle(
                          color: VibeColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      value: settings.romaniseLyrics,
                      onChanged: notifier.setRomaniseLyrics,
                    ),
                    const Divider(),
                    ListTile(
                      leading: const SettingsIconBadge(
                        icon: Icons.album_rounded,
                        color: Color(0xFF6B7280),
                      ),
                      title: const Text('Cover style'),
                      subtitle: Text(
                        switch (settings.coverStyle) {
                          CoverStyle.full => 'Full bleed + bass beat vibration',
                          CoverStyle.card => 'Framed card + bass beat vibration',
                          CoverStyle.vinyl =>
                            'Spinning vinyl + bass beat vibration',
                        },
                        style: const TextStyle(
                          color: VibeColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            settings.coverStyle.label,
                            style: const TextStyle(
                              color: VibeColors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: VibeColors.textMuted,
                          ),
                        ],
                      ),
                      onTap: () => _showGlassOptionPicker<CoverStyle>(
                        context: context,
                        title: 'Cover style',
                        values: CoverStyle.values,
                        current: settings.coverStyle,
                        labelOf: (c) => c.label,
                        onSelected: notifier.setCoverStyle,
                      ),
                    ),
                    const Divider(),
                    SwitchListTile(
                      secondary: const SettingsIconBadge(
                        icon: Icons.graphic_eq_rounded,
                        color: Color(0xFFF59E0B),
                      ),
                      title: const Text('Cover moves with the bass'),
                      subtitle: const Text(
                        'Speaker-cone vibration reacting to live low-end bass',
                        style: TextStyle(
                          color: VibeColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      value: settings.coverMovesWithBass,
                      onChanged: notifier.setCoverMovesWithBass,
                    ),
                    const Divider(),
                    SwitchListTile(
                      secondary: const SettingsIconBadge(
                        icon: Icons.motion_photos_on_rounded,
                        color: Color(0xFFB084FF),
                      ),
                      title: const Text('Moving covers'),
                      subtitle: const Text(
                        'Albums with a looping animated cover play it in Now Playing, on their page and on Home. Uses a little more data.',
                        style: TextStyle(
                          color: VibeColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      value: settings.movingCovers,
                      onChanged: notifier.setMovingCovers,
                    ),
                    const Divider(),
                    SwitchListTile(
                      secondary: const SettingsIconBadge(
                        icon: Icons.palette_rounded,
                        color: Color(0xFFFF4E78),
                      ),
                      title: const Text('Colours from the cover'),
                      subtitle: const Text(
                        'Now Playing takes its colours from each song\'s artwork.',
                        style: TextStyle(
                          color: VibeColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      value: settings.colorsFromCover,
                      onChanged: notifier.setColorsFromCover,
                    ),
                  ],
                ),

                // 5. APPEARANCE (Accent Colour Palette cleanly organized)
                const OledSectionLabel('Appearance'),
                OledSectionCard(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Accent colour',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'The tint on buttons, active tabs and highlights.',
                            style: TextStyle(
                              color: VibeColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              for (final swatch in VibeAccentColor.values)
                                GestureDetector(
                                  key: Key('accent_swatch_${swatch.name}'),
                                  onTap: () => notifier.setAccent(swatch),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 160),
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: swatch.color,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: settings.accent == swatch
                                            ? Colors.white
                                            : Colors.transparent,
                                        width: 2.5,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                // ANDROID BACKGROUND PLAYBACK PERMISSIONS
                if (Platform.isAndroid) ...[
                  const OledSectionLabel('Android Background Play'),
                  OledSectionCard(
                    children: [
                      ListTile(
                        leading: const SettingsIconBadge(
                          icon: Icons.notifications_active_rounded,
                          color: Color(0xFFFF4E78),
                        ),
                        title: const Text('Playback notifications'),
                        subtitle: Text(
                          (_notificationsGranted ?? false)
                              ? 'Granted (Android 13+)'
                              : 'Tap to allow lockscreen & notification controls',
                          style: const TextStyle(
                            color: VibeColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                        trailing: Icon(
                          (_notificationsGranted ?? false)
                              ? Icons.check_circle_rounded
                              : Icons.chevron_right_rounded,
                          color: (_notificationsGranted ?? false)
                              ? Colors.greenAccent
                              : VibeColors.textMuted,
                        ),
                        onTap: () async {
                          await ref
                              .read(androidPlatformServiceProvider)
                              .requestNotificationPermissionIfNeeded();
                          await _refreshAndroidPermissions();
                        },
                      ),
                      const Divider(),
                      ListTile(
                        leading: const SettingsIconBadge(
                          icon: Icons.battery_charging_full_rounded,
                          color: Color(0xFF8CD943),
                        ),
                        title: const Text('Unrestricted background battery'),
                        subtitle: Text(
                          (_batteryIgnored ?? false)
                              ? 'Excluded from battery optimisation'
                              : 'Recommended so music never stops with screen off',
                          style: const TextStyle(
                            color: VibeColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                        trailing: Icon(
                          (_batteryIgnored ?? false)
                              ? Icons.check_circle_rounded
                              : Icons.chevron_right_rounded,
                          color: (_batteryIgnored ?? false)
                              ? Colors.greenAccent
                              : VibeColors.textMuted,
                        ),
                        onTap: () async {
                          await ref
                              .read(androidPlatformServiceProvider)
                              .requestIgnoreBatteryOptimizations();
                          await _refreshAndroidPermissions();
                        },
                      ),
                    ],
                  ),
                ],

                // 6. UPDATES (right above About, matching ss/about.jpg!)
                const OledSectionLabel('Updates'),
                OledSectionCard(
                  children: [
                    ListTile(
                      leading: SettingsIconBadge(
                        icon: Icons.system_update_rounded,
                        color: accent,
                      ),
                      title: const Text('Check for updates'),
                      subtitle: Text(
                        _updateStatusMsg ?? 'Current version: v$_appVersion',
                        style: const TextStyle(
                          color: VibeColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      trailing: _checkingUpdate
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : (_latestUpdate != null
                              ? FilledButton(
                                  onPressed: () =>
                                      ExternalDownloaderService.openBrowserUrl(
                                    _latestUpdate!.releaseUrl,
                                  ),
                                  child: const Text('Update now'),
                                )
                              : OutlinedButton(
                                  onPressed: _checkForUpdates,
                                  child: const Text('Check'),
                                )),
                    ),
                    const Divider(),
                    SwitchListTile(
                      title: const Text('Update automatically'),
                      subtitle: const Text(
                        'New versions download on Wi-Fi and install while you\'re not listening. Off: VibeNova only tells you.',
                        style: TextStyle(
                          color: VibeColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      value: settings.autoUpdate,
                      onChanged: notifier.setAutoUpdate,
                    ),
                  ],
                ),

                // 7. ABOUT (matching ss/about.jpg â€” ONLY Version row kept!)
                const OledSectionLabel('About'),
                OledSectionCard(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.asset(
                                  'assets/logo/vibenova_logo.png',
                                  width: 34,
                                  height: 34,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Icon(
                                    Icons.graphic_eq_rounded,
                                    color: accent,
                                    size: 28,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                'VibeNova',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(fontSize: 22),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 24,
                                backgroundColor: VibeColors.surfaceElevated,
                                backgroundImage:
                                    const CachedNetworkImageProvider(
                                  _githubAvatarUrl,
                                ),
                              ),
                              const SizedBox(width: 14),
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Made by Tharusha Akash',
                                      style: TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      '@TharushaAkash',
                                      style: TextStyle(
                                        color: VibeColors.textSecondary,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'Made in Sri Lanka, for music lovers everywhere.',
                            style: TextStyle(
                              color: VibeColors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(),
                    const ListTile(
                      title: Text('Version'),
                      trailing: Text(
                        _appVersion,
                        style: TextStyle(
                          color: VibeColors.textSecondary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ]),
              ),
            ),
          ],
        ),
          ),
        ),
      ),
      ),
    );
  }


  Future<void> _showImportPlaylistDialog() async {
    final controller = TextEditingController();
    final link = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: VibeColors.surface,
        title: const Text('Import playlist link'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'https://music.youtube.com/playlist?list=...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (link == null || link.isEmpty) return;

    final db = ref.read(appDatabaseProvider);
    final client = ref.read(innerTubeClientProvider);
    if (db == null || client == null) return;

    final importer = PlaylistImporterService(database: db, innerTube: client);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Importing playlist tracks...'),
        backgroundColor: VibeColors.surfaceElevated,
        behavior: SnackBarBehavior.floating,
      ),
    );
    try {
      final res = PlaylistImporterService.extractSpotifyPlaylistId(link) != null
          ? await importer.importSpotifyPlaylist(link)
          : await importer.importYouTubePlaylist(link);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Imported "${res.playlistTitle}" (${res.importedCount} tracks) to Library!',
            ),
            backgroundColor: VibeColors.surfaceElevated,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Import failed: $e'),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _showGlassOptionPicker<T>({
    required BuildContext context,
    required String title,
    required List<T> values,
    required T current,
    required String Function(T) labelOf,
    required ValueChanged<T> onSelected,
  }) {
    final liteMode = ref.read(appSettingsProvider).effectiveLiteMode;
    showGlassPickerSheet<void>(
      context: context,
      liteMode: liteMode,
      title: title,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final item in values)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(labelOf(item)),
              trailing: current == item
                  ? Icon(
                      Icons.check_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    )
                  : null,
              onTap: () {
                onSelected(item);
                Navigator.pop(context);
              },
            ),
        ],
      ),
    );
  }

  void _showLyricsSourcePicker(
    BuildContext context,
    LyricsSourcePreference current,
    ValueChanged<LyricsSourcePreference> onSelected,
  ) {
    final liteMode = ref.read(appSettingsProvider).effectiveLiteMode;
    showGlassPickerSheet<void>(
      context: context,
      liteMode: liteMode,
      title: 'Lyrics source',
      subtitle:
          'Select a specific provider or choose Auto to pick the best synced result across all sources.',
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.55,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final pref in LyricsSourcePreference.values)
                ListTile(
                  key: Key('lyrics_source_${pref.name}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(pref.label),
                  trailing: current == pref
                      ? Icon(
                          Icons.check_rounded,
                          color: Theme.of(context).colorScheme.primary,
                        )
                      : null,
                  onTap: () {
                    onSelected(pref);
                    Navigator.pop(context);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _qualityTile({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required String title,
    required AudioQualityTier current,
    required ValueChanged<AudioQualityTier> onSelected,
  }) {
    final subtitle = switch (current) {
      AudioQualityTier.high => 'High â€¢ Best available (~144 MB/hr)',
      AudioQualityTier.medium => 'Medium â€¢ ~160 kbps Opus (~77 MB/hr)',
      AudioQualityTier.low => 'Low â€¢ ~64 kbps data saver (~29 MB/hr)',
    };

    return ListTile(
      leading: SettingsIconBadge(icon: icon, color: iconColor),
      title: Text(title),
      subtitle: Text(
        subtitle,
        style: const TextStyle(color: VibeColors.textSecondary, fontSize: 12),
      ),
      trailing: const Icon(
        Icons.chevron_right_rounded,
        color: VibeColors.textMuted,
      ),
      onTap: () => _showQualityPicker(context, title, current, onSelected),
    );
  }

  void _showQualityPicker(
    BuildContext context,
    String title,
    AudioQualityTier current,
    ValueChanged<AudioQualityTier> onSelected,
  ) {
    final liteMode = ref.read(appSettingsProvider).effectiveLiteMode;
    showGlassPickerSheet<void>(
      context: context,
      liteMode: liteMode,
      title: title,
      subtitle: 'Takes effect immediately on the next song.',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final tier in AudioQualityTier.values)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                tier.name[0].toUpperCase() + tier.name.substring(1),
              ),
              subtitle: Text(
                switch (tier) {
                  AudioQualityTier.high =>
                    'Best available AAC / Opus â€¢ ~144 MB/hr',
                  AudioQualityTier.medium =>
                    'Balanced Opus ~160 kbps â€¢ ~77 MB/hr',
                  AudioQualityTier.low =>
                    'About 64 kbps â€¢ smallest download â€¢ ~29 MB/hr',
                },
                style: const TextStyle(
                  color: VibeColors.textSecondary,
                  fontSize: 12,
                ),
              ),
              trailing: current == tier
                  ? Icon(
                      Icons.check_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    )
                  : null,
              onTap: () {
                onSelected(tier);
                Navigator.pop(context);
              },
            ),
        ],
      ),
    );
  }
}
