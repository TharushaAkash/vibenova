import 'package:dio/dio.dart';

import 'lyrics_models.dart';

/// Full-featured lyrics translation (14 languages incl. Sinhala, Tamil, Hindi)
/// AND phonetic pronunciation transliteration (sing foreign lyrics in your chosen
/// script via Google `dt=rm` + Google Input Tools) with in-memory caching.
class LyricsTranslatorService {
  LyricsTranslatorService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 5),
                receiveTimeout: const Duration(seconds: 8),
              ),
            );

  final Dio _dio;
  final Map<String, Map<int, String>> _cache = {};
  final Map<String, String> _romaniseCache = {};
  final Map<String, Map<int, String>> _pronounceCache = {};

  /// Translates [lines] to [targetLang] (e.g. `'si'`, `'en'`, `'ta'`, `'hi'`)
  /// in clean batches. Returns a map of `lineIndex -> translatedText`.
  Future<Map<int, String>> translateLines(
    String trackId,
    List<String> lines, {
    String targetLang = 'si',
  }) async {
    if (targetLang == 'off' || lines.isEmpty) return const {};
    final key = '$trackId|$targetLang';
    if (_cache.containsKey(key)) return _cache[key]!;

    final result = <int, String>{};
    try {
      const chunkSize = 14;
      for (var start = 0; start < lines.length; start += chunkSize) {
        final end = (start + chunkSize).clamp(0, lines.length);
        final chunk = lines.sublist(start, end);
        final joined = chunk.join('\n');
        final resp = await _dio.get<dynamic>(
          'https://translate.googleapis.com/translate_a/single',
          queryParameters: {
            'client': 'gtx',
            'sl': 'auto',
            'tl': targetLang,
            'dt': 't',
            'q': joined,
          },
          options: Options(validateStatus: (_) => true),
        );

        if (resp.statusCode != 200 || resp.data is! List) continue;
        final root = resp.data as List;
        if (root.isEmpty || root[0] is! List) continue;

        final sb = StringBuffer();
        for (final seg in root[0] as List) {
          if (seg is List && seg.isNotEmpty && seg[0] is String) {
            sb.write(seg[0] as String);
          }
        }
        final split = sb.toString().split('\n');
        for (var i = 0; i < chunk.length && i < split.length; i++) {
          final orig = chunk[i].trim();
          final trans = split[i].trim();
          if (trans.isNotEmpty && trans.toLowerCase() != orig.toLowerCase()) {
            result[start + i] = trans;
          }
        }
      }
      if (result.isNotEmpty) _cache[key] = result;
      return result;
    } catch (_) {
      return result;
    }
  }

  /// Phonetic pronunciation transliteration for 100% of a song's lyric lines!
  /// Rewrites HOW foreign lyrics sound into the user's chosen script (e.g.
  /// Tamil/Hindi/Korean/English -> Sinhala Unicode or Latin pronunciation).
  Future<Map<int, String>> pronounceLines(
    String trackId,
    List<String> lines, {
    required LyricsLanguage targetLang,
  }) async {
    if (targetLang == LyricsLanguage.off || lines.isEmpty) return const {};
    final key = '$trackId|pron|${targetLang.code}';
    if (_pronounceCache.containsKey(key)) return _pronounceCache[key]!;

    final result = <int, String>{};
    const waveSize = 6;
    for (var start = 0; start < lines.length; start += waveSize) {
      final end = (start + waveSize).clamp(0, lines.length);
      final futures = <Future<MapEntry<int, String>?>>[];
      for (var idx = start; idx < end; idx++) {
        futures.add(_pronounceSingleLine(idx, lines[idx], targetLang));
      }
      final entries = await Future.wait(futures);
      for (final e in entries) {
        if (e != null) result[e.key] = e.value;
      }
    }
    if (result.isNotEmpty) _pronounceCache[key] = result;
    return result;
  }

  Future<MapEntry<int, String>?> _pronounceSingleLine(
    int idx,
    String raw,
    LyricsLanguage targetLang,
  ) async {
    final clean = raw.trim();
    if (clean.isEmpty) return null;
    final hasNonLatin = clean.runes.any((r) => r > 0x024F);
    final latin = hasNonLatin ? (await _romaniseLine(clean)) : clean;
    if (latin == null || latin.isEmpty) return null;

    final itc = targetLang.inputToolCode;
    if (itc == null) {
      if (latin.toLowerCase() == clean.toLowerCase()) return null;
      return MapEntry(idx, latin);
    }

    final translit = await _transliterateLatinToScript(latin, itc);
    if (translit != null &&
        translit.isNotEmpty &&
        translit.toLowerCase() != clean.toLowerCase()) {
      return MapEntry(idx, translit);
    }
    return null;
  }

  Future<String?> _romaniseLine(String clean) async {
    if (_romaniseCache.containsKey(clean)) return _romaniseCache[clean];
    try {
      final resp = await _dio.get<dynamic>(
        'https://translate.googleapis.com/translate_a/single',
        queryParameters: {
          'client': 'gtx',
          'sl': 'auto',
          'tl': 'en',
          'dt': 'rm',
          'q': clean,
        },
        options: Options(validateStatus: (_) => true),
      );
      if (resp.statusCode != 200 || resp.data is! List) return null;
      final root = resp.data as List;
      if (root.isEmpty || root[0] is! List) return null;
      final parts = <String>[];
      for (final seg in root[0] as List) {
        if (seg is List) {
          final candidate = (seg.length > 3 && seg[3] is String)
              ? seg[3] as String
              : ((seg.length > 2 && seg[2] is String) ? seg[2] as String : null);
          if (candidate != null && candidate.trim().isNotEmpty) {
            parts.add(candidate.trim());
          }
        }
      }
      final out = parts.join(' ').trim();
      if (out.isNotEmpty) {
        _romaniseCache[clean] = out;
        return out;
      }
    } catch (_) {}
    return null;
  }

  Future<String?> _transliterateLatinToScript(String latin, String itc) async {
    try {
      final resp = await _dio.get<dynamic>(
        'https://inputtools.google.com/request',
        queryParameters: {
          'text': latin,
          'itc': itc,
          'num': '1',
          'cp': '0',
          'cs': '1',
          'ie': 'utf-8',
          'oe': 'utf-8',
          'app': 'demopage',
        },
        options: Options(validateStatus: (_) => true),
      );
      if (resp.statusCode != 200 || resp.data is! List) return null;
      final arr = resp.data as List;
      if (arr.length < 2 || arr[0] != 'SUCCESS' || arr[1] is! List) return null;
      final outWords = <String>[];
      for (final seg in arr[1] as List) {
        if (seg is List && seg.length > 1 && seg[1] is List && (seg[1] as List).isNotEmpty) {
          outWords.add((seg[1] as List).first.toString());
        } else if (seg is List && seg.isNotEmpty) {
          outWords.add(seg.first.toString());
        }
      }
      final joined = outWords.join(' ').trim();
      return joined.isEmpty ? null : joined;
    } catch (_) {
      return null;
    }
  }

  void dispose() {
    _dio.close();
  }
}
