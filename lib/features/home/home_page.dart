import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/collapsing_header.dart';
import '../../app/glass_widgets.dart';
import '../../app/theme.dart';
import '../../core/models/music_models.dart';
import '../../core/providers/player_providers.dart';
import '../../core/settings/app_settings.dart';
import '../../services/audio/queue_controller.dart';
import '../../services/downloads/external_downloader_service.dart';
import '../../services/mix/daily_mix_service.dart';
import '../../services/update/github_update_service.dart';
import '../details/collection_page.dart';
import '../details/collection_sheet.dart';
import '../player/connect_and_jam_dialogs.dart';
import '../player/now_playing_sheet.dart';

/// Home tab modeled after `ss/Screenshot_20261214_130723_hidara.jpg`:
/// - Top picks for you (tall hero cards)
/// - Recently played (from local Drift SQLite history)
/// - Infinite scrolling YouTube Music InnerTube shelves via continuation tokens
/// - 4-row horizontal Song Mixes / Quick Picks lists + square album/playlist shelves
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  final ScrollController _scrollController = ScrollController();

  List<HomeShelf> _shelves = const [];
  List<MusicTrack> _recentlyPlayed = const [];
  DailyMixBundle? _dailyMix;
  AppUpdateInfo? _updateInfo;
  bool _updateDismissed = false;
  String? _continuation;
  int _continuationCount = 0;
  bool _initialLoading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadInitial();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  Widget _buildSpeedDialSection(bool isDesktop) {
    final dialTracks = <MusicTrack>[
      ..._recentlyPlayed,
      ..._shelves.expand(
        (s) => s.items.map((i) => i.track).whereType<MusicTrack>(),
      ),
    ];
    final seen = <String>{};
    final unique = dialTracks.where((t) => seen.add(t.id)).take(10).toList();
    if (unique.length < 3) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'SPEED DIAL',
          style: TextStyle(
            color: VibeColors.textMuted,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.9,
          ),
        ),
        const Text(
          'Speed dial',
          style: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 10),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: isDesktop ? 5 : 3,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 1.0,
          ),
          itemCount: isDesktop ? unique.take(10).length : unique.take(9).length,
          itemBuilder: (_, i) {
            final tr = unique[i];
            return InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => unawaited(
                ref
                    .read(queueControllerProvider.notifier)
                    .playSingle(tr, sourceLabel: 'Speed dial'),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (tr.thumbnailUrl != null)
                      CachedNetworkImage(
                        imageUrl: tr.thumbnailUrl!,
                        fit: BoxFit.cover,
                        errorWidget: (_, _, _) =>
                            Container(color: VibeColors.surfaceElevated),
                      )
                    else
                      Container(color: VibeColors.surfaceElevated),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.82),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 8,
                      right: 8,
                      bottom: 8,
                      child: Text(
                        tr.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 26),
      ],
    );
  }

  String _greeting(DateTime now) {
    final h = now.hour;
    if (h >= 5 && h < 12) return 'Good morning';
    if (h >= 12 && h < 17) return 'Good afternoon';
    if (h >= 17 && h < 21) return 'Good evening';
    return 'Late night';
  }

  Future<void> _loadInitial() async {
    final client = ref.read(innerTubeClientProvider);
    unawaited(_loadRecentlyPlayed());
    unawaited(_loadDailyMix());
    unawaited(_checkForUpdate());

    if (client == null) {
      if (mounted) {
        setState(() {
          _shelves = const [];
          _initialLoading = false;
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        _initialLoading = _shelves.isEmpty;
        _error = null;
      });
    }

    try {
      _continuationCount = 0;
      final page = await client.getHomeFeedPage();
      if (!mounted) return;
      setState(() {
        _shelves = page.shelves;
        _continuation = page.continuation;
        _initialLoading = false;
      });
      if (_continuation != null && _shelves.length < 8) {
        unawaited(_loadMore());
      }
      // Load signature YouTube Music Home shelves (`Quick picks`, `Trending`,
      // `Forgotten favourites`, `Long listens`, `From the community`, `Covers and remixes`, `This year in music`)
      unawaited(
        client
            .getSupplementalHomeShelves(
              existingTitles: _shelves.map((s) => s.title).toSet(),
              recentTracks: _recentlyPlayed,
            )
            .then((extra) {
          if (!mounted || extra.isEmpty) return;
          final titles = _shelves.map((s) => s.title).toSet();
          final fresh = extra.where((s) => !titles.contains(s.title)).toList();
          if (fresh.isNotEmpty) {
            setState(() => _shelves = [..._shelves, ...fresh]);
          }
        }).catchError((_) {}),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Could not load live YouTube Music feed: $e';
          _initialLoading = false;
        });
      }
    }
  }

  Future<void> _loadRecentlyPlayed() async {
    final db = ref.read(appDatabaseProvider);
    if (db == null) return;
    try {
      final rows = await db.getRecentlyPlayed(limit: 12);
      final tracks = rows
          .map(
            (row) => MusicTrack(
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
            ),
          )
          .toList();
      if (mounted) {
        setState(() => _recentlyPlayed = tracks);
      }
    } catch (_) {}
  }

  Future<void> _loadDailyMix() async {
    final db = ref.read(appDatabaseProvider);
    final client = ref.read(innerTubeClientProvider);
    if (db == null || client == null) return;
    try {
      final svc = DailyMixService(database: db, innerTube: client);
      final mix = await svc.buildPersonalizedDailyMix();
      if (mounted && mix != null) {
        setState(() => _dailyMix = mix);
      }
    } catch (_) {}
  }

  Future<void> _checkForUpdate() async {
    try {
      final info = await GitHubUpdateService().checkForUpdate();
      if (mounted && info != null) {
        setState(() => _updateInfo = info);
      }
    } catch (_) {}
  }

  void _onScroll() {
    if (_loadingMore || _continuation == null) return;
    if (!_scrollController.hasClients) return;
    final maxExtent = _scrollController.position.maxScrollExtent;
    if (_scrollController.position.pixels >= maxExtent - 500) {
      unawaited(_loadMore());
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _continuation == null || _continuationCount >= 3) return;
    final client = ref.read(innerTubeClientProvider);
    if (client == null) return;

    final prevToken = _continuation;
    setState(() => _loadingMore = true);
    try {
      final page = await client.getHomeFeedPage(continuation: prevToken);
      if (!mounted) return;
      final existingTitles = _shelves.map((s) => s.title).toSet();
      final fresh =
          page.shelves.where((s) => !existingTitles.contains(s.title)).toList();
      final nextToken = (fresh.isEmpty || page.continuation == prevToken)
          ? null
          : page.continuation;
      setState(() {
        _shelves = [..._shelves, ...fresh];
        _continuation = nextToken;
        _continuationCount++;
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _continuation = null;
          _loadingMore = false;
        });
      }
    }
  }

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
        onRefresh: _loadInitial,
        child: CustomScrollView(
          controller: _scrollController,
          slivers: [
            VibeNovaCollapsingHeader(
              title: _greeting(DateTime.now()),
              liteMode: liteMode,
              expandedHeight: 74,
              collapsedHeight: 52,
              actions: [
                GlassCircleButton(
                  icon: Icons.groups_rounded,
                  tooltip: 'VibeJam (up to 5 users)',
                  size: 40,
                  iconSize: 20,
                  liteMode: liteMode,
                  isActive: true,
                  activeColor: accent,
                  onTap: () => showVibeJamDialog(context),
                ),
                const SizedBox(width: 8),
                if (!isDesktop)
                  GlassCircleButton(
                    key: const Key('home_settings_button'),
                    icon: Icons.person_rounded,
                    tooltip: 'Settings',
                    size: 40,
                    iconSize: 20,
                    liteMode: liteMode,
                    onTap: () => context.push('/settings'),
                  ),
              ],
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
                  // Subtle brand mark row
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Image.asset(
                          'assets/logo/vibenova_logo.png',
                          width: 20,
                          height: 20,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Icon(
                            Icons.graphic_eq_rounded,
                            size: 16,
                            color: accent,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'vibenova',
                        style: TextStyle(
                          color: VibeColors.textSecondary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Free GitHub Releases Update Banner (with Update now button!)
                  if (_updateInfo != null && !_updateDismissed) ...[
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            accent.withValues(alpha: 0.24),
                            VibeColors.surface,
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.system_update_rounded,
                              color: accent,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Update ${_updateInfo!.latestVersion} ready',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                                const Text(
                                  'New features & playback fixes available',
                                  style: TextStyle(
                                    color: VibeColors.textSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: accent,
                              foregroundColor: Colors.black,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              shape: const StadiumBorder(),
                            ),
                            onPressed: () =>
                                ExternalDownloaderService.openBrowserUrl(
                              _updateInfo!.releaseUrl,
                            ),
                            child: const Text(
                              'Update now',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () =>
                                setState(() => _updateDismissed = true),
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: VibeColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Top picks for you — 6 Daily Mix hero cards (like Spotify & YT Music)
                  Text(
                    'Top picks for you',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 14),
                  Builder(
                    builder: (_) {
                      final poolThumbs = <String>[
                        ..._recentlyPlayed
                            .map((t) => t.thumbnailUrl)
                            .whereType<String>()
                            .where((u) => u.isNotEmpty),
                        ..._shelves
                            .expand((s) => s.items)
                            .map((i) => i.thumbnailUrl)
                            .whereType<String>()
                            .where((u) => u.isNotEmpty),
                      ].toSet().toList();

                      List<String> mixArt(int mixIdx, String seedId) {
                        final seedThumb =
                            'https://i.ytimg.com/vi/$seedId/hqdefault.jpg';
                        if (mixIdx == 0 &&
                            _dailyMix != null &&
                            _dailyMix!.artworkUrls.isNotEmpty) {
                          return _dailyMix!.artworkUrls;
                        }
                        final out = <String>[seedThumb];
                        if (poolThumbs.isNotEmpty) {
                          final start = (mixIdx * 3) % poolThumbs.length;
                          for (int k = 0; k < 3 && out.length < 4; k++) {
                            final u = poolThumbs[(start + k) % poolThumbs.length];
                            if (!out.contains(u)) out.add(u);
                          }
                        }
                        return out;
                      }

                      return SizedBox(
                        height: 312,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            _DailyMixHeroCard(
                              title: _dailyMix?.title ?? 'Daily Mix 1',
                              subtitle: _dailyMix?.subtitle ??
                                  'Seeded from your top artists & fresh releases',
                              artworkUrls: mixArt(0, '4NRXx6U8ABQ'),
                              gradientColors: [
                                accent.withValues(alpha: 0.55),
                                const Color(0xFF140D18),
                              ],
                              onTap: () => openCollectionPage(
                                context,
                                kind: CollectionKind.playlist,
                                browseId: 'daily_mix_1',
                                title: _dailyMix?.title ?? 'Daily Mix 1',
                                subtitle: _dailyMix?.subtitle ??
                                    'Seeded from your top artists & fresh releases',
                                thumbnailUrl: mixArt(0, '4NRXx6U8ABQ').firstOrNull,
                                initialTracks: _dailyMix?.tracks,
                                radioSeedVideoId: '4NRXx6U8ABQ',
                              ),
                            ),
                            const SizedBox(width: 14),
                            _DailyMixHeroCard(
                              title: 'Daily Mix 2',
                              subtitle: 'Electronic, NCS & chill energy picks',
                              artworkUrls: mixArt(1, 'K4DyBUG242c'),
                              gradientColors: const [
                                Color(0xFF2B4196),
                                Color(0xFF0E1324),
                              ],
                              onTap: () => openCollectionPage(
                                context,
                                kind: CollectionKind.playlist,
                                browseId: 'daily_mix_2',
                                title: 'Daily Mix 2',
                                subtitle: 'Electronic, NCS & chill energy picks',
                                thumbnailUrl: mixArt(1, 'K4DyBUG242c').firstOrNull,
                                radioSeedVideoId: 'K4DyBUG242c',
                              ),
                            ),
                            const SizedBox(width: 14),
                            _DailyMixHeroCard(
                              title: 'Daily Mix 3',
                              subtitle: 'Global pop, synthwave & chart hits',
                              artworkUrls: mixArt(2, 'JGwWNGJdvx8'),
                              gradientColors: const [
                                Color(0xFF8E264B),
                                Color(0xFF1A0D16),
                              ],
                              onTap: () => openCollectionPage(
                                context,
                                kind: CollectionKind.playlist,
                                browseId: 'daily_mix_3',
                                title: 'Daily Mix 3',
                                subtitle: 'Global pop, synthwave & chart hits',
                                thumbnailUrl: mixArt(2, 'JGwWNGJdvx8').firstOrNull,
                                radioSeedVideoId: 'JGwWNGJdvx8',
                              ),
                            ),
                            const SizedBox(width: 14),
                            _DailyMixHeroCard(
                              title: 'Daily Mix 4',
                              subtitle: 'Hip-hop, rap anthems & late night beats',
                              artworkUrls: mixArt(3, 'S9bCLpwzSC0'),
                              gradientColors: const [
                                Color(0xFF1F5D48),
                                Color(0xFF0B1A16),
                              ],
                              onTap: () => openCollectionPage(
                                context,
                                kind: CollectionKind.playlist,
                                browseId: 'daily_mix_4',
                                title: 'Daily Mix 4',
                                subtitle: 'Hip-hop, rap anthems & late night beats',
                                thumbnailUrl: mixArt(3, 'S9bCLpwzSC0').firstOrNull,
                                radioSeedVideoId: 'S9bCLpwzSC0',
                              ),
                            ),
                            const SizedBox(width: 14),
                            _DailyMixHeroCard(
                              title: 'Daily Mix 5',
                              subtitle: 'Sinhala & South Asian trending mixes',
                              artworkUrls: mixArt(4, 'xYx-vh2mfKc'),
                              gradientColors: const [
                                Color(0xFF7A4E10),
                                Color(0xFF181209),
                              ],
                              onTap: () => openCollectionPage(
                                context,
                                kind: CollectionKind.playlist,
                                browseId: 'daily_mix_5',
                                title: 'Daily Mix 5',
                                subtitle: 'Sinhala & South Asian trending mixes',
                                thumbnailUrl: mixArt(4, 'xYx-vh2mfKc').firstOrNull,
                                radioSeedVideoId: 'xYx-vh2mfKc',
                              ),
                            ),
                            const SizedBox(width: 14),
                            _DailyMixHeroCard(
                              title: 'Daily Mix 6',
                              subtitle: 'Timeless classics & throwback favourites',
                              artworkUrls: mixArt(5, 'fJ9rUzIMcZQ'),
                              gradientColors: const [
                                Color(0xFF51278F),
                                Color(0xFF130B20),
                              ],
                              onTap: () => openCollectionPage(
                                context,
                                kind: CollectionKind.playlist,
                                browseId: 'daily_mix_6',
                                title: 'Daily Mix 6',
                                subtitle: 'Timeless classics & throwback favourites',
                                thumbnailUrl: mixArt(5, 'fJ9rUzIMcZQ').firstOrNull,
                                radioSeedVideoId: 'fJ9rUzIMcZQ',
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 24),

                  // Recently Played (from local Drift SQLite listening history)
                  if (_recentlyPlayed.isNotEmpty) ...[
                    Row(
                      children: [
                        Text(
                          'Recently played',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: VibeColors.textSecondary,
                          size: 22,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 196,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _recentlyPlayed.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (_, i) {
                          final track = _recentlyPlayed[i];
                          return _ShelfTileCard(
                            item: HomeShelfItem(
                              title: track.title,
                              subtitle: track.artistDisplay,
                              thumbnailUrl: track.thumbnailUrl,
                              track: track,
                            ),
                            onTap: () => ref
                                .read(queueControllerProvider.notifier)
                                .playTrackList(
                                  _recentlyPlayed,
                                  startIndex: i,
                                  sourceLabel: 'Recently played',
                                ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Live Infinite YouTube Music InnerTube Home Shelves
                  if (_initialLoading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_error != null && _shelves.isEmpty)
                    OledSectionCard(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Text(
                          _error!,
                          style: const TextStyle(
                            color: VibeColors.textSecondary,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    )
                  else if (_shelves.isEmpty)
                    const Text(
                      'Pull down to refresh or open Search to stream any track from YouTube Music.',
                      style: TextStyle(
                        color: VibeColors.textSecondary,
                        fontSize: 13,
                      ),
                    )
                  else ...[
                    // Auto-rank shelves below Daily Mixes by user interaction + place Speed dial in the MIDDLE!
                    ...() {
                      final counts = settings.shelfInteractionCounts;
                      final indexed = _shelves.asMap().entries.toList()
                        ..sort((a, b) {
                          final ca = counts[a.value.title] ?? 0;
                          final cb = counts[b.value.title] ?? 0;
                          if (cb != ca) return cb.compareTo(ca);
                          return a.key.compareTo(b.key);
                        });
                      final ranked = indexed.map((e) => e.value).toList();
                      final midIdx = (ranked.length ~/ 2)
                          .clamp(1, 2)
                          .clamp(0, ranked.length);
                      final widgets = <Widget>[];
                      for (var sIdx = 0; sIdx < ranked.length; sIdx++) {
                        if (sIdx == midIdx) {
                          widgets.add(_buildSpeedDialSection(isDesktop));
                        }
                        final shelf = ranked[sIdx];
                        widgets.addAll([
                          Text(
                            shelf.title,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          if (shelf.strapline != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              shelf.strapline!.toUpperCase(),
                              style: const TextStyle(
                                color: VibeColors.textMuted,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          if (shelf.isTrackListShelf)
                            _TrackMixColumnsShelf(
                              shelf: shelf,
                              onPlayTrack: (track) {
                                unawaited(
                                  ref
                                      .read(appSettingsProvider.notifier)
                                      .recordShelfInteraction(shelf.title),
                                );
                                _openShelfItem(
                                  ref,
                                  context,
                                  HomeShelfItem(
                                    title: track.title,
                                    subtitle: track.artistDisplay,
                                    thumbnailUrl: track.thumbnailUrl,
                                    track: track,
                                  ),
                                  shelf: shelf,
                                );
                              },
                              onAddToQueue: (track) => showTrackOptionsForTrack(
                                context,
                                ref,
                                track,
                              ),
                            )
                          else
                            SizedBox(
                              height: 210,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: shelf.items.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(width: 12),
                                itemBuilder: (ctx, i) {
                                  final item = shelf.items[i];
                                  return _ShelfTileCard(
                                    item: item,
                                    onTap: () {
                                      unawaited(
                                        ref
                                            .read(appSettingsProvider.notifier)
                                            .recordShelfInteraction(shelf.title),
                                      );
                                      _openShelfItem(
                                        ref,
                                        context,
                                        item,
                                        shelf: shelf,
                                      );
                                    },
                                  );
                                },
                              ),
                            ),
                          const SizedBox(height: 24),
                        ]);
                      }
                      return widgets;
                    }(),
                    if (_loadingMore)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Center(
                          child: SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(strokeWidth: 2.2),
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _playSeededMix(
    WidgetRef ref, {
    required String seedVideoId,
    required String mixTitle,
  }) async {
    final client = ref.read(innerTubeClientProvider);
    if (client != null) {
      try {
        final radioTracks = await client.getNextRadio(seedVideoId);
        if (radioTracks.isNotEmpty) {
          await ref.read(queueControllerProvider.notifier).playTrackList(
                radioTracks,
                sourceLabel: mixTitle,
              );
          unawaited(_loadRecentlyPlayed());
          return;
        }
      } catch (_) {}
    }
    final fallback = MusicTrack(
      id: seedVideoId,
      videoId: seedVideoId,
      title: mixTitle,
      artistDisplay: 'VibeNova Radio',
      thumbnailUrl: 'https://i.ytimg.com/vi/$seedVideoId/hqdefault.jpg',
    );
    await ref
        .read(queueControllerProvider.notifier)
        .playSingle(fallback, sourceLabel: mixTitle);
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
            sourceLabel: shelf?.title ?? 'Home',
          );
      unawaited(_loadRecentlyPlayed());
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
}

/// Renders a 4-row horizontal paged track shelf ("Song mixes" / "Quick picks"),
/// matching `ss/Screenshot_20261214_130723_hidara.jpg`.
class _TrackMixColumnsShelf extends StatelessWidget {
  const _TrackMixColumnsShelf({
    required this.shelf,
    required this.onPlayTrack,
    required this.onAddToQueue,
  });

  final HomeShelf shelf;
  final ValueChanged<MusicTrack> onPlayTrack;
  final ValueChanged<MusicTrack> onAddToQueue;

  @override
  Widget build(BuildContext context) {
    final tracks = shelf.items
        .where((i) => i.track != null)
        .map((i) => i.track!)
        .toList();
    final colCount = (tracks.length / 4).ceil();

    return SizedBox(
      height: 256,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: colCount,
        separatorBuilder: (_, _) => const SizedBox(width: 14),
        itemBuilder: (context, colIdx) {
          final start = colIdx * 4;
          final end = (start + 4).clamp(0, tracks.length);
          final group = tracks.sublist(start, end);
          return SizedBox(
            width: 310,
            child: Column(
              children: [
                for (final t in group)
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => onPlayTrack(t),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: t.thumbnailUrl != null
                                ? CachedNetworkImage(
                                    imageUrl: t.thumbnailUrl!,
                                    width: 48,
                                    height: 48,
                                    fit: BoxFit.cover,
                                    errorWidget: (_, _, _) => _thumbFallback(),
                                  )
                                : _thumbFallback(),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  t.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  t.artistDisplay,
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
                          InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () => onAddToQueue(t),
                            child: Tooltip(
                              message: 'Track options',
                              child: Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.08),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.14),
                                  ),
                                ),
                                child: const Icon(
                                  Icons.tune_rounded,
                                  color: Colors.white70,
                                  size: 16,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _thumbFallback() {
    return Container(
      width: 48,
      height: 48,
      color: VibeColors.surfaceElevated,
      child: const Icon(Icons.music_note_rounded, color: Colors.white54),
    );
  }
}

class _ShelfTileCard extends StatelessWidget {
  const _ShelfTileCard({required this.item, required this.onTap});

  final HomeShelfItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 146,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: item.thumbnailUrl != null
                  ? CachedNetworkImage(
                      imageUrl: item.thumbnailUrl!,
                      width: 146,
                      height: 146,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => _fallback(),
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
  }

  Widget _fallback() {
    return Container(
      width: 146,
      height: 146,
      color: VibeColors.surfaceElevated,
      child: const Icon(
        Icons.music_note_rounded,
        color: Colors.white54,
        size: 34,
      ),
    );
  }
}

class _DailyMixHeroCard extends StatelessWidget {
  const _DailyMixHeroCard({
    required this.title,
    required this.subtitle,
    required this.gradientColors,
    required this.onTap,
    this.artworkUrls = const [],
  });

  final String title;
  final String subtitle;
  final List<Color> gradientColors;
  final VoidCallback onTap;
  final List<String> artworkUrls;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 236,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          color: VibeColors.surfaceElevated,
          border: Border.all(color: VibeColors.borderSubtle),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top 2x2 square cover collage matching `SS/daily mix.jpg` 1:1
            Expanded(
              flex: 65,
              child: artworkUrls.length >= 4
                  ? Column(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Expanded(
                                child: CachedNetworkImage(
                                  imageUrl: artworkUrls[0],
                                  fit: BoxFit.cover,
                                  height: double.infinity,
                                  errorWidget: (_, _, _) =>
                                      Container(color: VibeColors.surface),
                                ),
                              ),
                              Expanded(
                                child: CachedNetworkImage(
                                  imageUrl: artworkUrls[1],
                                  fit: BoxFit.cover,
                                  height: double.infinity,
                                  errorWidget: (_, _, _) =>
                                      Container(color: VibeColors.surface),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Row(
                            children: [
                              Expanded(
                                child: CachedNetworkImage(
                                  imageUrl: artworkUrls[2],
                                  fit: BoxFit.cover,
                                  height: double.infinity,
                                  errorWidget: (_, _, _) =>
                                      Container(color: VibeColors.surface),
                                ),
                              ),
                              Expanded(
                                child: CachedNetworkImage(
                                  imageUrl: artworkUrls[3],
                                  fit: BoxFit.cover,
                                  height: double.infinity,
                                  errorWidget: (_, _, _) =>
                                      Container(color: VibeColors.surface),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    )
                  : (artworkUrls.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: artworkUrls.first,
                          fit: BoxFit.cover,
                          errorWidget: (_, _, _) =>
                              Container(color: VibeColors.surface),
                        )
                      : Container(color: VibeColors.surface)),
            ),
            // Bottom rich tinted gradient footer matching `SS/daily mix.jpg`
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: gradientColors,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'MADE FOR YOU',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.72),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.78),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
