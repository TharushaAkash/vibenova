import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/music_models.dart';
import 'tables.dart';

part 'app_database.g.dart';

/// Aggregated artist listening count for Daily Mix seeding & Ranks stats.
class TopArtistStat {
  const TopArtistStat({
    required this.artistId,
    required this.artistName,
    required this.playCount,
    this.topTrackId,
  });

  final String artistId;
  final String artistName;
  final int playCount;
  final String? topTrackId;
}

/// Aggregated top-track listening stat for the Ranks tab.
class TopTrackStat {
  const TopTrackStat({
    required this.track,
    required this.playCount,
    required this.totalListenMs,
  });

  final Track track;
  final int playCount;
  final int totalListenMs;
}

/// Aggregated downloaded track + file/artwork metadata for Offline Library.
class DownloadedTrackItem {
  const DownloadedTrackItem({
    required this.track,
    required this.download,
  });

  final Track track;
  final Download download;
}

/// Saved playback session snapshot for restoring queue & position on launch.
class SavedQueueSession {
  const SavedQueueSession({
    required this.trackIds,
    required this.currentIndex,
    required this.positionMs,
    required this.shuffleEnabled,
    required this.repeatMode,
  });

  final List<String> trackIds;
  final int currentIndex;
  final int positionMs;
  final bool shuffleEnabled;
  final String repeatMode;
}

@DriftDatabase(
  tables: [
    Artists,
    Albums,
    Tracks,
    TrackArtists,
    LocalFiles,
    Playlists,
    PlaylistTracks,
    ListeningHistory,
    Downloads,
    LyricsCache,
    QueueStateTable,
    SearchHistory,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  /// Opens an isolated in-memory SQLite instance for automated unit tests.
  factory AppDatabase.forTesting() => AppDatabase(NativeDatabase.memory());

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  static LazyDatabase _openConnection() {
    return LazyDatabase(() async {
      final dir = await getApplicationDocumentsDirectory();
      final dbDir = Directory(p.join(dir.path, 'VibeNova'));
      if (!await dbDir.exists()) {
        await dbDir.create(recursive: true);
      }
      final file = File(p.join(dbDir.path, 'vibenova.sqlite'));
      return NativeDatabase.createInBackground(file);
    });
  }

  // ── TRACKS, ARTISTS & ALBUMS ──────────────────────────────────────────────

  /// Upserts a [MusicTrack] along with its normalized `ARTISTS`, `TRACK_ARTISTS`,
  /// and optional `ALBUMS` rows inside a single transaction.
  Future<void> upsertMusicTrack(MusicTrack track) async {
    await transaction(() async {
      if (track.artists.isNotEmpty) {
        for (final artist in track.artists) {
          await into(artists).insertOnConflictUpdate(
            ArtistsCompanion(
              id: Value(artist.id),
              name: Value(artist.name),
              thumbnailUrl: Value(artist.thumbnailUrl),
            ),
          );
        }
      }

      if (track.albumId != null && track.albumId!.isNotEmpty) {
        await into(albums).insertOnConflictUpdate(
          AlbumsCompanion(
            id: Value(track.albumId!),
            title: Value(track.albumTitle ?? ''),
            artistId: Value(
              track.artists.isNotEmpty ? track.artists.first.id : null,
            ),
            thumbnailUrl: Value(track.thumbnailUrl),
          ),
        );
      }

      final existing = await (select(tracks)
            ..where((t) => t.id.equals(track.id)))
          .getSingleOrNull();

      await into(tracks).insertOnConflictUpdate(
        TracksCompanion(
          id: Value(track.id),
          source: Value(track.source),
          videoId: Value(track.effectiveVideoId),
          title: Value(track.title),
          artistDisplay: Value(track.artistDisplay),
          albumId: Value(track.albumId),
          durationMs: Value(track.durationMs),
          thumbnailUrl: Value(track.thumbnailUrl ?? existing?.thumbnailUrl),
          bestPartMs: Value(track.bestPartMs ?? existing?.bestPartMs),
          isLiked: Value(existing?.isLiked ?? track.isLiked),
          likedAt: Value(existing?.likedAt),
        ),
      );

      if (track.artists.isNotEmpty) {
        await (delete(trackArtists)..where((ta) => ta.trackId.equals(track.id)))
            .go();
        for (var i = 0; i < track.artists.length; i++) {
          await into(trackArtists).insertOnConflictUpdate(
            TrackArtistsCompanion.insert(
              trackId: track.id,
              artistId: track.artists[i].id,
              position: Value(i),
            ),
          );
        }
      }
    });
  }

  Future<Track?> getTrackById(String trackId) {
    return (select(tracks)..where((t) => t.id.equals(trackId)))
        .getSingleOrNull();
  }

  Future<List<Artist>> getArtistsForTrack(String trackId) async {
    final query = select(trackArtists).join([
      innerJoin(artists, artists.id.equalsExp(trackArtists.artistId)),
    ])
      ..where(trackArtists.trackId.equals(trackId))
      ..orderBy([OrderingTerm.asc(trackArtists.position)]);

    final rows = await query.get();
    return rows.map((row) => row.readTable(artists)).toList();
  }

  /// Toggles like state for [trackId] and returns the new `isLiked` value.
  Future<bool> toggleTrackLike(String trackId) async {
    final current = await getTrackById(trackId);
    if (current == null) return false;
    final nextLiked = !current.isLiked;
    await (update(tracks)..where((t) => t.id.equals(trackId))).write(
      TracksCompanion(
        isLiked: Value(nextLiked),
        likedAt: Value(nextLiked ? DateTime.now().toUtc() : null),
      ),
    );
    return nextLiked;
  }

  Stream<List<Track>> watchLikedTracks() {
    return (select(tracks)
          ..where((t) => t.isLiked.equals(true))
          ..orderBy([(t) => OrderingTerm.desc(t.likedAt)]))
        .watch();
  }

  /// Caches the resolved Best Part timestamp (`null` means not available).
  Future<void> setTrackBestPartMs(String trackId, int? bestPartMs) async {
    await (update(tracks)..where((t) => t.id.equals(trackId))).write(
      TracksCompanion(bestPartMs: Value(bestPartMs)),
    );
  }

  // ── LOCAL FILES & OFFLINE DOWNLOADS ───────────────────────────────────────

  Future<void> upsertLocalFile({
    required MusicTrack track,
    required String localPath,
    required int fileSizeBytes,
    required DateTime modifiedAt,
  }) async {
    await transaction(() async {
      await upsertMusicTrack(track);
      await into(localFiles).insertOnConflictUpdate(
        LocalFilesCompanion.insert(
          trackId: track.id,
          localPath: localPath,
          fileSizeBytes: Value(fileSizeBytes),
          modifiedAt: modifiedAt,
        ),
      );
    });
  }

  Future<void> upsertDownload({
    required String trackId,
    required String filePath,
    String? artworkPath,
    int fileSizeBytes = 0,
    String quality = 'high',
    String status = 'completed',
    double progress = 1.0,
    DateTime? downloadedAt,
  }) async {
    await into(downloads).insertOnConflictUpdate(
      DownloadsCompanion.insert(
        trackId: trackId,
        filePath: filePath,
        artworkPath: Value(artworkPath),
        fileSizeBytes: Value(fileSizeBytes),
        quality: Value(quality),
        status: Value(status),
        progress: Value(progress),
        downloadedAt: Value(downloadedAt ?? DateTime.now().toUtc()),
      ),
    );
  }

  Future<Download?> getDownload(String trackId) {
    return (select(downloads)..where((d) => d.trackId.equals(trackId)))
        .getSingleOrNull();
  }

  /// Resolves a playable local file path if [trackId] is either a completed
  /// offline download or a scanned local audio file (Priority 1 for StreamResolver).
  Future<String?> resolveLocalPlayablePath(String trackId) async {
    final dl = await (select(downloads)
          ..where(
            (d) => d.trackId.equals(trackId) & d.status.equals('completed'),
          ))
        .getSingleOrNull();
    if (dl != null && dl.filePath.isNotEmpty) {
      return dl.filePath;
    }

    final local = await (select(localFiles)
          ..where((l) => l.trackId.equals(trackId)))
        .getSingleOrNull();
    if (local != null && local.localPath.isNotEmpty) {
      return local.localPath;
    }
    return null;
  }

  // ── PLAYLISTS (DUPLICATES SUPPORTED VIA SURROGATE ID) ─────────────────────

  Future<int> createPlaylist(
    String name, {
    String description = '',
    String? coverUrl,
    String? sourceUrl,
  }) {
    return into(playlists).insert(
      PlaylistsCompanion.insert(
        name: name,
        description: Value(description),
        coverUrl: Value(coverUrl),
        sourceUrl: Value(sourceUrl),
      ),
    );
  }

  /// Appends [trackId] to [playlistId]. Duplicate entries are allowed because
  /// `PLAYLIST_TRACKS` uses an autoincrement surrogate primary key.
  Future<int> addTrackToPlaylist(int playlistId, String trackId) async {
    final existing = await (select(playlistTracks)
          ..where((pt) => pt.playlistId.equals(playlistId)))
        .get();
    final nextPos = existing.length;
    final rowId = await into(playlistTracks).insert(
      PlaylistTracksCompanion.insert(
        playlistId: playlistId,
        trackId: trackId,
        position: Value(nextPos),
      ),
    );
    await (update(playlists)..where((p) => p.id.equals(playlistId))).write(
      PlaylistsCompanion(updatedAt: Value(DateTime.now().toUtc())),
    );
    return rowId;
  }

  Future<void> removePlaylistEntryById(int playlistTrackRowId) async {
    await (delete(playlistTracks)
          ..where((pt) => pt.id.equals(playlistTrackRowId)))
        .go();
  }

  Future<List<Track>> getPlaylistTracks(int playlistId) async {
    final query = select(playlistTracks).join([
      innerJoin(tracks, tracks.id.equalsExp(playlistTracks.trackId)),
    ])
      ..where(playlistTracks.playlistId.equals(playlistId))
      ..orderBy([OrderingTerm.asc(playlistTracks.position)]);

    final rows = await query.get();
    return rows.map((row) => row.readTable(tracks)).toList();
  }

  // ── LISTENING HISTORY, RANKS & DAILY MIX QUERIES ──────────────────────────

  Future<void> logListeningEvent(
    String trackId, {
    int listenDurationMs = 0,
    DateTime? playedAt,
  }) async {
    await into(listeningHistory).insert(
      ListeningHistoryCompanion.insert(
        trackId: trackId,
        listenDurationMs: Value(listenDurationMs),
        playedAt: Value(playedAt ?? DateTime.now().toUtc()),
      ),
    );
  }

  Future<List<Track>> getRecentlyPlayed({int limit = 20}) async {
    final rows = await customSelect(
      '''
      SELECT t.* FROM tracks t
      INNER JOIN (
        SELECT track_id, MAX(played_at) AS last_played
        FROM listening_history
        GROUP BY track_id
      ) h ON t.id = h.track_id
      ORDER BY h.last_played DESC
      LIMIT ?
      ''',
      variables: [Variable.withInt(limit)],
      readsFrom: {tracks, listeningHistory},
    ).get();

    return rows.map((r) => tracks.map(r.data)).toList();
  }

  /// Returns top [limit] artists from the last [days] days along with each
  /// artist's most-played track ID (feeds the Daily Mix algorithm).
  Future<List<TopArtistStat>> getTopArtistsInWindow({
    int days = 30,
    int limit = 5,
    DateTime? now,
  }) async {
    final cutoff = (now ?? DateTime.now().toUtc())
        .subtract(Duration(days: days))
        .millisecondsSinceEpoch ~/
        1000;

    final rows = await customSelect(
      '''
      SELECT a.id AS artist_id,
             a.name AS artist_name,
             COUNT(lh.id) AS play_count,
             (
               SELECT ta2.track_id
               FROM track_artists ta2
               INNER JOIN listening_history lh2 ON lh2.track_id = ta2.track_id
               WHERE ta2.artist_id = a.id AND lh2.played_at >= ?
               GROUP BY ta2.track_id
               ORDER BY COUNT(lh2.id) DESC
               LIMIT 1
             ) AS top_track_id
      FROM listening_history lh
      INNER JOIN track_artists ta ON ta.track_id = lh.track_id
      INNER JOIN artists a ON a.id = ta.artist_id
      WHERE lh.played_at >= ?
      GROUP BY a.id, a.name
      ORDER BY play_count DESC
      LIMIT ?
      ''',
      variables: [
        Variable.withInt(cutoff),
        Variable.withInt(cutoff),
        Variable.withInt(limit),
      ],
      readsFrom: {listeningHistory, trackArtists, artists},
    ).get();

    return rows
        .map(
          (r) => TopArtistStat(
            artistId: r.read<String>('artist_id'),
            artistName: r.read<String>('artist_name'),
            playCount: r.read<int>('play_count'),
            topTrackId: r.readNullable<String>('top_track_id'),
          ),
        )
        .toList();
  }

  /// Returns track IDs played within the last [hours] (default 24h) so Daily Mix
  /// can exclude recently heard tracks.
  Future<Set<String>> getRecentlyPlayedTrackIds({
    int hours = 24,
    DateTime? now,
  }) async {
    final cutoff =
        (now ?? DateTime.now().toUtc()).subtract(Duration(hours: hours));
    final rows = await (select(listeningHistory)
          ..where((h) => h.playedAt.isBiggerOrEqualValue(cutoff)))
        .get();
    return rows.map((r) => r.trackId).toSet();
  }

  Future<int> getTotalListeningMs() async {
    final row = await customSelect(
      'SELECT COALESCE(SUM(listen_duration_ms), 0) AS total_ms FROM listening_history',
      readsFrom: {listeningHistory},
    ).getSingle();
    return row.read<int>('total_ms');
  }

  Future<int> getTotalPlayCount() async {
    final row = await customSelect(
      'SELECT COUNT(*) AS cnt FROM listening_history',
      readsFrom: {listeningHistory},
    ).getSingle();
    return row.read<int>('cnt');
  }

  Future<List<TopTrackStat>> getTopTracks({int limit = 20}) async {
    final rows = await customSelect(
      '''
      SELECT t.*,
             COUNT(lh.id) AS play_count,
             COALESCE(SUM(lh.listen_duration_ms), 0) AS total_listen_ms
      FROM listening_history lh
      INNER JOIN tracks t ON t.id = lh.track_id
      GROUP BY t.id
      ORDER BY play_count DESC
      LIMIT ?
      ''',
      variables: [Variable.withInt(limit)],
      readsFrom: {tracks, listeningHistory},
    ).get();

    return rows
        .map(
          (r) => TopTrackStat(
            track: tracks.map(r.data),
            playCount: r.read<int>('play_count'),
            totalListenMs: r.read<int>('total_listen_ms'),
          ),
        )
        .toList();
  }

  Future<List<DownloadedTrackItem>> getDownloadedTracks() async {
    final query = select(downloads).join([
      innerJoin(tracks, tracks.id.equalsExp(downloads.trackId)),
    ])
      ..where(downloads.status.equals('completed'))
      ..orderBy([OrderingTerm.desc(downloads.downloadedAt)]);

    final rows = await query.get();
    return rows
        .map(
          (r) => DownloadedTrackItem(
            track: r.readTable(tracks),
            download: r.readTable(downloads),
          ),
        )
        .toList();
  }

  Future<void> deleteDownload(String trackId) async {
    await (delete(downloads)..where((d) => d.trackId.equals(trackId))).go();
  }

  Future<List<Track>> getLocalAudioTracks() async {
    final query = select(localFiles).join([
      innerJoin(tracks, tracks.id.equalsExp(localFiles.trackId)),
    ])
      ..orderBy([OrderingTerm.desc(localFiles.modifiedAt)]);

    final rows = await query.get();
    return rows.map((r) => r.readTable(tracks)).toList();
  }

  Future<List<Playlist>> getAllPlaylists() {
    return (select(playlists)
          ..orderBy([(p) => OrderingTerm.desc(p.createdAt)]))
        .get();
  }

  Future<void> deletePlaylist(int playlistId) async {
    await transaction(() async {
      await (delete(playlistTracks)
            ..where((pt) => pt.playlistId.equals(playlistId)))
          .go();
      await (delete(playlists)..where((p) => p.id.equals(playlistId))).go();
    });
  }

  Future<List<Track>> getLikedTracks() {
    return (select(tracks)
          ..where((t) => t.isLiked.equals(true))
          ..orderBy([(t) => OrderingTerm.desc(t.likedAt)]))
        .get();
  }

  // ── LYRICS CACHE ──────────────────────────────────────────────────────────

  Future<void> putLyricsCache({
    required String trackId,
    String? syncedContent,
    String formatType = 'lrc',
    String? plainLyrics,
    required String source,
  }) async {
    await into(lyricsCache).insertOnConflictUpdate(
      LyricsCacheCompanion.insert(
        trackId: trackId,
        syncedContent: Value(syncedContent),
        formatType: Value(formatType),
        plainLyrics: Value(plainLyrics),
        source: source,
        cachedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<LyricsCacheData?> getLyricsCache(String trackId) {
    return (select(lyricsCache)..where((l) => l.trackId.equals(trackId)))
        .getSingleOrNull();
  }

  // ── QUEUE STATE (SESSION RESTORE) & SEARCH HISTORY ────────────────────────

  Future<void> saveQueueSession(SavedQueueSession session) async {
    await into(queueStateTable).insertOnConflictUpdate(
      QueueStateTableCompanion.insert(
        id: const Value(1),
        queueTrackIdsJson: Value(jsonEncode(session.trackIds)),
        currentIndex: Value(session.currentIndex),
        positionMs: Value(session.positionMs),
        shuffleEnabled: Value(session.shuffleEnabled),
        repeatMode: Value(session.repeatMode),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<SavedQueueSession?> loadQueueSession() async {
    final row = await (select(queueStateTable)..where((q) => q.id.equals(1)))
        .getSingleOrNull();
    if (row == null) return null;
    final decoded = (jsonDecode(row.queueTrackIdsJson) as List<dynamic>)
        .map((e) => e.toString())
        .toList();
    return SavedQueueSession(
      trackIds: decoded,
      currentIndex: row.currentIndex,
      positionMs: row.positionMs,
      shuffleEnabled: row.shuffleEnabled,
      repeatMode: row.repeatMode,
    );
  }

  Future<void> addSearchHistory(String query) async {
    final cleaned = query.trim();
    if (cleaned.isEmpty) return;
    await (delete(searchHistory)..where((s) => s.query.equals(cleaned))).go();
    await into(searchHistory).insert(
      SearchHistoryCompanion.insert(
        query: cleaned,
        searchedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<List<String>> getSearchHistory({int limit = 12}) async {
    final rows = await (select(searchHistory)
          ..orderBy([
            (s) => OrderingTerm.desc(s.searchedAt),
            (s) => OrderingTerm.desc(s.id),
          ])
          ..limit(limit))
        .get();
    return rows.map((r) => r.query).toList();
  }

  Future<void> clearSearchHistory() async {
    await delete(searchHistory).go();
  }
}
