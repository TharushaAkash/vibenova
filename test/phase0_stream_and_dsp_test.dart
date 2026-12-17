import 'package:flutter_test/flutter_test.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart';
import 'package:vibenova/services/audio/dsp_controller.dart';
import 'package:vibenova/services/stream/stream_resolver.dart';
import 'package:vibenova/services/stream/stream_source.dart';

class _FakeStreamSource implements StreamSource {
  _FakeStreamSource(this.name, this._handler);

  @override
  final String name;
  final Future<ResolvedAudioStream?> Function(
    String videoId,
    AudioQualityTier quality,
  ) _handler;
  int calls = 0;

  @override
  Future<ResolvedAudioStream?> resolve(
    String videoId, {
    required AudioQualityTier quality,
  }) async {
    calls++;
    return _handler(videoId, quality);
  }

  @override
  void dispose() {}
}

void main() {
  group('Stream expire parsing & expiry window', () {
    test('parses valid Unix expire query parameter', () {
      const url =
          'https://rr1---sn.googlevideo.com/videoplayback?expire=1800000000&itag=251';
      final parsed = parseStreamExpire(url);
      expect(
        parsed,
        DateTime.fromMillisecondsSinceEpoch(1800000000 * 1000, isUtc: true),
      );
    });

    test('returns null when expire param is missing or invalid', () {
      expect(parseStreamExpire('https://example.com/audio.webm'), isNull);
      expect(parseStreamExpire('https://example.com/?expire=abc'), isNull);
    });

    test('flags stream as near expiry within 10 minutes of expire timestamp', () {
      final now = DateTime.utc(2026, 12, 11, 12, 0, 0);
      final fresh = ResolvedAudioStream(
        videoId: 'abc',
        url: 'https://example.com/a',
        mimeType: 'audio/webm',
        bitrateKbps: 160,
        sourceName: 'fake',
        qualityTier: AudioQualityTier.high,
        expiresAt: now.add(const Duration(minutes: 25)),
      );
      final nearExpiry = ResolvedAudioStream(
        videoId: 'abc',
        url: 'https://example.com/a',
        mimeType: 'audio/webm',
        bitrateKbps: 160,
        sourceName: 'fake',
        qualityTier: AudioQualityTier.high,
        expiresAt: now.add(const Duration(minutes: 9)),
      );

      expect(fresh.isExpiredOrNearExpiry(now: now), isFalse);
      expect(nearExpiry.isExpiredOrNearExpiry(now: now), isTrue);
    });

    test('sanitizeMpvHeaders drops headers containing commas, CR, LF, or NUL', () {
      final clean = sanitizeMpvHeaders({
        'User-Agent': 'com.google.ios.youtube/20.10.4 (iPhone16,2; CPU iOS)',
        'X-Safe': 'VibeNova/1.0',
        'X-Inject': 'ok\r\nEvil: 1',
      });
      expect(clean.containsKey('User-Agent'), isFalse);
      expect(clean.containsKey('X-Inject'), isFalse);
      expect(clean['X-Safe'], 'VibeNova/1.0');
    });
  });

  group('StreamResolver caching & fallback chain', () {
    test('falls back to second source when primary fails', () async {
      final primary = _FakeStreamSource('primary', (_, _) async {
        throw Exception('403 forbidden');
      });
      final fallback = _FakeStreamSource('fallback', (id, q) async {
        return ResolvedAudioStream(
          videoId: id,
          url: 'https://example.com/$id?expire=1999999999',
          mimeType: 'audio/mp4',
          bitrateKbps: 128,
          sourceName: 'fallback',
          qualityTier: q,
          expiresAt: DateTime.utc(2099, 1, 1),
        );
      });

      final resolver = StreamResolver(sources: [primary, fallback]);
      final result =
          await resolver.resolve('track1', quality: AudioQualityTier.high);

      expect(result.sourceName, 'fallback');
      expect(primary.calls, 1);
      expect(fallback.calls, 1);
    });

    test('keys cache by (trackId, qualityTier) so network switch resolves new quality',
        () async {
      final source = _FakeStreamSource('src', (id, q) async {
        return ResolvedAudioStream(
          videoId: id,
          url: 'https://example.com/$id/${q.name}',
          mimeType: 'audio/webm',
          bitrateKbps: q == AudioQualityTier.high ? 160 : 64,
          sourceName: 'src',
          qualityTier: q,
          expiresAt: DateTime.utc(2099, 1, 1),
        );
      });

      final resolver = StreamResolver(sources: [source]);

      final high1 = await resolver.resolve('vid1', quality: AudioQualityTier.high);
      final high2 = await resolver.resolve('vid1', quality: AudioQualityTier.high);
      final low = await resolver.resolve('vid1', quality: AudioQualityTier.low);

      expect(high1.url, high2.url);
      expect(low.qualityTier, AudioQualityTier.low);
      expect(low.bitrateKbps, 64);
      expect(source.calls, 2);
    });
  });

  group('DspFilterBuilder', () {
    test('converts +12 semitones to 2.0x and -12 semitones to 0.5x', () {
      expect(DspFilterBuilder.semitonesToPitchRatio(12), closeTo(2.0, 0.0001));
      expect(DspFilterBuilder.semitonesToPitchRatio(-12), closeTo(0.5, 0.0001));
      expect(DspFilterBuilder.semitonesToPitchRatio(0), closeTo(1.0, 0.0001));
    });

    test('builds typed mpv_audio_kit effects for normal DSP and Slowed+Reverb', () {
      final normal = DspFilterBuilder.buildActiveEffects(
        spatial8dAmount: 0.7,
        spatial8dTurnSeconds: 10.0,
        bassEqDb: 6.0,
        slowedReverb: false,
      );
      expect(normal.length, 11);
      expect(normal[0], isA<ApulsatorEffect>());
      expect((normal[0] as ApulsatorEffect).hz, closeTo(0.1, 0.0001));
      expect((normal[0] as ApulsatorEffect).amount, closeTo(0.7, 0.0001));
      expect(normal[1], isA<EqualizerEffect>());
      expect((normal[1] as EqualizerEffect).gain, closeTo(6.0, 0.0001));

      final reverb = DspFilterBuilder.buildActiveEffects(
        spatial8dAmount: 0.0,
        spatial8dTurnSeconds: 10.0,
        bassEqDb: 0.0,
        slowedReverb: true,
      );
      expect(reverb.length, 1);
      expect(reverb.first, isA<AechoEffect>());
    });
  });
}
