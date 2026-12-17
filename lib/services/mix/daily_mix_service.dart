import '../../core/database/app_database.dart';
import '../../core/models/music_models.dart';
import '../innertube/innertube_client.dart';

typedef RadioSeedFetcher = Future<List<MusicTrack>> Function(String videoId);

/// A generated Daily Mix card ready to display on Home and play as a queue.
class DailyMixBundle {
  const DailyMixBundle({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.tracks,
    required this.artworkUrls,
    this.isPersonalized = false,
  });

  final String id;
  final String title;
  final String subtitle;
  final List<MusicTrack> tracks;
  final List<String> artworkUrls;
  final bool isPersonalized;
}

/// Implements the Daily Mix algorithm from Section 2.1 of the master plan:
/// 1. Take the user's top 3–5 artists from the last 30 days (Drift SQLite).
/// 2. Seed InnerTube `/next` radio with one top track per artist.
/// 3. Merge and deduplicate tracks.
/// 4. Exclude tracks already played in the last 24 hours.
class DailyMixService {
  DailyMixService({
    this.database,
    InnerTubeClient? innerTube,
    RadioSeedFetcher? radioFetcher,
  }) : _fetchRadio = radioFetcher ??
            ((videoId) async =>
                innerTube != null ? innerTube.getNextRadio(videoId) : const []);

  final AppDatabase? database;
  final RadioSeedFetcher _fetchRadio;

  /// Generates a personalized Daily Mix (or returns empty list if no seeds).
  Future<DailyMixBundle?> buildPersonalizedDailyMix({
    int maxTracks = 30,
    DateTime? now,
  }) async {
    if (database == null) return null;

    final topArtists = await database!.getTopArtistsInWindow(
      days: 30,
      limit: 5,
      now: now,
    );
    final excluded24h = await database!.getRecentlyPlayedTrackIds(
      hours: 24,
      now: now,
    );

    final seedIds = <String>[];
    final artistNames = <String>[];
    for (final a in topArtists) {
      if (a.topTrackId != null && a.topTrackId!.isNotEmpty) {
        seedIds.add(a.topTrackId!);
        artistNames.add(a.artistName);
      }
    }

    // Fallback: if artists table wasn't populated for some tracks, use recent
    // played tracks as seeds.
    if (seedIds.isEmpty) {
      final recent = await database!.getRecentlyPlayed(limit: 5);
      for (final t in recent) {
        final vid = t.videoId ?? (t.source == 'youtube' ? t.id : null);
        if (vid != null && vid.isNotEmpty) {
          seedIds.add(vid);
          if (t.artistDisplay.isNotEmpty &&
              !artistNames.contains(t.artistDisplay)) {
            artistNames.add(t.artistDisplay);
          }
        }
      }
    }

    if (seedIds.isEmpty) return null;

    final merged = <MusicTrack>[];
    final seen = <String>{...excluded24h};

    final radioLists = await Future.wait(
      seedIds.take(5).map((id) => _fetchRadio(id).catchError((_) => <MusicTrack>[])),
    );

    // Interleave tracks across artist seeds so the mix feels balanced.
    int maxLen = 0;
    for (final list in radioLists) {
      if (list.length > maxLen) maxLen = list.length;
    }
    for (int i = 0; i < maxLen && merged.length < maxTracks; i++) {
      for (final list in radioLists) {
        if (i >= list.length) continue;
        final track = list[i];
        if (seen.add(track.id)) {
          merged.add(track);
          if (merged.length >= maxTracks) break;
        }
      }
    }

    if (merged.isEmpty) return null;

    final thumbs = merged
        .map((t) => t.thumbnailUrl)
        .whereType<String>()
        .where((u) => u.isNotEmpty)
        .take(4)
        .toList();

    final subtitle = artistNames.isNotEmpty
        ? '${artistNames.take(3).join(", ")} and more'
        : 'Personalized from your last 30 days';

    return DailyMixBundle(
      id: 'daily_mix_1',
      title: 'Daily Mix 1',
      subtitle: subtitle,
      tracks: merged,
      artworkUrls: thumbs,
      isPersonalized: true,
    );
  }
}
