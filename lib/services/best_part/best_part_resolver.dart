import '../../core/database/app_database.dart';
import '../../core/models/music_models.dart';
import '../innertube/innertube_client.dart';
import '../lyrics/lrc_parser.dart';
import '../lyrics/lyrics_models.dart';

typedef HeatmapFetcher = Future<int?> Function(String videoId, {int? durationMs});
typedef OmvIdFinder = Future<String?> Function(String title, String artist);

/// Resolves the **✨ Best part** timestamp using the 4-step fallback chain:
/// 1. `mostReplayed` heatmap from the track itself
/// 2. `mostReplayed` heatmap from the matching Official Music Video (OMV)
/// 3. Most-repeated lyric line (chorus) from synced lyrics
/// 4. Return `null` -> UI hides the Best Part button cleanly (never jumps to 0:00)
class BestPartResolver {
  BestPartResolver({
    InnerTubeClient? innerTube,
    this.database,
    HeatmapFetcher? heatmapFetcher,
    OmvIdFinder? omvIdFinder,
  })  : _fetchHeatmap = heatmapFetcher ??
            ((id, {durationMs}) async =>
                innerTube?.getMostReplayedPeakMs(id, durationMs: durationMs)),
        _findOmvId = omvIdFinder ??
            ((title, artist) async =>
                innerTube?.findOfficialMusicVideoId(title, artist));

  final AppDatabase? database;
  final HeatmapFetcher _fetchHeatmap;
  final OmvIdFinder _findOmvId;

  /// Validates that [ms] is strictly after the first 5 s and before the last 5 s.
  static int? validateTimestamp(int? ms, {int? durationMs}) {
    if (ms == null || ms <= 5000) return null;
    if (durationMs != null && durationMs > 10000 && ms >= durationMs - 5000) {
      return null;
    }
    return ms;
  }

  Future<int?> resolve(
    MusicTrack track, {
    LyricsResult? lyrics,
  }) async {
    final dur = track.durationMs > 0 ? track.durationMs : null;

    // 0. Check cached DB value first.
    if (track.bestPartMs != null) {
      final valid = validateTimestamp(track.bestPartMs, durationMs: dur);
      if (valid != null) return valid;
    }
    if (database != null) {
      try {
        final dbTrack = await database!.getTrackById(track.id);
        final cached = validateTimestamp(dbTrack?.bestPartMs, durationMs: dur);
        if (cached != null) return cached;
      } catch (_) {}
    }

    int? resolved;
    final videoId = track.effectiveVideoId;

    // Step 1: Heatmap from the track itself.
    if (videoId != null) {
      resolved = validateTimestamp(
        await _fetchHeatmap(videoId, durationMs: dur),
        durationMs: dur,
      );
    }

    // Step 2: Heatmap from matching Official Music Video (OMV).
    if (resolved == null && videoId != null && track.title.isNotEmpty) {
      final omvId = await _findOmvId(track.title, track.artistDisplay);
      if (omvId != null && omvId != videoId) {
        resolved = validateTimestamp(
          await _fetchHeatmap(omvId, durationMs: dur),
          durationMs: dur,
        );
      }
    }

    // Step 3: Most-repeated chorus line from synced lyrics.
    if (resolved == null && lyrics != null && lyrics.isSynced) {
      resolved = validateTimestamp(
        LrcParser.findChorusStartMs(lyrics.lines, durationMs: dur),
        durationMs: dur,
      );
    }

    // Cache result in Drift SQLite (null means not available).
    if (database != null) {
      try {
        await database!.setTrackBestPartMs(track.id, resolved);
      } catch (_) {}
    }

    // Step 4: null -> UI hides the Best Part button.
    return resolved;
  }
}
