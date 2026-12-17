import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/collapsing_header.dart';
import '../../app/glass_widgets.dart';
import '../../app/theme.dart';
import '../../core/database/app_database.dart';
import '../../core/models/music_models.dart';
import '../../core/providers/player_providers.dart';
import '../../core/settings/app_settings.dart';
import '../../services/audio/queue_controller.dart';
import '../../services/downloads/download_manager.dart';
import '../../services/import/playlist_importer_service.dart';
import '../../services/local/local_audio_scanner.dart';
import '../details/collection_page.dart';
import '../details/collection_sheet.dart';
import 'library_collection_page.dart';

/// Library tab: Liked Songs, Offline Downloads, Local Audio Files scanner,
/// Listening History, Custom Playlists, and Free ($0) YouTube/Spotify/JSON Importers.
class LibraryPage extends ConsumerStatefulWidget {
  const LibraryPage({super.key});

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage> {
  int _likedCount = 0;
  int _downloadCount = 0;
  int _localCount = 0;
  int _historyCount = 0;
  List<Playlist> _playlists = const [];
  bool _scanningLocal = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final db = ref.read(appDatabaseProvider);
    if (db == null) return;
    try {
      final liked = await db.getLikedTracks();
      final downloads = await db.getDownloadedTracks();
      final locals = await db.getLocalAudioTracks();
      final history = await db.getRecentlyPlayed(limit: 50);
      final playlists = await db.getAllPlaylists();
      if (!mounted) return;
      setState(() {
        _likedCount = liked.length;
        _downloadCount = downloads.length;
        _localCount = locals.length;
        _historyCount = history.length;
        _playlists = playlists;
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
    final activeDownloads = ref.watch(downloadManagerProvider);
    final downloadingNow = activeDownloads.values
        .where((j) => j.status == DownloadJobStatus.downloading)
        .length;

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: accent,
        onRefresh: _refresh,
        child: CustomScrollView(
          slivers: [
            VibeNovaCollapsingHeader(
              title: 'Library',
              liteMode: liteMode,
              actions: [
                IconButton(
                  tooltip: 'New playlist',
                  onPressed: _showCreatePlaylistDialog,
                  icon: Icon(Icons.add_rounded, color: accent, size: 26),
                ),
              ],
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                20,
                10,
                20,
                isDesktop ? 28 : 175,
              ),
              sliver: SliverList.list(
                children: [

            // Core Local Collections
            OledSectionCard(
              children: [
                ListTile(
                  leading: const SettingsIconBadge(
                    icon: Icons.favorite_rounded,
                    color: Color(0xFFFF4E78),
                  ),
                  title: const Text('Liked songs'),
                  subtitle: Text(
                    '$_likedCount tracks • Stored locally on device',
                    style: const TextStyle(
                      color: VibeColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right_rounded,
                    color: VibeColors.textMuted,
                  ),
                  onTap: () => _openTrackListSheet(
                    title: 'Liked songs',
                    loader: (db) async =>
                        (await db.getLikedTracks()).map(_rowToTrack).toList(),
                  ),
                ),
                const Divider(),
                ListTile(
                  leading: const SettingsIconBadge(
                    icon: Icons.download_done_rounded,
                    color: Color(0xFF2ED8C3),
                  ),
                  title: const Text('Downloads'),
                  subtitle: Text(
                    downloadingNow > 0
                        ? '$_downloadCount saved • $downloadingNow downloading...'
                        : '$_downloadCount tracks • Offline audio, artwork & lyrics',
                    style: const TextStyle(
                      color: VibeColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right_rounded,
                    color: VibeColors.textMuted,
                  ),
                  onTap: _openDownloadsSheet,
                ),
                const Divider(),
                ListTile(
                  leading: const SettingsIconBadge(
                    icon: Icons.folder_rounded,
                    color: Color(0xFFF7B93E),
                  ),
                  title: const Text('Local audio files'),
                  subtitle: Text(
                    _scanningLocal
                        ? 'Scanning Music & Downloads folders...'
                        : '$_localCount files • MP3, M4A, FLAC offline playback',
                    style: const TextStyle(
                      color: VibeColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  trailing: _scanningLocal
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : TextButton(
                          onPressed: _scanLocalMusic,
                          child: const Text('Scan'),
                        ),
                  onTap: () => _openTrackListSheet(
                    title: 'Local audio files',
                    loader: (db) async => (await db.getLocalAudioTracks())
                        .map(_rowToTrack)
                        .toList(),
                  ),
                ),
                const Divider(),
                ListTile(
                  leading: const SettingsIconBadge(
                    icon: Icons.history_rounded,
                    color: Color(0xFFB084FF),
                  ),
                  title: const Text('Listening history'),
                  subtitle: Text(
                    '$_historyCount recent tracks • Feeds Daily Mix & Ranks',
                    style: const TextStyle(
                      color: VibeColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right_rounded,
                    color: VibeColors.textMuted,
                  ),
                  onTap: () => _openTrackListSheet(
                    title: 'Listening history',
                    loader: (db) async =>
                        (await db.getRecentlyPlayed(limit: 50))
                            .map(_rowToTrack)
                            .toList(),
                  ),
                ),
                const Divider(),
                ListTile(
                  leading: const SettingsIconBadge(
                    icon: Icons.person_rounded,
                    color: Color(0xFF5AE4A8),
                  ),
                  title: const Text('Followed artists'),
                  subtitle: Text(
                    '${settings.followedArtistIds.length} artists • Quick access to artist pages',
                    style: const TextStyle(
                      color: VibeColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right_rounded,
                    color: VibeColors.textMuted,
                  ),
                  onTap: () => _showFollowedArtistsSheet(
                    settings.followedArtistIds.toList(),
                    accent,
                  ),
                ),
              ],
            ),

            // Free Importers & Backup
            const OledSectionLabel('Free Import & Backup'),
            OledSectionCard(
              children: [
                ListTile(
                  leading: const SettingsIconBadge(
                    icon: Icons.link_rounded,
                    color: Color(0xFF4EA8FF),
                  ),
                  title: const Text('Import YouTube or Spotify playlist'),
                  subtitle: const Text(
                    'Paste any public playlist link • 100% free, no login needed',
                    style: TextStyle(
                      color: VibeColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right_rounded,
                    color: VibeColors.textMuted,
                  ),
                  onTap: _showImportLinkDialog,
                ),
                const Divider(),
                ListTile(
                  leading: const SettingsIconBadge(
                    icon: Icons.backup_rounded,
                    color: Color(0xFF8CD943),
                  ),
                  title: const Text('Backup / Restore JSON'),
                  subtitle: const Text(
                    'Copy or restore your Liked Songs & Playlists',
                    style: TextStyle(
                      color: VibeColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right_rounded,
                    color: VibeColors.textMuted,
                  ),
                  onTap: _showJsonBackupSheet,
                ),
              ],
            ),

            // Custom & Imported Playlists
            Row(
              children: [
                const OledSectionLabel('Your Playlists'),
                const Spacer(),
                TextButton.icon(
                  onPressed: _showCreatePlaylistDialog,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Create'),
                ),
              ],
            ),
            if (_playlists.isEmpty)
              const OledSectionCard(
                padding: EdgeInsets.all(18),
                children: [
                  Text(
                    'No playlists yet. Tap Create or import a YouTube / Spotify playlist link above.',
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
                  for (var i = 0; i < _playlists.length; i++) ...[
                    if (i > 0) const Divider(),
                    ListTile(
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: _playlists[i].coverUrl != null
                            ? CachedNetworkImage(
                                imageUrl: _playlists[i].coverUrl!,
                                width: 46,
                                height: 46,
                                fit: BoxFit.cover,
                                errorWidget: (_, _, _) => _artFallback(),
                              )
                            : _artFallback(),
                      ),
                      title: Text(_playlists[i].name),
                      subtitle: Text(
                        _playlists[i].description.isNotEmpty
                            ? _playlists[i].description
                            : 'Local playlist',
                        style: const TextStyle(
                          color: VibeColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      trailing: IconButton(
                        tooltip: 'Delete playlist',
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          color: VibeColors.textMuted,
                          size: 20,
                        ),
                        onPressed: () async {
                          final db = ref.read(appDatabaseProvider);
                          if (db == null) return;
                          await db.deletePlaylist(_playlists[i].id);
                          await _refresh();
                        },
                      ),
                      onTap: () => _openTrackListSheet(
                        title: _playlists[i].name,
                        loader: (db) async =>
                            (await db.getPlaylistTracks(_playlists[i].id))
                                .map(_rowToTrack)
                                .toList(),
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

  Future<void> _scanLocalMusic() async {
    final db = ref.read(appDatabaseProvider);
    if (db == null || _scanningLocal) return;
    setState(() => _scanningLocal = true);
    int total = 0;
    try {
      for (final dir in LocalAudioScanner.defaultMusicDirectories()) {
        total += await LocalAudioScanner.scanDirectory(dir, db);
      }
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Scanned local folders: $total audio files indexed.'),
            backgroundColor: VibeColors.surfaceElevated,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _scanningLocal = false);
    }
  }

  Future<void> _openTrackListSheet({
    required String title,
    required Future<List<MusicTrack>> Function(AppDatabase db) loader,
  }) async {
    final db = ref.read(appDatabaseProvider);
    if (db == null) return;
    final tracks = await loader(db);
    if (!mounted) return;
    await openLibraryCollectionPage(context, title: title, tracks: tracks);
    await _refresh();
  }

  Future<void> _openDownloadsSheet() async {
    final db = ref.read(appDatabaseProvider);
    if (db == null) return;
    final items = await db.getDownloadedTracks();
    if (!mounted) return;
    final tracks = items.map((e) => _rowToTrack(e.track)).toList();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: VibeColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.75,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        expand: false,
        builder: (_, scrollController) => Column(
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
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
              child: Row(
                children: [
                  Text('Downloads', style: Theme.of(ctx).textTheme.titleLarge),
                  const Spacer(),
                  if (tracks.isNotEmpty)
                    FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        unawaited(
                          ref
                              .read(queueControllerProvider.notifier)
                              .playTrackList(tracks, sourceLabel: 'Downloads'),
                        );
                      },
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: const Text('Play offline'),
                    ),
                ],
              ),
            ),
            const Divider(),
            Expanded(
              child: items.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'No offline downloads yet.\nOpen Now Playing → ⋯ → Download for offline.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: VibeColors.textSecondary),
                        ),
                      ),
                    )
                  : ListView.separated(
                      controller: scrollController,
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const Divider(indent: 72),
                      itemBuilder: (_, i) {
                        final item = items[i];
                        final artPath = item.download.artworkPath;
                        final mb = (item.download.fileSizeBytes / (1024 * 1024))
                            .toStringAsFixed(1);
                        return ListTile(
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: (artPath != null &&
                                    File(artPath).existsSync())
                                ? Image.file(
                                    File(artPath),
                                    width: 46,
                                    height: 46,
                                    fit: BoxFit.cover,
                                  )
                                : _artFallback(),
                          ),
                          title: Text(
                            item.track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '${item.track.artistDisplay} • $mb MB (${item.download.quality})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: VibeColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                          trailing: IconButton(
                            tooltip: 'Delete download',
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              color: Colors.redAccent,
                              size: 20,
                            ),
                            onPressed: () async {
                              await ref
                                  .read(downloadManagerProvider.notifier)
                                  .removeDownload(item.track.id);
                              if (ctx.mounted) Navigator.pop(ctx);
                            },
                          ),
                          onTap: () {
                            Navigator.pop(ctx);
                            unawaited(
                              ref
                                  .read(queueControllerProvider.notifier)
                                  .playTrackList(
                                    tracks,
                                    startIndex: i,
                                    sourceLabel: 'Downloads',
                                  ),
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
    await _refresh();
  }

  Future<void> _showCreatePlaylistDialog() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: VibeColors.surface,
        title: const Text('New playlist'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Playlist name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty) return;

    final db = ref.read(appDatabaseProvider);
    if (db == null) return;
    await db.createPlaylist(name);
    await _refresh();
  }

  Future<void> _showImportLinkDialog() async {
    final controller = TextEditingController();
    final link = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: VibeColors.surface,
        title: const Text('Import playlist link'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Paste a YouTube, YouTube Music, or public Spotify playlist URL:',
              style: TextStyle(color: VibeColors.textSecondary, fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'https://music.youtube.com/playlist?list=...',
              ),
            ),
          ],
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
      final ImportResult res;
      if (PlaylistImporterService.extractSpotifyPlaylistId(link) != null) {
        res = await importer.importSpotifyPlaylist(link);
      } else {
        res = await importer.importYouTubePlaylist(link);
      }
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Imported "${res.playlistTitle}" (${res.importedCount} tracks)!',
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

  Future<void> _showJsonBackupSheet() async {
    final db = ref.read(appDatabaseProvider);
    if (db == null) return;
    final importer = PlaylistImporterService(database: db);

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: VibeColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.copy_rounded),
                title: const Text('Copy JSON backup to clipboard'),
                subtitle: const Text(
                  'Exports all Liked Songs & custom playlists',
                  style: TextStyle(color: VibeColors.textSecondary, fontSize: 12),
                ),
                onTap: () async {
                  final jsonStr = await importer.exportLibraryJson();
                  await Clipboard.setData(ClipboardData(text: jsonStr));
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Library JSON backup copied to clipboard!'),
                        backgroundColor: VibeColors.surfaceElevated,
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.restore_rounded),
                title: const Text('Restore JSON backup from clipboard'),
                subtitle: const Text(
                  'Merges Liked Songs & playlists into this device',
                  style: TextStyle(color: VibeColors.textSecondary, fontSize: 12),
                ),
                onTap: () async {
                  final clip = await Clipboard.getData(Clipboard.kTextPlain);
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (clip?.text == null || clip!.text!.trim().isEmpty) return;
                  try {
                    final r = await importer.importLibraryJson(clip.text!);
                    await _refresh();
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Restored ${r.likedCount} liked songs & ${r.playlistCount} playlists!',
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
                          content: Text('Invalid JSON backup: $e'),
                          backgroundColor: Colors.redAccent,
                        ),
                      );
                    }
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showFollowedArtistsSheet(List<String> artistIds, Color accent) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: VibeColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Followed artists',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              if (artistIds.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    'No followed artists yet. Open any artist page and tap Follow.',
                    style: TextStyle(color: VibeColors.textSecondary),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: artistIds.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final id = artistIds[i];
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: accent.withValues(alpha: 0.2),
                          child: Icon(Icons.person_rounded, color: accent),
                        ),
                        title: Text(
                          id.startsWith('UC') ? 'Artist ($id)' : id,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: TextButton(
                          onPressed: () {
                            ref
                                .read(appSettingsProvider.notifier)
                                .toggleFollowArtist(id);
                            Navigator.pop(ctx);
                          },
                          child: const Text('Unfollow'),
                        ),
                        onTap: () {
                          Navigator.pop(ctx);
                          openCollectionPage(
                            context,
                            kind: CollectionKind.artist,
                            browseId: id,
                            title: id.startsWith('UC') ? 'Artist' : id,
                          );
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

  Widget _artFallback() {
    return Container(
      width: 46,
      height: 46,
      color: VibeColors.surfaceElevated,
      child: const Icon(Icons.music_note_rounded, color: Colors.white54),
    );
  }
}
