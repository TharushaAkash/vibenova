import 'lyrics_models.dart';

/// Pure, unit-testable LRC timestamp parser, active-line finder, and
/// chorus-detection helper (Step 3 of the Best Part 4-step fallback chain).
class LrcParser {
  static final RegExp _tagRegex = RegExp(r'\[(\d{1,2}):(\d{2})(?:[.:](\d{1,3}))?\]');

  /// Parses standard LRC text (`[mm:ss.xx]` or `[mm:ss.xxx]`, including
  /// multi-timestamp lines) into sorted [LyricLine] entries.
  static List<LyricLine> parseLrc(String rawLrc) {
    final parsed = <LyricLine>[];

    for (final rawLine in rawLrc.split(RegExp(r'\r?\n'))) {
      final matches = _tagRegex.allMatches(rawLine).toList();
      if (matches.isEmpty) continue;

      final text = rawLine.replaceAll(_tagRegex, '').trim();
      if (text.isEmpty) continue;

      for (final m in matches) {
        final mins = int.parse(m.group(1)!);
        final secs = int.parse(m.group(2)!);
        final fracRaw = m.group(3);
        int millis = 0;
        if (fracRaw != null) {
          if (fracRaw.length == 1) {
            millis = int.parse(fracRaw) * 100;
          } else if (fracRaw.length == 2) {
            millis = int.parse(fracRaw) * 10;
          } else {
            millis = int.parse(fracRaw);
          }
        }
        final startMs = (mins * 60 + secs) * 1000 + millis;
        parsed.add(LyricLine(text: text, startMs: startMs));
      }
    }

    parsed.sort((a, b) => (a.startMs ?? 0).compareTo(b.startMs ?? 0));
    return parsed;
  }

  /// Parses plain unsynced lyrics into [LyricLine] entries.
  static List<LyricLine> parsePlain(String rawPlain) {
    return rawPlain
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .map((l) => LyricLine(text: l))
        .toList();
  }

  /// Returns the index of the active synced line for [positionMs], or `-1`
  /// before the first timestamped line.
  static int activeLineIndexAt(List<LyricLine> lines, int positionMs) {
    int active = -1;
    for (var i = 0; i < lines.length; i++) {
      final start = lines[i].startMs;
      if (start == null) continue;
      if (start <= positionMs) {
        active = i;
      } else {
        break;
      }
    }
    return active;
  }

  /// Finds the start timestamp (ms) of the most-repeated non-trivial lyric line
  /// (chorus heuristic for Best Part Step 3), enforcing valid bounds
  /// (`> 5000 ms` and `< durationMs - 5000 ms`).
  static int? findChorusStartMs(
    List<LyricLine> lines, {
    int? durationMs,
  }) {
    final counts = <String, int>{};
    final firstValidMs = <String, int>{};

    for (final line in lines) {
      final start = line.startMs;
      if (start == null || start <= 5000) continue;
      if (durationMs != null && durationMs > 10000 && start >= durationMs - 5000) {
        continue;
      }

      final normalized = line.text
          .toLowerCase()
          .replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (normalized.length < 8) continue;

      counts[normalized] = (counts[normalized] ?? 0) + 1;
      firstValidMs.putIfAbsent(normalized, () => start);
    }

    String? bestKey;
    int bestCount = 1; // Require at least 2 occurrences to qualify as chorus.
    for (final entry in counts.entries) {
      if (entry.value > bestCount) {
        bestCount = entry.value;
        bestKey = entry.key;
      }
    }

    return bestKey != null ? firstValidMs[bestKey] : null;
  }
}
