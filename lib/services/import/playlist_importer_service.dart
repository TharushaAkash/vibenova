import 'dart:convert';

import 'package:dio/dio.dart';

import '../../core/database/app_database.dart';
import '../../core/models/music_models.dart';
import '../innertube/innertube_client.dart';

class ImportResult {
  const ImportResult({
    required this.playlistId,
    required this.playlistTitle,
    required this.importedCount,
    this.skippedCount = 0,
  });

  final int playlistId;
  final String playlistTitle;
  final int importedCount;
  final int skippedCount;
}

class SpotifyTrackQuery {
  const SpotifyTrackQuery({
    required this.title,
    required this.artist,
  });

  final String title;
  final String artist;
}

/// 100% free (`$0`) client-side importers & library backup/restore:
/// 1. YouTube / YT Music Playlist URL importer
/// 2. Public Spotify Playlist URL matcher (parses public embed HTML, matches on YT Music)
/// 3. JSON Library Backup & Restore (Liked Songs + Playlists)
class PlaylistImporterService {
  PlaylistImporterService({
    required this.database,
    this.innerTube,
    Dio? dio,
  }) : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 15),
              ),
            );

  final AppDatabase database;
  final InnerTubeClient? innerTube;
  final Dio _dio;

  // ── 1. YOUTUBE PLAYLIST IMPORTER ──────────────────────────────────────────

  /// Extracts the `list=` playlist ID from a YouTube / YT Music URL or raw ID.
  static String? extractYouTubePlaylistId(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.queryParameters.containsKey('list')) {
      final id = uri.queryParameters['list']?.trim();
      if (id != null && id.isNotEmpty) return id;
    }
    if (RegExp(r'^(PL|OLAK|RDCLAK|VL)[a-zA-Z0-9_-]{8,}$').hasMatch(trimmed)) {
      return trimmed;
    }
    return null;
  }

  Future<ImportResult> importYouTubePlaylist(String rawUrl) async {
    final listId = extractYouTubePlaylistId(rawUrl);
    if (listId == null) {
      throw const FormatException('Invalid YouTube or YouTube Music playlist link.');
    }
    if (innerTube == null) {
      throw StateError('InnerTube client unavailable');
    }

    final detail = await innerTube!.getPlaylist(listId);
    if (detail == null || detail.tracks.isEmpty) {
      throw StateError('No playable tracks found in that playlist.');
    }

    final title = detail.title.isNotEmpty ? detail.title : 'Imported YouTube Mix';
    final localId = await database.createPlaylist(
      title,
      description: 'Imported from YouTube Music',
      coverUrl: detail.thumbnailUrl,
      sourceUrl: rawUrl,
    );

    for (final track in detail.tracks) {
      await database.upsertMusicTrack(track);
      await database.addTrackToPlaylist(localId, track.id);
    }

    return ImportResult(
      playlistId: localId,
      playlistTitle: title,
      importedCount: detail.tracks.length,
    );
  }

  // ── 2. PUBLIC SPOTIFY PLAYLIST IMPORTER ($0, NO API KEY) ──────────────────

  /// Extracts the Spotify playlist ID from `https://open.spotify.com/playlist/<id>`.
  static String? extractSpotifyPlaylistId(String rawInput) {
    final match = RegExp(
      r'open\.spotify\.com/(?:intl-[a-z-]+/)?(?:embed/)?playlist/([a-zA-Z0-9]+)',
    ).firstMatch(rawInput.trim());
    return match?.group(1);
  }

  /// Parses track title + artist pairs from Spotify's public embed page
  /// `__NEXT_DATA__` JSON (requires zero Spotify API keys or OAuth).
  static ({String title, List<SpotifyTrackQuery> tracks}) parseSpotifyEmbedHtml(
    String html,
  ) {
    final nextMatch = RegExp(
      r'<script id="__NEXT_DATA__" type="application/json">(.*?)</script>',
      dotAll: true,
    ).firstMatch(html);

    if (nextMatch == null) {
      return (title: 'Spotify Import', tracks: const []);
    }

    try {
      final decoded = jsonDecode(nextMatch.group(1)!) as Map<String, dynamic>;
      final entity = (((decoded['props'] as Map?)?['pageProps'] as Map?)?['state']
              as Map?)?['data']?['entity'] as Map?;
      final title = (entity?['name'] as String?)?.trim() ?? 'Spotify Import';
      final rawList = (entity?['trackList'] as List?) ?? const [];

      final tracks = <SpotifyTrackQuery>[];
      for (final item in rawList.whereType<Map>()) {
        final t = (item['title'] as String?)?.trim() ?? '';
        final a = (item['subtitle'] as String?)?.trim() ?? '';
        if (t.isNotEmpty) {
          tracks.add(SpotifyTrackQuery(title: t, artist: a));
        }
      }
      return (title: title, tracks: tracks);
    } catch (_) {
      return (title: 'Spotify Import', tracks: const []);
    }
  }

  Future<ImportResult> importSpotifyPlaylist(
    String rawUrl, {
    void Function(int current, int total)? onProgress,
  }) async {
    final playlistId = extractSpotifyPlaylistId(rawUrl);
    if (playlistId == null) {
      throw const FormatException('Invalid public Spotify playlist link.');
    }
    if (innerTube == null) {
      throw StateError('InnerTube client unavailable');
    }

    final resp = await _dio.get<String>(
      'https://open.spotify.com/embed/playlist/$playlistId',
      options: Options(
        headers: {
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/133.0.0.0 Safari/537.36',
        },
      ),
    );

    final parsed = parseSpotifyEmbedHtml(resp.data ?? '');
    if (parsed.tracks.isEmpty) {
      throw StateError(
        'Could not read tracks from this Spotify playlist. Make sure it is public.',
      );
    }

    final localId = await database.createPlaylist(
      parsed.title,
      description: 'Imported from Spotify',
      sourceUrl: rawUrl,
    );

    int imported = 0;
    int skipped = 0;

    for (var i = 0; i < parsed.tracks.length; i++) {
      onProgress?.call(i + 1, parsed.tracks.length);
      final q = parsed.tracks[i];
      try {
        final res = await innerTube!.search(
          '${q.title} ${q.artist}'.trim(),
          filter: SearchFilter.songs,
        );
        if (res.songs.isNotEmpty) {
          final match = res.songs.first;
          await database.upsertMusicTrack(match);
          await database.addTrackToPlaylist(localId, match.id);
          imported++;
        } else {
          skipped++;
        }
      } catch (_) {
        skipped++;
      }
    }

    return ImportResult(
      playlistId: localId,
      playlistTitle: parsed.title,
      importedCount: imported,
      skippedCount: skipped,
    );
  }

  // ── 3. JSON BACKUP & RESTORE ──────────────────────────────────────────────

  Future<String> exportLibraryJson() async {
    final liked = await database.getLikedTracks();
    final playlists = await database.getAllPlaylists();

    final exportedPlaylists = <Map<String, dynamic>>[];
    for (final pl in playlists) {
      final tracks = await database.getPlaylistTracks(pl.id);
      exportedPlaylists.add({
        'id': pl.id,
        'title': pl.name,
        'description': pl.description,
        'coverUrl': pl.coverUrl,
        'sourceUrl': pl.sourceUrl,
        'tracks': tracks.map(_trackRowToJson).toList(),
      });
    }

    final payload = {
      'app': 'VibeNova',
      'version': 1,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'likedTracks': liked.map(_trackRowToJson).toList(),
      'playlists': exportedPlaylists,
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<({int likedCount, int playlistCount})> importLibraryJson(
    String rawJson,
  ) async {
    final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
    int likedCount = 0;
    int playlistCount = 0;

    final likedRaw = (decoded['likedTracks'] as List?) ?? const [];
    for (final item in likedRaw.whereType<Map<String, dynamic>>()) {
      final track = _trackFromJson(item).copyWith(isLiked: true);
      await database.upsertMusicTrack(track);
      final existing = await database.getTrackById(track.id);
      if (existing != null && !existing.isLiked) {
        await database.toggleTrackLike(track.id);
      }
      likedCount++;
    }

    final playlistsRaw = (decoded['playlists'] as List?) ?? const [];
    for (final pl in playlistsRaw.whereType<Map<String, dynamic>>()) {
      final title = (pl['title'] as String?) ?? 'Restored Playlist';
      final pid = await database.createPlaylist(
        title,
        description: (pl['description'] as String?) ?? '',
        coverUrl: pl['coverUrl'] as String?,
        sourceUrl: pl['sourceUrl'] as String?,
      );
      final tracksRaw = (pl['tracks'] as List?) ?? const [];
      for (final t in tracksRaw.whereType<Map<String, dynamic>>()) {
        final track = _trackFromJson(t);
        await database.upsertMusicTrack(track);
        await database.addTrackToPlaylist(pid, track.id);
      }
      playlistCount++;
    }

    return (likedCount: likedCount, playlistCount: playlistCount);
  }

  static Map<String, dynamic> _trackRowToJson(Track t) => {
        'id': t.id,
        'source': t.source,
        'videoId': t.videoId,
        'title': t.title,
        'artistDisplay': t.artistDisplay,
        'albumId': t.albumId,
        'durationMs': t.durationMs,
        'thumbnailUrl': t.thumbnailUrl,
        'bestPartMs': t.bestPartMs,
      };

  static MusicTrack _trackFromJson(Map<String, dynamic> m) => MusicTrack(
        id: m['id'] as String,
        source: (m['source'] as String?) ?? 'youtube',
        videoId: m['videoId'] as String?,
        title: (m['title'] as String?) ?? '',
        artistDisplay: (m['artistDisplay'] as String?) ?? '',
        albumId: m['albumId'] as String?,
        durationMs: (m['durationMs'] as int?) ?? 0,
        thumbnailUrl: m['thumbnailUrl'] as String?,
        bestPartMs: m['bestPartMs'] as int?,
      );
}
