import 'package:flutter_test/flutter_test.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart';
import 'package:vibenova/core/models/music_models.dart';
import 'package:vibenova/services/audio/dsp_controller.dart';
import 'package:vibenova/services/lyrics/lyrics_models.dart';
import 'package:vibenova/services/lyrics/lyrics_provider.dart';
import 'package:vibenova/services/lyrics/romaniser.dart';

class _StubLyricsProvider implements LyricsProvider {
  _StubLyricsProvider(this.name, this.result);

  @override
  final String name;
  final LyricsResult? result;
  int callCount = 0;

  @override
  Future<LyricsResult?> fetch(
    MusicTrack track, {
    Duration timeout = const Duration(milliseconds: 1500),
  }) async {
    callCount++;
    return result;
  }
}

void main() {
  group('Phase 5: LyricsRomaniser (Sinhala, Hindi, Korean, Japanese)', () {
    test('transliterates Sinhala lyrics into sing-along Latin script', () {
      expect(LyricsRomaniser.romanise('Hello world'), isNull);

      final periyamulla = LyricsRomaniser.romanise('පෙරියමුල්ල');
      expect(periyamulla, isNotNull);
      expect(periyamulla!.toLowerCase(), contains('periyamulla'));

      final adare = LyricsRomaniser.romanise('ආදරේ');
      expect(adare, isNotNull);
      expect(adare!.toLowerCase(), contains('aad'));
    });

    test('transliterates Hindi, Korean Hangul, and Japanese Kana', () {
      expect(LyricsRomaniser.romanise('तुम ही हो'), isNotNull);
      expect(LyricsRomaniser.romanise('사랑해'), isNotNull);
      expect(LyricsRomaniser.romanise('ありがとう'), isNotNull);
    });
  });

  group('Phase 5: Parallel Tier 1 / Tier 2 Lyrics Waterfall & Word-Sync', () {
    test('parses LyricsPlus word-by-word syllabus JSON', () {
      final json = {
        'lyrics': [
          {
            'time': 12000,
            'duration': 2500,
            'text': 'Blinding lights',
            'syllabus': [
              {'time': 12000, 'duration': 900, 'text': 'Blinding '},
              {'time': 12900, 'duration': 1100, 'text': 'lights'},
            ],
          },
        ],
      };
      final parsed = LyricsPlusProvider.parseLyricsPlusJson(json);
      expect(parsed, isNotNull);
      expect(parsed!.syncType, LyricsSyncType.wordSynced);
      expect(parsed.lines.first.words.length, 2);
      expect(parsed.lines.first.words.last.startMs, 12900);
    });

    test('prefers wordSynced over lineSynced in Tier 1 without calling Tier 2',
        () async {
      const track = MusicTrack(
        id: 'vid_1',
        videoId: 'vid_1',
        title: 'Test',
        artistDisplay: 'Artist',
      );
      final pLine = _StubLyricsProvider(
        'lrclib',
        const LyricsResult(
          lines: [LyricLine(text: 'Line', startMs: 1000)],
          source: 'lrclib',
          syncType: LyricsSyncType.lineSynced,
        ),
      );
      final pWord = _StubLyricsProvider(
        'lyricsPlus',
        const LyricsResult(
          lines: [
            LyricLine(
              text: 'Line',
              startMs: 1000,
              words: [LyricWord(text: 'Line', startMs: 1000, endMs: 1500)],
            ),
          ],
          source: 'lyricsPlus',
          syncType: LyricsSyncType.wordSynced,
        ),
      );
      final pTier2 = _StubLyricsProvider(
        'kugou',
        const LyricsResult(
          lines: [LyricLine(text: 'Fallback', startMs: 1000)],
          source: 'kugou',
          syncType: LyricsSyncType.lineSynced,
        ),
      );

      final svc = LyricsService(
        tier1Providers: [pLine, pWord],
        tier2Providers: [pTier2],
      );
      final res = await svc.getLyrics(track);
      expect(res?.source, 'lyricsPlus');
      expect(res?.syncType, LyricsSyncType.wordSynced);
      expect(pTier2.callCount, 0);
    });

    test('falls back to Tier 2 when all Tier 1 providers return null',
        () async {
      const track = MusicTrack(
        id: 'vid_2',
        videoId: 'vid_2',
        title: 'Rare Track',
        artistDisplay: 'Artist',
      );
      final pTier1 = _StubLyricsProvider('lrclib', null);
      final pTier2 = _StubLyricsProvider(
        'kugou',
        const LyricsResult(
          lines: [LyricLine(text: 'Found in Tier 2', startMs: 2000)],
          source: 'kugou',
          syncType: LyricsSyncType.lineSynced,
        ),
      );

      final svc = LyricsService(
        tier1Providers: [pTier1],
        tier2Providers: [pTier2],
      );
      final res = await svc.getLyrics(track);
      expect(res?.source, 'kugou');
      expect(pTier2.callCount, 1);
    });
  });

  group('Phase 5: 10-Band EQ & Spatial 8D DSP Builder', () {
    test('builds 1 ApulsatorEffect + 10 EqualizerEffects for normal DSP', () {
      final bands = [6.0, 4.0, 2.0, 0.0, 0.0, 1.0, 2.0, 3.0, 1.0, 0.0];
      final fx = DspFilterBuilder.buildActiveEffects(
        spatial8dAmount: 0.75,
        spatial8dTurnSeconds: 8.0,
        bassEqDb: 6.0,
        slowedReverb: false,
        eqBandsDb: bands,
      );
      expect(fx.length, 11);
      expect(fx.first, isA<ApulsatorEffect>());
      final eqs = fx.whereType<EqualizerEffect>().toList();
      expect(eqs.length, 10);
      expect(eqs.first.frequency, 31);
      expect(eqs.first.gain, 6.0);
      expect(eqs.last.frequency, 16000);
    });
  });
}
