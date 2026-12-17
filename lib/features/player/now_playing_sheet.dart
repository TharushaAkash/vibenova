import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart' show SpectrumSettings;

import '../../app/glass_widgets.dart';
import '../../app/theme.dart';
import '../../core/models/music_models.dart';
import '../../core/providers/player_providers.dart';
import '../../core/settings/app_settings.dart';
import '../../services/audio/queue_controller.dart';
import '../../services/downloads/external_downloader_service.dart';
import '../../services/lyrics/lrc_parser.dart';
import '../../services/lyrics/lyrics_models.dart';
import '../../services/lyrics/lyrics_translator.dart';
import '../../services/lyrics/romaniser.dart';
import '../../services/stream/stream_source.dart';
import '../details/collection_page.dart';
import '../details/collection_sheet.dart';
import '../sound_fx/sound_effects_sheet.dart';
import 'connect_and_jam_dialogs.dart';
import 'queue_sheet.dart';

/// Opens the full-screen Now Playing modal sheet (uses full window width on
/// Desktop instead of Material's 640px cap, with a cinematic widescreen player!).
Future<void> showNowPlayingSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    constraints: const BoxConstraints(maxWidth: double.infinity),
    backgroundColor: Colors.black,
    builder: (ctx) => const FractionallySizedBox(
      heightFactor: 1.0,
      child: NowPlayingSheet(),
    ),
  );
}

class NowPlayingSheet extends ConsumerStatefulWidget {
  const NowPlayingSheet({super.key});

  @override
  ConsumerState<NowPlayingSheet> createState() => _NowPlayingSheetState();
}

class _NowPlayingSheetState extends ConsumerState<NowPlayingSheet>
    with TickerProviderStateMixin {
  bool _showLyricsView = false;
  bool _lyricsControlsHidden = false;
  bool _videoMode = false;
  int _desktopRightTab = 0; // 0 = Lyrics, 1 = Up Next, 2 = Sound Effects
  Timer? _lyricsHideTimer;

  Color _dominantColor = const Color(0xFF1D1E26);
  String? _lastExtractedThumb;
  double? _dragSeekMs;

  // Vinyl rotation + live bass-beat speaker-cone punch state.
  late final AnimationController _vinylController;
  double _slowBass = 0.35;
  final ValueNotifier<double> _bassPunchNotifier = ValueNotifier<double>(0.0);
  StreamSubscription<dynamic>? _spectrumSub;

  @override
  void initState() {
    super.initState();
    _vinylController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _attachSpectrumListener();
      final mode = ref.read(appSettingsProvider).musicVideoMode;
      if (mode == MusicVideoMode.always && mounted) {
        setState(() => _videoMode = true);
      }
    });
  }

  @override
  void dispose() {
    _lyricsHideTimer?.cancel();
    _spectrumSub?.cancel();
    _bassPunchNotifier.dispose();
    _vinylController.dispose();
    super.dispose();
  }

  void _attachSpectrumListener() {
    final core = ref.read(playerCoreProvider);
    final settings = ref.read(appSettingsProvider);
    if (core == null || settings.effectiveLiteMode || !settings.coverMovesWithBass) {
      return;
    }
    try {
      // Configure lightweight 30fps FFT spectrum; _SmoothBassScale lerps it to 60fps.
      core.player.setSpectrum(
        const SpectrumSettings(
          bandCount: 32,
          emitInterval: Duration(milliseconds: 32),
          attackSmoothing: 0.72,
          releaseSmoothing: 0.20,
        ),
      );
      _spectrumSub = core.player.stream.fft.listen((frame) {
        final bands = frame.bands;
        if (!mounted || bands.isEmpty) return;
        // Focus on sub-bass & kick fundamental (20 Hz – ~150 Hz = first 8 of 32 bands).
        final count = math.min(8, bands.length);
        double peak = 0.0;
        double sum = 0.0;
        for (int i = 0; i < count; i++) {
          final v = bands[i].abs();
          sum += v;
          if (v > peak) peak = v;
        }
        final instantBass = (sum / count) * 0.55 + peak * 0.45;
        // Slow rolling baseline isolates sharp kick/bass drops from steady loudness.
        _slowBass = _slowBass * 0.92 + instantBass * 0.08;
        final transient = ((instantBass - _slowBass) * 3.8).clamp(0.0, 1.0);
        final rumble = ((instantBass - 0.30).clamp(0.0, 0.70) * 0.45);
        final targetPunch = (transient + rumble).clamp(0.0, 1.0);

        // Snappy attack, smooth speaker-cone spring decay (ValueNotifier = 0 full-tree rebuilds!).
        final prevPunch = _bassPunchNotifier.value;
        final nextPunch = targetPunch > prevPunch
            ? targetPunch
            : (prevPunch * 0.82 + targetPunch * 0.18);

        if ((nextPunch - prevPunch).abs() > 0.005) {
          _bassPunchNotifier.value = nextPunch;
        }
      });
    } catch (_) {}
  }

  void _enterLyricsMode() {
    setState(() {
      _showLyricsView = true;
      _lyricsControlsHidden = false;
    });
    _resetLyricsAutoHideTimer();
  }

  void _exitLyricsMode() {
    _lyricsHideTimer?.cancel();
    setState(() {
      _showLyricsView = false;
      _lyricsControlsHidden = false;
    });
  }

  void _resetLyricsAutoHideTimer() {
    _lyricsHideTimer?.cancel();
    if (!_showLyricsView) return;
    _lyricsHideTimer = Timer(const Duration(seconds: 5), () {
      if (mounted && _showLyricsView) {
        setState(() => _lyricsControlsHidden = true);
      }
    });
  }

  void _onLyricsScreenTouch() {
    if (!_showLyricsView) return;
    if (_lyricsControlsHidden) {
      setState(() => _lyricsControlsHidden = false);
    }
    _resetLyricsAutoHideTimer();
  }

  String? _highResCoverUrl(String? url) {
    if (url == null || url.isEmpty) return null;
    if (url.contains('lh3.googleusercontent.com') ||
        url.contains('yt3.ggpht.com') ||
        url.contains('yt3.googleusercontent.com')) {
      if (RegExp(r'=w\d+-h\d+').hasMatch(url)) {
        return url.replaceFirst(
          RegExp(r'=w\d+-h\d+[^&\s]*'),
          '=w1200-h1200-l95-rj',
        );
      }
      if (RegExp(r'=s\d+').hasMatch(url)) {
        return url.replaceFirst(RegExp(r'=s\d+[^&\s]*'), '=s1200');
      }
      return '$url=w1200-h1200-l95-rj';
    }
    final ytMatch =
        RegExp(r'https?://i\d*\.ytimg\.com/vi(?:_webp)?/([a-zA-Z0-9_-]{11})/')
            .firstMatch(url);
    if (ytMatch != null) {
      return 'https://i.ytimg.com/vi/${ytMatch.group(1)}/sddefault.jpg';
    }
    return url;
  }

  void _maybeExtractPalette(String? thumbUrl, bool enabled) {
    if (!enabled || thumbUrl == null || thumbUrl == _lastExtractedThumb) return;
    _lastExtractedThumb = thumbUrl;
    ColorScheme.fromImageProvider(
      provider: CachedNetworkImageProvider(thumbUrl),
      brightness: Brightness.dark,
    ).then((scheme) {
      if (!mounted) return;
      setState(() {
        _dominantColor = scheme.primaryContainer;
      });
    }).catchError((_) {});
  }

  String _fmt(Duration d) {
    final totalSecs = d.inSeconds.abs();
    final h = totalSecs ~/ 3600;
    final m = (totalSecs % 3600) ~/ 60;
    final s = (totalSecs % 60).toString().padLeft(2, '0');
    if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$s';
    return '$m:$s';
  }

  String _formatQualityBadge(ResolvedAudioStream? stream, AudioQualityTier prefTier) {
    if (stream == null) return prefTier.name.toUpperCase();
    final codec = stream.mimeType.contains('mp4')
        ? 'AAC'
        : (stream.mimeType.contains('flac') ? 'FLAC' : 'OPUS');
    final kbps = stream.bitrateKbps > 0
        ? '${stream.bitrateKbps} kbps'
        : switch (stream.qualityTier) {
            AudioQualityTier.high => '160 kbps',
            AudioQualityTier.medium => '128 kbps',
            AudioQualityTier.low => '64 kbps',
          };
    return '$codec · $kbps · 48 kHz';
  }

  @override
  Widget build(BuildContext context) {
    final queue = ref.watch(queueControllerProvider);
    final controller = ref.read(queueControllerProvider.notifier);
    final core = ref.watch(playerCoreProvider);
    final settings = ref.watch(appSettingsProvider);
    final liteMode = settings.effectiveLiteMode;
    final accent = settings.accent.color;

    final track = queue.currentTrack;
    final stream =
        ref.watch(currentStreamProvider).asData?.value ?? core?.currentStream;
    final playing = ref.watch(isPlayingProvider).asData?.value ?? false;
    final buffering = ref.watch(isBufferingProvider).asData?.value ?? false;
    final position = ref.watch(positionProvider).asData?.value ??
        Duration(milliseconds: queue.restoredPositionMs);
    final duration = ref.watch(durationProvider).asData?.value ??
        Duration(milliseconds: track?.durationMs ?? 0);

    // Sync vinyl rotation smoothly with playback state.
    if (settings.coverStyle == CoverStyle.vinyl && playing && !liteMode) {
      if (!_vinylController.isAnimating) _vinylController.repeat();
    } else if (_vinylController.isAnimating) {
      _vinylController.stop();
    }

    final title = track?.title ?? stream?.title ?? 'Nothing playing';
    final artist = track?.artistDisplay ?? stream?.artist ?? 'VibeNova';
    final rawThumbUrl = track?.thumbnailUrl ?? stream?.thumbnailUrl;
    final thumbUrl = _highResCoverUrl(rawThumbUrl);

    final useCoverColors = settings.colorsFromCover && !liteMode;
    _maybeExtractPalette(thumbUrl, useCoverColors);

    final maxMs = duration.inMilliseconds > 0
        ? duration.inMilliseconds.toDouble()
        : 1.0;
    final currentMs = _dragSeekMs ??
        position.inMilliseconds.clamp(0, maxMs.toInt()).toDouble();
    final remaining = Duration(
      milliseconds: (maxMs - currentMs).clamp(0, maxMs).round(),
    );

    final lyrics = queue.currentLyrics;
    final activeLyricIdx = (lyrics != null && lyrics.isSynced)
        ? LrcParser.activeLineIndexAt(lyrics.lines, currentMs.round())
        : -1;
    final activeLyricLine = (lyrics != null &&
            activeLyricIdx >= 0 &&
            activeLyricIdx < lyrics.lines.length)
        ? lyrics.lines[activeLyricIdx]
        : null;

    final bestPartMs = queue.bestPartMs;
    final showBestPart = bestPartMs != null && bestPartMs > 5000;

    // Real-time speaker-cone bass-beat forward pop (`1.00 .. 1.13`, zero in Lite Mode).
    final bassActive = !liteMode && settings.coverMovesWithBass && playing;

    final bgTint = useCoverColors
        ? Color.lerp(Colors.black, _dominantColor, 0.62)!
        : const Color(0xFF0A0A0D);

    final qualityText = _formatQualityBadge(stream, settings.wifiQuality);

    // Cinematic Widescreen Desktop Now Playing UI (Requirement 8: fills the full monitor!)
    if (MediaQuery.sizeOf(context).width >= kDesktopBreakpoint) {
      return _buildDesktopCinemaPlayer(
        context: context,
        track: track,
        stream: stream,
        title: title,
        artist: artist,
        thumbUrl: thumbUrl,
        bgTint: bgTint,
        accent: accent,
        playing: playing,
        buffering: buffering,
        bassActive: bassActive,
        currentMs: currentMs,
        maxMs: maxMs,
        remaining: remaining,
        qualityText: qualityText,
        showBestPart: showBestPart,
        queue: queue,
        controller: controller,
        core: core,
        settings: settings,
      );
    }

    return Scaffold(
      key: const Key('now_playing_sheet'),
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: _showLyricsView ? _onLyricsScreenTouch : null,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Full-bleed top cover art (for CoverStyle.full) with 60fps interpolated bass thump!
            if (settings.coverStyle == CoverStyle.full &&
                thumbUrl != null &&
                !_showLyricsView)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: MediaQuery.sizeOf(context).height * 0.62,
                child: ClipRect(
                  child: _SmoothBassScale(
                    targetNotifier: _bassPunchNotifier,
                    active: bassActive,
                    maxScaleDelta: 0.11,
                    child: CachedNetworkImage(
                      imageUrl: thumbUrl,
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.medium,
                      errorWidget: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),

            // Seamless cover-color gradient scrim (matching Screenshot_20261214_160832)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: settings.coverStyle == CoverStyle.full && !_showLyricsView
                        ? const [0.0, 0.38, 0.60, 1.0]
                        : const [0.0, 0.45, 0.80, 1.0],
                    colors: settings.coverStyle == CoverStyle.full && !_showLyricsView
                        ? [
                            Colors.black.withValues(alpha: 0.25),
                            Colors.transparent,
                            bgTint.withValues(alpha: 0.94),
                            Color.lerp(Colors.black, bgTint, 0.72)!,
                          ]
                        : [
                            bgTint,
                            Color.lerp(Colors.black, bgTint, 0.55)!,
                            Colors.black.withValues(alpha: 0.94),
                            Colors.black,
                          ],
                  ),
                ),
              ),
            ),

            // Main Foreground Content
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                child: Column(
                  children: [
                    // Top Handle + Audio / Video Mode Switch + Header (auto-hides in 5s lyrics mode!)
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 280),
                      child: (_showLyricsView && _lyricsControlsHidden)
                          ? const SizedBox(height: 6, key: ValueKey('hidden_top'))
                          : Column(
                              key: const ValueKey('visible_top'),
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 38,
                                  height: 4,
                                  margin: const EdgeInsets.only(bottom: 10),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.35),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                                if (_showLyricsView)
                                  // Compact Lyrics Top Header matching Screenshot_20261214_145633
                                  Row(
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(10),
                                        child: thumbUrl != null
                                            ? CachedNetworkImage(
                                                imageUrl: thumbUrl,
                                                width: 44,
                                                height: 44,
                                                fit: BoxFit.cover,
                                                errorWidget: (_, _, _) =>
                                                    _smallFallback(),
                                              )
                                            : _smallFallback(),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 15.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            Text(
                                              artist,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: VibeColors.textSecondary,
                                                fontSize: 12.5,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      GlassCircleButton(
                                        icon: Icons.translate_rounded,
                                        size: 38,
                                        iconSize: 18,
                                        liteMode: liteMode,
                                        useBlur: false,
                                        isActive: settings.translateLyrics,
                                        activeColor: accent,
                                        tooltip: 'Translate lyrics',
                                        onTap: () {
                                          ref
                                              .read(appSettingsProvider.notifier)
                                              .setTranslateLyrics(
                                                !settings.translateLyrics,
                                              );
                                          _resetLyricsAutoHideTimer();
                                        },
                                      ),
                                      const SizedBox(width: 8),
                                      GlassCircleButton(
                                        icon: queue.isCurrentLiked
                                            ? Icons.favorite_rounded
                                            : Icons.favorite_border_rounded,
                                        size: 38,
                                        iconSize: 19,
                                        liteMode: liteMode,
                                        useBlur: false,
                                        isActive: queue.isCurrentLiked,
                                        activeColor: accent,
                                        onTap: () {
                                          unawaited(
                                            controller.toggleLikeCurrent(),
                                          );
                                          _resetLyricsAutoHideTimer();
                                        },
                                      ),
                                      const SizedBox(width: 8),
                                      GlassCircleButton(
                                        icon: Icons.more_horiz_rounded,
                                        size: 38,
                                        iconSize: 20,
                                        liteMode: liteMode,
                                        useBlur: false,
                                        onTap: () =>
                                            _showTrackOptions(context, ref),
                                      ),
                                    ],
                                  )
                                else
                                  // Normal Now Playing Top Bar with Audio | Video Toggle!
                                  Row(
                                    children: [
                                      GlassCircleButton(
                                        icon: Icons.keyboard_arrow_down_rounded,
                                        size: 40,
                                        iconSize: 24,
                                        liteMode: liteMode,
                                        useBlur: false,
                                        tooltip: 'Dismiss',
                                        onTap: () =>
                                            Navigator.of(context).pop(),
                                      ),
                                      const Spacer(),
                                      // Audio / Video Mode Switch Pill
                                      if (settings.musicVideoMode !=
                                          MusicVideoMode.off)
                                        GlassSurface(
                                          liteMode: liteMode,
                                          useBlur: false,
                                          borderRadius: 22,
                                          padding: const EdgeInsets.all(3),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              _ModeChip(
                                                label: 'Audio',
                                                selected: !_videoMode,
                                                accent: accent,
                                                onTap: () => setState(
                                                  () => _videoMode = false,
                                                ),
                                              ),
                                              _ModeChip(
                                                label: 'Video',
                                                selected: _videoMode,
                                                accent: accent,
                                                onTap: () => setState(
                                                  () => _videoMode = true,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      const Spacer(),
                                      GlassCircleButton(
                                        icon: Icons.more_horiz_rounded,
                                        size: 40,
                                        iconSize: 22,
                                        liteMode: liteMode,
                                        useBlur: false,
                                        tooltip: 'Options',
                                        onTap: () =>
                                            _showTrackOptions(context, ref),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                    ),

                    const SizedBox(height: 12),

                    // Center Stage: Cover Art (Full / Card / Vinyl + Bass Pulse) OR Full-Screen Lyrics
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 260),
                        child: _showLyricsView
                            ? SyncedLyricsBody(
                                key: const ValueKey('np_lyrics'),
                                accent: accent,
                                onInteraction: _onLyricsScreenTouch,
                              )
                            : RepaintBoundary(
                                child: ValueListenableBuilder<double>(
                                  valueListenable: _bassPunchNotifier,
                                  builder: (_, punch, _) {
                                    final pulse =
                                        bassActive ? (1.0 + punch * 0.13) : 1.0;
                                    final glow = bassActive ? punch : 0.0;
                                    return _buildArtworkStage(
                                      thumbUrl: thumbUrl,
                                      coverStyle: settings.coverStyle,
                                      bassPulse: pulse,
                                      bassGlow: glow,
                                      videoMode: _videoMode,
                                      title: title,
                                      accent: accent,
                                    );
                                  },
                                ),
                              ),
                      ),
                    ),

                    // Bottom Controls (auto-hides after 5s in Full-Screen Lyrics mode!)
                    AnimatedSize(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOutCubic,
                      child: (_showLyricsView && _lyricsControlsHidden)
                          ? const SizedBox.shrink()
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (!_showLyricsView) ...[
                                  const SizedBox(height: 10),
                                  // Glass Track Info Pill matching Screenshot_20261214_160832
                                  GlassSurface(
                                    liteMode: liteMode,
                                    useBlur: false,
                                    borderRadius: 28,
                                    padding: const EdgeInsets.fromLTRB(
                                        18, 12, 10, 12),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                artist,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color:
                                                      VibeColors.textSecondary,
                                                  fontSize: 13.5,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        GlassCircleButton(
                                          icon: queue.isCurrentLiked
                                              ? Icons.favorite_rounded
                                              : Icons.favorite_border_rounded,
                                          size: 40,
                                          iconSize: 20,
                                          liteMode: liteMode,
                                          useBlur: false,
                                          isActive: queue.isCurrentLiked,
                                          activeColor: accent,
                                          tooltip: 'Like',
                                          onTap: () => unawaited(
                                            controller.toggleLikeCurrent(),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        GlassCircleButton(
                                          icon: Icons.more_horiz_rounded,
                                          size: 40,
                                          iconSize: 20,
                                          liteMode: liteMode,
                                          useBlur: false,
                                          tooltip: 'More options',
                                          onTap: () =>
                                              _showTrackOptions(context, ref),
                                        ),
                                      ],
                                    ),
                                  ),

                                  // Inline Live Word-by-Word Bouncing Lyric Line (tap opens full lyrics!)
                                  GestureDetector(
                                    onTap: _enterLyricsMode,
                                    child: Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.fromLTRB(
                                          4, 14, 4, 8),
                                      child: _buildInlineSyncedLyric(
                                        line: activeLyricLine,
                                        nextLineStartMs: (lyrics != null &&
                                                activeLyricIdx >= 0 &&
                                                activeLyricIdx + 1 <
                                                    lyrics.lines.length)
                                            ? lyrics.lines[activeLyricIdx + 1]
                                                .startMs
                                            : null,
                                        positionMs: currentMs.round(),
                                        isPlaying: playing,
                                        lyricsLoading: queue.lyricsLoading,
                                        hasLyrics:
                                            lyrics != null && !lyrics.isEmpty,
                                        source: lyrics?.source,
                                        accent: accent,
                                      ),
                                    ),
                                  ),
                                ],

                                // Seekbar + Transport Controls (visible in BOTH Cover & Lyrics views,
                                // and auto-hides together with bottom pill after 5s in Lyrics mode!)
                                SliderTheme(
                                    data: SliderTheme.of(context).copyWith(
                                      trackHeight: 4.5,
                                      activeTrackColor: Colors.white,
                                      inactiveTrackColor:
                                          Colors.white.withValues(alpha: 0.2),
                                      thumbColor: Colors.white,
                                      thumbShape: const RoundSliderThumbShape(
                                        enabledThumbRadius: 6,
                                      ),
                                      overlayShape:
                                          const RoundSliderOverlayShape(
                                        overlayRadius: 14,
                                      ),
                                    ),
                                    child: Slider(
                                      value: currentMs.clamp(0.0, maxMs),
                                      max: maxMs,
                                      onChanged: (v) =>
                                          setState(() => _dragSeekMs = v),
                                      onChangeEnd: (v) {
                                        setState(() => _dragSeekMs = null);
                                        unawaited(
                                          core?.seek(
                                            Duration(milliseconds: v.round()),
                                          ),
                                        );
                                      },
                                    ),
                                  ),

                                  // Elapsed | Audio Quality Badge | ✨ Best | Remaining (-3:47)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 4),
                                    child: Row(
                                      children: [
                                        Text(
                                          _fmt(
                                            Duration(
                                              milliseconds: currentMs.round(),
                                            ),
                                          ),
                                          style: const TextStyle(
                                            color: VibeColors.textSecondary,
                                            fontSize: 12,
                                          ),
                                        ),
                                        const Spacer(),
                                        // Audio Quality Badge matching Screenshot_20261214_160832
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 9,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.white
                                                .withValues(alpha: 0.08),
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            border: Border.all(
                                              color: Colors.white
                                                  .withValues(alpha: 0.16),
                                            ),
                                          ),
                                          child: Text(
                                            qualityText,
                                            style: TextStyle(
                                              color: Colors.white
                                                  .withValues(alpha: 0.82),
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        if (showBestPart) ...[
                                          const SizedBox(width: 6),
                                          GestureDetector(
                                            key: const Key('best_part_button'),
                                            onTap: () => unawaited(
                                              controller.jumpToBestPart(),
                                            ),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 9,
                                                vertical: 3,
                                              ),
                                              decoration: BoxDecoration(
                                                color: Colors.white
                                                    .withValues(alpha: 0.1),
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                border: Border.all(
                                                  color: Colors.white
                                                      .withValues(alpha: 0.22),
                                                ),
                                              ),
                                              child: const Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.auto_awesome_rounded,
                                                    size: 12,
                                                    color: Colors.white,
                                                  ),
                                                  SizedBox(width: 4),
                                                  Text(
                                                    'Best',
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 10.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                        const Spacer(),
                                        Text(
                                          '-${_fmt(remaining)}',
                                          style: const TextStyle(
                                            color: VibeColors.textSecondary,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  const SizedBox(height: 16),

                                  // Glass Circular Transport Controls matching Screenshot_20261214_160832
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      IconButton(
                                        tooltip: 'Shuffle',
                                        onPressed: controller.toggleShuffle,
                                        icon: Icon(
                                          Icons.shuffle_rounded,
                                          size: 22,
                                          color: queue.shuffleEnabled
                                              ? accent
                                              : Colors.white
                                                  .withValues(alpha: 0.72),
                                        ),
                                      ),
                                      GlassCircleButton(
                                        icon: Icons.fast_rewind_rounded,
                                        size: 56,
                                        iconSize: 28,
                                        liteMode: liteMode,
                                        useBlur: false,
                                        tooltip: 'Previous',
                                        onTap: () => unawaited(
                                          controller.skipPrevious(),
                                        ),
                                      ),
                                      GestureDetector(
                                        key:
                                            const Key('now_playing_play_pause'),
                                        onTap: () {
                                          if (core == null) return;
                                          if (stream == null && track != null) {
                                            unawaited(
                                              controller.jumpToIndex(
                                                queue.currentIndex,
                                              ),
                                            );
                                          } else {
                                            unawaited(core.playOrPause());
                                          }
                                        },
                                        child: GlassSurface(
                                          liteMode: liteMode,
                                          useBlur: false,
                                          borderRadius: 40,
                                          padding: EdgeInsets.zero,
                                          child: SizedBox(
                                            width: 74,
                                            height: 74,
                                            child: Center(
                                              child: (queue.isLoadingTrack ||
                                                      buffering)
                                                  ? const SizedBox(
                                                      width: 26,
                                                      height: 26,
                                                      child:
                                                          CircularProgressIndicator(
                                                        strokeWidth: 2.5,
                                                        color: Colors.white,
                                                      ),
                                                    )
                                                  : Icon(
                                                      playing
                                                          ? Icons.pause_rounded
                                                          : Icons
                                                              .play_arrow_rounded,
                                                      color: Colors.white,
                                                      size: 38,
                                                    ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      GlassCircleButton(
                                        icon: Icons.fast_forward_rounded,
                                        size: 56,
                                        iconSize: 28,
                                        liteMode: liteMode,
                                        useBlur: false,
                                        tooltip: 'Next',
                                        onTap: () =>
                                            unawaited(controller.skipNext()),
                                      ),
                                      IconButton(
                                        tooltip:
                                            'Repeat (${queue.repeatMode.name})',
                                        onPressed: controller.cycleRepeatMode,
                                        icon: Icon(
                                          queue.repeatMode ==
                                                  QueueRepeatMode.one
                                              ? Icons.repeat_one_rounded
                                              : Icons.repeat_rounded,
                                          size: 22,
                                          color: queue.repeatMode ==
                                                  QueueRepeatMode.off
                                              ? Colors.white
                                                  .withValues(alpha: 0.72)
                                              : accent,
                                        ),
                                      ),
                                    ],
                                  ),

                                const SizedBox(height: 12),

                                // Compact Centered 4-Icon Bottom Glass Pill (matching ss/upnext.jpg)
                                Center(
                                  child: GlassSurface(
                                    liteMode: liteMode,
                                    useBlur: false,
                                    borderRadius: 28,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 3,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          tooltip: 'Lyrics',
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () {
                                            if (_showLyricsView) {
                                              _exitLyricsMode();
                                            } else {
                                              _enterLyricsMode();
                                            }
                                          },
                                          icon: Icon(
                                            Icons.format_quote_rounded,
                                            color: _showLyricsView
                                                ? accent
                                                : Colors.white
                                                    .withValues(alpha: 0.82),
                                            size: 21,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        IconButton(
                                          tooltip: 'Sound Effects',
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () =>
                                              showSoundEffectsSheet(context),
                                          icon: Icon(
                                            Icons.tune_rounded,
                                            color: Colors.white
                                                .withValues(alpha: 0.82),
                                            size: 21,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        IconButton(
                                          tooltip: 'Sleep Timer',
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () =>
                                              showSleepTimerSheet(context, ref),
                                          icon: Icon(
                                            queue.hasSleepTimer
                                                ? Icons.bedtime_rounded
                                                : Icons.sensors_rounded,
                                            color: queue.hasSleepTimer
                                                ? accent
                                                : Colors.white
                                                    .withValues(alpha: 0.82),
                                            size: 21,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        IconButton(
                                          tooltip: 'Up Next Queue',
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () =>
                                              showQueueSheet(context),
                                          icon: Icon(
                                            Icons.queue_music_rounded,
                                            color: Colors.white
                                                .withValues(alpha: 0.82),
                                            size: 21,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInlineSyncedLyric({
    required LyricLine? line,
    required int? nextLineStartMs,
    required int positionMs,
    required bool isPlaying,
    required bool lyricsLoading,
    required bool hasLyrics,
    required String? source,
    required Color accent,
  }) {
    if (line == null) {
      return Text(
        lyricsLoading
            ? 'Syncing lyrics...'
            : (hasLyrics ? 'Tap to open lyrics ($source)' : ''),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.45),
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
      );
    }

    return _BouncingWordLine(
      line: line,
      nextLineStartMs: nextLineStartMs,
      positionMs: positionMs,
      fontSize: 17,
      accent: accent,
      isPlaying: isPlaying,
    );
  }

  Widget _buildArtworkStage({
    required String? thumbUrl,
    required CoverStyle coverStyle,
    required double bassPulse,
    required double bassGlow,
    required bool videoMode,
    required String title,
    required Color accent,
  }) {
    if (videoMode) {
      // Official Music Video synced visual stage (gracefully displays widescreen
      // video preview with cover fallback).
      return Center(
        key: const ValueKey('np_video_stage'),
        child: Transform.scale(
          scale: bassPulse,
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (thumbUrl != null)
                    CachedNetworkImage(
                      imageUrl: thumbUrl,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => _artFallback(),
                    )
                  else
                    _artFallback(),
                  Positioned(
                    right: 10,
                    top: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.videocam_rounded, size: 13, color: accent),
                          const SizedBox(width: 4),
                          const Text(
                            'Video sync',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (coverStyle == CoverStyle.full && thumbUrl != null) {
      return const SizedBox.expand(key: ValueKey('np_full_bleed'));
    }

    if (coverStyle == CoverStyle.vinyl) {
      // Rotating Vinyl Disc + Real-Time Bass-Beat Speaker-Cone Thump!
      return Center(
        key: const ValueKey('np_vinyl_cover'),
        child: Transform.scale(
          scale: bassPulse,
          child: RotationTransition(
            turns: _vinylController,
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF111114),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.16 + bassGlow * 0.25),
                  width: 3,
                ),
                boxShadow: [
                  BoxShadow(
                    color: _dominantColor.withValues(
                      alpha: 0.40 + bassGlow * 0.45,
                    ),
                    blurRadius: 28 + bassGlow * 28,
                    spreadRadius: 2 + bassGlow * 10,
                  ),
                ],
              ),
              padding: const EdgeInsets.all(14),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  ClipOval(
                    child: thumbUrl != null
                        ? CachedNetworkImage(
                            imageUrl: thumbUrl,
                            width: 252,
                            height: 252,
                            fit: BoxFit.cover,
                            errorWidget: (_, _, _) => _artFallback(),
                          )
                        : _artFallback(),
                  ),
                  // Vinyl spindle center hole
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.black,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.35),
                        width: 2.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // CoverStyle.card + Real-Time Bass-Beat Speaker-Cone Thump!
    return Center(
      key: const ValueKey('np_card_cover'),
      child: Transform.scale(
        scale: bassPulse,
        child: AspectRatio(
          aspectRatio: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 310, maxHeight: 310),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: _dominantColor.withValues(
                      alpha: 0.35 + bassGlow * 0.50,
                    ),
                    blurRadius: 24 + bassGlow * 28,
                    spreadRadius: bassGlow * 8,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: thumbUrl != null
                    ? CachedNetworkImage(
                        imageUrl: thumbUrl,
                        fit: BoxFit.cover,
                        errorWidget: (_, _, _) => _artFallback(),
                      )
                    : _artFallback(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _artFallback() {
    return Container(
      color: VibeColors.surfaceElevated,
      child: const Center(
        child: Icon(Icons.music_note_rounded, size: 72, color: Colors.white30),
      ),
    );
  }

  Widget _smallFallback() {
    return Container(
      width: 44,
      height: 44,
      color: VibeColors.surfaceElevated,
      child: const Icon(Icons.music_note_rounded, color: Colors.white54),
    );
  }

  /// Rich Track Action Sheet matching `ss/Screenshot_20261214_162142_hidara.jpg`.
  void _showTrackOptions(BuildContext context, WidgetRef ref) {
    final track = ref.read(queueControllerProvider).currentTrack;
    if (track == null) return;
    showTrackOptionsForTrack(
      context,
      ref,
      track,
      onOpenLyricsSource: () => _showLyricsSourceSheet(context),
    );
  }


  /// Opens the Lyrics & Translation Menu (`SS/lyrics.jpg`) on Desktop & Mobile!
  Future<void> _showLyricsTranslateMenu(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF101015),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => Consumer(
        builder: (ctx, ref, _) {
          final settings = ref.watch(appSettingsProvider);
          final notifier = ref.read(appSettingsProvider.notifier);
          final accent = settings.accent.color;
          final lyrics = ref.watch(queueControllerProvider).currentLyrics;

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Lyrics & Translation',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 14),
                  OledSectionCard(
                    children: [
                      SwitchListTile(
                        secondary: const SettingsIconBadge(
                          icon: Icons.translate_rounded,
                          color: Color(0xFF2196F3),
                        ),
                        title: const Text('Translate'),
                        subtitle: const Text(
                          'A translation under each line',
                          style: TextStyle(
                            color: VibeColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                        value: settings.translateLyrics &&
                            settings.translateLanguage != LyricsLanguage.off,
                        onChanged: (v) {
                          if (v &&
                              settings.translateLanguage ==
                                  LyricsLanguage.off) {
                            notifier.setTranslateLanguage(
                              LyricsLanguage.sinhala,
                            );
                          } else {
                            notifier.setTranslateLyrics(v);
                          }
                        },
                      ),
                      const Divider(),
                      ListTile(
                        leading: const SettingsIconBadge(
                          icon: Icons.language_rounded,
                          color: Color(0xFF26A69A),
                        ),
                        title: const Text('Translate into'),
                        trailing: Text(
                          settings.translateLanguage.label,
                          style: TextStyle(
                            color: accent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        onTap: () => _showLanguagePicker(
                          ctx,
                          title: 'Translate into',
                          current: settings.translateLanguage,
                          onSelect: notifier.setTranslateLanguage,
                        ),
                      ),
                      const Divider(),
                      SwitchListTile(
                        secondary: const SettingsIconBadge(
                          icon: Icons.record_voice_over_rounded,
                          color: Color(0xFF8B5CF6),
                        ),
                        title: const Text('Pronunciation'),
                        subtitle: const Text(
                          'Sing foreign lyrics phonetically in your language',
                          style: TextStyle(
                            color: VibeColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                        value: settings.pronounceLyrics &&
                            settings.pronounceLanguage != LyricsLanguage.off,
                        onChanged: (v) {
                          if (v &&
                              settings.pronounceLanguage ==
                                  LyricsLanguage.off) {
                            notifier.setPronounceLanguage(
                              LyricsLanguage.sinhala,
                            );
                          } else {
                            notifier.setPronounceLyrics(v);
                          }
                        },
                      ),
                      const Divider(),
                      ListTile(
                        leading: const SettingsIconBadge(
                          icon: Icons.record_voice_over_rounded,
                          color: Color(0xFF6366F1),
                        ),
                        title: const Text('Pronounce in'),
                        trailing: Text(
                          settings.pronounceLanguage.label,
                          style: TextStyle(
                            color: accent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        onTap: () => _showLanguagePicker(
                          ctx,
                          title: 'Pronounce in',
                          current: settings.pronounceLanguage,
                          onSelect: notifier.setPronounceLanguage,
                        ),
                      ),
                      const Divider(),
                      SwitchListTile(
                        secondary: const SettingsIconBadge(
                          icon: Icons.format_quote_rounded,
                          color: Color(0xFFFFA000),
                        ),
                        title: const Text('Romanise'),
                        value: settings.romaniseLyrics,
                        onChanged: notifier.setRomaniseLyrics,
                      ),
                      if (lyrics != null && !lyrics.isEmpty) ...[
                        const Divider(),
                        ListTile(
                          leading: const SettingsIconBadge(
                            icon: Icons.copy_rounded,
                            color: Color(0xFFFF3366),
                          ),
                          title: const Text('Copy lyrics'),
                          onTap: () {
                            Clipboard.setData(
                              ClipboardData(
                                text: lyrics.lines
                                    .map((l) => l.text)
                                    .join('\n'),
                              ),
                            );
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Lyrics copied to clipboard!'),
                              ),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _showLanguagePicker(
    BuildContext context, {
    required String title,
    required LyricsLanguage current,
    required Future<void> Function(LyricsLanguage) onSelect,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF14141A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: 440,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Expanded(
                child: ListView.separated(
                  itemCount: LyricsLanguage.values.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final lang = LyricsLanguage.values[i];
                    final sel = lang == current;
                    return ListTile(
                      title: Text(
                        lang.label,
                        style: TextStyle(
                          fontWeight: sel ? FontWeight.w800 : FontWeight.w400,
                        ),
                      ),
                      trailing: sel
                          ? const Icon(Icons.check_rounded, color: Colors.white)
                          : null,
                      onTap: () async {
                        await onSelect(lang);
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Dedicated Lyrics Source Picker showing active source + instant switching!
  Future<void> _showLyricsSourceSheet(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF101015),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => Consumer(
        builder: (ctx, ref, _) {
          final settings = ref.watch(appSettingsProvider);
          final notifier = ref.read(appSettingsProvider.notifier);
          final queue = ref.watch(queueControllerProvider);
          final accent = settings.accent.color;
          final activeSrc = queue.currentLyrics?.source;

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Lyrics source',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    activeSrc != null
                        ? 'Currently playing from: $activeSrc'
                        : 'No lyrics loaded for current track',
                    style: TextStyle(
                      color: accent,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: LyricsSourcePreference.values.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final src = LyricsSourcePreference.values[i];
                        final isPref = src == settings.lyricsSource;
                        final isLive = activeSrc != null &&
                            activeSrc.toLowerCase() == src.label.toLowerCase();
                        return ListTile(
                          title: Text(
                            src.label,
                            style: TextStyle(
                              fontWeight:
                                  isPref ? FontWeight.w800 : FontWeight.w400,
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (isLive)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: accent.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    'Active',
                                    style: TextStyle(
                                      color: accent,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              if (isPref) ...[
                                const SizedBox(width: 8),
                                Icon(Icons.check_rounded, color: accent),
                              ],
                            ],
                          ),
                          onTap: () async {
                            await notifier.setLyricsSource(src);
                            final curIdx = queue.currentIndex;
                            if (curIdx >= 0) {
                              unawaited(
                                ref
                                    .read(queueControllerProvider.notifier)
                                    .jumpToIndex(curIdx),
                              );
                            }
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Cinematic Widescreen Desktop Now Playing UI (`>= 840px`, Requirement 8!)
  Widget _buildDesktopCinemaPlayer({
    required BuildContext context,
    required MusicTrack? track,
    required ResolvedAudioStream? stream,
    required String title,
    required String artist,
    required String? thumbUrl,
    required Color bgTint,
    required Color accent,
    required bool playing,
    required bool buffering,
    required bool bassActive,
    required double currentMs,
    required double maxMs,
    required Duration remaining,
    required String qualityText,
    required bool showBestPart,
    required PlaybackQueueState queue,
    required QueueController controller,
    required dynamic core,
    required AppSettingsState settings,
  }) {
    final activeSource = queue.currentLyrics?.source;

    return Scaffold(
      key: const Key('now_playing_sheet'),
      backgroundColor: Colors.black,
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(-0.45, -0.25),
            radius: 1.25,
            colors: [
              bgTint.withValues(alpha: 0.85),
              Color.lerp(Colors.black, bgTint, 0.35)!,
              const Color(0xFF06060A),
            ],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(32, 16, 32, 24),
            child: Column(
              children: [
                // Top Cinematic Action Bar
                Row(
                  children: [
                    GlassCircleButton(
                      icon: Icons.keyboard_arrow_down_rounded,
                      tooltip: 'Minimize player',
                      size: 42,
                      iconSize: 26,
                      liteMode: settings.effectiveLiteMode,
                      onTap: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 14),
                    Text(
                      queue.sourceLabel.toUpperCase(),
                      style: const TextStyle(
                        color: VibeColors.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const Spacer(),
                    if (activeSource != null)
                      InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => _showLyricsSourceSheet(context),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.16),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.format_quote_rounded,
                                size: 15,
                                color: accent,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                activeSource,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(width: 10),
                    GlassCircleButton(
                      icon: Icons.translate_rounded,
                      tooltip: 'Translate & Pronunciation',
                      size: 40,
                      iconSize: 20,
                      isActive:
                          settings.translateLyrics || settings.pronounceLyrics,
                      activeColor: accent,
                      liteMode: settings.effectiveLiteMode,
                      onTap: () => _showLyricsTranslateMenu(context),
                    ),
                    const SizedBox(width: 8),
                    GlassCircleButton(
                      icon: Icons.devices_rounded,
                      tooltip: 'Connect & VibeJam',
                      size: 40,
                      iconSize: 20,
                      liteMode: settings.effectiveLiteMode,
                      onTap: () => showVibeConnectDialog(context),
                    ),
                    const SizedBox(width: 8),
                    if (track != null)
                      GlassCircleButton(
                        icon: Icons.download_rounded,
                        tooltip: 'Download with VeloGrab',
                        size: 40,
                        iconSize: 20,
                        liteMode: settings.effectiveLiteMode,
                        onTap: () => ExternalDownloaderService.handoffTrackDownload(
                          context,
                          track,
                        ),
                      ),
                    const SizedBox(width: 8),
                    GlassCircleButton(
                      icon: Icons.more_horiz_rounded,
                      tooltip: 'More options',
                      size: 40,
                      iconSize: 20,
                      liteMode: settings.effectiveLiteMode,
                      onTap: () => _showTrackOptions(context, ref),
                    ),
                  ],
                ),
                const SizedBox(height: 22),

                // Main Widescreen Split: Left = Artwork + Controls | Right = Live Lyrics / Queue / FX
                Expanded(
                  child: Row(
                    children: [
                      // Left Pane (46% width)
                      Expanded(
                        flex: 46,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _SmoothBassScale(
                              targetNotifier: _bassPunchNotifier,
                              active: bassActive,
                              maxScaleDelta: 0.08,
                              child: Container(
                                width: 340,
                                height: 340,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(28),
                                  boxShadow: [
                                    BoxShadow(
                                      color: bgTint.withValues(alpha: 0.65),
                                      blurRadius: 56,
                                      spreadRadius: 6,
                                      offset: const Offset(0, 18),
                                    ),
                                  ],
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(28),
                                  child: thumbUrl != null
                                      ? CachedNetworkImage(
                                          imageUrl: thumbUrl,
                                          fit: BoxFit.cover,
                                          errorWidget: (_, _, _) => Container(
                                            color: VibeColors.surfaceElevated,
                                          ),
                                        )
                                      : Container(
                                          color: VibeColors.surfaceElevated,
                                          child: const Icon(
                                            Icons.music_note_rounded,
                                            size: 72,
                                            color: Colors.white54,
                                          ),
                                        ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 26),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 420),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 22,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              artist,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: VibeColors.textSecondary,
                                                fontSize: 15,
                                              ),
                                            ),
                                            Builder(
                                              builder: (_) {
                                                final lyr = queue.currentLyrics;
                                                if (lyr == null || lyr.isEmpty) {
                                                  return const SizedBox.shrink();
                                                }
                                                final idx = lyr.isSynced
                                                    ? LrcParser.activeLineIndexAt(
                                                        lyr.lines,
                                                        currentMs.round(),
                                                      )
                                                    : 0;
                                                final lineText = idx >= 0 &&
                                                        idx < lyr.lines.length
                                                    ? lyr.lines[idx].text
                                                    : lyr.lines.first.text;
                                                return Padding(
                                                  padding: const EdgeInsets.only(
                                                    top: 6,
                                                  ),
                                                  child: AnimatedSwitcher(
                                                    duration: const Duration(
                                                      milliseconds: 240,
                                                    ),
                                                    child: Row(
                                                      key: ValueKey(lineText),
                                                      children: [
                                                        Icon(
                                                          Icons.lyrics_rounded,
                                                          size: 14,
                                                          color: accent,
                                                        ),
                                                        const SizedBox(width: 6),
                                                        Expanded(
                                                          child: Text(
                                                            lineText,
                                                            maxLines: 1,
                                                            overflow: TextOverflow
                                                                .ellipsis,
                                                            style: TextStyle(
                                                              color: Colors.white
                                                                  .withValues(
                                                                alpha: 0.88,
                                                              ),
                                                              fontSize: 13,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                );
                                              },
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        onPressed: () => unawaited(
                                          controller.toggleLikeCurrent(),
                                        ),
                                        icon: Icon(
                                          queue.isCurrentLiked
                                              ? Icons.favorite_rounded
                                              : Icons.favorite_border_rounded,
                                          color: queue.isCurrentLiked
                                              ? accent
                                              : Colors.white70,
                                          size: 26,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Slider(
                                    value: currentMs,
                                    max: maxMs,
                                    onChanged: (v) =>
                                        setState(() => _dragSeekMs = v),
                                    onChangeEnd: (v) {
                                      setState(() => _dragSeekMs = null);
                                      unawaited(
                                        core?.seek(
                                          Duration(milliseconds: v.round()),
                                        ),
                                      );
                                    },
                                  ),
                                  Row(
                                    children: [
                                      Text(
                                        _fmt(
                                          Duration(
                                            milliseconds: currentMs.round(),
                                          ),
                                        ),
                                        style: const TextStyle(
                                          color: VibeColors.textSecondary,
                                          fontSize: 12,
                                        ),
                                      ),
                                      const Spacer(),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white
                                              .withValues(alpha: 0.1),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          qualityText,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      if (showBestPart) ...[
                                        const SizedBox(width: 8),
                                        InkWell(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          onTap: () => unawaited(
                                            controller.jumpToBestPart(),
                                          ),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 9,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color:
                                                  accent.withValues(alpha: 0.24),
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Text(
                                              'Best',
                                              style: TextStyle(
                                                color: accent,
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                      const Spacer(),
                                      Text(
                                        '-${_fmt(remaining)}',
                                        style: const TextStyle(
                                          color: VibeColors.textSecondary,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 16),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceEvenly,
                                    children: [
                                      IconButton(
                                        onPressed: controller.toggleShuffle,
                                        icon: Icon(
                                          Icons.shuffle_rounded,
                                          color: queue.shuffleEnabled
                                              ? accent
                                              : Colors.white70,
                                        ),
                                      ),
                                      IconButton(
                                        iconSize: 34,
                                        onPressed: () =>
                                            unawaited(controller.skipPrevious()),
                                        icon: const Icon(
                                          Icons.skip_previous_rounded,
                                          color: Colors.white,
                                        ),
                                      ),
                                      FilledButton(
                                        style: FilledButton.styleFrom(
                                          shape: const CircleBorder(),
                                          padding: const EdgeInsets.all(18),
                                          backgroundColor: Colors.white,
                                          foregroundColor: Colors.black,
                                        ),
                                        onPressed: () =>
                                            unawaited(core?.playOrPause()),
                                        child: buffering
                                            ? const SizedBox(
                                                width: 28,
                                                height: 28,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2.5,
                                                  color: Colors.black,
                                                ),
                                              )
                                            : Icon(
                                                playing
                                                    ? Icons.pause_rounded
                                                    : Icons.play_arrow_rounded,
                                                size: 32,
                                              ),
                                      ),
                                      IconButton(
                                        iconSize: 34,
                                        onPressed: () =>
                                            unawaited(controller.skipNext()),
                                        icon: const Icon(
                                          Icons.skip_next_rounded,
                                          color: Colors.white,
                                        ),
                                      ),
                                      IconButton(
                                        onPressed: controller.cycleRepeatMode,
                                        icon: Icon(
                                          queue.repeatMode ==
                                                  QueueRepeatMode.one
                                              ? Icons.repeat_one_rounded
                                              : Icons.repeat_rounded,
                                          color: queue.repeatMode !=
                                                  QueueRepeatMode.off
                                              ? accent
                                              : Colors.white70,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(width: 28),

                      // Right Pane (54% width): Frosted Glass Tabs for Lyrics | Up Next | Sound Effects
                      Expanded(
                        flex: 54,
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.34),
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.12),
                            ),
                          ),
                          padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  for (final item in const [
                                    (0, 'Lyrics'),
                                    (1, 'Up Next'),
                                    (2, 'Sound Effects'),
                                  ])
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                      ),
                                      child: ChoiceChip(
                                        label: Text(item.$2),
                                        selected: _desktopRightTab == item.$1,
                                        selectedColor: Colors.white,
                                        labelStyle: TextStyle(
                                          color: _desktopRightTab == item.$1
                                              ? Colors.black
                                              : Colors.white70,
                                          fontWeight: FontWeight.w700,
                                        ),
                                        backgroundColor:
                                            Colors.white.withValues(alpha: 0.08),
                                        onSelected: (_) => setState(
                                          () => _desktopRightTab = item.$1,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Expanded(
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 260),
                                  child: switch (_desktopRightTab) {
                                    0 => SyncedLyricsBody(
                                        key: const ValueKey('desk_np_lyrics'),
                                        accent: accent,
                                      ),
                                    1 => const QueueListBody(
                                        key: ValueKey('desk_np_queue'),
                                      ),
                                    _ => const SoundEffectsBody(
                                        key: ValueKey('desk_np_fx'),
                                      ),
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? Colors.white.withValues(alpha: 0.2) : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : Colors.white.withValues(alpha: 0.65),
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.iconColor = Colors.white,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: VibeColors.surfaceElevated,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: iconColor, size: 22),
                const SizedBox(height: 6),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Reusable Synced Lyrics viewer supporting BOTH:
/// - `LyricsVisualStyle.blurFocus` (default, matching `ss/Screenshot_20261214_145633_hidara.jpg`:
///   bold crisp active line with translation/romanisation, surrounding lines softly blurred & faded)
/// - `LyricsVisualStyle.glowBar` (vertical glowing accent bar + tinted card)
/// Automatically degrades blur in Lite Mode for locked 60 fps.
class SyncedLyricsBody extends ConsumerStatefulWidget {
  const SyncedLyricsBody({
    super.key,
    required this.accent,
    this.onInteraction,
  });

  final Color accent;
  final VoidCallback? onInteraction;

  @override
  ConsumerState<SyncedLyricsBody> createState() => _SyncedLyricsBodyState();
}

class _SyncedLyricsBodyState extends ConsumerState<SyncedLyricsBody> {
  final ScrollController _scrollController = ScrollController();
  final Map<int, GlobalKey> _lineKeys = {};
  final LyricsTranslatorService _translator = LyricsTranslatorService();

  int _lastScrolledIdx = -1;
  String? _lastTrackId;
  String? _lastTranslatedKey;
  String? _lastPronouncedKey;
  Map<int, String> _translations = const {};
  Map<int, String> _pronunciations = const {};
  bool _userDragging = false;
  Timer? _resumeAutoScrollTimer;

  @override
  void dispose() {
    _resumeAutoScrollTimer?.cancel();
    _translator.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  GlobalKey _keyForLine(int index) =>
      _lineKeys.putIfAbsent(index, GlobalKey.new);

  void _scheduleAutoScroll(int activeIdx) {
    if (_userDragging || activeIdx < 0 || activeIdx == _lastScrolledIdx) return;
    _lastScrolledIdx = activeIdx;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _userDragging) return;
      final ctx = _lineKeys[activeIdx]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.32,
          duration: const Duration(milliseconds: 680),
          curve: Curves.easeInOutCubicEmphasized,
        );
      }
    });
  }

  void _onUserScrollStart() {
    _userDragging = true;
    _resumeAutoScrollTimer?.cancel();
    widget.onInteraction?.call();
  }

  void _onUserScrollEnd() {
    _resumeAutoScrollTimer?.cancel();
    _resumeAutoScrollTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        _userDragging = false;
        _lastScrolledIdx = -1;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final queue = ref.watch(queueControllerProvider);
    final core = ref.watch(playerCoreProvider);
    final settings = ref.watch(appSettingsProvider);
    final liteMode = settings.effectiveLiteMode;
    final position = ref.watch(positionProvider).asData?.value ?? Duration.zero;
    final lyrics = queue.currentLyrics;
    final accent = widget.accent;

    if (queue.currentTrack?.id != _lastTrackId) {
      _lastTrackId = queue.currentTrack?.id;
      _lastScrolledIdx = -1;
      _translations = const {};
      _pronunciations = const {};
      _lastTranslatedKey = null;
      _lastPronouncedKey = null;
      _lineKeys.clear();
    }

    final transLang = settings.translateLanguage;
    final transKey = '$_lastTrackId|${transLang.code}';
    if (settings.translateLyrics &&
        transLang != LyricsLanguage.off &&
        lyrics != null &&
        !lyrics.isEmpty &&
        _lastTrackId != null &&
        _lastTranslatedKey != transKey) {
      _lastTranslatedKey = transKey;
      unawaited(
        _translator
            .translateLines(
              _lastTrackId!,
              lyrics.lines.map((l) => l.text).toList(),
              targetLang: transLang.code,
            )
            .then((map) {
          if (mounted && _lastTrackId == queue.currentTrack?.id) {
            setState(() => _translations = map);
          }
        }),
      );
    }

    final pronLang = settings.pronounceLanguage;
    final pronKey = '$_lastTrackId|${pronLang.code}';
    if (settings.pronounceLyrics &&
        pronLang != LyricsLanguage.off &&
        lyrics != null &&
        !lyrics.isEmpty &&
        _lastTrackId != null &&
        _lastPronouncedKey != pronKey) {
      _lastPronouncedKey = pronKey;
      unawaited(
        _translator
            .pronounceLines(
              _lastTrackId!,
              lyrics.lines.map((l) => l.text).toList(),
              targetLang: pronLang,
            )
            .then((map) {
          if (mounted && _lastTrackId == queue.currentTrack?.id) {
            setState(() => _pronunciations = map);
          }
        }),
      );
    }

    if (queue.currentTrack == null) {
      return const Center(
        child: Text(
          'Play a song to view synced lyrics.',
          style: TextStyle(color: VibeColors.textSecondary),
        ),
      );
    }

    if (queue.lyricsLoading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: accent, strokeWidth: 2.5),
            const SizedBox(height: 12),
            const Text(
              'Loading synced lyrics...',
              style: TextStyle(color: VibeColors.textSecondary, fontSize: 13),
            ),
          ],
        ),
      );
    }

    if (lyrics == null || lyrics.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            settings.lyricsSource == LyricsSourcePreference.auto
                ? 'No synced lyrics found for this track yet.'
                : 'No lyrics found from ${settings.lyricsSource.label}.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: VibeColors.textSecondary,
              fontSize: 14,
            ),
          ),
        ),
      );
    }

    final activeIdx = lyrics.isSynced
        ? LrcParser.activeLineIndexAt(lyrics.lines, position.inMilliseconds)
        : -1;

    if (lyrics.isSynced && activeIdx >= 0) {
      _scheduleAutoScroll(activeIdx);
    }

    return ShaderMask(
      shaderCallback: (bounds) => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.transparent,
          Colors.white,
          Colors.white,
          Colors.transparent,
        ],
        stops: [0.0, 0.08, 0.88, 1.0],
      ).createShader(bounds),
      blendMode: BlendMode.dstIn,
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is ScrollStartNotification &&
              notification.dragDetails != null) {
            _onUserScrollStart();
          } else if (notification is ScrollEndNotification && _userDragging) {
            _onUserScrollEnd();
          }
          return false;
        },
        child: SingleChildScrollView(
          controller: _scrollController,
          padding: const EdgeInsets.symmetric(vertical: 54),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var index = 0; index < lyrics.lines.length; index++)
                _buildLyricLine(
                  index: index,
                  line: lyrics.lines[index],
                  nextLineStartMs: index + 1 < lyrics.lines.length
                      ? lyrics.lines[index + 1].startMs
                      : null,
                  positionMs: position.inMilliseconds,
                  activeIdx: activeIdx,
                  style: settings.lyricsStyle,
                  liteMode: liteMode,
                  accent: accent,
                  romanised: settings.romaniseLyrics
                      ? LyricsRomaniser.romanise(lyrics.lines[index].text)
                      : null,
                  pronounced: settings.pronounceLyrics &&
                          settings.pronounceLanguage != LyricsLanguage.off
                      ? _pronunciations[index]
                      : null,
                  translated: settings.translateLyrics &&
                          settings.translateLanguage != LyricsLanguage.off
                      ? _translations[index]
                      : null,
                  onTap: lyrics.lines[index].startMs != null
                      ? () {
                          _userDragging = false;
                          _lastScrolledIdx = -1;
                          widget.onInteraction?.call();
                          unawaited(
                            core?.seek(
                              Duration(
                                milliseconds: lyrics.lines[index].startMs!,
                              ),
                            ),
                          );
                        }
                      : null,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLyricLine({
    required int index,
    required LyricLine line,
    required int? nextLineStartMs,
    required int positionMs,
    required int activeIdx,
    required LyricsVisualStyle style,
    required bool liteMode,
    required Color accent,
    required String? romanised,
    required String? pronounced,
    required String? translated,
    required VoidCallback? onTap,
  }) {
    final isActive = index == activeIdx;
    final isPast = activeIdx >= 0 && index < activeIdx;
    final distance = activeIdx < 0 ? 0 : (index - activeIdx).abs();

    // ── STYLE 1: BLUR FOCUS (Default, matching ss/Screenshot_20261214_145633) ──
    if (style == LyricsVisualStyle.blurFocus) {
      final blurSigma = (!liteMode && activeIdx >= 0 && !isActive)
          ? (distance * 1.15).clamp(0.0, 3.8)
          : 0.0;

      final primaryStyle = TextStyle(
        color: Colors.white,
        fontSize: isActive ? 27 : 23,
        fontWeight: FontWeight.w800,
        height: 1.24,
        letterSpacing: -0.4,
      );

      Widget lineContent = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isActive)
            _BouncingWordLine(
              line: line,
              nextLineStartMs: nextLineStartMs,
              positionMs: positionMs,
              fontSize: 27,
              accent: accent,
            )
          else
            Text(line.text, style: primaryStyle),
          if (pronounced != null) ...[
            const SizedBox(height: 5),
            Text(
              pronounced,
              style: TextStyle(
                color: Colors.white.withValues(alpha: isActive ? 0.90 : 0.55),
                fontSize: isActive ? 16.5 : 14.5,
                fontWeight: FontWeight.w500,
                height: 1.35,
              ),
            ),
          ],
          if (translated != null) ...[
            const SizedBox(height: 6),
            Text(
              translated,
              style: TextStyle(
                color: Colors.white.withValues(alpha: isActive ? 0.92 : 0.65),
                fontSize: isActive ? 17 : 15,
                fontWeight: FontWeight.w500,
                height: 1.35,
              ),
            ),
          ],
          if (romanised != null) ...[
            const SizedBox(height: 4),
            Text(
              romanised,
              style: TextStyle(
                color: accent.withValues(alpha: isActive ? 0.95 : 0.65),
                fontSize: isActive ? 15 : 13.5,
                fontStyle: FontStyle.italic,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      );

      if (blurSigma > 0.2) {
        lineContent = ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: lineContent,
        );
      }

      return Container(
        key: _keyForLine(index),
        margin: const EdgeInsets.symmetric(vertical: 12),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: AnimatedOpacity(
            opacity: isActive ? 1.0 : (isPast ? 0.34 : 0.50),
            duration: const Duration(milliseconds: 300),
            child: AnimatedScale(
              scale: isActive ? 1.02 : 0.96,
              alignment: Alignment.centerLeft,
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              child: lineContent,
            ),
          ),
        ),
      );
    }

    // ── STYLE 2: GLOW BAR (Previous style preserved for user choice!) ─────────
    final baseStyle = TextStyle(
      color: Colors.white,
      fontSize: isActive ? 22 : 17.5,
      fontWeight: isActive ? FontWeight.w800 : FontWeight.w600,
      height: 1.38,
      shadows: isActive
          ? [Shadow(color: accent.withValues(alpha: 0.65), blurRadius: 18)]
          : null,
    );

    return Container(
      key: _keyForLine(index),
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.fromLTRB(
            isActive ? 14 : 6,
            isActive ? 12 : 8,
            10,
            isActive ? 12 : 8,
          ),
          decoration: BoxDecoration(
            color:
                isActive ? accent.withValues(alpha: 0.12) : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                width: isActive ? 3.5 : 0,
                height: isActive ? 26 : 0,
                margin: EdgeInsets.only(right: isActive ? 12 : 0),
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Expanded(
                child: AnimatedOpacity(
                  opacity: isActive ? 1.0 : (isPast ? 0.36 : 0.58),
                  duration: const Duration(milliseconds: 260),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (isActive)
                        _BouncingWordLine(
                          line: line,
                          nextLineStartMs: nextLineStartMs,
                          positionMs: positionMs,
                          fontSize: 22,
                          accent: accent,
                        )
                      else
                        Text(line.text, style: baseStyle),
                      if (romanised != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          romanised,
                          style: TextStyle(
                            color: accent.withValues(alpha: 0.88),
                            fontSize: 13,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                      if (pronounced != null) ...[
            const SizedBox(height: 5),
            Text(
              pronounced,
              style: TextStyle(
                color: Colors.white.withValues(alpha: isActive ? 0.90 : 0.55),
                fontSize: isActive ? 16.5 : 14.5,
                fontWeight: FontWeight.w500,
                height: 1.35,
              ),
            ),
          ],
          if (translated != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          translated,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.65),
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


/// Renders an active lyric line with a **60fps liquid-smooth left-to-right
/// karaoke gradient sweep** (matching `ss/video.mp4` pixel-for-pixel!).
/// Interpolates playback position at 60fps between mpv position ticks so words
/// glide seamlessly without chopping, bouncing, or sticking during pauses.
class _BouncingWordLine extends StatefulWidget {
  const _BouncingWordLine({
    required this.line,
    required this.nextLineStartMs,
    required this.positionMs,
    required this.fontSize,
    required this.accent,
    this.isPlaying = true,
  });

  final LyricLine line;
  final int? nextLineStartMs;
  final int positionMs;
  final double fontSize;
  final Color accent;
  final bool isPlaying;

  @override
  State<_BouncingWordLine> createState() => _BouncingWordLineState();
}

class _BouncingWordLineState extends State<_BouncingWordLine>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  int _anchorPosMs = 0;
  DateTime _anchorWall = DateTime.now();
  double _liveMs = 0;

  @override
  void initState() {
    super.initState();
    _anchorPosMs = widget.positionMs;
    _anchorWall = DateTime.now();
    _liveMs = widget.positionMs.toDouble();
    _ticker = createTicker(_onTick);
    if (widget.isPlaying) {
      _ticker.start();
    }
  }

  @override
  void didUpdateWidget(covariant _BouncingWordLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.positionMs != oldWidget.positionMs ||
        widget.line.text != oldWidget.line.text) {
      _anchorPosMs = widget.positionMs;
      _anchorWall = DateTime.now();
      // Snap immediately on seeks or line changes; otherwise stay monotonic.
      if ((widget.positionMs - _liveMs).abs() > 380 ||
          widget.line.text != oldWidget.line.text) {
        _liveMs = widget.positionMs.toDouble();
      }
    }
    if (widget.isPlaying && !_ticker.isActive) {
      _anchorWall = DateTime.now();
      _ticker.start();
    } else if (!widget.isPlaying && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _onTick(Duration _) {
    final elapsed = DateTime.now().difference(_anchorWall).inMilliseconds;
    // Cap extrapolation to 600ms past last mpv tick so pausing/buffering stops cleanly.
    final next = _anchorPosMs + elapsed.clamp(0, 600).toDouble();
    if ((next - _liveMs).abs() >= 10) {
      setState(() => _liveMs = next);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final line = widget.line;
    final List<({String text, int startMs, int endMs})> tokens;
    if (line.hasWordSync) {
      tokens = line.words
          .map((w) => (
                text: w.text.trim(),
                startMs: w.startMs,
                endMs: math.max(w.startMs + 80, w.endMs),
              ))
          .where((t) => t.text.isNotEmpty)
          .toList();
    } else {
      final rawWords =
          line.text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
      final lineStart = line.startMs ?? widget.positionMs;
      final rawSpan = (widget.nextLineStartMs != null &&
              widget.nextLineStartMs! > lineStart)
          ? ((widget.nextLineStartMs! - lineStart) * 0.88).round()
          : rawWords.length * 320;
      final totalDur = rawSpan.clamp(
        math.max(500, rawWords.length * 140),
        math.max(1200, rawWords.length * 500),
      );
      final totalWeight = rawWords.fold<int>(0, (s, w) => s + w.length + 1);
      var cursor = lineStart.toDouble();
      tokens = [];
      for (final w in rawWords) {
        final wDur = totalWeight > 0
            ? (totalDur * ((w.length + 1) / totalWeight))
            : 280.0;
        final start = cursor.round();
        final end = (cursor + math.max(90.0, wDur)).round();
        tokens.add((text: w, startMs: start, endMs: end));
        cursor += wDur;
      }
    }

    return RepaintBoundary(
      child: Wrap(
        spacing: widget.fontSize * 0.25,
        runSpacing: 3,
        children: [
          for (final token in tokens)
            _KaraokeSweepWord(
              text: token.text,
              progress: token.endMs > token.startMs
                  ? ((_liveMs - token.startMs) / (token.endMs - token.startMs))
                      .clamp(0.0, 1.0)
                  : (_liveMs >= token.startMs ? 1.0 : 0.0),
              fontSize: widget.fontSize,
            ),
        ],
      ),
    );
  }
}

/// Paints a single word with a soft-edged left-to-right white-over-grey
/// karaoke gradient fill (matching `ss/video.mp4`).
class _KaraokeSweepWord extends StatelessWidget {
  const _KaraokeSweepWord({
    required this.text,
    required this.progress,
    required this.fontSize,
  });

  final String text;
  final double progress;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: Colors.white,
      fontSize: fontSize,
      fontWeight: FontWeight.w800,
      height: 1.25,
      letterSpacing: -0.3,
    );

    if (progress <= 0.001) {
      return Text(
        text,
        style: style.copyWith(color: Colors.white.withValues(alpha: 0.36)),
      );
    }
    if (progress >= 0.999) {
      return Text(text, style: style);
    }

    // Soft feathered transition edge (~14% of word width) gliding left-to-right
    final feather = 0.14;
    final leftStop = (progress - feather).clamp(0.0, 1.0);
    final rightStop = (progress + feather).clamp(0.0, 1.0);

    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          Colors.white,
          Colors.white,
          Colors.white.withValues(alpha: 0.36),
          Colors.white.withValues(alpha: 0.36),
        ],
        stops: [0.0, leftStop, rightStop, 1.0],
      ).createShader(bounds),
      child: Text(text, style: style),
    );
  }
}

/// Smoothly interpolates discrete FFT bass punches to a silky 60fps scale
/// transform inside an isolated [RepaintBoundary] (zero parent rebuilds!).
class _SmoothBassScale extends StatefulWidget {
  const _SmoothBassScale({
    required this.targetNotifier,
    required this.active,
    required this.maxScaleDelta,
    required this.child,
  });

  final ValueNotifier<double> targetNotifier;
  final bool active;
  final double maxScaleDelta;
  final Widget child;

  @override
  State<_SmoothBassScale> createState() => _SmoothBassScaleState();
}

class _SmoothBassScaleState extends State<_SmoothBassScale>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  double _current = 0.0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    if (widget.active) _ticker.start();
  }

  @override
  void didUpdateWidget(covariant _SmoothBassScale oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_ticker.isActive) {
      _ticker.start();
    } else if (!widget.active && _ticker.isActive) {
      _ticker.stop();
      if (_current != 0.0) setState(() => _current = 0.0);
    }
  }

  void _onTick(Duration _) {
    final target = widget.active ? widget.targetNotifier.value : 0.0;
    final lerpFactor = target > _current ? 0.38 : 0.16;
    final next = _current + (target - _current) * lerpFactor;
    if ((next - _current).abs() > 0.001) {
      setState(() => _current = next);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Transform.scale(
        scale: 1.0 + _current * widget.maxScaleDelta,
        alignment: Alignment.center,
        child: widget.child,
      ),
    );
  }
}

/// Shared frosted Player More menu UI used by the Now Playing More button,
/// Home shelves ("Song mixes", "Quick picks", "Trending songs for you"),
/// and Explore/Playlist/Artist track lists.
///
/// Includes: Like, Download (VeloGrab), Playlist, Share, **Go to Artist**,
/// Play next, Add to queue, Sleep timer, Sound effects, and Lyrics source.
void showTrackOptionsForTrack(
  BuildContext context,
  WidgetRef ref,
  MusicTrack track, {
  VoidCallback? onOpenLyricsSource,
}) {
  final queue = ref.read(queueControllerProvider);
  final controller = ref.read(queueControllerProvider.notifier);
  final accent = ref.read(appSettingsProvider).accent.color;
  final isCurrent = queue.currentTrack?.id == track.id;
  final isLiked = isCurrent ? queue.isCurrentLiked : track.isLiked;
  final primaryArtistName = track.artists.isNotEmpty
      ? track.artists.first.name
      : track.artistDisplay.split(',').first.trim();
  final primaryArtistId =
      track.artists.isNotEmpty ? track.artists.first.id : null;

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF141418),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: track.thumbnailUrl != null
                  ? CachedNetworkImage(
                      imageUrl: track.thumbnailUrl!,
                      width: 112,
                      height: 112,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => Container(
                        width: 112,
                        height: 112,
                        color: VibeColors.surfaceElevated,
                        child: const Icon(
                          Icons.music_note_rounded,
                          color: Colors.white54,
                          size: 40,
                        ),
                      ),
                    )
                  : Container(
                      width: 112,
                      height: 112,
                      color: VibeColors.surfaceElevated,
                      child: const Icon(
                        Icons.music_note_rounded,
                        color: Colors.white54,
                        size: 40,
                      ),
                    ),
            ),
            const SizedBox(height: 10),
            Text(
              track.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              track.artistDisplay,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: VibeColors.textSecondary,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 16),

            // 4 Quick Action Tiles: Like | Download | Playlist | Share
            Row(
              children: [
                _QuickActionTile(
                  icon: isLiked
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  iconColor: isLiked ? accent : Colors.white,
                  label: 'Like',
                  onTap: () {
                    Navigator.pop(ctx);
                    if (isCurrent) {
                      unawaited(controller.toggleLikeCurrent());
                    } else {
                      final db = ref.read(appDatabaseProvider);
                      if (db != null) {
                        unawaited(() async {
                          await db.upsertMusicTrack(track);
                          await db.toggleTrackLike(track.id);
                        }());
                      }
                    }
                  },
                ),
                const SizedBox(width: 8),
                _QuickActionTile(
                  icon: Icons.download_rounded,
                  iconColor: Colors.white,
                  label: 'Download',
                  onTap: () {
                    Navigator.pop(ctx);
                    unawaited(
                      ExternalDownloaderService.handoffTrackDownload(
                        context,
                        track,
                      ),
                    );
                  },
                ),
                const SizedBox(width: 8),
                _QuickActionTile(
                  icon: Icons.add_circle_outline_rounded,
                  label: 'Playlist',
                  onTap: () async {
                    Navigator.pop(ctx);
                    final db = ref.read(appDatabaseProvider);
                    if (db == null) return;
                    final playlists = await db.getAllPlaylists();
                    if (!context.mounted) return;
                    await showModalBottomSheet<void>(
                      context: context,
                      backgroundColor: VibeColors.surface,
                      shape: const RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.vertical(top: Radius.circular(24)),
                      ),
                      builder: (pCtx) => SafeArea(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Add to playlist',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 12),
                              if (playlists.isEmpty)
                                const Text(
                                  'No custom playlists yet. Create one in Library.',
                                  style: TextStyle(
                                    color: VibeColors.textSecondary,
                                  ),
                                )
                              else
                                for (final pl in playlists)
                                  ListTile(
                                    leading: const Icon(
                                      Icons.queue_music_rounded,
                                    ),
                                    title: Text(pl.name),
                                    onTap: () async {
                                      await db.upsertMusicTrack(track);
                                      await db.addTrackToPlaylist(
                                        pl.id,
                                        track.id,
                                      );
                                      if (pCtx.mounted) Navigator.pop(pCtx);
                                    },
                                  ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(width: 8),
                _QuickActionTile(
                  icon: Icons.share_rounded,
                  label: 'Share',
                  onTap: () async {
                    Navigator.pop(ctx);
                    final vid = track.effectiveVideoId;
                    final url = vid != null
                        ? 'https://music.youtube.com/watch?v=$vid'
                        : track.title;
                    await Clipboard.setData(ClipboardData(text: url));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Song link copied to clipboard!'),
                          backgroundColor: VibeColors.surfaceElevated,
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Action Rows
            OledSectionCard(
              children: [
                if (primaryArtistName.isNotEmpty) ...[
                  ListTile(
                    title: Text('Go to $primaryArtistName'),
                    trailing: const Icon(Icons.person_rounded),
                    onTap: () async {
                      Navigator.pop(ctx);
                      await _navigateToTrackArtist(
                        context,
                        ref,
                        artistName: primaryArtistName,
                        artistId: primaryArtistId,
                        fallbackThumb: track.thumbnailUrl,
                      );
                    },
                  ),
                  const Divider(),
                ],
                ListTile(
                  title: const Text('Play next'),
                  trailing: const Icon(Icons.playlist_play_rounded),
                  onTap: () {
                    controller.playNext(track);
                    Navigator.pop(ctx);
                  },
                ),
                const Divider(),
                ListTile(
                  title: const Text('Add to queue'),
                  trailing: const Icon(Icons.queue_music_rounded),
                  onTap: () {
                    controller.addToQueue(track);
                    Navigator.pop(ctx);
                  },
                ),
                const Divider(),
                ListTile(
                  title: const Text('Stop playing in'),
                  trailing: const Icon(Icons.bedtime_outlined),
                  onTap: () {
                    Navigator.pop(ctx);
                    showSleepTimerSheet(context, ref);
                  },
                ),
                const Divider(),
                ListTile(
                  title: const Text('Sound effects'),
                  trailing: const Icon(Icons.tune_rounded),
                  onTap: () {
                    Navigator.pop(ctx);
                    showSoundEffectsSheet(context);
                  },
                ),
                if (onOpenLyricsSource != null) ...[
                  const Divider(),
                  ListTile(
                    title: const Text('Lyrics source'),
                    subtitle: Text(
                      ref.read(queueControllerProvider).currentLyrics?.source ??
                          ref.read(appSettingsProvider).lyricsSource.label,
                      style: const TextStyle(
                        color: VibeColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    trailing: const Icon(Icons.format_quote_rounded),
                    onTap: () {
                      Navigator.pop(ctx);
                      onOpenLyricsSource();
                    },
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> _navigateToTrackArtist(
  BuildContext context,
  WidgetRef ref, {
  required String artistName,
  String? artistId,
  String? fallbackThumb,
}) async {
  String? resolvedId = artistId;
  String? resolvedThumb = fallbackThumb;
  if (resolvedId == null || resolvedId.isEmpty) {
    final client = ref.read(innerTubeClientProvider);
    if (client != null) {
      try {
        final res = await client.search(
          artistName,
          filter: SearchFilter.artists,
        );
        if (res.artists.isNotEmpty) {
          resolvedId = res.artists.first.id;
          resolvedThumb = res.artists.first.thumbnailUrl ?? fallbackThumb;
        }
      } catch (_) {}
    }
  }
  if (!context.mounted) return;
  if (resolvedId != null && resolvedId.isNotEmpty) {
    await openCollectionPage(
      context,
      kind: CollectionKind.artist,
      browseId: resolvedId,
      title: artistName,
      subtitle: 'Artist',
      thumbnailUrl: resolvedThumb,
    );
  } else {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Could not open artist page for $artistName'),
        backgroundColor: VibeColors.surfaceElevated,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
