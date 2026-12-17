import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/collapsing_header.dart';
import '../../app/glass_widgets.dart';
import '../../app/theme.dart';
import '../../core/database/app_database.dart';
import '../../core/models/music_models.dart';
import '../../core/providers/player_providers.dart';
import '../../core/settings/app_settings.dart';
import '../../services/audio/queue_controller.dart';

/// Ranks tab: 100% local, zero-server listening stats (Listening Minutes,
/// Total Plays, Top Artists in last 30 days, and Top Tracks) computed from
/// Drift SQLite.
class RanksPage extends ConsumerStatefulWidget {
  const RanksPage({super.key});

  @override
  ConsumerState<RanksPage> createState() => _RanksPageState();
}

class _RanksPageState extends ConsumerState<RanksPage> {
  int _totalMinutes = 0;
  int _totalPlays = 0;
  List<TopArtistStat> _topArtists = const [];
  List<TopTrackStat> _topTracks = const [];

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    final db = ref.read(appDatabaseProvider);
    if (db == null) return;
    try {
      final totalMs = await db.getTotalListeningMs();
      final totalPlays = await db.getTotalPlayCount();
      final topArtists = await db.getTopArtistsInWindow(days: 30, limit: 10);
      final topTracks = await db.getTopTracks(limit: 15);
      if (!mounted) return;
      setState(() {
        _totalMinutes = (totalMs / 60000).round();
        _totalPlays = totalPlays;
        _topArtists = topArtists;
        _topTracks = topTracks;
      });
    } catch (_) {}
  }

  MusicTrack _rowToTrack(Track row) => MusicTrack(
        id: row.id,
        source: row.source,
        videoId: row.videoId,
        title: row.title,
        artistDisplay: row.artistDisplay,
        albumId: row.albumId,
        durationMs: row.durationMs,
        thumbnailUrl: row.thumbnailUrl,
        bestPartMs: row.bestPartMs,
        isLiked: row.isLiked,
      );

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final accent = settings.accent.color;
    final liteMode = settings.effectiveLiteMode;
    final isDesktop = MediaQuery.sizeOf(context).width >= kDesktopBreakpoint;

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: accent,
        onRefresh: _loadStats,
        child: CustomScrollView(
          slivers: [
            VibeNovaCollapsingHeader(
              title: 'Ranks',
              liteMode: liteMode,
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                20,
                8,
                20,
                isDesktop ? 28 : 175,
              ),
              sliver: SliverList.list(
                children: [
                  const Text(
                    'Your personal listening stats — computed 100% locally on this device.',
                    style: TextStyle(color: VibeColors.textSecondary, fontSize: 13),
                  ),
                  const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: _StatCard(
                    label: 'Minutes listened',
                    value: '$_totalMinutes',
                    icon: Icons.timer_rounded,
                    accent: accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _StatCard(
                    label: 'Songs played',
                    value: '$_totalPlays',
                    icon: Icons.emoji_events_rounded,
                    accent: const Color(0xFFF7B93E),
                  ),
                ),
              ],
            ),

            const OledSectionLabel('Top Tracks'),
            if (_topTracks.isEmpty)
              const OledSectionCard(
                padding: EdgeInsets.all(18),
                children: [
                  Text(
                    'Play a few songs and pull down to refresh your personal Top Tracks chart.',
                    style: TextStyle(
                      color: VibeColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              )
            else
              OledSectionCard(
                children: [
                  for (var i = 0; i < _topTracks.length; i++) ...[
                    if (i > 0) const Divider(),
                    ListTile(
                      leading: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 24,
                            child: Text(
                              '#${i + 1}',
                              style: TextStyle(
                                color: i < 3 ? accent : VibeColors.textMuted,
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: _topTracks[i].track.thumbnailUrl != null
                                ? CachedNetworkImage(
                                    imageUrl:
                                        _topTracks[i].track.thumbnailUrl!,
                                    width: 44,
                                    height: 44,
                                    fit: BoxFit.cover,
                                    errorWidget: (_, _, _) => _artFallback(),
                                  )
                                : _artFallback(),
                          ),
                        ],
                      ),
                      title: Text(
                        _topTracks[i].track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        _topTracks[i].track.artistDisplay,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: VibeColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${_topTracks[i].playCount}×',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      onTap: () {
                        final list =
                            _topTracks.map((e) => _rowToTrack(e.track)).toList();
                        unawaited(
                          ref
                              .read(queueControllerProvider.notifier)
                              .playTrackList(
                                list,
                                startIndex: i,
                                sourceLabel: 'Top Tracks',
                              ),
                        );
                      },
                    ),
                  ],
                ],
              ),

            const OledSectionLabel('Top Artists (Last 30 Days)'),
            if (_topArtists.isEmpty)
              const OledSectionCard(
                padding: EdgeInsets.all(18),
                children: [
                  Text(
                    'Start playing songs to build your personal Top Artists chart and Daily Mix seeds.',
                    style: TextStyle(
                      color: VibeColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              )
            else
              OledSectionCard(
                children: [
                  for (var i = 0; i < _topArtists.length; i++) ...[
                    if (i > 0) const Divider(),
                    ListTile(
                      leading: CircleAvatar(
                        backgroundColor: accent.withValues(alpha: 0.18),
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            color: accent,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      title: Text(_topArtists[i].artistName),
                      trailing: Text(
                        '${_topArtists[i].playCount} plays',
                        style: const TextStyle(
                          color: VibeColors.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _artFallback() {
    return Container(
      width: 44,
      height: 44,
      color: VibeColors.surfaceElevated,
      child: const Icon(Icons.music_note_rounded, color: Colors.white54),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: VibeColors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: VibeColors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: accent, size: 24),
          const SizedBox(height: 12),
          Text(
            value,
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
          ),
          Text(
            label,
            style: const TextStyle(
              color: VibeColors.textSecondary,
              fontSize: 12.5,
            ),
          ),
        ],
      ),
    );
  }
}
