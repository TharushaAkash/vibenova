import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibenova/core/database/app_database.dart';
import 'package:vibenova/core/models/music_models.dart';
import 'package:vibenova/core/providers/player_providers.dart';
import 'package:vibenova/core/settings/app_settings.dart';
import 'package:vibenova/services/audio/queue_controller.dart';
import 'package:vibenova/services/best_part/best_part_resolver.dart';
import 'package:vibenova/services/innertube/innertube_parsers.dart';
import 'package:vibenova/services/lyrics/lrc_parser.dart';
import 'package:vibenova/services/lyrics/lyrics_models.dart';
import 'package:vibenova/services/lyrics/lyrics_provider.dart';
import 'package:vibenova/services/stream/local_stream_proxy.dart';

void main() {
  group('Phase 3: LrcParser', () {
    test('parses timestamps, multi-tag lines, and sorts chronologically', () {
      const raw = '''
[ar:The Weeknd]
[00:12.50]I've been tryna call
[00:20.00][01:05.25]I said, ooh, I'm blinded by the lights
[00:05.100]Intro line
''';
      final lines = LrcParser.parseLrc(raw);
      expect(lines.length, 4);
      expect(lines[0].startMs, 5100);
      expect(lines[0].text, 'Intro line');
      expect(lines[1].startMs, 12500);
      expect(lines[2].startMs, 20000);
      expect(lines[3].startMs, 65250);
      expect(lines[3].text, "I said, ooh, I'm blinded by the lights");

      expect(LrcParser.activeLineIndexAt(lines, 3000), -1);
      expect(LrcParser.activeLineIndexAt(lines, 5100), 0);
      expect(LrcParser.activeLineIndexAt(lines, 25000), 2);
      expect(LrcParser.activeLineIndexAt(lines, 90000), 3);
    });

    test('findChorusStartMs finds repeated chorus within valid >5s bounds', () {
      final lines = LrcParser.parseLrc('''
[00:02.00]Repeated too early intro line
[00:04.00]Repeated too early intro line
[00:15.00]Verse one line here
[00:48.00]I said, ooh, I'm blinded by the lights
[01:30.00]I said, ooh, I'm blinded by the lights
''');
      final chorusMs = LrcParser.findChorusStartMs(lines, durationMs: 200000);
      expect(chorusMs, 48000);
    });
  });

  group('Phase 3: BestPartResolver 4-step fallback', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.forTesting();
    });

    tearDown(() async {
      await db.close();
    });

    test('Step 1 -> Step 2 (OMV) -> Step 3 (Chorus) -> Step 4 (Hide/null)',
        () async {
      final peaks = <String, int?>{
        'vid_direct': 62000,
        'vid_omv_src': null,
        'vid_omv_target': 74000,
        'vid_too_early': 2000, // <= 5000ms must be rejected!
      };
      final omvMatches = <String, String?>{
        'Song Two|Artist B': 'vid_omv_target',
      };

      final resolver = BestPartResolver(
        database: db,
        heatmapFetcher: (id, {durationMs}) async => peaks[id],
        omvIdFinder: (title, artist) async => omvMatches['$title|$artist'],
      );

      // Step 1: Direct track heatmap
      const t1 = MusicTrack(
        id: 'vid_direct',
        videoId: 'vid_direct',
        title: 'Song One',
        artistDisplay: 'Artist A',
        durationMs: 200000,
      );
      expect(await resolver.resolve(t1), 62000);

      // Step 2: Matching OMV heatmap fallback
      const t2 = MusicTrack(
        id: 'vid_omv_src',
        videoId: 'vid_omv_src',
        title: 'Song Two',
        artistDisplay: 'Artist B',
        durationMs: 210000,
      );
      expect(await resolver.resolve(t2), 74000);

      // Step 3: Chorus lyric fallback when heatmaps are absent or invalid
      const t3 = MusicTrack(
        id: 'vid_too_early',
        videoId: 'vid_too_early',
        title: 'Song Three',
        artistDisplay: 'Artist C',
        durationMs: 180000,
      );
      final lyrics = LyricsResult(
        lines: LrcParser.parseLrc('''
[00:52.00]Catchy chorus repeated twice
[01:25.00]Catchy chorus repeated twice
'''),
        source: 'LRCLIB',
        syncType: LyricsSyncType.lineSynced,
      );
      expect(await resolver.resolve(t3, lyrics: lyrics), 52000);

      // Step 4: Hide button (null) when nothing valid exists
      const t4 = MusicTrack(
        id: 'vid_none',
        videoId: 'vid_none',
        title: 'Ambient Track',
        artistDisplay: 'Artist D',
        durationMs: 180000,
      );
      expect(await resolver.resolve(t4), isNull);
    });
  });

  group('Phase 3: QueueController & Session Restore', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.forTesting();
    });

    tearDown(() async {
      await db.close();
    });

    test('reorder, shuffle, repeat, sleep timer, and Drift session restore',
        () async {
      const t1 = MusicTrack(
        id: 'track_1',
        videoId: 'track_1',
        title: 'Track 1',
        artistDisplay: 'Artist 1',
        durationMs: 180000,
      );
      const t2 = MusicTrack(
        id: 'track_2',
        videoId: 'track_2',
        title: 'Track 2',
        artistDisplay: 'Artist 2',
        durationMs: 190000,
      );
      const t3 = MusicTrack(
        id: 'track_3',
        videoId: 'track_3',
        title: 'Track 3',
        artistDisplay: 'Artist 3',
        durationMs: 200000,
      );

      await db.upsertMusicTrack(t1);
      await db.upsertMusicTrack(t2);
      await db.upsertMusicTrack(t3);

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          lyricsServiceProvider.overrideWithValue(
            LyricsService(database: db, providers: const []),
          ),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(queueControllerProvider.notifier);
      await ctrl.playTrackList([t1, t2, t3], startIndex: 1, sourceLabel: 'Mix');
      expect(container.read(queueControllerProvider).currentIndex, 1);
      expect(
        container.read(queueControllerProvider).currentTrack?.id,
        'track_2',
      );

      // Dragging item 2 above currentIndex (1) shifts currentIndex to 2.
      ctrl.reorder(2, 0);
      final reordered = container.read(queueControllerProvider);
      expect(reordered.tracks.map((t) => t.id).toList(), [
        'track_3',
        'track_1',
        'track_2',
      ]);
      expect(reordered.currentIndex, 2);

      // Repeat mode cycles off -> all -> one -> off
      ctrl.cycleRepeatMode();
      expect(
        container.read(queueControllerProvider).repeatMode,
        QueueRepeatMode.all,
      );
      expect(container.read(queueControllerProvider).computeNextIndex(), 0);

      ctrl.cycleRepeatMode();
      expect(
        container.read(queueControllerProvider).repeatMode,
        QueueRepeatMode.one,
      );
      expect(container.read(queueControllerProvider).computeNextIndex(), 2);

      // Sleep timer set & cancel
      ctrl.setSleepTimer(const Duration(minutes: 15));
      expect(container.read(queueControllerProvider).hasSleepTimer, isTrue);
      ctrl.cancelSleepTimer();
      expect(container.read(queueControllerProvider).hasSleepTimer, isFalse);

      // Verify Drift QUEUE_STATE restore in a brand-new ProviderContainer
      await db.saveQueueSession(
        const SavedQueueSession(
          trackIds: ['track_1', 'track_2', 'track_3'],
          currentIndex: 1,
          positionMs: 42000,
          shuffleEnabled: true,
          repeatMode: 'all',
        ),
      );

      final restoredContainer = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(restoredContainer.dispose);

      await restoredContainer
          .read(queueControllerProvider.notifier)
          .restoreLastSession();
      final restored = restoredContainer.read(queueControllerProvider);
      expect(restored.tracks.length, 3);
      expect(restored.currentIndex, 1);
      expect(restored.restoredPositionMs, 42000);
      expect(restored.shuffleEnabled, isTrue);
      expect(restored.repeatMode, QueueRepeatMode.all);
    });
  });

  group('Phase 3: Lyrics Source Settings (8 sources)', () {
    test('persists lyricsSource, translateLyrics, and romaniseLyrics',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );
      addTearDown(container.dispose);

      expect(LyricsSourcePreference.values.length, 9);
      final notifier = container.read(appSettingsProvider.notifier);
      notifier.setLyricsSource(LyricsSourcePreference.betterLyrics);
      notifier.setTranslateLyrics(true);
      notifier.setRomaniseLyrics(true);

      final updated = container.read(appSettingsProvider);
      expect(updated.lyricsSource, LyricsSourcePreference.betterLyrics);
      expect(updated.translateLyrics, isTrue);
      expect(updated.romaniseLyrics, isTrue);
    });
  });

  group('Phase 3 fixes: LocalStreamProxy & Home/Explore parsers', () {
    test('parseTotalLengthFromContentRange extracts full byte size', () {
      expect(
        LocalStreamProxy.parseTotalLengthFromContentRange(
          'bytes 0-524287/3842100',
        ),
        3842100,
      );
      expect(LocalStreamProxy.parseTotalLengthFromContentRange(null), isNull);
    });

    test('parseContinuationToken & parseMoodsAndGenres parse InnerTube JSON',
        () {
      final homeJson = {
        'contents': {
          'sectionListRenderer': {
            'continuations': [
              {
                'nextContinuationData': {
                  'continuation': '4qmFsgK_HOME_NEXT_TOKEN',
                },
              },
            ],
          },
        },
      };
      expect(
        InnerTubeParsers.parseContinuationToken(homeJson),
        '4qmFsgK_HOME_NEXT_TOKEN',
      );

      final moodsJson = {
        'contents': [
          {
            'gridRenderer': {
              'header': {
                'gridHeaderRenderer': {
                  'title': {'simpleText': 'Moods & moments'},
                },
              },
              'items': [
                {
                  'musicNavigationButtonRenderer': {
                    'buttonText': {'simpleText': 'Chill'},
                    'clickCommand': {
                      'browseEndpoint': {
                        'browseId': 'FEmusic_moods_and_genres_category',
                        'params': 'ggMPOg1uX1JOQWZFeDByc2Jm',
                      },
                    },
                  },
                },
              ],
            },
          },
          {
            'gridRenderer': {
              'header': {
                'gridHeaderRenderer': {
                  'title': {'simpleText': 'Genres'},
                },
              },
              'items': [
                {
                  'musicNavigationButtonRenderer': {
                    'buttonText': {'simpleText': 'Pop'},
                    'clickCommand': {
                      'browseEndpoint': {
                        'browseId': 'FEmusic_moods_and_genres_category',
                        'params': 'ggMPOg1uX1J4M1F6a1J0',
                      },
                    },
                  },
                },
              ],
            },
          },
        ],
      };
      final parsed = InnerTubeParsers.parseMoodsAndGenres(moodsJson);
      expect(parsed.moods.length, 1);
      expect(parsed.moods.first.title, 'Chill');
      expect(parsed.genres.length, 1);
      expect(parsed.genres.first.title, 'Pop');
    });
  });
}
