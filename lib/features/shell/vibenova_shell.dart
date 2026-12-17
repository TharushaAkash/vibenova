import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/glass_widgets.dart';
import '../../app/theme.dart';
import '../../core/providers/player_providers.dart';
import '../../core/settings/app_settings.dart';
import '../../services/audio/queue_controller.dart';
import '../player/connect_and_jam_dialogs.dart';
import '../player/now_playing_sheet.dart';
import '../player/queue_sheet.dart';
import '../sound_fx/sound_effects_sheet.dart';

enum _DesktopSidePanel { none, queue, lyrics, soundFx }

/// Adaptive VibeNova application shell:
/// - Mobile (`< 840px`): Floating Liquid Glass pill nav (**Home**, **Explore**,
///   **Library**, **Ranks**) + detached circular **Search** button + floating
///   glass Mini-Player above the nav bar (tap/swipe-up opens Now Playing,
///   swipe left/right skips tracks).
/// - Desktop (`>= 840px`): Persistent Left Sidebar + Main Viewport + collapsible
///   Right Panel (real Queue & Synced Lyrics) + Full-width Bottom Glass Player
///   Bar + keyboard shortcuts (`Ctrl+Right`, `Ctrl+Left`, `Ctrl+K`, `Space`).
class VibeNovaShell extends ConsumerStatefulWidget {
  const VibeNovaShell({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<VibeNovaShell> createState() => _VibeNovaShellState();
}

class _VibeNovaShellState extends ConsumerState<VibeNovaShell> {
  _DesktopSidePanel _sidePanel = _DesktopSidePanel.none;
  bool _muted = false;
  bool _navCollapsed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final win = ref.read(windowsAdapterProvider);
      if (win != null) {
        win.onNext = () =>
            unawaited(ref.read(queueControllerProvider.notifier).skipNext());
        win.onPrevious = () => unawaited(
              ref.read(queueControllerProvider.notifier).skipPrevious(),
            );
      }
    });
  }

  void _goBranch(int index) {
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  void _togglePanel(_DesktopSidePanel target) {
    setState(() {
      _sidePanel = _sidePanel == target ? _DesktopSidePanel.none : target;
    });
  }

  bool _isTextFieldFocused() {
    final focus = FocusManager.instance.primaryFocus;
    if (focus == null || focus.context == null) return false;
    final w = focus.context!.widget;
    if (w is EditableText) return true;
    return focus.context!.findAncestorWidgetOfExactType<EditableText>() != null ||
        focus.context!.findAncestorWidgetOfExactType<TextField>() != null;
  }

  @override
  Widget build(BuildContext context) {
    // Surface playback errors cleanly as dark OLED snackbars.
    ref.listen<String?>(
      queueControllerProvider.select((s) => s.lastErrorMessage),
      (prev, next) {
        if (next != null && next.isNotEmpty && next != prev) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(next),
                backgroundColor: VibeColors.surfaceElevated,
                behavior: SnackBarBehavior.floating,
              ),
            );
          ref.read(queueControllerProvider.notifier).clearError();
        }
      },
    );

    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= kDesktopBreakpoint;
    final settings = ref.watch(appSettingsProvider);
    final liteMode = settings.effectiveLiteMode;
    final accent = settings.accent.color;

    if (isDesktop) {
      return _buildDesktopLayout(context, liteMode: liteMode, accent: accent);
    }
    return _buildMobileLayout(context, liteMode: liteMode, accent: accent);
  }

  // ── MOBILE LAYOUT (< 840px) ────────────────────────────────────────────────
  Widget _buildMobileLayout(
    BuildContext context, {
    required bool liteMode,
    required Color accent,
  }) {
    final currentIndex = widget.navigationShell.currentIndex;
    final queue = ref.watch(queueControllerProvider);
    final controller = ref.read(queueControllerProvider.notifier);
    final core = ref.watch(playerCoreProvider);
    final currentStream =
        ref.watch(currentStreamProvider).asData?.value ?? core?.currentStream;
    final isPlaying = ref.watch(isPlayingProvider).asData?.value ?? false;

    final track = queue.currentTrack;
    final hasActiveMedia = track != null || currentStream != null;
    final displayTitle = track?.title ?? currentStream?.title ?? '';
    final displayArtist =
        track?.artistDisplay ?? currentStream?.artist ?? 'YouTube Music';
    final displayThumb = track?.thumbnailUrl ?? currentStream?.thumbnailUrl;

    IconData activeTabIcon() => switch (currentIndex) {
          0 => Icons.home_rounded,
          1 => Icons.grid_view_rounded,
          2 => Icons.library_music_rounded,
          3 => Icons.emoji_events_rounded,
          _ => Icons.search_rounded,
        };

    return Scaffold(
      key: const Key('vibenova_mobile_shell'),
      backgroundColor: VibeColors.background,
      body: Stack(
        children: [
          Positioned.fill(
            child: NotificationListener<ScrollUpdateNotification>(
              onNotification: (notification) {
                if (notification.metrics.axis == Axis.vertical) {
                  final delta = notification.scrollDelta ?? 0.0;
                  final pixels = notification.metrics.pixels;
                  if (delta > 1.5 && pixels > 12 && !_navCollapsed) {
                    setState(() => _navCollapsed = true);
                  } else if ((delta < -3.0 || pixels <= 4) && _navCollapsed) {
                    setState(() => _navCollapsed = false);
                  }
                }
                return false;
              },
              child: widget.navigationShell,
            ),
          ),

          // Fixed-chrome floating Mini-Player + floating Pill Nav + detached Search.
          // Collapses into the compact `ss/nav.jpg` single-row bar on scroll down!
          Positioned(
            left: 14,
            right: 14,
            bottom: MediaQuery.paddingOf(context).bottom + 10,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: _navCollapsed
                  ? Row(
                      key: const ValueKey('mobile_collapsed_nav'),
                      children: [
                        GlassCircleButton(
                          icon: activeTabIcon(),
                          tooltip: 'Expand navigation',
                          size: 58,
                          iconSize: 25,
                          liteMode: liteMode,
                          isActive: true,
                          activeColor: accent,
                          onTap: () => setState(() => _navCollapsed = false),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: hasActiveMedia
                              ? GestureDetector(
                                  onTap: () => showNowPlayingSheet(context),
                                  child: GlassSurface(
                                    liteMode: liteMode,
                                    borderRadius: 30,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 7,
                                    ),
                                    child: Row(
                                      children: [
                                        ClipOval(
                                          child: displayThumb != null
                                              ? CachedNetworkImage(
                                                  imageUrl: displayThumb,
                                                  width: 42,
                                                  height: 42,
                                                  fit: BoxFit.cover,
                                                  errorWidget: (_, _, _) =>
                                                      Container(
                                                    width: 42,
                                                    height: 42,
                                                    color: VibeColors
                                                        .surfaceElevated,
                                                    child: const Icon(
                                                      Icons.music_note_rounded,
                                                      size: 20,
                                                    ),
                                                  ),
                                                )
                                              : Container(
                                                  width: 42,
                                                  height: 42,
                                                  color: VibeColors
                                                      .surfaceElevated,
                                                  child: const Icon(
                                                    Icons.music_note_rounded,
                                                    size: 20,
                                                  ),
                                                ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            displayTitle,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        IconButton(
                                          onPressed: () {
                                            if (currentStream == null &&
                                                track != null) {
                                              unawaited(
                                                controller.jumpToIndex(
                                                  queue.currentIndex,
                                                ),
                                              );
                                            } else {
                                              unawaited(core?.playOrPause());
                                            }
                                          },
                                          icon: Icon(
                                            isPlaying
                                                ? Icons.pause_rounded
                                                : Icons.play_arrow_rounded,
                                            color: Colors.white,
                                            size: 26,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                        const SizedBox(width: 10),
                        GlassCircleButton(
                          key: const Key('mobile_detached_search_button'),
                          icon: Icons.search_rounded,
                          tooltip: 'Search',
                          size: 58,
                          iconSize: 25,
                          liteMode: liteMode,
                          isActive: currentIndex == 4,
                          activeColor: accent,
                          onTap: () => _goBranch(4),
                        ),
                      ],
                    )
                  : Column(
                      key: const ValueKey('mobile_expanded_nav'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (hasActiveMedia) ...[
                          _MobileMiniPlayerPill(
                            title: displayTitle,
                            artist: displayArtist,
                            thumbnailUrl: displayThumb,
                            isPlaying: isPlaying,
                            isLoading: queue.isLoadingTrack,
                            liteMode: liteMode,
                            onTap: () => showNowPlayingSheet(context),
                            onPlayPause: () {
                              if (currentStream == null && track != null) {
                                unawaited(
                                  controller.jumpToIndex(queue.currentIndex),
                                );
                              } else {
                                unawaited(core?.playOrPause());
                              }
                            },
                            onSkipNext: () => unawaited(controller.skipNext()),
                            onSkipPrev: () =>
                                unawaited(controller.skipPrevious()),
                          ),
                          const SizedBox(height: 10),
                        ],
                        Row(
                          children: [
                            Expanded(
                              child: GlassSurface(
                                liteMode: liteMode,
                                borderRadius: 34,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 5,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceAround,
                                  children: [
                                    _MobileNavItem(
                                      icon: Icons.home_rounded,
                                      label: 'Home',
                                      selected: currentIndex == 0,
                                      accent: accent,
                                      onTap: () => _goBranch(0),
                                    ),
                                    _MobileNavItem(
                                      icon: Icons.grid_view_rounded,
                                      label: 'Explore',
                                      selected: currentIndex == 1,
                                      accent: accent,
                                      onTap: () => _goBranch(1),
                                    ),
                                    _MobileNavItem(
                                      icon: Icons.library_music_rounded,
                                      label: 'Library',
                                      selected: currentIndex == 2,
                                      accent: accent,
                                      onTap: () => _goBranch(2),
                                    ),
                                    _MobileNavItem(
                                      icon: Icons.emoji_events_rounded,
                                      label: 'Ranks',
                                      selected: currentIndex == 3,
                                      accent: accent,
                                      onTap: () => _goBranch(3),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            GlassCircleButton(
                              key: const Key('mobile_detached_search_button'),
                              icon: Icons.search_rounded,
                              tooltip: 'Search',
                              size: 62,
                              iconSize: 25,
                              liteMode: liteMode,
                              isActive: currentIndex == 4,
                              activeColor: accent,
                              onTap: () => _goBranch(4),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  // ── DESKTOP LAYOUT (>= 840px) ──────────────────────────────────────────────
  Widget _buildDesktopLayout(
    BuildContext context, {
    required bool liteMode,
    required Color accent,
  }) {
    final currentIndex = widget.navigationShell.currentIndex;
    final core = ref.read(playerCoreProvider);
    final controller = ref.read(queueControllerProvider.notifier);

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
            _goBranch(4),
        const SingleActivator(LogicalKeyboardKey.arrowRight, control: true):
            () => unawaited(controller.skipNext()),
        const SingleActivator(LogicalKeyboardKey.arrowLeft, control: true):
            () => unawaited(controller.skipPrevious()),
      },
      child: Focus(
        autofocus: true,
        onKeyEvent: (node, event) {
          // NEVER swallow unmodified keys (Space, M, etc.) while typing in any TextField!
          if (event is! KeyDownEvent || _isTextFieldFocused()) {
            return KeyEventResult.ignored;
          }
          if (HardwareKeyboard.instance.isControlPressed ||
              HardwareKeyboard.instance.isAltPressed ||
              HardwareKeyboard.instance.isMetaPressed) {
            return KeyEventResult.ignored;
          }
          if (event.logicalKey == LogicalKeyboardKey.space) {
            unawaited(core?.playOrPause());
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.keyM) {
            _muted = !_muted;
            unawaited(core?.player.setVolume(_muted ? 0 : 100));
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Scaffold(
          key: const Key('vibenova_desktop_shell'),
          backgroundColor: VibeColors.background,
          body: Column(
            children: [
              Expanded(
                child: Row(
                  children: [
                    // Persistent Left Sidebar
                    Container(
                      key: const Key('desktop_sidebar'),
                      width: 236,
                      decoration: const BoxDecoration(
                        color: Color(0xFF0A0A0C),
                        border: Border(
                          right: BorderSide(color: VibeColors.borderSubtle),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 22, 16, 18),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Image.asset(
                                    'assets/logo/vibenova_logo.png',
                                    width: 36,
                                    height: 36,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: accent.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(
                                        Icons.graphic_eq_rounded,
                                        color: accent,
                                        size: 20,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  'VibeNova',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleLarge
                                      ?.copyWith(fontSize: 18),
                                ),
                              ],
                            ),
                          ),
                          _DesktopNavTile(
                            icon: Icons.home_rounded,
                            label: 'Home',
                            selected: currentIndex == 0,
                            accent: accent,
                            onTap: () => _goBranch(0),
                          ),
                          _DesktopNavTile(
                            icon: Icons.grid_view_rounded,
                            label: 'Explore',
                            selected: currentIndex == 1,
                            accent: accent,
                            onTap: () => _goBranch(1),
                          ),
                          _DesktopNavTile(
                            icon: Icons.search_rounded,
                            label: 'Search',
                            selected: currentIndex == 4,
                            accent: accent,
                            onTap: () => _goBranch(4),
                          ),
                          _DesktopNavTile(
                            icon: Icons.library_music_rounded,
                            label: 'Library',
                            selected: currentIndex == 2,
                            accent: accent,
                            onTap: () => _goBranch(2),
                          ),
                          _DesktopNavTile(
                            icon: Icons.emoji_events_rounded,
                            label: 'Ranks',
                            selected: currentIndex == 3,
                            accent: accent,
                            onTap: () => _goBranch(3),
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            child: Divider(),
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 4,
                            ),
                            child: Text(
                              'YOUR LIBRARY',
                              style: TextStyle(
                                color: VibeColors.textMuted,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.0,
                              ),
                            ),
                          ),
                          _DesktopNavTile(
                            icon: Icons.favorite_rounded,
                            label: 'Liked Songs',
                            selected: false,
                            accent: accent,
                            onTap: () => _goBranch(2),
                          ),
                          _DesktopNavTile(
                            icon: Icons.download_done_rounded,
                            label: 'Downloads & Local',
                            selected: false,
                            accent: accent,
                            onTap: () => _goBranch(2),
                          ),
                          _DesktopNavTile(
                            icon: Icons.history_rounded,
                            label: 'History & Mixes',
                            selected: false,
                            accent: accent,
                            onTap: () => _goBranch(2),
                          ),
                          const Spacer(),
                          _DesktopNavTile(
                            icon: Icons.settings_rounded,
                            label: 'Settings',
                            selected: false,
                            accent: accent,
                            onTap: () => context.push('/settings'),
                          ),
                          const SizedBox(height: 12),
                        ],
                      ),
                    ),

                    // Main Content Viewport
                    Expanded(child: widget.navigationShell),

                    // Collapsible Right Drawer (Real Queue / Synced Lyrics / Sound FX)
                    if (_sidePanel != _DesktopSidePanel.none)
                      Container(
                        width: 340,
                        decoration: const BoxDecoration(
                          color: Color(0xFF0A0A0C),
                          border: Border(
                            left: BorderSide(color: VibeColors.borderSubtle),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(18, 16, 10, 8),
                              child: Row(
                                children: [
                                  Text(
                                    switch (_sidePanel) {
                                      _DesktopSidePanel.queue => 'Up Next Queue',
                                      _DesktopSidePanel.lyrics =>
                                        'Synced Lyrics',
                                      _DesktopSidePanel.soundFx =>
                                        'Sound Effects',
                                      _DesktopSidePanel.none => '',
                                    },
                                    style: const TextStyle(
                                      fontSize: 16.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const Spacer(),
                                  IconButton(
                                    onPressed: () => setState(
                                      () => _sidePanel = _DesktopSidePanel.none,
                                    ),
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 20,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Divider(height: 1),
                            Expanded(
                              child: switch (_sidePanel) {
                                _DesktopSidePanel.queue =>
                                  const QueueListBody(),
                                _DesktopSidePanel.lyrics => Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                        18, 12, 18, 12),
                                    child: SyncedLyricsBody(accent: accent),
                                  ),
                                _DesktopSidePanel.soundFx =>
                                  const SoundEffectsBody(),
                                _DesktopSidePanel.none =>
                                  const SizedBox.shrink(),
                              },
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),

              // Full-width Bottom Player Bar (Fixed Chrome)
              _DesktopBottomPlayerBar(
                liteMode: liteMode,
                accent: accent,
                activePanel: _sidePanel,
                onTogglePanel: _togglePanel,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MobileNavItem extends StatelessWidget {
  const _MobileNavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? accent : Colors.white.withValues(alpha: 0.78);
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
          decoration: BoxDecoration(
            color: selected
                ? Colors.white.withValues(alpha: 0.12)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(26),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 22, color: fg),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: fg,
                  fontSize: 10.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MobileMiniPlayerPill extends StatelessWidget {
  const _MobileMiniPlayerPill({
    required this.title,
    required this.artist,
    required this.thumbnailUrl,
    required this.isPlaying,
    required this.isLoading,
    required this.liteMode,
    required this.onTap,
    required this.onPlayPause,
    required this.onSkipNext,
    required this.onSkipPrev,
  });

  final String title;
  final String artist;
  final String? thumbnailUrl;
  final bool isPlaying;
  final bool isLoading;
  final bool liteMode;
  final VoidCallback onTap;
  final VoidCallback onPlayPause;
  final VoidCallback onSkipNext;
  final VoidCallback onSkipPrev;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: const Key('mobile_mini_player_pill'),
      onTap: onTap,
      onVerticalDragEnd: (details) {
        if ((details.primaryVelocity ?? 0) < -250) {
          onTap();
        }
      },
      onHorizontalDragEnd: (details) {
        final v = details.primaryVelocity ?? 0;
        if (v < -300) {
          onSkipNext();
        } else if (v > 300) {
          onSkipPrev();
        }
      },
      child: GlassSurface(
        liteMode: liteMode,
        borderRadius: 30,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: thumbnailUrl != null
                  ? CachedNetworkImage(
                      imageUrl: thumbnailUrl!,
                      width: 42,
                      height: 42,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => _artFallback(),
                    )
                  : _artFallback(),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: VibeColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onPlayPause,
              icon: isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(
                      isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 26,
                    ),
            ),
            IconButton(
              onPressed: onSkipNext,
              icon: const Icon(
                Icons.skip_next_rounded,
                color: Colors.white,
                size: 24,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _artFallback() {
    return Container(
      width: 42,
      height: 42,
      color: VibeColors.surfaceElevated,
      child: const Icon(Icons.music_note_rounded, color: Colors.white54),
    );
  }
}

class _DesktopNavTile extends StatelessWidget {
  const _DesktopNavTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          gradient: selected
              ? LinearGradient(
                  colors: [
                    accent.withValues(alpha: 0.24),
                    accent.withValues(alpha: 0.06),
                  ],
                )
              : null,
          borderRadius: BorderRadius.circular(14),
          border: selected
              ? Border.all(color: accent.withValues(alpha: 0.32))
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: selected ? 3.5 : 0,
                    height: selected ? 18 : 0,
                    margin: EdgeInsets.only(right: selected ? 10 : 0),
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(4),
                      boxShadow: selected
                          ? [
                              BoxShadow(
                                color: accent.withValues(alpha: 0.7),
                                blurRadius: 8,
                              ),
                            ]
                          : null,
                    ),
                  ),
                  Icon(
                    icon,
                    size: 21,
                    color: selected ? accent : VibeColors.textSecondary,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color:
                            selected ? Colors.white : VibeColors.textSecondary,
                        fontSize: 14,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                      ),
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
}

class _DesktopBottomPlayerBar extends ConsumerWidget {
  const _DesktopBottomPlayerBar({
    required this.liteMode,
    required this.accent,
    required this.activePanel,
    required this.onTogglePanel,
  });

  final bool liteMode;
  final Color accent;
  final _DesktopSidePanel activePanel;
  final ValueChanged<_DesktopSidePanel> onTogglePanel;

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final core = ref.watch(playerCoreProvider);
    final queue = ref.watch(queueControllerProvider);
    final controller = ref.read(queueControllerProvider.notifier);
    final stream =
        ref.watch(currentStreamProvider).asData?.value ?? core?.currentStream;
    final playing = ref.watch(isPlayingProvider).asData?.value ?? false;
    final position = ref.watch(positionProvider).asData?.value ??
        Duration(milliseconds: queue.restoredPositionMs);
    final duration = ref.watch(durationProvider).asData?.value ??
        Duration(milliseconds: queue.currentTrack?.durationMs ?? 0);

    final track = queue.currentTrack;
    final hasMedia = track != null || stream != null;
    final title = track?.title ?? stream?.title ?? 'Nothing playing';
    final artist =
        track?.artistDisplay ?? stream?.artist ?? 'Pick a song from Search';
    final thumbUrl = track?.thumbnailUrl ?? stream?.thumbnailUrl;

    final maxMs = duration.inMilliseconds > 0
        ? duration.inMilliseconds.toDouble()
        : 1.0;
    final posMs = position.inMilliseconds.clamp(0, maxMs.toInt()).toDouble();
    final showBestPart =
        queue.bestPartMs != null && queue.bestPartMs! > 5000;

    final qualityLabel = stream == null
        ? ''
        : '${stream.mimeType.contains('mp4') ? 'AAC' : 'OPUS'} · ${stream.bitrateKbps > 0 ? '${stream.bitrateKbps} kbps' : stream.qualityTier.name.toUpperCase()}';

    return Container(
      key: const Key('desktop_player_bar'),
      height: 100,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFF14141A),
            Color.lerp(const Color(0xFF0B0B0E), accent, 0.05)!,
          ],
        ),
        border: const Border(top: BorderSide(color: VibeColors.glassRim)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: Row(
        children: [
          // Left: Spacious Track Info + Quality Badge + Like (tap opens Full Now Playing)
          SizedBox(
            width: 310,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: hasMedia ? () => showNowPlayingSheet(context) : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                child: Row(
                  children: [
                    Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: thumbUrl != null
                              ? CachedNetworkImage(
                                  imageUrl: thumbUrl,
                                  width: 58,
                                  height: 58,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, _, _) => _artFallback(),
                                )
                              : _artFallback(),
                        ),
                        if (hasMedia)
                          Positioned(
                            right: 3,
                            bottom: 3,
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Icon(
                                Icons.open_in_full_rounded,
                                size: 11,
                                color: Colors.white,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: VibeColors.textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                          if (qualityLabel.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              qualityLabel,
                              style: TextStyle(
                                color: accent.withValues(alpha: 0.9),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (hasMedia)
                      IconButton(
                        tooltip: queue.isCurrentLiked ? 'Unlike' : 'Like',
                        onPressed: () =>
                            unawaited(controller.toggleLikeCurrent()),
                        icon: Icon(
                          queue.isCurrentLiked
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          size: 21,
                          color: queue.isCurrentLiked
                              ? accent
                              : VibeColors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),

          // Center: Transport + Seekbar
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: 'Shuffle',
                      onPressed: controller.toggleShuffle,
                      icon: Icon(
                        Icons.shuffle_rounded,
                        size: 18,
                        color: queue.shuffleEnabled
                            ? accent
                            : VibeColors.textSecondary,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Previous (Ctrl+Left)',
                      onPressed: () => unawaited(controller.skipPrevious()),
                      icon: const Icon(
                        Icons.skip_previous_rounded,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 6),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        shape: const CircleBorder(),
                        padding: const EdgeInsets.all(10),
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.black,
                      ),
                      onPressed: !hasMedia
                          ? null
                          : () {
                              if (stream == null && track != null) {
                                unawaited(
                                  controller.jumpToIndex(queue.currentIndex),
                                );
                              } else {
                                unawaited(core?.playOrPause());
                              }
                            },
                      child: queue.isLoadingTrack
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.black,
                              ),
                            )
                          : Icon(
                              playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 24,
                            ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Next (Ctrl+Right)',
                      onPressed: () => unawaited(controller.skipNext()),
                      icon: const Icon(
                        Icons.skip_next_rounded,
                        size: 24,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Repeat (${queue.repeatMode.name})',
                      onPressed: controller.cycleRepeatMode,
                      icon: Icon(
                        queue.repeatMode == QueueRepeatMode.one
                            ? Icons.repeat_one_rounded
                            : Icons.repeat_rounded,
                        size: 18,
                        color: queue.repeatMode == QueueRepeatMode.off
                            ? VibeColors.textSecondary
                            : accent,
                      ),
                    ),
                  ],
                ),
                SizedBox(
                  height: 22,
                  child: Row(
                    children: [
                      Text(
                        _fmt(position),
                        style: const TextStyle(
                          color: VibeColors.textMuted,
                          fontSize: 11,
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          value: posMs,
                          max: maxMs,
                          onChanged: stream == null
                              ? null
                              : (v) => core?.seek(
                                    Duration(milliseconds: v.round()),
                                  ),
                        ),
                      ),
                      Text(
                        _fmt(duration),
                        style: const TextStyle(
                          color: VibeColors.textMuted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Right: Best Part + VibeConnect + VibeJam + Lyrics / Sound FX / Queue
          SizedBox(
            width: 290,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (showBestPart)
                  IconButton(
                    tooltip: 'Jump to Best Part',
                    onPressed: () => unawaited(controller.jumpToBestPart()),
                    icon: Icon(
                      Icons.auto_awesome_rounded,
                      size: 20,
                      color: accent,
                    ),
                  ),
                IconButton(
                  tooltip: 'Connect to a device',
                  onPressed: () => showVibeConnectDialog(context),
                  icon: const Icon(
                    Icons.devices_rounded,
                    size: 20,
                    color: VibeColors.textSecondary,
                  ),
                ),
                IconButton(
                  tooltip: 'VibeJam (up to 5 users)',
                  onPressed: () => showVibeJamDialog(context),
                  icon: const Icon(
                    Icons.groups_rounded,
                    size: 20,
                    color: VibeColors.textSecondary,
                  ),
                ),
                IconButton(
                  tooltip: 'Synced Lyrics',
                  onPressed: () => onTogglePanel(_DesktopSidePanel.lyrics),
                  icon: Icon(
                    Icons.format_quote_rounded,
                    size: 20,
                    color: activePanel == _DesktopSidePanel.lyrics
                        ? accent
                        : VibeColors.textSecondary,
                  ),
                ),
                IconButton(
                  tooltip: 'Sound Effects',
                  onPressed: () => onTogglePanel(_DesktopSidePanel.soundFx),
                  icon: Icon(
                    Icons.tune_rounded,
                    size: 20,
                    color: activePanel == _DesktopSidePanel.soundFx
                        ? accent
                        : VibeColors.textSecondary,
                  ),
                ),
                IconButton(
                  tooltip: 'Up Next Queue',
                  onPressed: () => onTogglePanel(_DesktopSidePanel.queue),
                  icon: Icon(
                    Icons.queue_music_rounded,
                    size: 20,
                    color: activePanel == _DesktopSidePanel.queue
                        ? accent
                        : VibeColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _artFallback() {
    return Container(
      width: 58,
      height: 58,
      color: VibeColors.surfaceElevated,
      child: const Icon(Icons.music_note_rounded, color: Colors.white54),
    );
  }
}
