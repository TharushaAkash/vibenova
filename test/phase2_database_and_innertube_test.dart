import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vibenova/core/database/app_database.dart';
import 'package:vibenova/core/models/music_models.dart';
import 'package:vibenova/core/network/network_quality_service.dart';
import 'package:vibenova/services/innertube/innertube_parsers.dart';
import 'package:vibenova/services/stream/stream_resolver.dart';
import 'package:vibenova/services/stream/stream_source.dart';

class _ThrowingSource implements StreamSource {
  @override
  String get name => 'network_stub';

  @override
  Future<ResolvedAudioStream?> resolve(
    String videoId, {
    required AudioQualityTier quality,
  }) async {
    throw StateError('Network should not be called when local file exists');
  }

  @override
  void dispose() {}
}

void main() {
  group('Drift SQLite AppDatabase DAOs (in-memory)', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.forTesting();
    });

    tearDown(() async {
      await db.close();
    });

    test('upserts multi-artist track, album, likes, and nullable bestPartMs',
        () async {
      const track = MusicTrack(
        id: 'vid_multi',
        videoId: 'vid_multi',
        title: 'Periyamulla',
        artistDisplay: 'BigDoggy, Shan Putha',
        artists: [
          MusicArtistRef(id: 'UC_bigdoggy', name: 'BigDoggy'),
          MusicArtistRef(id: 'UC_shan', name: 'Shan Putha'),
        ],
        albumId: 'MPREb_single1',
        albumTitle: 'Periyamulla Single',
        durationMs: 289000,
        thumbnailUrl: 'https://img.example.com/thumb.jpg',
      );

      await db.upsertMusicTrack(track);

      final loaded = await db.getTrackById('vid_multi');
      expect(loaded, isNotNull);
      expect(loaded!.source, 'youtube');
      expect(loaded.videoId, 'vid_multi');
      expect(loaded.bestPartMs, isNull);

      final trackArtists = await db.getArtistsForTrack('vid_multi');
      expect(trackArtists.map((a) => a.name).toList(), ['BigDoggy', 'Shan Putha']);

      expect(await db.toggleTrackLike('vid_multi'), isTrue);
      await db.setTrackBestPartMs('vid_multi', 59000);
      final updated = await db.getTrackById('vid_multi');
      expect(updated!.isLiked, isTrue);
      expect(updated.bestPartMs, 59000);
    });

    test('playlists allow duplicate tracks via surrogate id PK', () async {
      await db.upsertMusicTrack(
        const MusicTrack(
          id: 'vid_dup',
          videoId: 'vid_dup',
          title: 'Blinding Lights',
          artistDisplay: 'The Weeknd',
        ),
      );

      final playlistId = await db.createPlaylist('Gym Mix');
      final row1 = await db.addTrackToPlaylist(playlistId, 'vid_dup');
      final row2 = await db.addTrackToPlaylist(playlistId, 'vid_dup');
      expect(row1, isNot(row2));

      final tracks = await db.getPlaylistTracks(playlistId);
      expect(tracks.length, 2);

      await db.removePlaylistEntryById(row1);
      final afterRemove = await db.getPlaylistTracks(playlistId);
      expect(afterRemove.length, 1);
    });

    test('stores downloads (with artworkPath) & local files for Priority 1 playback',
        () async {
      await db.upsertMusicTrack(
        const MusicTrack(
          id: 'vid_dl',
          videoId: 'vid_dl',
          title: 'Offline Track',
          artistDisplay: 'Artist',
        ),
      );
      await db.upsertDownload(
        trackId: 'vid_dl',
        filePath: '/app/downloads/vid_dl.webm',
        artworkPath: '/app/artwork/vid_dl.jpg',
        fileSizeBytes: 4200000,
        status: 'completed',
      );

      final dl = await db.getDownload('vid_dl');
      expect(dl?.artworkPath, '/app/artwork/vid_dl.jpg');
      expect(
        await db.resolveLocalPlayablePath('vid_dl'),
        '/app/downloads/vid_dl.webm',
      );

      await db.upsertLocalFile(
        track: const MusicTrack(
          id: 'local:abc123',
          source: 'local',
          title: 'Local FLAC',
          artistDisplay: 'Local Artist',
        ),
        localPath: 'D:/Music/song.flac',
        fileSizeBytes: 25000000,
        modifiedAt: DateTime.utc(2026, 12, 1),
      );
      expect(
        await db.resolveLocalPlayablePath('local:abc123'),
        'D:/Music/song.flac',
      );
    });

    test('computes top artists in 30d window, 24h exclusions, and total minutes',
        () async {
      final now = DateTime.utc(2026, 12, 12, 12, 0, 0);
      await db.upsertMusicTrack(
        const MusicTrack(
          id: 't1',
          videoId: 't1',
          title: 'Song A',
          artistDisplay: 'Artist 1',
          artists: [MusicArtistRef(id: 'a1', name: 'Artist 1')],
          durationMs: 180000,
        ),
      );
      await db.upsertMusicTrack(
        const MusicTrack(
          id: 't2',
          videoId: 't2',
          title: 'Song B',
          artistDisplay: 'Artist 2',
          artists: [MusicArtistRef(id: 'a2', name: 'Artist 2')],
          durationMs: 240000,
        ),
      );

      await db.logListeningEvent(
        't1',
        listenDurationMs: 180000,
        playedAt: now.subtract(const Duration(days: 3)),
      );
      await db.logListeningEvent(
        't1',
        listenDurationMs: 180000,
        playedAt: now.subtract(const Duration(hours: 2)),
      );
      await db.logListeningEvent(
        't2',
        listenDurationMs: 240000,
        playedAt: now.subtract(const Duration(days: 5)),
      );

      final topArtists = await db.getTopArtistsInWindow(days: 30, now: now);
      expect(topArtists.length, 2);
      expect(topArtists.first.artistId, 'a1');
      expect(topArtists.first.playCount, 2);
      expect(topArtists.first.topTrackId, 't1');

      final recent24h = await db.getRecentlyPlayedTrackIds(hours: 24, now: now);
      expect(recent24h, {'t1'});
      expect(await db.getTotalListeningMs(), 600000);
    });

    test('persists queue session, lyrics cache, and search history cleanly',
        () async {
      await db.upsertMusicTrack(
        const MusicTrack(
          id: 't_cache',
          videoId: 't_cache',
          title: 'Cached',
          artistDisplay: 'Singer',
        ),
      );

      await db.putLyricsCache(
        trackId: 't_cache',
        syncedContent: '[00:10.00]Hello world',
        source: 'lrclib',
      );
      final cachedLyrics = await db.getLyricsCache('t_cache');
      expect(cachedLyrics?.syncedContent, '[00:10.00]Hello world');

      await db.saveQueueSession(
        const SavedQueueSession(
          trackIds: ['t_cache', 't2'],
          currentIndex: 1,
          positionMs: 42500,
          shuffleEnabled: true,
          repeatMode: 'all',
        ),
      );
      final restored = await db.loadQueueSession();
      expect(restored?.trackIds, ['t_cache', 't2']);
      expect(restored?.currentIndex, 1);
      expect(restored?.positionMs, 42500);
      expect(restored?.shuffleEnabled, isTrue);
      expect(restored?.repeatMode, 'all');

      await db.addSearchHistory('The Weeknd');
      await db.addSearchHistory('Periyamulla');
      await db.addSearchHistory('The Weeknd'); // de-duplicated to top
      final history = await db.getSearchHistory();
      expect(history, ['The Weeknd', 'Periyamulla']);
    });
  });

  group('InnerTubeParsers', () {
    test('parses mm:ss and hh:mm:ss durations accurately', () {
      expect(InnerTubeParsers.parseDurationMs('3:45'), 225000);
      expect(InnerTubeParsers.parseDurationMs('1:02:15'), 3735000);
      expect(InnerTubeParsers.parseDurationMs('invalid'), 0);
    });

    test('parses search suggestions and categorized search results', () {
      final suggestionsJson = {
        'contents': [
          {
            'searchSuggestionsSectionRenderer': {
              'contents': [
                {
                  'searchSuggestionRenderer': {
                    'navigationEndpoint': {
                      'searchEndpoint': {'query': 'periyamulla'},
                    },
                  },
                },
                {
                  'searchSuggestionRenderer': {
                    'suggestion': {
                      'runs': [
                        {'text': 'blinding lights'},
                      ],
                    },
                  },
                },
              ],
            },
          },
        ],
      };

      expect(
        InnerTubeParsers.parseSearchSuggestions(suggestionsJson),
        ['periyamulla', 'blinding lights'],
      );

      final searchJson = {
        'contents': [
          {
            'musicResponsiveListItemRenderer': {
              'playlistItemData': {'videoId': '4NRXx6U8ABQ'},
              'thumbnail': {
                'musicThumbnailRenderer': {
                  'thumbnail': {
                    'thumbnails': [
                      {'url': 'https://lh3.googleusercontent.com/abc=w120-h120'},
                    ],
                  },
                },
              },
              'flexColumns': [
                {
                  'musicResponsiveListItemFlexColumnRenderer': {
                    'text': {
                      'runs': [
                        {'text': 'Blinding Lights'},
                      ],
                    },
                  },
                },
                {
                  'musicResponsiveListItemFlexColumnRenderer': {
                    'text': {
                      'runs': [
                        {
                          'text': 'The Weeknd',
                          'navigationEndpoint': {
                            'browseEndpoint': {'browseId': 'UC_weeknd'},
                          },
                        },
                        {'text': ' • '},
                        {
                          'text': 'After Hours',
                          'navigationEndpoint': {
                            'browseEndpoint': {'browseId': 'MPREb_afterhours'},
                          },
                        },
                        {'text': ' • '},
                        {'text': '3:20'},
                      ],
                    },
                  },
                },
              ],
            },
          },
        ],
      };

      final res = InnerTubeParsers.parseSearchResults(searchJson);
      expect(res.songs.length, 1);
      final song = res.songs.first;
      expect(song.id, '4NRXx6U8ABQ');
      expect(song.title, 'Blinding Lights');
      expect(song.artistDisplay, 'The Weeknd');
      expect(song.artists.first.id, 'UC_weeknd');
      expect(song.albumId, 'MPREb_afterhours');
      expect(song.durationMs, 200000);
      expect(song.thumbnailUrl, contains('=w544-h544'));
    });

    test('parses /next radio queue and rejects invalid <=5s / outro heatmap peaks',
        () {
      final nextJson = {
        'contents': {
          'playlistPanelVideoRenderer': {
            'videoId': 'K4DyBUG242c',
            'title': {
              'runs': [
                {'text': 'On & On'},
              ],
            },
            'shortBylineText': {
              'runs': [
                {
                  'text': 'Cartoon',
                  'navigationEndpoint': {
                    'browseEndpoint': {'browseId': 'UC_cartoon'},
                  },
                },
              ],
            },
            'lengthText': {'simpleText': '3:28'},
          },
        },
      };

      final radio = InnerTubeParsers.parseNextRadio(nextJson);
      expect(radio.length, 1);
      expect(radio.first.id, 'K4DyBUG242c');
      expect(radio.first.durationMs, 208000);

      // Heatmap with a 1.0 peak at 0:00 (intro trap) and valid 0.92 peak at 59s.
      final heatmapJson = {
        'markers': [
          {
            'heatMarkerRenderer': {
              'timeRangeStartMillis': 0,
              'heatMarkerIntensityScoreNormalized': 1.0,
            },
          },
          {
            'heatMarkerRenderer': {
              'timeRangeStartMillis': 59000,
              'heatMarkerIntensityScoreNormalized': 0.92,
            },
          },
          {
            'heatMarkerRenderer': {
              'timeRangeStartMillis': 205000,
              'heatMarkerIntensityScoreNormalized': 0.99,
            },
          },
        ],
      };

      expect(
        InnerTubeParsers.parseMostReplayedPeakMs(
          heatmapJson,
          durationMs: 208000,
        ),
        59000,
      );
    });
  });

  group('StreamResolver Priority 1 Local Offline & NetworkQualityService', () {
    test('returns local file directly without touching network sources',
        () async {
      final resolver = StreamResolver(
        sources: [_ThrowingSource()],
        localPathLookup: (id) async =>
            id == 'vid_offline' ? '/downloads/vid_offline.m4a' : null,
        fileExistsCheck: (_) async => true,
      );

      final stream = await resolver.resolve('vid_offline');
      expect(stream.sourceName, 'local_file');
      expect(stream.mimeType, 'audio/mp4');
      expect(stream.url, startsWith('file://'));
    });

    test('detects cellular-only vs Wi-Fi/Ethernet accurately', () {
      expect(
        NetworkQualityService.isCellularOnly([ConnectivityResult.mobile]),
        isTrue,
      );
      expect(
        NetworkQualityService.isCellularOnly([
          ConnectivityResult.wifi,
          ConnectivityResult.mobile,
        ]),
        isFalse,
      );
      expect(
        NetworkQualityService.isCellularOnly([ConnectivityResult.ethernet]),
        isFalse,
      );
    });
  });
}
