import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/collapsing_header.dart';
import '../../app/glass_widgets.dart';
import '../../app/theme.dart';
import '../../core/models/music_models.dart';
import '../../core/providers/player_providers.dart';
import '../../core/settings/app_settings.dart';
import '../../services/audio/queue_controller.dart';
import '../details/collection_sheet.dart';
import 'category_page.dart';

/// Explore tab matching `ss/Screenshot_20261214_135500_hidara.jpg` & `ss/cards.jpg`:
/// - Collapsing header that shrinks, centers & becomes translucent on scroll
/// - Top `New releases` & `Charts` quick pill buttons (open full crossfade page)
/// - Live Explore carousels
/// - Virtualized 2-column `Moods & moments` & `Genres` `SliverGrid` whose
///   geometric line patterns animate in **once** when entering the viewport
///   (and replay cleanly when scrolling back up/down — zero idle animation!).
class ExplorePage extends ConsumerWidget {
  const ExplorePage({super.key});

  static const List<Color> _tilePalette = [
    Color(0xFF1F4B99),
    Color(0xFF7B6318),
    Color(0xFF1E7E34),
    Color(0xFF6B363C),
    Color(0xFF4B2B8C),
    Color(0xFF8C2424),
    Color(0xFF8E4D1F),
    Color(0xFF1D6E82),
    Color(0xFF8A227D),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final accent = settings.accent.color;
    final liteMode = settings.effectiveLiteMode;
    final isDesktop = MediaQuery.sizeOf(context).width >= kDesktopBreakpoint;
    final crossAxisCount = isDesktop ? 4 : 2;
    final exploreFeed = ref.watch(exploreFeedProvider);
    final moodsGenres = ref.watch(exploreMoodsGenresProvider);

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: accent,
        onRefresh: () async {
          ref.invalidate(exploreMoodsGenresProvider);
          final _ = await ref.refresh(exploreFeedProvider.future);
        },
        child: CustomScrollView(
          slivers: [
            VibeNovaCollapsingHeader(
              title: 'Explore',
              liteMode: liteMode,
            ),

            // Top quick pills + Live Explore Carousels
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              sliver: SliverList.list(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _ExploreQuickPill(
                          icon: Icons.auto_awesome_rounded,
                          iconColor: accent,
                          label: 'New releases',
                          onTap: () => openExploreCategoryPage(
                            context,
                            title: 'New releases',
                            browseId: 'FEmusic_new_releases',
                            headerTint: accent,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _ExploreQuickPill(
                          icon: Icons.bar_chart_rounded,
                          iconColor: accent,
                          label: 'Charts',
                          onTap: () => openExploreCategoryPage(
                            context,
                            title: 'Charts',
                            browseId: 'FEmusic_charts',
                            headerTint: const Color(0xFF4EA8FF),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  ...exploreFeed.when(
                    data: (shelves) => shelves.isEmpty
                        ? const [
                            OledSectionCard(
                              padding: EdgeInsets.all(18),
                              children: [
                                Text(
                                  'Pull down to load live New Releases, Charts, and Trending songs from YouTube Music.',
                                  style: TextStyle(
                                    color: VibeColors.textSecondary,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 18),
                          ]
                        : [
                            for (final shelf in shelves) ...[
                              Text(
                                shelf.title,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 12),
                              SizedBox(
                                height: 205,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: shelf.items.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(width: 12),
                                  itemBuilder: (_, i) {
                                    final item = shelf.items[i];
                                    return GestureDetector(
                                      onTap: () => _openShelfItem(
                                        ref,
                                        context,
                                        item,
                                        shelf: shelf,
                                      ),
                                      child: SizedBox(
                                        width: 142,
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(16),
                                              child: item.thumbnailUrl != null
                                                  ? CachedNetworkImage(
                                                      imageUrl:
                                                          item.thumbnailUrl!,
                                                      width: 142,
                                                      height: 142,
                                                      fit: BoxFit.cover,
                                                      errorWidget: (_, _, _) =>
                                                          _fallback(),
                                                    )
                                                  : _fallback(),
                                            ),
                                            const SizedBox(height: 8),
                                            Text(
                                              item.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 13.5,
                                              ),
                                            ),
                                            Text(
                                              item.subtitle,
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
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(height: 22),
                            ],
                          ],
                    loading: () => const [SizedBox(height: 8)],
                    error: (err, _) => [
                      OledSectionCard(
                        padding: const EdgeInsets.all(16),
                        children: [
                          Text(
                            'Could not load Explore feed: $err',
                            style: const TextStyle(
                              color: VibeColors.textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                    ],
                  ),
                ],
              ),
            ),

            // Moods & moments + Genres virtualized SliverGrids
            ...moodsGenres.when(
              data: (data) => [
                if (data.moods.isNotEmpty) ...[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                    sliver: SliverToBoxAdapter(
                      child: Text(
                        'Moods & moments',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ),
                  _buildCategorySliverGrid(
                    data.moods,
                    crossAxisCount: crossAxisCount,
                    liteMode: liteMode,
                  ),
                ],
                if (data.genres.isNotEmpty) ...[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
                    sliver: SliverToBoxAdapter(
                      child: Text(
                        'Genres',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ),
                  _buildCategorySliverGrid(
                    data.genres,
                    crossAxisCount: crossAxisCount,
                    colorOffset: 2,
                    liteMode: liteMode,
                  ),
                ],
              ],
              loading: () => [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                  sliver: SliverToBoxAdapter(
                    child: Text(
                      'Moods & moments',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 1.75,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, i) => _SkeletonMoodCard(
                        patternIndex: i % 4,
                        liteMode: liteMode,
                      ),
                      childCount: 6,
                    ),
                  ),
                ),
              ],
              error: (_, _) => const [],
            ),

            SliverToBoxAdapter(
              child: SizedBox(height: isDesktop ? 28 : 175),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategorySliverGrid(
    List<ExploreCategoryTile> tiles, {
    required int crossAxisCount,
    int colorOffset = 0,
    required bool liteMode,
  }) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.75,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, i) {
            final tile = tiles[i];
            final bg = _tilePalette[(i + colorOffset) % _tilePalette.length];
            return _AnimatedMoodCard(
              title: tile.title,
              backgroundColor: bg,
              patternIndex: (i + colorOffset) % 4,
              liteMode: liteMode,
              onTap: () => openExploreCategoryPage(
                context,
                title: tile.title,
                browseId: tile.browseId,
                params: tile.params,
                headerTint: bg,
              ),
            );
          },
          childCount: tiles.length,
          // Keep-alive disabled so off-screen cards dispose and replay their
          // crisp one-shot line-drawing entrance when scrolled back into view!
          addAutomaticKeepAlives: false,
        ),
      ),
    );
  }

  Future<void> _openShelfItem(
    WidgetRef ref,
    BuildContext context,
    HomeShelfItem item, {
    HomeShelf? shelf,
  }) async {
    if (item.track != null) {
      final shelfTracks = shelf?.items
              .where((e) => e.track != null)
              .map((e) => e.track!)
              .toList() ??
          [item.track!];
      final idx = shelfTracks.indexWhere((t) => t.id == item.track!.id);
      await ref.read(queueControllerProvider.notifier).playTrackList(
            shelfTracks,
            startIndex: idx < 0 ? 0 : idx,
            sourceLabel: shelf?.title ?? 'Explore',
          );
    } else if (item.playlist != null) {
      await showCollectionSheet(
        context,
        kind: CollectionKind.playlist,
        browseId: item.playlist!.id,
        title: item.title,
        subtitle: item.subtitle,
        thumbnailUrl: item.thumbnailUrl,
      );
    } else if (item.album != null) {
      await showCollectionSheet(
        context,
        kind: CollectionKind.album,
        browseId: item.album!.id,
        title: item.title,
        subtitle: item.subtitle,
        thumbnailUrl: item.thumbnailUrl,
      );
    } else if (item.artist != null) {
      await showCollectionSheet(
        context,
        kind: CollectionKind.artist,
        browseId: item.artist!.id,
        title: item.title,
        subtitle: item.subtitle,
        thumbnailUrl: item.thumbnailUrl,
      );
    }
  }

  Widget _fallback() {
    return Container(
      width: 142,
      height: 142,
      color: VibeColors.surfaceElevated,
      child:
          const Icon(Icons.music_note_rounded, color: Colors.white54, size: 32),
    );
  }
}

/// Moods / Genres card that plays a smooth **one-shot** line-pattern entrance
/// animation when it enters the viewport (scrolling down or back up), then
/// rests completely still (0% idle CPU/GPU overhead!).
class _AnimatedMoodCard extends StatefulWidget {
  const _AnimatedMoodCard({
    required this.title,
    required this.backgroundColor,
    required this.patternIndex,
    required this.liteMode,
    required this.onTap,
  });

  final String title;
  final Color backgroundColor;
  final int patternIndex;
  final bool liteMode;
  final VoidCallback onTap;

  @override
  State<_AnimatedMoodCard> createState() => _AnimatedMoodCardState();
}

class _AnimatedMoodCardState extends State<_AnimatedMoodCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _progress;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 620),
    );
    _progress = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    if (widget.liteMode) {
      _controller.value = 1.0;
    } else {
      _controller.forward();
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
      child: Material(
        color: widget.backgroundColor,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          child: AnimatedBuilder(
            animation: _progress,
            builder: (_, child) {
              return CustomPaint(
                painter: _MoodPatternPainter(
                  patternIndex: widget.patternIndex,
                  progress: _progress.value,
                ),
                child: child,
              );
            },
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                child: Text(
                  widget.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shimmering moving-line skeleton card shown while Moods & Genres are loading.
class _SkeletonMoodCard extends StatefulWidget {
  const _SkeletonMoodCard({
    required this.patternIndex,
    required this.liteMode,
  });

  final int patternIndex;
  final bool liteMode;

  @override
  State<_SkeletonMoodCard> createState() => _SkeletonMoodCardState();
}

class _SkeletonMoodCardState extends State<_SkeletonMoodCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    if (!widget.liteMode) {
      _controller.repeat(reverse: true);
    } else {
      _controller.value = 0.6;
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
      child: AnimatedBuilder(
        animation: _controller,
        builder: (_, _) {
          return Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: VibeColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: VibeColors.borderSubtle),
            ),
            child: CustomPaint(
              painter: _MoodPatternPainter(
                patternIndex: widget.patternIndex,
                progress: _controller.value,
                isSkeleton: true,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Draws the 4 geometric line patterns from `ss/cards.jpg` progressively from
/// `progress = 0.0` (hidden) to `progress = 1.0` (fully drawn):
/// 0 = concentric rings, 1 = vertical rounded bars, 2 = curved arc, 3 = sine wave.
class _MoodPatternPainter extends CustomPainter {
  const _MoodPatternPainter({
    required this.patternIndex,
    required this.progress,
    this.isSkeleton = false,
  });

  final int patternIndex;
  final double progress;
  final bool isSkeleton;

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    if (p <= 0.01) return;

    final alpha = isSkeleton ? (0.07 + 0.11 * p) : (0.24 * p);
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    switch (patternIndex) {
      case 0:
        // Concentric rings expanding outward from top-right
        final center = Offset(size.width * 0.82, size.height * 0.16);
        for (int r = 1; r <= 3; r++) {
          final ringP = ((p - (r - 1) * 0.14) / 0.72).clamp(0.0, 1.0);
          if (ringP > 0) {
            canvas.drawCircle(center, r * 18.0 * ringP, paint);
          }
        }
        break;
      case 1:
        // Rounded vertical equalizer bars dropping smoothly from top
        final baseX = size.width * 0.56;
        final heights = [22.0, 48.0, 38.0, 28.0];
        for (int b = 0; b < 4; b++) {
          final barP = ((p - b * 0.10) / 0.70).clamp(0.0, 1.0);
          if (barP > 0) {
            final h = (heights[b] * barP).clamp(4.0, size.height * 0.65);
            final rect = RRect.fromRectAndRadius(
              Rect.fromLTWH(baseX + b * 14.0, -4, 7.5, h),
              const Radius.circular(4),
            );
            canvas.drawRRect(rect, paint);
          }
        }
        break;
      case 2:
        // Curved arc sweeping in cleanly
        final center = Offset(size.width * 0.88, size.height * 0.22);
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: 44),
          math.pi * 0.65,
          math.pi * 0.75 * p,
          false,
          paint,
        );
        break;
      default:
        // Sine wave tracing left-to-right
        final path = Path();
        final startX = size.width * 0.44;
        final endX = startX + (size.width + 4 - startX) * p;
        final baseY = size.height * 0.26;
        bool first = true;
        for (double x = startX; x <= endX; x += 4) {
          final y = baseY + math.sin((x - startX) * 0.08) * 9.0;
          if (first) {
            path.moveTo(x, y);
            first = false;
          } else {
            path.lineTo(x, y);
          }
        }
        canvas.drawPath(path, paint);
        break;
    }

    if (isSkeleton) {
      final barPaint = Paint()
        ..color = Colors.white.withValues(alpha: alpha * 0.9);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(14, size.height - 26, size.width * 0.45, 12),
          const Radius.circular(6),
        ),
        barPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MoodPatternPainter old) =>
      old.progress != progress ||
      old.patternIndex != patternIndex ||
      old.isSkeleton != isSkeleton;
}

class _ExploreQuickPill extends StatelessWidget {
  const _ExploreQuickPill({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: VibeColors.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: VibeColors.borderSubtle),
          ),
          child: Row(
            children: [
              Icon(icon, color: iconColor, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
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
