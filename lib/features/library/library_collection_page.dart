import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/glass_widgets.dart';
import '../../app/theme.dart';
import '../../app/transitions.dart';
import '../../core/models/music_models.dart';
import '../../core/settings/app_settings.dart';
import '../../services/audio/queue_controller.dart';
import '../../services/downloads/external_downloader_service.dart';

/// Dedicated full-screen Library collection page matching
/// `ss/Screenshot_20261214_182216_hidara.jpg` (glass Back button, large title,
/// side-by-side `[▶ Play]` & `[🔀 Shuffle]` OLED pills, and full tracklist with
/// currently playing track highlighted in accent colour).
class LibraryCollectionPage extends ConsumerWidget {
  const LibraryCollectionPage({
    super.key,
    required this.title,
    required this.tracks,
  });

  final String title;
  final List<MusicTrack> tracks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final accent = settings.accent.color;
    final liteMode = settings.effectiveLiteMode;
    final currentTrackId = ref.watch(
      queueControllerProvider.select((q) => q.currentTrack?.id),
    );

    return Scaffold(
      backgroundColor: VibeColors.background,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 165),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: GlassCircleButton(
                icon: Icons.chevron_left_rounded,
                size: 44,
                iconSize: 28,
                liteMode: liteMode,
                onTap: () => Navigator.of(context).pop(),
              ),
            ),
            const SizedBox(height: 14),
            Text(title, style: Theme.of(context).textTheme.headlineLarge),
            const SizedBox(height: 18),

            // Side-by-side [▶ Play] & [🔀 Shuffle] OLED pills matching screenshot
            Row(
              children: [
                Expanded(
                  child: _ActionPillButton(
                    icon: Icons.play_arrow_rounded,
                    label: 'Play',
                    accent: accent,
                    onTap: tracks.isEmpty
                        ? null
                        : () => unawaited(
                              ref
                                  .read(queueControllerProvider.notifier)
                                  .playTrackList(tracks, sourceLabel: title),
                            ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ActionPillButton(
                    icon: Icons.shuffle_rounded,
                    label: 'Shuffle',
                    accent: accent,
                    onTap: tracks.isEmpty
                        ? null
                        : () {
                            final shuffled = List<MusicTrack>.from(tracks)
                              ..shuffle();
                            unawaited(
                              ref
                                  .read(queueControllerProvider.notifier)
                                  .playTrackList(shuffled, sourceLabel: title),
                            );
                          },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            if (tracks.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(
                  child: Text(
                    'No tracks here yet.',
                    style: TextStyle(color: VibeColors.textSecondary),
                  ),
                ),
              )
            else
              for (var i = 0; i < tracks.length; i++) ...[
                if (i > 0) const Divider(indent: 68),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: tracks[i].thumbnailUrl != null
                        ? CachedNetworkImage(
                            imageUrl: tracks[i].thumbnailUrl!,
                            width: 50,
                            height: 50,
                            fit: BoxFit.cover,
                            errorWidget: (_, _, _) => _thumbFallback(),
                          )
                        : _thumbFallback(),
                  ),
                  title: Text(
                    tracks[i].title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tracks[i].id == currentTrackId
                          ? accent
                          : Colors.white,
                      fontWeight: tracks[i].id == currentTrackId
                          ? FontWeight.w700
                          : FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  subtitle: Text(
                    tracks[i].artistDisplay,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: VibeColors.textSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                  trailing: IconButton(
                    icon: const Icon(
                      Icons.more_horiz_rounded,
                      color: VibeColors.textMuted,
                    ),
                    onPressed: () =>
                        ExternalDownloaderService.handoffTrackDownload(
                      context,
                      tracks[i],
                    ),
                  ),
                  onTap: () => unawaited(
                    ref.read(queueControllerProvider.notifier).playTrackList(
                          tracks,
                          startIndex: i,
                          sourceLabel: title,
                        ),
                  ),
                ),
              ],
          ],
        ),
      ),
    );
  }

  Widget _thumbFallback() {
    return Container(
      width: 50,
      height: 50,
      color: VibeColors.surfaceElevated,
      child: const Icon(Icons.music_note_rounded, color: Colors.white54),
    );
  }
}

class _ActionPillButton extends StatelessWidget {
  const _ActionPillButton({
    required this.icon,
    required this.label,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: VibeColors.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: VibeColors.borderSubtle),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: accent, size: 22),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: accent,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> openLibraryCollectionPage(
  BuildContext context, {
  required String title,
  required List<MusicTrack> tracks,
}) {
  return Navigator.of(context).push<void>(
    buildCrossfadeRoute(
      LibraryCollectionPage(title: title, tracks: tracks),
    ),
  );
}
