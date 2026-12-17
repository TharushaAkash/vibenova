import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/collapsing_header.dart';
import '../../app/theme.dart';
import '../../core/providers/player_providers.dart';
import '../../core/settings/app_settings.dart';
import '../../services/audio/queue_controller.dart';

/// Opens the Up Next Queue modal bottom sheet on mobile.
Future<void> showQueueSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: const Color(0xFF0E0E12),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) {
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        builder: (context, scrollController) {
          return Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: QueueListBody(
                  showHeader: true,
                  onClose: () => Navigator.of(ctx).pop(),
                ),
              ),
            ],
          );
        },
      );
    },
  );
}

/// Opens the Sleep Timer picker sheet (5/15/30/45/60 min or End of Track).
Future<void> showSleepTimerSheet(BuildContext context, WidgetRef ref) {
  final queue = ref.read(queueControllerProvider);
  final controller = ref.read(queueControllerProvider.notifier);
  final settings = ref.read(appSettingsProvider);
  final accent = settings.accent.color;
  final liteMode = settings.effectiveLiteMode;

  final presets = <({String label, Duration? duration, bool endOfTrack})>[
    (label: '5 minutes', duration: const Duration(minutes: 5), endOfTrack: false),
    (label: '15 minutes', duration: const Duration(minutes: 15), endOfTrack: false),
    (label: '30 minutes', duration: const Duration(minutes: 30), endOfTrack: false),
    (label: '45 minutes', duration: const Duration(minutes: 45), endOfTrack: false),
    (label: '1 hour', duration: const Duration(hours: 1), endOfTrack: false),
    (label: 'End of current track', duration: null, endOfTrack: true),
  ];

  return showGlassPickerSheet<void>(
    context: context,
    liteMode: liteMode,
    title: 'Sleep timer',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final preset in presets)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(preset.label),
            trailing: (preset.endOfTrack && queue.sleepAtEndOfTrack)
                ? Icon(Icons.check_rounded, color: accent)
                : null,
            onTap: () {
              controller.setSleepTimer(
                preset.duration,
                endOfTrack: preset.endOfTrack,
              );
              Navigator.pop(context);
            },
          ),
        if (queue.hasSleepTimer) ...[
          const Divider(),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading:
                const Icon(Icons.timer_off_rounded, color: Colors.redAccent),
            title: const Text(
              'Turn off sleep timer',
              style: TextStyle(color: Colors.redAccent),
            ),
            onTap: () {
              controller.cancelSleepTimer();
              Navigator.pop(context);
            },
          ),
        ],
      ],
    ),
  );
}

/// Reusable Up Next Queue body shared between the mobile modal sheet and the
/// Desktop right side panel.
class QueueListBody extends ConsumerWidget {
  const QueueListBody({
    super.key,
    this.showHeader = false,
    this.onClose,
  });

  final bool showHeader;
  final VoidCallback? onClose;

  String _formatSleep(PlaybackQueueState q) {
    if (q.sleepAtEndOfTrack) return 'End of track';
    final rem = q.sleepTimerRemaining;
    if (rem == null) return 'Off';
    final m = rem.inMinutes;
    final s = rem.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(queueControllerProvider);
    final controller = ref.read(queueControllerProvider.notifier);
    final accent = ref.watch(appSettingsProvider).accent.color;
    final isPlaying = ref.watch(isPlayingProvider).asData?.value ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showHeader)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 12, 8),
            child: Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Up Next',
                        style: Theme.of(context).textTheme.titleLarge),
                    Text(
                      '${queue.tracks.length} tracks • ${queue.sourceLabel}',
                      style: const TextStyle(
                        color: VibeColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Sleep timer',
                  onPressed: () => showSleepTimerSheet(context, ref),
                  icon: Icon(
                    queue.hasSleepTimer
                        ? Icons.bedtime_rounded
                        : Icons.bedtime_outlined,
                    color: queue.hasSleepTimer ? accent : VibeColors.textSecondary,
                  ),
                ),
                if (onClose != null)
                  IconButton(
                    onPressed: onClose,
                    icon: const Icon(Icons.close_rounded),
                  ),
              ],
            ),
          ),

        // Autoplay Radio + Sleep Timer status strip
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: VibeColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: VibeColors.borderSubtle),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.radio_rounded,
                  size: 18,
                  color: queue.autoplayRadioEnabled
                      ? accent
                      : VibeColors.textMuted,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Autoplay radio',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        'Add similar songs when queue ends',
                        style: TextStyle(
                          color: VibeColors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: queue.autoplayRadioEnabled,
                  onChanged: (_) => controller.toggleAutoplayRadio(),
                ),
              ],
            ),
          ),
        ),

        if (queue.hasSleepTimer)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: InkWell(
              onTap: () => showSleepTimerSheet(context, ref),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.bedtime_rounded, size: 15, color: accent),
                    const SizedBox(width: 6),
                    Text(
                      'Sleep timer: ${_formatSleep(queue)}',
                      style: TextStyle(
                        color: accent,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

        if (queue.tracks.isEmpty)
          const Expanded(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Your queue is empty.\nPlay a track from Home, Explore, or Search.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: VibeColors.textSecondary,
                    fontSize: 13.5,
                    height: 1.5,
                  ),
                ),
              ),
            ),
          )
        else
          Expanded(
            child: ReorderableListView.builder(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 24),
              buildDefaultDragHandles: false,
              itemCount: queue.tracks.length,
              onReorderItem: (oldIndex, newIndex) => controller.reorder(
                oldIndex,
                newIndex > oldIndex ? newIndex + 1 : newIndex,
              ),
              itemBuilder: (context, index) {
                final track = queue.tracks[index];
                final isCurrent = index == queue.currentIndex;
                return Dismissible(
                  key: ValueKey('queue_${track.id}_$index'),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.delete_outline_rounded,
                        color: Colors.redAccent),
                  ),
                  onDismissed: (_) => controller.removeAt(index),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 2,
                      ),
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox(
                          width: 46,
                          height: 46,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              track.thumbnailUrl != null
                                  ? CachedNetworkImage(
                                      imageUrl: track.thumbnailUrl!,
                                      width: 46,
                                      height: 46,
                                      fit: BoxFit.cover,
                                      errorWidget: (_, _, _) => _artFallback(),
                                    )
                                  : _artFallback(),
                              if (isCurrent)
                                _PlayingEqOverlay(isPlaying: isPlaying),
                            ],
                          ),
                        ),
                      ),
                      title: Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14.5,
                          fontWeight:
                              isCurrent ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                      subtitle: Text(
                        track.artistDisplay,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: VibeColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      trailing: ReorderableDragStartListener(
                        index: index,
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(
                            Icons.drag_handle_rounded,
                            color: VibeColors.textMuted,
                            size: 20,
                          ),
                        ),
                      ),
                      onTap: () => unawaited(controller.jumpToIndex(index)),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _artFallback() {
    return Container(
      width: 46,
      height: 46,
      color: VibeColors.surfaceElevated,
      child: const Icon(Icons.music_note_rounded,
          color: Colors.white54, size: 20),
    );
  }
}

/// 3 animated white equalizer bars overlaid on the currently playing track's
/// artwork in Up Next (matching `ss/upnext.jpg`).
class _PlayingEqOverlay extends StatefulWidget {
  const _PlayingEqOverlay({required this.isPlaying});

  final bool isPlaying;

  @override
  State<_PlayingEqOverlay> createState() => _PlayingEqOverlayState();
}

class _PlayingEqOverlayState extends State<_PlayingEqOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (widget.isPlaying) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant _PlayingEqOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.isPlaying && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Container(
        color: Colors.black.withValues(alpha: 0.48),
        alignment: Alignment.center,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (_, _) {
            final t = _controller.value * 2 * math.pi;
            final h1 = widget.isPlaying ? (6.0 + 10.0 * math.sin(t).abs()) : 7.0;
            final h2 = widget.isPlaying
                ? (7.0 + 12.0 * math.sin(t + 1.3).abs())
                : 11.0;
            final h3 = widget.isPlaying
                ? (5.0 + 10.0 * math.sin(t + 2.6).abs())
                : 8.0;
            return Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _bar(h1),
                const SizedBox(width: 3),
                _bar(h2),
                const SizedBox(width: 3),
                _bar(h3),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _bar(double height) {
    return Container(
      width: 3.5,
      height: height,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}
