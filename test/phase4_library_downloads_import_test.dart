import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vibenova/core/database/app_database.dart';
import 'package:vibenova/core/models/music_models.dart';
import 'package:vibenova/services/import/playlist_importer_service.dart';
import 'package:vibenova/services/local/local_audio_scanner.dart';
import 'package:vibenova/services/mix/daily_mix_service.dart';
import 'package:vibenova/services/update/github_update_service.dart';

void main() {
  group('Phase 4: DailyMixService algorithm', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.forTesting();
    });

    tearDown(() async {
      await db.close();
    });

    test('seeds from 30d top artists, deduplicates, and excludes last 24h plays',
        () async {
      final now = DateTime.utc(2026, 12, 14, 12, 0);

      // Two tracks played 3 days ago (eligible for 30d top artists, NOT in 24h exclusion).
      const tA = MusicTrack(
        id: 'seed_a',
        videoId: 'seed_a',
        title: 'Seed Song A',
        artistDisplay: 'Artist A',
        artists: [MusicArtistRef(id: 'ar_a', name: 'Artist A')],
      );
      const tB = MusicTrack(
        id: 'seed_b',
        videoId: 'seed_b',
        title: 'Seed Song B',
        artistDisplay: 'Artist B',
        artists: [MusicArtistRef(id: 'ar_b', name: 'Artist B')],
      );
      // Track played 2 hours ago (MUST be excluded from Daily Mix!).
      const tRecent = MusicTrack(
        id: 'played_2h_ago',
        videoId: 'played_2h_ago',
        title: 'Just Heard',
        artistDisplay: 'Artist A',
      );

      await db.upsertMusicTrack(tA);
      await db.upsertMusicTrack(tB);
      await db.upsertMusicTrack(tRecent);

      await db.logListeningEvent(
        tA.id,
        playedAt: now.subtract(const Duration(days: 3)),
      );
      await db.logListeningEvent(
        tB.id,
        playedAt: now.subtract(const Duration(days: 5)),
      );
      await db.logListeningEvent(
        tRecent.id,
        playedAt: now.subtract(const Duration(hours: 2)),
      );

      final service = DailyMixService(
        database: db,
        radioFetcher: (seedId) async {
          if (seedId == 'seed_a') {
            return const [
              MusicTrack(
                id: 'played_2h_ago',
                title: 'Just Heard',
                artistDisplay: 'Artist A',
              ),
              MusicTrack(
                id: 'fresh_1',
                title: 'Fresh One',
                artistDisplay: 'Artist A',
                thumbnailUrl: 'https://img/1.jpg',
              ),
              MusicTrack(
                id: 'shared_dup',
                title: 'Shared Track',
                artistDisplay: 'Artist X',
                thumbnailUrl: 'https://img/2.jpg',
              ),
            ];
          }
          return const [
            MusicTrack(
              id: 'shared_dup',
              title: 'Shared Track',
              artistDisplay: 'Artist X',
              thumbnailUrl: 'https://img/2.jpg',
            ),
            MusicTrack(
              id: 'fresh_2',
              title: 'Fresh Two',
              artistDisplay: 'Artist B',
              thumbnailUrl: 'https://img/3.jpg',
            ),
          ];
        },
      );

      final mix = await service.buildPersonalizedDailyMix(now: now);
      expect(mix, isNotNull);
      final ids = mix!.tracks.map((t) => t.id).toList();
      expect(ids, isNot(contains('played_2h_ago')));
      expect(ids, containsAll(['fresh_1', 'fresh_2', 'shared_dup']));
      expect(ids.length, 3); // Deduplicated!
    });
  });

  group('Phase 4: GitHubUpdateService semver', () {
    test('compares release tags accurately', () {
      expect(GitHubUpdateService.isNewerVersion('v1.2.0', '1.0.0'), isTrue);
      expect(GitHubUpdateService.isNewerVersion('1.0.1', '1.0.0'), isTrue);
      expect(GitHubUpdateService.isNewerVersion('1.0.0', '1.0.0'), isFalse);
      expect(GitHubUpdateService.isNewerVersion('0.9.9', '1.0.0'), isFalse);
    });
  });

  group('Phase 4: Free Importers & JSON Backup/Restore', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.forTesting();
    });

    tearDown(() async {
      await db.close();
    });

    test('extracts YouTube & Spotify playlist IDs and parses Spotify embed HTML',
        () {
      expect(
        PlaylistImporterService.extractYouTubePlaylistId(
          'https://music.youtube.com/playlist?list=PL1234567890abcdef',
        ),
        'PL1234567890abcdef',
      );
      expect(
        PlaylistImporterService.extractSpotifyPlaylistId(
          'https://open.spotify.com/playlist/37i9dQZF1DXcBWIGoYBM5M?si=abc',
        ),
        '37i9dQZF1DXcBWIGoYBM5M',
      );

      final fakeEmbed = '''
<html><body>
<script id="__NEXT_DATA__" type="application/json">${jsonEncode({
        'props': {
          'pageProps': {
            'state': {
              'data': {
                'entity': {
                  'name': 'Late Night Chill',
                  'trackList': [
                    {'title': 'Blinding Lights', 'subtitle': 'The Weeknd'},
                    {'title': 'Starboy', 'subtitle': 'The Weeknd, Daft Punk'},
                  ],
                },
              },
            },
          },
        },
      })}</script>
</body></html>
''';
      final parsed = PlaylistImporterService.parseSpotifyEmbedHtml(fakeEmbed);
      expect(parsed.title, 'Late Night Chill');
      expect(parsed.tracks.length, 2);
      expect(parsed.tracks.first.title, 'Blinding Lights');
      expect(parsed.tracks.last.artist, 'The Weeknd, Daft Punk');
    });

    test('exports and restores Liked Songs & Playlists JSON cleanly', () async {
      final exporter = PlaylistImporterService(database: db);
      const t1 = MusicTrack(
        id: 'yt_song_1',
        videoId: 'yt_song_1',
        title: 'Midnight City',
        artistDisplay: 'M83',
      );
      await db.upsertMusicTrack(t1);
      await db.toggleTrackLike(t1.id);
      final plId = await db.createPlaylist('Synthwave');
      await db.addTrackToPlaylist(plId, t1.id);

      final backupJson = await exporter.exportLibraryJson();

      // Restore into a completely fresh in-memory database.
      final freshDb = AppDatabase.forTesting();
      addTearDown(freshDb.close);
      final restorer = PlaylistImporterService(database: freshDb);
      final stats = await restorer.importLibraryJson(backupJson);

      expect(stats.likedCount, 1);
      expect(stats.playlistCount, 1);
      final restoredLiked = await freshDb.getLikedTracks();
      expect(restoredLiked.length, 1);
      expect(restoredLiked.first.title, 'Midnight City');
      final restoredPlaylists = await freshDb.getAllPlaylists();
      expect(restoredPlaylists.length, 1);
      final restoredPlTracks =
          await freshDb.getPlaylistTracks(restoredPlaylists.first.id);
      expect(restoredPlTracks.length, 1);
    });
  });

  group('Phase 4: LocalAudioScanner', () {
    test('generates deterministic local:<hash> IDs and parses filename metadata',
        () {
      final id1 = LocalAudioScanner.buildLocalTrackId('C:/Music/A.mp3', 1024);
      final id2 = LocalAudioScanner.buildLocalTrackId('c:/music/a.mp3', 1024);
      expect(id1, startsWith('local:'));
      expect(id1, equals(id2));

      final meta = LocalAudioScanner.parseFilenameMetadata(
        'C:/Music/The Weeknd - Blinding Lights.flac',
      );
      expect(meta.artist, 'The Weeknd');
      expect(meta.title, 'Blinding Lights');
    });
  });
}
