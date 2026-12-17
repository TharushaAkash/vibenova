import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/lyrics/lyrics_models.dart';
import '../../services/stream/stream_source.dart';

/// Seven curated OLED accent swatches matching the reference design (`ss/`).
enum VibeAccentColor {
  sunsetOrange('Sunset Orange', Color(0xFFF26E35)),
  coralPink('Coral Pink', Color(0xFFFF4E78)),
  lavender('Lavender', Color(0xFFB084FF)),
  skyBlue('Sky Blue', Color(0xFF4EA8FF)),
  teal('Teal', Color(0xFF2ED8C3)),
  lime('Lime', Color(0xFF8CD943)),
  amberGold('Amber Gold', Color(0xFFF7B93E));

  const VibeAccentColor(this.label, this.color);
  final String label;
  final Color color;
}

/// Now Playing artwork presentation style.
enum CoverStyle {
  full('Full'),
  card('Card'),
  vinyl('Vinyl');

  const CoverStyle(this.label);
  final String label;
}

/// Synced lyrics visual presentation style.
enum LyricsVisualStyle {
  blurFocus('Blur focus'),
  glowBar('Glow bar');

  const LyricsVisualStyle(this.label);
  final String label;
}

/// Official Music Video playback policy in Now Playing.
enum MusicVideoMode {
  off('Off'),
  wifiOnly('On Wi-Fi'),
  always('Always');

  const MusicVideoMode(this.label);
  final String label;
}

/// User preference for Lite Mode (Auto detects low-RAM or frame jank).
enum LiteModePreference {
  auto('Auto'),
  on('On'),
  off('Off');

  const LiteModePreference(this.label);
  final String label;
}

/// Pure, unit-testable heuristics for auto-enabling Lite Mode on low-end
/// devices while respecting manual overrides.
class LiteModeDetector {
  /// 4 GiB RAM ceiling below/at which Lite Mode auto-activates on Android.
  static const int lowRamThresholdBytes = 4 * 1024 * 1024 * 1024;

  /// Average frame duration (build + raster) above which blur is auto-disabled.
  static const double jankFrameThresholdMs = 24.0;

  static bool shouldAutoEnable({
    int? totalRamBytes,
    bool isLowRamDevice = false,
    double? avgFrameMs,
  }) {
    if (isLowRamDevice) return true;
    if (totalRamBytes != null &&
        totalRamBytes > 0 &&
        totalRamBytes <= lowRamThresholdBytes) {
      return true;
    }
    if (avgFrameMs != null && avgFrameMs > jankFrameThresholdMs) {
      return true;
    }
    return false;
  }

  static bool resolveEffective({
    required LiteModePreference preference,
    required bool autoDetectedLowEnd,
  }) {
    return switch (preference) {
      LiteModePreference.on => true,
      LiteModePreference.off => false,
      LiteModePreference.auto => autoDetectedLowEnd,
    };
  }
}

class AppSettingsState {
  const AppSettingsState({
    this.accent = VibeAccentColor.sunsetOrange,
    this.liteModePref = LiteModePreference.auto,
    this.autoLiteDetected = false,
    this.autoLiteReason,
    this.coverStyle = CoverStyle.full,
    this.coverMovesWithBass = true,
    this.movingCovers = true,
    this.colorsFromCover = true,
    this.musicVideoMode = MusicVideoMode.wifiOnly,
    this.lyricsStyle = LyricsVisualStyle.blurFocus,
    this.wifiQuality = AudioQualityTier.high,
    this.mobileQuality = AudioQualityTier.medium,
    this.lyricsSource = LyricsSourcePreference.auto,
    this.translateLyrics = false,
    this.translateLanguage = LyricsLanguage.sinhala,
    this.pronounceLyrics = false,
    this.pronounceLanguage = LyricsLanguage.sinhala,
    this.romaniseLyrics = false,
    this.followedArtistIds = const {},
    this.shelfInteractionCounts = const {},
    this.autoUpdate = true,
  });

  final VibeAccentColor accent;
  final LiteModePreference liteModePref;
  final bool autoLiteDetected;
  final String? autoLiteReason;
  final CoverStyle coverStyle;
  final bool coverMovesWithBass;
  final bool movingCovers;
  final bool colorsFromCover;
  final MusicVideoMode musicVideoMode;
  final LyricsVisualStyle lyricsStyle;
  final AudioQualityTier wifiQuality;
  final AudioQualityTier mobileQuality;
  final LyricsSourcePreference lyricsSource;
  final bool translateLyrics;
  final LyricsLanguage translateLanguage;
  final bool pronounceLyrics;
  final LyricsLanguage pronounceLanguage;
  final bool romaniseLyrics;
  final Set<String> followedArtistIds;
  final Map<String, int> shelfInteractionCounts;
  final bool autoUpdate;

  bool isFollowingArtist(String browseId) => followedArtistIds.contains(browseId);

  bool get effectiveLiteMode => LiteModeDetector.resolveEffective(
        preference: liteModePref,
        autoDetectedLowEnd: autoLiteDetected,
      );

  AppSettingsState copyWith({
    VibeAccentColor? accent,
    LiteModePreference? liteModePref,
    bool? autoLiteDetected,
    String? autoLiteReason,
    CoverStyle? coverStyle,
    bool? coverMovesWithBass,
    bool? movingCovers,
    bool? colorsFromCover,
    MusicVideoMode? musicVideoMode,
    LyricsVisualStyle? lyricsStyle,
    AudioQualityTier? wifiQuality,
    AudioQualityTier? mobileQuality,
    LyricsSourcePreference? lyricsSource,
    bool? translateLyrics,
    LyricsLanguage? translateLanguage,
    bool? pronounceLyrics,
    LyricsLanguage? pronounceLanguage,
    bool? romaniseLyrics,
    Set<String>? followedArtistIds,
    Map<String, int>? shelfInteractionCounts,
    bool? autoUpdate,
  }) {
    return AppSettingsState(
      accent: accent ?? this.accent,
      liteModePref: liteModePref ?? this.liteModePref,
      autoLiteDetected: autoLiteDetected ?? this.autoLiteDetected,
      autoLiteReason: autoLiteReason ?? this.autoLiteReason,
      coverStyle: coverStyle ?? this.coverStyle,
      coverMovesWithBass: coverMovesWithBass ?? this.coverMovesWithBass,
      movingCovers: movingCovers ?? this.movingCovers,
      colorsFromCover: colorsFromCover ?? this.colorsFromCover,
      musicVideoMode: musicVideoMode ?? this.musicVideoMode,
      lyricsStyle: lyricsStyle ?? this.lyricsStyle,
      wifiQuality: wifiQuality ?? this.wifiQuality,
      mobileQuality: mobileQuality ?? this.mobileQuality,
      lyricsSource: lyricsSource ?? this.lyricsSource,
      translateLyrics: translateLyrics ?? this.translateLyrics,
      translateLanguage: translateLanguage ?? this.translateLanguage,
      pronounceLyrics: pronounceLyrics ?? this.pronounceLyrics,
      pronounceLanguage: pronounceLanguage ?? this.pronounceLanguage,
      romaniseLyrics: romaniseLyrics ?? this.romaniseLyrics,
      followedArtistIds: followedArtistIds ?? this.followedArtistIds,
      shelfInteractionCounts:
          shelfInteractionCounts ?? this.shelfInteractionCounts,
      autoUpdate: autoUpdate ?? this.autoUpdate,
    );
  }
}

/// SharedPreferences provider overridden at startup in `main.dart`.
final sharedPreferencesProvider = Provider<SharedPreferences?>((ref) => null);

class AppSettingsNotifier extends Notifier<AppSettingsState> {
  static const _kAccent = 'settings.accent';
  static const _kLitePref = 'settings.liteModePref';
  static const _kCoverStyle = 'settings.coverStyle';
  static const _kBassCover = 'settings.coverMovesWithBass';
  static const _kMovingCovers = 'settings.movingCovers';
  static const _kColorsFromCover = 'settings.colorsFromCover';
  static const _kMusicVideoMode = 'settings.musicVideoMode';
  static const _kLyricsStyle = 'settings.lyricsStyle';
  static const _kWifiQuality = 'settings.wifiQuality';
  static const _kMobileQuality = 'settings.mobileQuality';
  static const _kLyricsSource = 'settings.lyricsSource';
  static const _kTranslateLyrics = 'settings.translateLyrics';
  static const _kTranslateLang = 'settings.translateLang';
  static const _kPronounceLyrics = 'settings.pronounceLyrics';
  static const _kPronounceLang = 'settings.pronounceLang';
  static const _kRomaniseLyrics = 'settings.romaniseLyrics';
  static const _kFollowedArtists = 'settings.followedArtists';
  static const _kShelfCounts = 'settings.shelfCounts';
  static const _kAutoUpdate = 'settings.autoUpdate';

  @override
  AppSettingsState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    if (prefs == null) return const AppSettingsState();

    return AppSettingsState(
      accent: _enumByName(
        VibeAccentColor.values,
        prefs.getString(_kAccent),
        VibeAccentColor.sunsetOrange,
      ),
      liteModePref: _enumByName(
        LiteModePreference.values,
        prefs.getString(_kLitePref),
        LiteModePreference.auto,
      ),
      coverStyle: _enumByName(
        CoverStyle.values,
        prefs.getString(_kCoverStyle),
        CoverStyle.full,
      ),
      coverMovesWithBass: prefs.getBool(_kBassCover) ?? true,
      movingCovers: prefs.getBool(_kMovingCovers) ?? true,
      colorsFromCover: prefs.getBool(_kColorsFromCover) ?? true,
      musicVideoMode: _enumByName(
        MusicVideoMode.values,
        prefs.getString(_kMusicVideoMode),
        MusicVideoMode.wifiOnly,
      ),
      lyricsStyle: _enumByName(
        LyricsVisualStyle.values,
        prefs.getString(_kLyricsStyle),
        LyricsVisualStyle.blurFocus,
      ),
      wifiQuality: _enumByName(
        AudioQualityTier.values,
        prefs.getString(_kWifiQuality),
        AudioQualityTier.high,
      ),
      mobileQuality: _enumByName(
        AudioQualityTier.values,
        prefs.getString(_kMobileQuality),
        AudioQualityTier.medium,
      ),
      lyricsSource: _enumByName(
        LyricsSourcePreference.values,
        prefs.getString(_kLyricsSource),
        LyricsSourcePreference.auto,
      ),
      translateLyrics: prefs.getBool(_kTranslateLyrics) ?? false,
      translateLanguage: _enumByName(
        LyricsLanguage.values,
        prefs.getString(_kTranslateLang),
        LyricsLanguage.sinhala,
      ),
      pronounceLyrics: prefs.getBool(_kPronounceLyrics) ?? false,
      pronounceLanguage: _enumByName(
        LyricsLanguage.values,
        prefs.getString(_kPronounceLang),
        LyricsLanguage.sinhala,
      ),
      romaniseLyrics: prefs.getBool(_kRomaniseLyrics) ?? false,
      followedArtistIds:
          (prefs.getStringList(_kFollowedArtists) ?? const <String>[]).toSet(),
      shelfInteractionCounts: _decodeCounts(prefs.getString(_kShelfCounts)),
      autoUpdate: prefs.getBool(_kAutoUpdate) ?? true,
    );
  }

  Map<String, int> _decodeCounts(String? raw) {
    if (raw == null || raw.isEmpty) return const {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map.map((k, v) => MapEntry(k, (v as num).toInt()));
    } catch (_) {
      return const {};
    }
  }

  T _enumByName<T extends Enum>(List<T> values, String? name, T fallback) {
    if (name == null) return fallback;
    for (final v in values) {
      if (v.name == name) return v;
    }
    return fallback;
  }

  Future<void> setAccent(VibeAccentColor accent) async {
    state = state.copyWith(accent: accent);
    await ref.read(sharedPreferencesProvider)?.setString(_kAccent, accent.name);
  }

  Future<void> setLiteModePreference(LiteModePreference pref) async {
    state = state.copyWith(liteModePref: pref);
    await ref.read(sharedPreferencesProvider)?.setString(_kLitePref, pref.name);
  }

  void reportAutoLiteDetection({
    required bool isLowEnd,
    String? reason,
  }) {
    if (isLowEnd && !state.autoLiteDetected) {
      state = state.copyWith(
        autoLiteDetected: true,
        autoLiteReason: reason,
      );
    }
  }

  Future<void> setCoverStyle(CoverStyle style) async {
    state = state.copyWith(coverStyle: style);
    await ref
        .read(sharedPreferencesProvider)
        ?.setString(_kCoverStyle, style.name);
  }

  Future<void> setCoverMovesWithBass(bool enabled) async {
    state = state.copyWith(coverMovesWithBass: enabled);
    await ref.read(sharedPreferencesProvider)?.setBool(_kBassCover, enabled);
  }

  Future<void> setMovingCovers(bool enabled) async {
    state = state.copyWith(movingCovers: enabled);
    await ref.read(sharedPreferencesProvider)?.setBool(_kMovingCovers, enabled);
  }

  Future<void> setColorsFromCover(bool enabled) async {
    state = state.copyWith(colorsFromCover: enabled);
    await ref
        .read(sharedPreferencesProvider)
        ?.setBool(_kColorsFromCover, enabled);
  }

  Future<void> setMusicVideoMode(MusicVideoMode mode) async {
    state = state.copyWith(musicVideoMode: mode);
    await ref
        .read(sharedPreferencesProvider)
        ?.setString(_kMusicVideoMode, mode.name);
  }

  Future<void> setLyricsStyle(LyricsVisualStyle style) async {
    state = state.copyWith(lyricsStyle: style);
    await ref
        .read(sharedPreferencesProvider)
        ?.setString(_kLyricsStyle, style.name);
  }

  Future<void> setWifiQuality(AudioQualityTier tier) async {
    state = state.copyWith(wifiQuality: tier);
    await ref
        .read(sharedPreferencesProvider)
        ?.setString(_kWifiQuality, tier.name);
  }

  Future<void> setMobileQuality(AudioQualityTier tier) async {
    state = state.copyWith(mobileQuality: tier);
    await ref
        .read(sharedPreferencesProvider)
        ?.setString(_kMobileQuality, tier.name);
  }

  Future<void> setLyricsSource(LyricsSourcePreference source) async {
    state = state.copyWith(lyricsSource: source);
    await ref
        .read(sharedPreferencesProvider)
        ?.setString(_kLyricsSource, source.name);
  }

  Future<void> setTranslateLyrics(bool enabled) async {
    state = state.copyWith(translateLyrics: enabled);
    await ref
        .read(sharedPreferencesProvider)
        ?.setBool(_kTranslateLyrics, enabled);
  }

  Future<void> setTranslateLanguage(LyricsLanguage lang) async {
    final enabled = lang != LyricsLanguage.off;
    state = state.copyWith(translateLanguage: lang, translateLyrics: enabled);
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs?.setString(_kTranslateLang, lang.name);
    await prefs?.setBool(_kTranslateLyrics, enabled);
  }

  Future<void> setPronounceLyrics(bool enabled) async {
    state = state.copyWith(pronounceLyrics: enabled);
    await ref
        .read(sharedPreferencesProvider)
        ?.setBool(_kPronounceLyrics, enabled);
  }

  Future<void> setPronounceLanguage(LyricsLanguage lang) async {
    final enabled = lang != LyricsLanguage.off;
    state = state.copyWith(pronounceLanguage: lang, pronounceLyrics: enabled);
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs?.setString(_kPronounceLang, lang.name);
    await prefs?.setBool(_kPronounceLyrics, enabled);
  }

  Future<void> toggleFollowArtist(String browseId) async {
    final next = Set<String>.from(state.followedArtistIds);
    if (next.contains(browseId)) {
      next.remove(browseId);
    } else {
      next.add(browseId);
    }
    state = state.copyWith(followedArtistIds: next);
    await ref
        .read(sharedPreferencesProvider)
        ?.setStringList(_kFollowedArtists, next.toList());
  }

  Future<void> recordShelfInteraction(String shelfTitle) async {
    final key = shelfTitle.trim();
    if (key.isEmpty) return;
    final next = Map<String, int>.from(state.shelfInteractionCounts);
    next[key] = (next[key] ?? 0) + 1;
    state = state.copyWith(shelfInteractionCounts: next);
    await ref
        .read(sharedPreferencesProvider)
        ?.setString(_kShelfCounts, jsonEncode(next));
  }

  Future<void> setRomaniseLyrics(bool enabled) async {
    state = state.copyWith(romaniseLyrics: enabled);
    await ref
        .read(sharedPreferencesProvider)
        ?.setBool(_kRomaniseLyrics, enabled);
  }

  Future<void> setAutoUpdate(bool enabled) async {
    state = state.copyWith(autoUpdate: enabled);
    await ref.read(sharedPreferencesProvider)?.setBool(_kAutoUpdate, enabled);
  }
}

final appSettingsProvider =
    NotifierProvider<AppSettingsNotifier, AppSettingsState>(
  AppSettingsNotifier.new,
);
