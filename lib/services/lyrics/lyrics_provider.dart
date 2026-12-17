import 'dart:convert';

import 'package:dio/dio.dart';

import '../../core/database/app_database.dart';
import '../../core/models/music_models.dart';
import 'lrc_parser.dart';
import 'lyrics_models.dart';

/// Swappable abstraction for any lyrics backend (BetterLyrics/LyricsPlus,
/// SimpMusic, LRCLIB, KuGou, Unison, YouTube Music). Every implementation
/// must fail silently and honor the caller's timeout.
abstract class LyricsProvider {
  String get name;

  Future<LyricsResult?> fetch(
    MusicTrack track, {
    Duration timeout = const Duration(milliseconds: 1500),
  });
}

String _cleanLyricsTitle(String raw) {
  return raw
      .replaceAll(
        RegExp(
          r'\s*[\(\[]\s*(official\s*(music\s*)?video|official\s*audio|lyrics?|audio|hd|4k|visualizer)\s*[\)\]]',
          caseSensitive: false,
        ),
        '',
      )
      .trim();
}

/// Tier 1: Free, open-source synced lyrics provider backed by LRCLIB.
class LrcLibProvider implements LyricsProvider {
  LrcLibProvider({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 4),
                receiveTimeout: const Duration(seconds: 4),
                headers: const {
                  'User-Agent': 'VibeNova/1.0 (https://github.com/vibenova)',
                },
              ),
            );

  final Dio _dio;

  @override
  String get name => 'lrclib';

  @override
  Future<LyricsResult?> fetch(
    MusicTrack track, {
    Duration timeout = const Duration(milliseconds: 1500),
  }) async {
    try {
      final cleanTitle = _cleanLyricsTitle(track.title);
      final cleanArtist = track.artistDisplay.split(',').first.trim();

      final resp = await _dio
          .get<Map<String, dynamic>>(
            'https://lrclib.net/api/get',
            queryParameters: {
              'track_name': cleanTitle,
              'artist_name': cleanArtist,
              if (track.albumTitle != null && track.albumTitle!.isNotEmpty)
                'album_name': track.albumTitle,
              if (track.durationMs > 0)
                'duration': (track.durationMs / 1000).round(),
            },
            options: Options(validateStatus: (_) => true),
          )
          .timeout(timeout);

      if (resp.statusCode == 200 && resp.data != null) {
        return _fromLrcLibPayload(resp.data!);
      }

      final searchResp = await _dio
          .get<List<dynamic>>(
            'https://lrclib.net/api/search',
            queryParameters: {'q': '$cleanTitle $cleanArtist'},
            options: Options(validateStatus: (_) => true),
          )
          .timeout(timeout);

      if (searchResp.statusCode == 200 &&
          searchResp.data != null &&
          searchResp.data!.isNotEmpty) {
        final candidates =
            searchResp.data!.whereType<Map<String, dynamic>>().toList();
        final synced = candidates.firstWhere(
          (c) => (c['syncedLyrics'] as String?)?.trim().isNotEmpty == true,
          orElse: () => candidates.first,
        );
        return _fromLrcLibPayload(synced);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  LyricsResult? _fromLrcLibPayload(Map<String, dynamic> data) {
    final syncedRaw = (data['syncedLyrics'] as String?)?.trim();
    final plainRaw = (data['plainLyrics'] as String?)?.trim();

    if (syncedRaw != null && syncedRaw.isNotEmpty) {
      final lines = LrcParser.parseLrc(syncedRaw);
      if (lines.isNotEmpty) {
        return LyricsResult(
          lines: lines,
          source: name,
          syncType: LyricsSyncType.lineSynced,
          rawSynced: syncedRaw,
          rawPlain: plainRaw,
        );
      }
    }

    if (plainRaw != null && plainRaw.isNotEmpty) {
      final lines = LrcParser.parsePlain(plainRaw);
      if (lines.isNotEmpty) {
        return LyricsResult(
          lines: lines,
          source: name,
          syncType: LyricsSyncType.plain,
          rawPlain: plainRaw,
        );
      }
    }

    return null;
  }
}

/// Tier 1: Word-by-word / syllable-synced lyrics provider (LyricsPlus /
/// BetterLyrics community JSON schema). Fails silently if unavailable.
class LyricsPlusProvider implements LyricsProvider {
  LyricsPlusProvider({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 4),
                receiveTimeout: const Duration(seconds: 4),
              ),
            );

  final Dio _dio;

  @override
  String get name => 'lyricsPlus';

  @override
  Future<LyricsResult?> fetch(
    MusicTrack track, {
    Duration timeout = const Duration(milliseconds: 1500),
  }) async {
    try {
      final cleanTitle = _cleanLyricsTitle(track.title);
      final cleanArtist = track.artistDisplay.split(',').first.trim();
      final resp = await _dio
          .get<Map<String, dynamic>>(
            'https://lyricsplus.prjktla.workers.dev/v2/lyrics/get',
            queryParameters: {
              'title': cleanTitle,
              'artist': cleanArtist,
              if (track.durationMs > 0)
                'duration': (track.durationMs / 1000).round(),
              'source': 'apple,lyricsplus,musixmatch,spotify',
            },
            options: Options(validateStatus: (_) => true),
          )
          .timeout(timeout);

      if (resp.statusCode != 200 || resp.data == null) return null;
      return parseLyricsPlusJson(resp.data!, sourceName: name);
    } catch (_) {
      return null;
    }
  }

  /// Pure parser for LyricsPlus word-synced (`syllabus`) or line-synced JSON.
  static LyricsResult? parseLyricsPlusJson(
    Map<String, dynamic> data, {
    String sourceName = 'lyricsPlus',
  }) {
    final rawLines = data['lyrics'] as List?;
    if (rawLines == null || rawLines.isEmpty) return null;

    final parsed = <LyricLine>[];
    bool hasAnyWords = false;

    for (final item in rawLines.whereType<Map>()) {
      final text = (item['text'] as String?)?.trim() ?? '';
      final startMs = (item['time'] as num?)?.round();
      final durMs = (item['duration'] as num?)?.round();
      final syllabus = (item['syllabus'] as List?) ?? const [];

      final words = <LyricWord>[];
      for (final syl in syllabus.whereType<Map>()) {
        final wText = (syl['text'] as String?) ?? '';
        final wStart = (syl['time'] as num?)?.round();
        final wDur = (syl['duration'] as num?)?.round() ?? 250;
        if (wText.isNotEmpty && wStart != null) {
          words.add(
            LyricWord(
              text: wText,
              startMs: wStart,
              endMs: wStart + wDur,
            ),
          );
        }
      }

      if (words.isNotEmpty) hasAnyWords = true;
      final lineText =
          text.isNotEmpty ? text : words.map((w) => w.text).join().trim();
      if (lineText.isEmpty) continue;

      parsed.add(
        LyricLine(
          text: lineText,
          startMs: startMs,
          endMs: (startMs != null && durMs != null) ? startMs + durMs : null,
          words: words,
        ),
      );
    }

    if (parsed.isEmpty) return null;
    return LyricsResult(
      lines: parsed,
      source: sourceName,
      syncType: hasAnyWords
          ? LyricsSyncType.wordSynced
          : (parsed.any((l) => l.startMs != null)
              ? LyricsSyncType.lineSynced
              : LyricsSyncType.plain),
      rawPlain: parsed.map((l) => l.text).join('\n'),
    );
  }
}

/// Tier 1: SimpMusic public lyrics endpoint (line-synced LRC).
class SimpMusicLyricsProvider implements LyricsProvider {
  SimpMusicLyricsProvider({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 4),
                receiveTimeout: const Duration(seconds: 4),
              ),
            );

  final Dio _dio;

  @override
  String get name => 'simpMusic';

  @override
  Future<LyricsResult?> fetch(
    MusicTrack track, {
    Duration timeout = const Duration(milliseconds: 1500),
  }) async {
    final vid = track.effectiveVideoId;
    if (vid == null) return null;
    try {
      final resp = await _dio
          .get<Map<String, dynamic>>(
            'https://api-lyrics.simpmusic.org/v1/$vid',
            options: Options(validateStatus: (_) => true),
          )
          .timeout(timeout);
      if (resp.statusCode != 200 || resp.data == null) return null;
      final list = resp.data!['data'] as List?;
      if (list == null || list.isEmpty) return null;
      final first = list.first as Map?;
      final synced = (first?['syncedLyrics'] as String?)?.trim();
      final plain = (first?['plainLyric'] as String?)?.trim();
      if (synced != null && synced.isNotEmpty) {
        final lines = LrcParser.parseLrc(synced);
        if (lines.isNotEmpty) {
          return LyricsResult(
            lines: lines,
            source: name,
            syncType: LyricsSyncType.lineSynced,
            rawSynced: synced,
            rawPlain: plain,
          );
        }
      }
      if (plain != null && plain.isNotEmpty) {
        return LyricsResult(
          lines: LrcParser.parsePlain(plain),
          source: name,
          syncType: LyricsSyncType.plain,
          rawPlain: plain,
        );
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}

/// Tier 2: KuGou public search/download synced LRC fallback.
class KuGouLyricsProvider implements LyricsProvider {
  KuGouLyricsProvider({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 4),
                receiveTimeout: const Duration(seconds: 4),
              ),
            );

  final Dio _dio;

  @override
  String get name => 'kugou';

  @override
  Future<LyricsResult?> fetch(
    MusicTrack track, {
    Duration timeout = const Duration(milliseconds: 1500),
  }) async {
    try {
      final q = '${_cleanLyricsTitle(track.title)} ${track.artistDisplay}'.trim();
      final resp = await _dio
          .get<Map<String, dynamic>>(
            'https://lyrics.kugou.com/search',
            queryParameters: {
              'ver': 1,
              'man': 'yes',
              'client': 'mobi',
              'keyword': q,
              if (track.durationMs > 0) 'duration': track.durationMs,
            },
            options: Options(validateStatus: (_) => true),
          )
          .timeout(timeout);
      if (resp.statusCode != 200 || resp.data == null) return null;
      final candidates = resp.data!['candidates'] as List?;
      if (candidates == null || candidates.isEmpty) return null;
      final first = candidates.first as Map?;
      final id = first?['id'];
      final accesskey = first?['accesskey'];
      if (id == null || accesskey == null) return null;

      final dlResp = await _dio
          .get<Map<String, dynamic>>(
            'https://lyrics.kugou.com/download',
            queryParameters: {
              'ver': 1,
              'client': 'pc',
              'id': id,
              'accesskey': accesskey,
              'fmt': 'lrc',
              'charset': 'utf8',
            },
            options: Options(validateStatus: (_) => true),
          )
          .timeout(timeout);
      final b64 = dlResp.data?['content'] as String?;
      if (b64 == null || b64.isEmpty) return null;
      final decoded = String.fromCharCodes(Uri.parse('data:;base64,$b64').data!.contentAsBytes());
      final lines = LrcParser.parseLrc(decoded);
      if (lines.isEmpty) return null;
      return LyricsResult(
        lines: lines,
        source: name,
        syncType: LyricsSyncType.lineSynced,
        rawSynced: decoded,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Tier 3: Gemini AI lyrics fallback when standard lyrics providers have no match.
class GeminiAiLyricsProvider implements LyricsProvider {
  GeminiAiLyricsProvider({Dio? dio, String? apiKey})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 25),
              ),
            ),
        _apiKey = apiKey ??
            const String.fromEnvironment(
              'GEMINI_API_KEY',
              defaultValue: '',
            );

  final Dio _dio;
  final String _apiKey;

  @override
  String get name => 'geminiAi';

  @override
  Future<LyricsResult?> fetch(
    MusicTrack track, {
    Duration timeout = const Duration(milliseconds: 18000),
  }) async {
    if (_apiKey.isEmpty) return null;
    final cleanTitle = _cleanLyricsTitle(track.title);
    final cleanArtist = track.artistDisplay.split(',').first.trim();
    final durSec = (track.durationMs / 1000).round();
    final durHint = durSec > 10
        ? ' The track length is ${durSec ~/ 60}:${(durSec % 60).toString().padLeft(2, '0')}.'
        : '';
    final prompt =
        'You are a strict, factual song lyrics database. '
        'Provide the EXACT, VERIFIED original lyrics for the song "$cleanTitle"'
        '${cleanArtist.isNotEmpty ? ' by "$cleanArtist"' : ''}.$durHint '
        'CRITICAL RULES: '
        '1. ONLY output the real, authentic lyrics of this EXACT song in its original language (Sinhala/Tamil/Hindi/English/etc.). '
        '2. NEVER invent, guess, paraphrase, or substitute lyrics from another song. '
        '3. If you do not know the exact real lyrics of this specific song with high confidence, reply with ONLY: NOT_FOUND '
        '4. If you know the exact real lyrics, format them with estimated timestamps like [00:15] line text. Output ONLY the lyrics lines with no intro, no markdown, and no commentary.';
    final rawText = await callPrompt(prompt, timeout: timeout);
    if (rawText == null || rawText.isEmpty) return null;
    final text = rawText
        .replaceAll(RegExp(r'^```[a-zA-Z]*\s*', multiLine: true), '')
        .replaceAll('```', '')
        .trim();
    if (text.toUpperCase().contains('NOT_FOUND') ||
        text.toLowerCase().startsWith("i'm sorry") ||
        text.toLowerCase().startsWith('i cannot') ||
        text.toLowerCase().startsWith('sorry,')) {
      return null;
    }
    final lrc = LrcParser.parseLrc(text);
    final totalMs = track.durationMs;
    if (lrc.length >= 3) {
      final calibrated = _calibrateGeminiTimestamps(lrc, totalMs);
      return LyricsResult(
        lines: calibrated,
        source: 'Gemini AI',
        syncType: LyricsSyncType.lineSynced,
        rawSynced: text,
        rawPlain: calibrated.map((l) => l.text).join('\n'),
      );
    }
    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !l.startsWith('```'))
        .map((l) => LyricLine(text: l))
        .toList();
    if (lines.length < 3) return null;
    if (totalMs >= 20000) {
      final calibrated = _calibrateGeminiTimestamps(lines, totalMs);
      return LyricsResult(
        lines: calibrated,
        source: 'Gemini AI',
        syncType: LyricsSyncType.lineSynced,
        rawPlain: calibrated.map((l) => l.text).join('\n'),
      );
    }
    return LyricsResult(
      lines: lines,
      source: 'Gemini AI',
      syncType: LyricsSyncType.plain,
      rawPlain: lines.map((l) => l.text).join('\n'),
    );
  }

  List<LyricLine> _calibrateGeminiTimestamps(
    List<LyricLine> lines,
    int durationMs,
  ) {
    if (lines.isEmpty || durationMs < 20000) return lines;
    final hasAllTs = lines.every((l) => l.startMs != null);
    if (hasAllTs) {
      final sorted = List<LyricLine>.from(lines)
        ..sort((a, b) => (a.startMs ?? 0).compareTo(b.startMs ?? 0));
      final firstMs = sorted.first.startMs ?? 0;
      final lastMs = sorted.last.startMs ?? 0;
      final span = lastMs - firstMs;
      if (firstMs >= 0 &&
          firstMs <= durationMs ~/ 3 &&
          lastMs <= durationMs &&
          span >= (durationMs * 0.48).round()) {
        return sorted;
      }
    }

    final introMs = (durationMs * 0.08).round().clamp(5000, 18000);
    final outroMs =
        (durationMs * 0.92).round().clamp(introMs + 10000, durationMs);
    final usableMs = (outroMs - introMs).toDouble();
    final weights = lines
        .map((l) => (l.text.length < 14 ? 14 : l.text.length).toDouble())
        .toList();
    final totalWeight = weights.fold<double>(0.0, (a, b) => a + b);
    double acc = 0.0;
    return [
      for (int i = 0; i < lines.length; i++)
        () {
          final ts = introMs +
              (usableMs * (acc / (totalWeight > 0 ? totalWeight : 1.0)))
                  .round();
          acc += weights[i];
          return LyricLine(startMs: ts, text: lines[i].text);
        }(),
    ];
  }

  /// Real Multimodal Audio Song Recognition (Samsung/Shazam-style):
  /// Sends recorded WAV microphone audio directly to Gemini multimodal models.
  Future<String?> identifySongFromAudioWav(List<int> wavBytes) async {
    if (_apiKey.isEmpty || wavBytes.length < 4000) return null;
    final b64 = base64Encode(wavBytes);
    const prompt =
        'Listen carefully to this audio recording of music (it may be a song playing from a speaker, singing, or humming in English, Sinhala, Tamil, Hindi, or any language). '
        'Identify the exact Song Title and Artist Name. '
        'If you recognize the song, reply with ONLY: Song Title - Artist Name (one single line, no extra text). '
        'If it is silence, noise, or you cannot identify the song, reply with ONLY: UNKNOWN';
    const models = [
      'gemini-3.6-flash',
      'gemini-3-flash-preview',
      'gemini-3.1-flash-lite',
    ];
    for (final model in models) {
      final ep =
          'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$_apiKey';
      try {
        final resp = await _dio
            .post<Map<String, dynamic>>(
              ep,
              data: {
                'contents': [
                  {
                    'role': 'user',
                    'parts': [
                      {'text': prompt},
                      {
                        'inline_data': {
                          'mime_type': 'audio/wav',
                          'data': b64,
                        },
                      },
                    ],
                  },
                ],
                'generationConfig': {'temperature': 0.1},
              },
              options: Options(
                headers: const {'Content-Type': 'application/json'},
                validateStatus: (_) => true,
              ),
            )
            .timeout(const Duration(seconds: 25));
        if (resp.statusCode != 200 || resp.data == null) continue;
        final candidates = resp.data!['candidates'] as List?;
        final content = candidates?.firstOrNull is Map
            ? (candidates!.first as Map)['content'] as Map?
            : null;
        final parts = content?['parts'] as List?;
        if (parts == null) continue;
        final text = parts
            .whereType<Map>()
            .map((p) => p['text'] as String?)
            .whereType<String>()
            .join('\n')
            .trim();
        final firstLine = text.split('\n').first.trim();
        if (firstLine.isNotEmpty &&
            firstLine.toUpperCase() != 'UNKNOWN' &&
            firstLine.toUpperCase() != 'SILENCE' &&
            !firstLine.toLowerCase().contains('cannot identify')) {
          return firstLine;
        }
      } catch (_) {}
    }
    return null;
  }

  /// Identifies a song's Title & Artist from a heard/typed lyric snippet (Song Search).
  Future<String?> identifySongFromSnippet(String snippet) async {
    final clean = snippet.trim();
    if (clean.length < 3 || _apiKey.isEmpty) return null;
    final prompt =
        'A user sang, hummed, or remembered these lyrics: "$clean". '
        'Identify the most likely song and reply with ONLY: Song Title - Artist Name';
    final res = await callPrompt(prompt, timeout: const Duration(seconds: 12));
    return res?.split('\n').first.trim();
  }

  Future<String?> callPrompt(
    String prompt, {
    Duration timeout = const Duration(seconds: 25),
  }) async {
    if (_apiKey.isEmpty) return null;
    const models = [
      'gemini-3.1-flash-lite',
      'gemini-3-flash-preview',
      'gemini-3.6-flash',
    ];
    for (final model in models) {
      final ep =
          'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$_apiKey';
      try {
        final resp = await _dio
            .post<Map<String, dynamic>>(
              ep,
              data: {
                'contents': [
                  {
                    'role': 'user',
                    'parts': [
                      {'text': prompt},
                    ],
                  },
                ],
                'generationConfig': {
                  'temperature': 0.05,
                  'maxOutputTokens': 1536,
                },
              },
              options: Options(
                headers: const {'Content-Type': 'application/json'},
                validateStatus: (_) => true,
              ),
            )
            .timeout(timeout);
        if (resp.statusCode != 200 || resp.data == null) continue;
        final candidates = resp.data!['candidates'] as List?;
        final content = candidates?.firstOrNull is Map
            ? (candidates!.first as Map)['content'] as Map?
            : null;
        final parts = content?['parts'] as List?;
        if (parts == null) continue;
        final text = parts
            .whereType<Map>()
            .map((p) => p['text'] as String?)
            .whereType<String>()
            .join('\n')
            .trim();
        if (text.isNotEmpty) return text;
      } catch (_) {}
    }
    return null;
  }
}

/// Orchestrates cached + 2-tier parallel remote lyrics resolution + Gemini AI fallback:
/// - Tier 1 (parallel, 1.5 s): `LyricsPlus` (word-synced), `SimpMusic`, `LRCLIB`
/// - Tier 2 (parallel, 1.5 s, only if Tier 1 misses): `KuGou`
/// - Tier 3 (fallback when Tier 1 & 2 miss): `Gemini AI`
class LyricsService {
  LyricsService({
    this.database,
    List<LyricsProvider>? tier1Providers,
    List<LyricsProvider>? tier2Providers,
    GeminiAiLyricsProvider? geminiProvider,
    // Kept for backwards compatibility with Phase 3 tests:
    List<LyricsProvider>? providers,
  })  : _tier1 = providers ??
            tier1Providers ??
            [
              LyricsPlusProvider(),
              SimpMusicLyricsProvider(),
              LrcLibProvider(),
            ],
        _tier2 = providers != null
            ? const []
            : (tier2Providers ?? [KuGouLyricsProvider()]),
        _gemini = geminiProvider ?? GeminiAiLyricsProvider();

  final AppDatabase? database;
  final List<LyricsProvider> _tier1;
  final List<LyricsProvider> _tier2;
  final GeminiAiLyricsProvider _gemini;

  Future<LyricsResult?> getLyrics(
    MusicTrack track, {
    LyricsSourcePreference preference = LyricsSourcePreference.auto,
    Duration perProviderTimeout = const Duration(milliseconds: 1800),
  }) async {
    // 1. Check Drift SQLite LYRICS_CACHE first when in Auto mode (instant + offline).
    if (database != null && preference == LyricsSourcePreference.auto) {
      try {
        final cached = await database!.getLyricsCache(track.id);
        if (cached != null) {
          if (cached.syncedContent != null && cached.syncedContent!.isNotEmpty) {
            final lines = LrcParser.parseLrc(cached.syncedContent!);
            if (lines.isNotEmpty) {
              return LyricsResult(
                lines: lines,
                source: cached.source,
                syncType: LyricsSyncType.lineSynced,
                rawSynced: cached.syncedContent,
                rawPlain: cached.plainLyrics,
              );
            }
          }
          if (cached.plainLyrics != null && cached.plainLyrics!.isNotEmpty) {
            return LyricsResult(
              lines: LrcParser.parsePlain(cached.plainLyrics!),
              source: cached.source,
              syncType: LyricsSyncType.plain,
              rawPlain: cached.plainLyrics,
            );
          }
        }
      } catch (_) {}
    }

    // 2. If user selected a SPECIFIC source in Settings, strictly use ONLY
    //    that selected source (do not silently fall back to LRCLIB!).
    LyricsResult? best;
    if (preference == LyricsSourcePreference.geminiAi) {
      return _gemini.fetch(track);
    }
    if (preference != LyricsSourcePreference.auto) {
      final all = [..._tier1, ..._tier2];
      final targetName = switch (preference) {
        LyricsSourcePreference.betterLyrics => 'lyricsPlus',
        LyricsSourcePreference.unison => 'simpMusic',
        _ => preference.name,
      };
      final preferred = all.where((p) => p.name == targetName).toList();
      if (preferred.isEmpty) return null;
      best = await _queryBatch(preferred, track, perProviderTimeout);
      if (best == null) return null;
      return best;
    }

    // 3. Auto mode: Parallel Tier 1 waterfall (1.5–1.8s).
    best = await _queryBatch(_tier1, track, perProviderTimeout);

    // 4. Parallel Tier 2 fallback ONLY if Tier 1 missed completely.
    if (best == null && _tier2.isNotEmpty) {
      best = await _queryBatch(_tier2, track, perProviderTimeout);
    }

    // 5. Tier 3: Gemini AI lyrics fallback when no lyrics provider matched!
    best ??= await _gemini.fetch(track).catchError((_) => null);

    if (best == null) return null;

    // 5. Persist to Drift LYRICS_CACHE so downloaded tracks keep lyrics offline.
    if (database != null) {
      try {
        await database!.upsertMusicTrack(track);
        await database!.putLyricsCache(
          trackId: track.id,
          syncedContent: best.rawSynced,
          plainLyrics: best.rawPlain,
          source: best.source,
        );
      } catch (_) {}
    }

    return best;
  }

  Future<LyricsResult?> _queryBatch(
    List<LyricsProvider> batch,
    MusicTrack track,
    Duration timeout,
  ) async {
    if (batch.isEmpty) return null;
    final futures = batch.map(
      (p) => p.fetch(track, timeout: timeout).catchError((_) => null),
    );
    final results = (await Future.wait(futures)).whereType<LyricsResult>().toList();
    if (results.isEmpty) return null;
    // Priority: wordSynced (0) < lineSynced (1) < plain (2)
    results.sort((a, b) => a.syncType.index.compareTo(b.syncType.index));
    return results.first;
  }
}
