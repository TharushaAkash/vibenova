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
import '../details/collection_page.dart';
import '../details/collection_sheet.dart';

/// Dedicated full-screen Mood / Genre / New Releases / Charts category page
/// matching `ss/page.jpg` & `ss/Screenshot_20261214_182202_hidara.jpg`.
class ExploreCategoryPage extends ConsumerStatefulWidget {
  const ExploreCategoryPage({
    super.key,
    required this.title,
    required this.browseId,
    this.params,
    this.headerTint,
  });

  final String title;
  final String browseId;
  final String? params;
  final Color? headerTint;

  @override
  ConsumerState<ExploreCategoryPage> createState() =>
      _ExploreCategoryPageState();
}

class _ExploreCategoryPageState extends ConsumerState<ExploreCategoryPage> {
  bool _loading = true;
  String? _error;
  List<HomeShelf> _shelves = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final client = ref.read(innerTubeClientProvider);
    if (client == null) {
      setState(() {
        _loading = false;
        _error = 'InnerTube client unavailable';
      });
      return;
    }
    try {
      final shelves = await client.getBrowseShelves(
        widget.browseId,
        params: widget.params,
      );
      if (mounted) {
        setState(() {
          _shelves = shelves;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Could not load ${widget.title}: $e';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final liteMode = settings.effectiveLiteMode;
    final tint = widget.headerTint ?? settings.accent.color;

    return Scaffold(
      backgroundColor: VibeColors.background,
      body: Stack(
        children: [
          if (!liteMode)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 180,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      tint.withValues(alpha: 0.36),
                      VibeColors.background,
                    ],
                  ),
                ),
              ),
            ),
          SafeArea(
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
                Text(
                  widget.title,
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
                const SizedBox(height: 20),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_error != null)
                  Text(
                    _error!,
                    style: const TextStyle(color: Colors.redAccent),
                  )
                else if (_shelves.isEmpty)
                  const Text(
                    'No shelves found in this category.',
                    style: TextStyle(color: VibeColors.textSecondary),
                  )
                else
                  for (final shelf in _shelves) ...[
                    Text(
                      shelf.title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 214,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: shelf.items.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (_, i) {
                          final item = shelf.items[i];
                          return GestureDetector(
                            onTap: () => _openItem(item, shelf),
                            child: SizedBox(
                              width: 150,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(16),
                                    child: item.thumbnailUrl != null
                                        ? CachedNetworkImage(
                                            imageUrl: item.thumbnailUrl!,
                                            width: 150,
                                            height: 150,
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
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openItem(HomeShelfItem item, HomeShelf shelf) async {
    if (item.track != null) {
      final shelfTracks = shelf.items
          .where((e) => e.track != null)
          .map((e) => e.track!)
          .toList();
      final idx = shelfTracks.indexWhere((t) => t.id == item.track!.id);
      await ref.read(queueControllerProvider.notifier).playTrackList(
            shelfTracks,
            startIndex: idx < 0 ? 0 : idx,
            sourceLabel: shelf.title,
          );
    } else if (item.playlist != null) {
      await openCollectionPage(
        context,
        kind: CollectionKind.playlist,
        browseId: item.playlist!.id,
        title: item.title,
        subtitle: item.subtitle,
        thumbnailUrl: item.thumbnailUrl,
      );
    } else if (item.album != null) {
      await openCollectionPage(
        context,
        kind: CollectionKind.album,
        browseId: item.album!.id,
        title: item.title,
        subtitle: item.subtitle,
        thumbnailUrl: item.thumbnailUrl,
      );
    } else if (item.artist != null) {
      await openCollectionPage(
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
      width: 150,
      height: 150,
      color: VibeColors.surfaceElevated,
      child:
          const Icon(Icons.music_note_rounded, color: Colors.white54, size: 32),
    );
  }
}

Future<void> openExploreCategoryPage(
  BuildContext context, {
  required String title,
  required String browseId,
  String? params,
  Color? headerTint,
}) {
  return Navigator.of(context).push<void>(
    buildCrossfadeRoute(
      ExploreCategoryPage(
        title: title,
        browseId: browseId,
        params: params,
        headerTint: headerTint,
      ),
    ),
  );
}
