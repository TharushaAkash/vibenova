/// Lyrics source preference matching `ss/Screenshot_20261211_203945_hidara.jpg`.
enum LyricsSourcePreference {
  auto('Auto (all sources)'),
  betterLyrics('BetterLyrics'),
  lyricsPlus('LyricsPlus'),
  simpMusic('SimpMusic'),
  lrclib('LRCLIB'),
  kugou('KuGou'),
  unison('Unison'),
  youtubeMusic('YouTube Music'),
  geminiAi('Gemini AI');

  const LyricsSourcePreference(this.label);
  final String label;
}

/// Supported translation & phonetic pronunciation languages (`SS/languages.jpg`).
enum LyricsLanguage {
  off('Off', 'off', null),
  english('English', 'en', null),
  sinhala('Sinhala', 'si', 'si-t-i0-und'),
  tamil('Tamil', 'ta', 'ta-t-i0-und'),
  hindi('Hindi', 'hi', 'hi-t-i0-und'),
  spanish('Spanish', 'es', null),
  french('French', 'fr', null),
  german('German', 'de', null),
  japanese('Japanese', 'ja', 'ja-t-i0-und'),
  korean('Korean', 'ko', null),
  portuguese('Portuguese', 'pt', null),
  russian('Russian', 'ru', 'ru-t-i0-und'),
  arabic('Arabic', 'ar', 'ar-t-i0-und'),
  chinese('Chinese', 'zh-CN', 'zh-t-i0-pinyin');

  const LyricsLanguage(this.label, this.code, this.inputToolCode);
  final String label;
  final String code;
  final String? inputToolCode;
}

/// Optional word-level timing segment inside a synced lyric line (used by
/// karaoke word-by-word highlighting in Phase 5).
class LyricWord {
  const LyricWord({
    required this.text,
    required this.startMs,
    required this.endMs,
  });

  final String text;
  final int startMs;
  final int endMs;
}

/// A single line of lyrics with an optional start timestamp and optional
/// per-word timings.
class LyricLine {
  const LyricLine({
    required this.text,
    this.startMs,
    this.endMs,
    this.words = const [],
  });

  final String text;
  final int? startMs;
  final int? endMs;
  final List<LyricWord> words;

  bool get hasWordSync => words.isNotEmpty;
}

enum LyricsSyncType {
  wordSynced,
  lineSynced,
  plain,
}

class LyricsResult {
  const LyricsResult({
    required this.lines,
    required this.source,
    required this.syncType,
    this.rawSynced,
    this.rawPlain,
  });

  final List<LyricLine> lines;
  final String source;
  final LyricsSyncType syncType;
  final String? rawSynced;
  final String? rawPlain;

  bool get isSynced =>
      syncType == LyricsSyncType.lineSynced ||
      syncType == LyricsSyncType.wordSynced;

  bool get isEmpty => lines.isEmpty;
}
