/// Client-side (`$0`, offline) script transliteration for **Romanise** mode:
/// - Custom **Sinhala-to-Latin** transliteration table (`U+0D80..U+0DFF`)
/// - Devanagari (Hindi) basic transliteration (`U+0900..U+097F`)
/// - Korean Hangul Jamo decomposition (`U+AC00..U+D7A3`)
/// - Japanese Hiragana & Katakana (`U+3040..U+30FF`)
class LyricsRomaniser {
  static final RegExp _nonLatinScript = RegExp(
    r'[\u0D80-\u0DFF\u0900-\u097F\uAC00-\uD7A3\u3040-\u30FF]',
  );

  static bool needsRomanisation(String text) => _nonLatinScript.hasMatch(text);

  /// Romanises Sinhala, Hindi, Korean, or Japanese lines into sing-along Latin
  /// script. Returns `null` if the line is already Latin/ASCII.
  static String? romanise(String input) {
    if (!needsRomanisation(input)) return null;
    final sb = StringBuffer();
    final runes = input.runes.toList();
    int i = 0;

    while (i < runes.length) {
      final cp = runes[i];

      // 1. Sinhala block (U+0D80..U+0DFF)
      if (cp >= 0x0D80 && cp <= 0x0DFF) {
        final consumed = _transliterateSinhalaAt(runes, i, sb);
        i += consumed;
        continue;
      }

      // 2. Devanagari / Hindi block (U+0900..U+097F)
      if (cp >= 0x0900 && cp <= 0x097F) {
        final consumed = _transliterateDevanagariAt(runes, i, sb);
        i += consumed;
        continue;
      }

      // 3. Korean Hangul Syllables (U+AC00..U+D7A3)
      if (cp >= 0xAC00 && cp <= 0xD7A3) {
        sb.write(_transliterateHangulSyllable(cp));
        i++;
        continue;
      }

      // 4. Japanese Hiragana / Katakana (U+3040..U+30FF)
      if (cp >= 0x3040 && cp <= 0x30FF) {
        final ch = String.fromCharCode(cp);
        sb.write(_kanaMap[ch] ?? ch);
        i++;
        continue;
      }

      sb.writeCharCode(cp);
      i++;
    }

    final result = sb.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    return result.isEmpty ? null : result;
  }

  // ── SINHALA TRANSLITERATION TABLE ─────────────────────────────────────────

  static const Map<int, String> _sinhalaVowels = {
    0x0D85: 'a', // අ
    0x0D86: 'aa', // ආ
    0x0D87: 'ae', // ඇ
    0x0D88: 'aae', // ඈ
    0x0D89: 'i', // ඉ
    0x0D8A: 'ii', // ඊ
    0x0D8B: 'u', // උ
    0x0D8C: 'uu', // ඌ
    0x0D8D: 'ri', // ඍ
    0x0D91: 'e', // එ
    0x0D92: 'ee', // ඒ
    0x0D93: 'ai', // ඓ
    0x0D94: 'o', // ඔ
    0x0D95: 'oo', // ඕ
    0x0D96: 'au', // ඖ
  };

  static const Map<int, String> _sinhalaConsonants = {
    0x0D9A: 'k', // ක
    0x0D9B: 'kh', // ඛ
    0x0D9C: 'g', // ග
    0x0D9D: 'gh', // ඝ
    0x0D9E: 'ng', // ඞ
    0x0D9F: 'ng', // ඟ
    0x0DA0: 'ch', // ච
    0x0DA1: 'chh', // ඡ
    0x0DA2: 'j', // ජ
    0x0DA3: 'jh', // ඣ
    0x0DA4: 'ny', // ඤ
    0x0DA5: 'jny', // ඥ
    0x0DA6: 'nj', // ඦ
    0x0DA7: 't', // ට
    0x0DA8: 'th', // ඨ
    0x0DA9: 'd', // ඩ
    0x0DAA: 'dh', // ඪ
    0x0DAB: 'n', // ණ
    0x0DAC: 'nd', // ඬ
    0x0DAD: 'th', // ත
    0x0DAE: 'th', // ථ
    0x0DAF: 'd', // ද
    0x0DB0: 'dh', // ධ
    0x0DB1: 'n', // න
    0x0DB3: 'nd', // ඳ
    0x0DB4: 'p', // ප
    0x0DB5: 'ph', // ඵ
    0x0DB6: 'b', // බ
    0x0DB7: 'bh', // භ
    0x0DB8: 'm', // ම
    0x0DB9: 'mb', // ඹ
    0x0DBA: 'y', // ය
    0x0DBB: 'r', // ර
    0x0DBD: 'l', // ල
    0x0DC0: 'w', // ව
    0x0DC1: 'sh', // ශ
    0x0DC2: 'sh', // ෂ
    0x0DC3: 's', // ස
    0x0DC4: 'h', // හ
    0x0DC5: 'l', // ළ
    0x0DC6: 'f', // ෆ
  };

  static const Map<int, String> _sinhalaVowelSigns = {
    0x0DCA: '', // ් (hal kirima / virama — suppresses inherent 'a')
    0x0DCF: 'aa', // ා
    0x0DD0: 'ae', // ැ
    0x0DD1: 'aae', // ෑ
    0x0DD2: 'i', // ි
    0x0DD3: 'ii', // ී
    0x0DD4: 'u', // ු
    0x0DD6: 'uu', // ූ
    0x0DD8: 'ru', // ෘ
    0x0DD9: 'e', // ෙ
    0x0DDA: 'ee', // ේ
    0x0DDB: 'ai', // ෛ
    0x0DDC: 'o', // ො
    0x0DDD: 'oo', // ෝ
    0x0DDE: 'au', // ෞ
    0x0DDF: 'l', // ෟ
  };

  static int _transliterateSinhalaAt(List<int> runes, int idx, StringBuffer sb) {
    final cp = runes[idx];

    if (cp == 0x0D82) {
      sb.write('ng'); // ං anusvara
      return 1;
    }
    if (cp == 0x0D83) {
      sb.write('h'); // ඃ visarga
      return 1;
    }
    if (_sinhalaVowels.containsKey(cp)) {
      sb.write(_sinhalaVowels[cp]);
      return 1;
    }

    final consonant = _sinhalaConsonants[cp];
    if (consonant != null) {
      sb.write(consonant);
      int consumed = 1;

      // Handle ZWJ yansaya (්‍ය) / rakaransaya (්‍ර) conjuncts.
      if (idx + 3 < runes.length &&
          runes[idx + 1] == 0x0DCA &&
          runes[idx + 2] == 0x200D &&
          (runes[idx + 3] == 0x0DBA || runes[idx + 3] == 0x0DBB)) {
        sb.write(runes[idx + 3] == 0x0DBA ? 'y' : 'r');
        consumed = 4;
      }

      if (idx + consumed < runes.length &&
          _sinhalaVowelSigns.containsKey(runes[idx + consumed])) {
        sb.write(_sinhalaVowelSigns[runes[idx + consumed]]);
        consumed++;
      } else {
        // Inherent 'a' vowel when no hal kirima or vowel sign follows.
        sb.write('a');
      }
      return consumed;
    }

    // Standalone vowel sign fallback
    if (_sinhalaVowelSigns.containsKey(cp)) {
      sb.write(_sinhalaVowelSigns[cp]);
      return 1;
    }

    return 1;
  }

  // ── DEVANAGARI (HINDI) TRANSLITERATION ────────────────────────────────────

  static const Map<int, String> _devanagariVowels = {
    0x0905: 'a', 0x0906: 'aa', 0x0907: 'i', 0x0908: 'ee',
    0x0909: 'u', 0x090A: 'oo', 0x090F: 'e', 0x0910: 'ai',
    0x0913: 'o', 0x0914: 'au',
  };

  static const Map<int, String> _devanagariConsonants = {
    0x0915: 'k', 0x0916: 'kh', 0x0917: 'g', 0x0918: 'gh',
    0x091A: 'ch', 0x091B: 'chh', 0x091C: 'j', 0x091D: 'jh',
    0x091F: 't', 0x0920: 'th', 0x0921: 'd', 0x0922: 'dh', 0x0923: 'n',
    0x0924: 't', 0x0925: 'th', 0x0926: 'd', 0x0927: 'dh', 0x0928: 'n',
    0x092A: 'p', 0x092B: 'ph', 0x092C: 'b', 0x092D: 'bh', 0x092E: 'm',
    0x092F: 'y', 0x0930: 'r', 0x0932: 'l', 0x0935: 'v',
    0x0936: 'sh', 0x0937: 'sh', 0x0938: 's', 0x0939: 'h',
  };

  static const Map<int, String> _devanagariSigns = {
    0x094D: '', // virama
    0x093E: 'aa', 0x093F: 'i', 0x0940: 'ee', 0x0941: 'u', 0x0942: 'oo',
    0x0947: 'e', 0x0948: 'ai', 0x094B: 'o', 0x094C: 'au',
  };

  static int _transliterateDevanagariAt(
    List<int> runes,
    int idx,
    StringBuffer sb,
  ) {
    final cp = runes[idx];
    if (cp == 0x0902 || cp == 0x0901) {
      sb.write('n');
      return 1;
    }
    if (_devanagariVowels.containsKey(cp)) {
      sb.write(_devanagariVowels[cp]);
      return 1;
    }
    final c = _devanagariConsonants[cp];
    if (c != null) {
      sb.write(c);
      if (idx + 1 < runes.length &&
          _devanagariSigns.containsKey(runes[idx + 1])) {
        sb.write(_devanagariSigns[runes[idx + 1]]);
        return 2;
      }
      sb.write('a');
      return 1;
    }
    return 1;
  }

  // ── KOREAN HANGUL DECOMPOSITION ───────────────────────────────────────────

  static const List<String> _hangulLead = [
    'g', 'kk', 'n', 'd', 'tt', 'r', 'm', 'b', 'pp', 's', 'ss', '', 'j', 'jj',
    'ch', 'k', 't', 'p', 'h',
  ];
  static const List<String> _hangulVowel = [
    'a', 'ae', 'ya', 'yae', 'eo', 'e', 'yeo', 'ye', 'o', 'wa', 'wae', 'oe',
    'yo', 'u', 'wo', 'we', 'wi', 'yu', 'eu', 'ui', 'i',
  ];
  static const List<String> _hangulTail = [
    '', 'k', 'k', 'k', 'n', 'n', 'n', 't', 'l', 'l', 'l', 'l', 'l', 'l', 'l',
    'l', 'm', 'p', 'p', 't', 't', 'ng', 't', 't', 'k', 't', 'p', 't',
  ];

  static String _transliterateHangulSyllable(int cp) {
    final sIndex = cp - 0xAC00;
    final lead = sIndex ~/ 588;
    final vowel = (sIndex % 588) ~/ 28;
    final tail = sIndex % 28;
    return '${_hangulLead[lead]}${_hangulVowel[vowel]}${_hangulTail[tail]}';
  }

  // ── JAPANESE KANA ─────────────────────────────────────────────────────────

  static const Map<String, String> _kanaMap = {
    'あ': 'a', 'い': 'i', 'う': 'u', 'え': 'e', 'お': 'o',
    'か': 'ka', 'き': 'ki', 'く': 'ku', 'け': 'ke', 'こ': 'ko',
    'さ': 'sa', 'し': 'shi', 'す': 'su', 'せ': 'se', 'そ': 'so',
    'た': 'ta', 'ち': 'chi', 'つ': 'tsu', 'て': 'te', 'と': 'to',
    'な': 'na', 'に': 'ni', 'ぬ': 'nu', 'ね': 'ne', 'の': 'no',
    'は': 'ha', 'ひ': 'hi', 'ふ': 'fu', 'へ': 'he', 'ほ': 'ho',
    'ま': 'ma', 'み': 'mi', 'む': 'mu', 'め': 'me', 'も': 'mo',
    'や': 'ya', 'ゆ': 'yu', 'よ': 'yo',
    'ら': 'ra', 'り': 'ri', 'る': 'ru', 'れ': 're', 'ろ': 'ro',
    'わ': 'wa', 'を': 'o', 'ん': 'n',
    'ア': 'a', 'イ': 'i', 'ウ': 'u', 'エ': 'e', 'オ': 'o',
    'カ': 'ka', 'キ': 'ki', 'ク': 'ku', 'ケ': 'ke', 'コ': 'ko',
    'サ': 'sa', 'シ': 'shi', 'ス': 'su', 'セ': 'se', 'ソ': 'so',
    'タ': 'ta', 'チ': 'chi', 'ツ': 'tsu', 'テ': 'te', 'ト': 'to',
    'ナ': 'na', 'ニ': 'ni', 'ヌ': 'nu', 'ネ': 'ne', 'ノ': 'no',
    'ハ': 'ha', 'ヒ': 'hi', 'フ': 'fu', 'ヘ': 'he', 'ホ': 'ho',
    'マ': 'ma', 'ミ': 'mi', 'ム': 'mu', 'メ': 'me', 'モ': 'mo',
    'ヤ': 'ya', 'ユ': 'yu', 'ヨ': 'yo',
    'ラ': 'ra', 'リ': 'ri', 'ル': 'ru', 'レ': 're', 'ロ': 'ro',
    'ワ': 'wa', 'ヲ': 'o', 'ン': 'n',
  };
}
