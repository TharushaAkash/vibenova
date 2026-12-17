import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/glass_widgets.dart';
import '../../app/theme.dart';
import '../../app/transitions.dart';
import '../../core/models/music_models.dart';
import '../../core/providers/player_providers.dart';
import '../../core/settings/app_settings.dart';
import '../../services/audio/queue_controller.dart';
import '../../services/downloads/external_downloader_service.dart';
import '../details/collection_sheet.dart';
import '../player/now_playing_sheet.dart';

/// Dedicated full-screen Playlist / Album / Artist detail page matching
/// `ss/playlist.jpg` (full-bleed hero artwork fading into OLED black, glass
/// Back/+/`⋯` buttons, centered title/subtitle, `[Shuffle] [Play] [Download]`
/// action bar, and full tracklist).
class CollectionPage extends ConsumerStatefulWidget {
  const CollectionPage({
    super.key,
    required this.kind,
    required this.browseId,
    required this.title,
    this.subtitle = '',
    this.thumbnailUrl,
    this.initialTracks,
    this.radioSeedVideoId,
  });

  final CollectionKind kind;
  final String browseId;
  final String title;
  final String subtitle;
  final String? thumbnailUrl;
  final List<MusicTrack>? initialTracks;
  final String? radioSeedVideoId;

  @override
  ConsumerState<CollectionPage> createState() => _CollectionPageState();
}

class _CollectionPageState extends ConsumerState<CollectionPage> {
  bool _loading = true;
  String? _error;
  List<MusicTrack> _tracks = const [];
  List<MusicAlbumRef> _artistAlbums = const [];
  List<MusicPlaylistRef> _artistPlaylists = const [];
  List<MusicArtistRef> _relatedArtists = const [];
  String? _artistAbout;
  bool _aboutExpanded = false;
  String? _resolvedThumb;
  String? _resolvedSubtitle;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (widget.initialTracks != null && widget.initialTracks!.isNotEmpty) {
      setState(() {
        _tracks = widget.initialTracks!;
        _resolvedThumb =
            widget.thumbnailUrl ?? widget.initialTracks!.first.thumbnailUrl;
        _resolvedSubtitle = widget.subtitle;
        _loading = false;
      });
      return;
    }

    final client = ref.read(innerTubeClientProvider);
    if (client == null) {
      setState(() {
        _loading = false;
        _error = 'InnerTube client unavailable';
      });
      return;
    }

    try {
      if (widget.radioSeedVideoId != null &&
          widget.radioSeedVideoId!.isNotEmpty) {
        final radioTracks = await client.getNextRadio(widget.radioSeedVideoId!);
        if (mounted) {
          setState(() {
            _tracks = radioTracks;
            _resolvedThumb = widget.thumbnailUrl ??
                radioTracks.firstOrNull?.thumbnailUrl;
            _resolvedSubtitle = widget.subtitle;
            _loading = false;
          });
        }
        return;
      }
      switch (widget.kind) {
        case CollectionKind.playlist:
          final detail = await client.getPlaylist(widget.browseId);
          if (mounted) {
            setState(() {
              _tracks = detail?.tracks ?? const [];
              _resolvedThumb = detail?.thumbnailUrl ?? widget.thumbnailUrl;
              _resolvedSubtitle = detail?.artistDisplay ?? widget.subtitle;
              _loading = false;
            });
          }
          break;
        case CollectionKind.album:
          final detail = await client.getAlbum(widget.browseId);
          if (mounted) {
            setState(() {
              _tracks = detail?.tracks ?? const [];
              _resolvedThumb = detail?.thumbnailUrl ?? widget.thumbnailUrl;
              _resolvedSubtitle = detail?.artistDisplay ?? widget.subtitle;
              _loading = false;
            });
          }
          break;
        case CollectionKind.artist:
          final detail = await client.getArtist(widget.browseId);
          if (mounted) {
            setState(() {
              _tracks = detail?.topSongs ?? const [];
              _artistAlbums = detail?.albums ?? const [];
              _artistPlaylists = detail?.playlists ?? const [];
              _relatedArtists = detail?.relatedArtists ?? const [];
              _artistAbout = detail?.description;
              _resolvedThumb = detail?.thumbnailUrl ?? widget.thumbnailUrl;
              _resolvedSubtitle = (detail?.subscribers.isNotEmpty == true)
                  ? detail!.subscribers
                  : (widget.subtitle.isNotEmpty ? widget.subtitle : 'Artist');
              _loading = false;
            });
          }
          break;
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Could not load tracks: $e';
        });
      }
    }
  }

  Future<void> _saveToLibrary() async {
    final db = ref.read(appDatabaseProvider);
    if (db == null || _tracks.isEmpty) return;
    final plId = await db.createPlaylist(
      widget.title,
      description: _resolvedSubtitle ?? 'Saved from YouTube Music',
      coverUrl: _resolvedThumb ?? widget.thumbnailUrl,
    );
    for (final t in _tracks) {
      await db.upsertMusicTrack(t);
      await db.addTrackToPlaylist(plId, t.id);
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved "${widget.title}" to Library!'),
          backgroundColor: VibeColors.surfaceElevated,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final accent = settings.accent.color;
    final liteMode = settings.effectiveLiteMode;
    final currentTrackId = ref.watch(
      queueControllerProvider.select((q) => q.currentTrack?.id),
    );
    final thumb = _resolvedThumb ?? widget.thumbnailUrl;

    return Scaffold(
      backgroundColor: VibeColors.background,
      body: CustomScrollView(
        slivers: [
          // Full-bleed Hero Header matching ss/playlist.jpg
          SliverToBoxAdapter(
            child: Stack(
              children: [
                if (thumb != null)
                  SizedBox(
                    height: 360,
                    width: double.infinity,
                    child: CachedNetworkImage(
                      imageUrl: thumb,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => Container(
                        color: VibeColors.surfaceElevated,
                      ),
                    ),
                  )
                else
                  Container(
                    height: 260,
                    color: VibeColors.surfaceElevated,
                  ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.0, 0.45, 0.85, 1.0],
                        colors: [
                          Colors.black.withValues(alpha: 0.35),
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.88),
                          VibeColors.background,
                        ],
                      ),
                    ),
                  ),
                ),
                SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            GlassCircleButton(
                              icon: Icons.chevron_left_rounded,
                              size: 44,
                              iconSize: 28,
                              liteMode: liteMode,
                              onTap: () => Navigator.of(context).pop(),
                            ),
                            const Spacer(),
                            GlassCircleButton(
                              icon: Icons.add_rounded,
                              size: 42,
                              iconSize: 24,
                              liteMode: liteMode,
                              tooltip: 'Save playlist to Library',
                              onTap: _saveToLibrary,
                            ),
                          ],
                        ),
                        const SizedBox(height: 190),
                        Text(
                          widget.title,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          (_resolvedSubtitle?.isNotEmpty == true
                              ? _resolvedSubtitle!
                              : 'YouTube Music'),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: accent,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (widget.kind == CollectionKind.artist) ...[
                          const SizedBox(height: 10),
                          Builder(
                            builder: (ctx) {
                              final following =
                                  settings.isFollowingArtist(widget.browseId);
                              return OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: following
                                      ? Colors.white.withValues(alpha: 0.16)
                                      : Colors.white,
                                  foregroundColor:
                                      following ? Colors.white : Colors.black,
                                  side: BorderSide(
                                    color: Colors.white.withValues(alpha: 0.35),
                                  ),
                                  shape: const StadiumBorder(),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                    vertical: 8,
                                  ),
                                ),
                                onPressed: () => ref
                                    .read(appSettingsProvider.notifier)
                                    .toggleFollowArtist(widget.browseId),
                                child: Text(
                                  following ? 'Following' : 'Follow',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              );
                            },
                          ),
                        ] else if (_tracks.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            '${_tracks.length} SONGS',
                            style: const TextStyle(
                              color: VibeColors.textMuted,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        // [Shuffle Circle] [White Play Pill] [Download Circle]
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            GlassCircleButton(
                              icon: Icons.shuffle_rounded,
                              size: 50,
                              iconSize: 22,
                              liteMode: liteMode,
                              tooltip: 'Shuffle',
                              onTap: _tracks.isEmpty
                                  ? () {}
                                  : () {
                                      final shuffled =
                                          List<MusicTrack>.from(_tracks)
                                            ..shuffle();
                                      unawaited(
                                        ref
                                            .read(
                                              queueControllerProvider.notifier,
                                            )
                                            .playTrackList(
                                              shuffled,
                                              sourceLabel: widget.title,
                                            ),
                                      );
                                    },
                            ),
                            const SizedBox(width: 14),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: Colors.black,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 34,
                                  vertical: 14,
                                ),
                                shape: const StadiumBorder(),
                              ),
                              onPressed: _tracks.isEmpty
                                  ? null
                                  : () => unawaited(
                                        ref
                                            .read(
                                              queueControllerProvider.notifier,
                                            )
                                            .playTrackList(
                                              _tracks,
                                              sourceLabel: widget.title,
                                            ),
                                      ),
                              icon: const Icon(Icons.play_arrow_rounded,
                                  size: 24),
                              label: const Text(
                                'Play',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            GlassCircleButton(
                              icon: Icons.download_rounded,
                              size: 50,
                              iconSize: 22,
                              liteMode: liteMode,
                              tooltip: 'Download first track',
                              onTap: _tracks.isEmpty
                                  ? () {}
                                  : () => ExternalDownloaderService
                                      .handoffTrackDownload(
                                        context,
                                        _tracks.first,
                                      ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Tracklist
          if (_loading)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.redAccent),
                  ),
                ),
              ),
            )
          else if (_tracks.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Text(
                  'No playable tracks found.',
                  style: TextStyle(color: VibeColors.textSecondary),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 160),
              sliver: SliverList.separated(
                itemCount: _tracks.length,
                separatorBuilder: (_, _) => const Divider(indent: 72),
                itemBuilder: (context, i) {
                  final track = _tracks[i];
                  final isCurrent = track.id == currentTrackId;
                  return ListTile(
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: track.thumbnailUrl != null
                          ? CachedNetworkImage(
                              imageUrl: track.thumbnailUrl!,
                              width: 48,
                              height: 48,
                              fit: BoxFit.cover,
                              errorWidget: (_, _, _) => _thumbFallback(),
                            )
                          : _thumbFallback(),
                    ),
                    title: Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isCurrent ? accent : Colors.white,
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
                        fontSize: 12.5,
                      ),
                    ),
                    trailing: IconButton(
                      tooltip: 'More options',
                      icon: const Icon(
                        Icons.more_horiz_rounded,
                        color: VibeColors.textMuted,
                      ),
                      onPressed: () =>
                          showTrackOptionsForTrack(context, ref, track),
                    ),
                    onTap: () => unawaited(
                      ref.read(queueControllerProvider.notifier).playTrackList(
                            _tracks,
                            startIndex: i,
                            sourceLabel: widget.title,
                          ),
                    ),
                  );
                },
              ),
            ),
          if (widget.kind == CollectionKind.artist && _artistAlbums.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Albums & Singles',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 196,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _artistAlbums.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (ctx, i) {
                          final alb = _artistAlbums[i];
                          return InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => openCollectionPage(
                              ctx,
                              kind: CollectionKind.album,
                              browseId: alb.id,
                              title: alb.title,
                              subtitle: alb.artistDisplay,
                              thumbnailUrl: alb.thumbnailUrl,
                            ),
                            child: SizedBox(
                              width: 144,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(14),
                                    child: alb.thumbnailUrl != null
                                        ? CachedNetworkImage(
                                            imageUrl: alb.thumbnailUrl!,
                                            width: 144,
                                            height: 144,
                                            fit: BoxFit.cover,
                                          )
                                        : Container(
                                            width: 144,
                                            height: 144,
                                            color: VibeColors.surfaceElevated,
                                          ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    alb.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
                                  Text(
                                    alb.artistDisplay,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: VibeColors.textSecondary,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (widget.kind == CollectionKind.artist &&
              _artistPlaylists.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Featured Playlists',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 196,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _artistPlaylists.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (ctx, i) {
                          final pl = _artistPlaylists[i];
                          return InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => openCollectionPage(
                              ctx,
                              kind: CollectionKind.playlist,
                              browseId: pl.id,
                              title: pl.title,
                              subtitle: pl.subtitle,
                              thumbnailUrl: pl.thumbnailUrl,
                            ),
                            child: SizedBox(
                              width: 144,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(14),
                                    child: pl.thumbnailUrl != null
                                        ? CachedNetworkImage(
                                            imageUrl: pl.thumbnailUrl!,
                                            width: 144,
                                            height: 144,
                                            fit: BoxFit.cover,
                                          )
                                        : Container(
                                            width: 144,
                                            height: 144,
                                            color: VibeColors.surfaceElevated,
                                          ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    pl.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
                                  Text(
                                    pl.subtitle.isNotEmpty
                                        ? pl.subtitle
                                        : 'Playlist',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: VibeColors.textSecondary,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (widget.kind == CollectionKind.artist &&
              _relatedArtists.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Fans might also like',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 162,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _relatedArtists.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 14),
                        itemBuilder: (ctx, i) {
                          final rel = _relatedArtists[i];
                          return InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => openCollectionPage(
                              ctx,
                              kind: CollectionKind.artist,
                              browseId: rel.id,
                              title: rel.name,
                              subtitle: 'Artist',
                              thumbnailUrl: rel.thumbnailUrl,
                            ),
                            child: SizedBox(
                              width: 116,
                              child: Column(
                                children: [
                                  ClipOval(
                                    child: rel.thumbnailUrl != null
                                        ? CachedNetworkImage(
                                            imageUrl: rel.thumbnailUrl!,
                                            width: 110,
                                            height: 110,
                                            fit: BoxFit.cover,
                                          )
                                        : Container(
                                            width: 110,
                                            height: 110,
                                            color: VibeColors.surfaceElevated,
                                            child: const Icon(
                                              Icons.person_rounded,
                                              color: Colors.white54,
                                              size: 36,
                                            ),
                                          ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    rel.name,
                                    maxLines: 2,
                                    textAlign: TextAlign.center,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (widget.kind == CollectionKind.artist &&
              _artistAbout != null &&
              _artistAbout!.trim().isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => setState(() => _aboutExpanded = !_aboutExpanded),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: VibeColors.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: VibeColors.borderSubtle),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'About',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _artistAbout!,
                          maxLines: _aboutExpanded ? null : 4,
                          overflow: _aboutExpanded
                              ? TextOverflow.visible
                              : TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: VibeColors.textSecondary,
                            fontSize: 13.5,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _aboutExpanded ? 'Show less' : 'Read more',
                          style: TextStyle(
                            color: accent,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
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

/// Pushes [CollectionPage] using a smooth crossfade navigation transition.
Future<void> openCollectionPage(
  BuildContext context, {
  required CollectionKind kind,
  required String browseId,
  required String title,
  String subtitle = '',
  String? thumbnailUrl,
  List<MusicTrack>? initialTracks,
  String? radioSeedVideoId,
}) {
  return Navigator.of(context).push<void>(
    buildCrossfadeRoute(
      CollectionPage(
        kind: kind,
        browseId: browseId,
        title: title,
        subtitle: subtitle,
        thumbnailUrl: thumbnailUrl,
        initialTracks: initialTracks,
        radioSeedVideoId: radioSeedVideoId,
      ),
    ),
  );
}
