/// Lightweight artist reference attached to a track or album.
class MusicArtistRef {
  const MusicArtistRef({
    required this.id,
    required this.name,
    this.thumbnailUrl,
  });

  final String id;
  final String name;
  final String? thumbnailUrl;
}

/// Unified track model for both YouTube Music (`source == 'youtube'`) and
/// scanned local audio files (`source == 'local'`, `id == 'local:<hash>'`).
class MusicTrack {
  const MusicTrack({
    required this.id,
    required this.title,
    required this.artistDisplay,
    this.source = 'youtube',
    this.videoId,
    this.artists = const [],
    this.albumId,
    this.albumTitle,
    this.durationMs = 0,
    this.thumbnailUrl,
    this.bestPartMs,
    this.isLiked = false,
  });

  final String id;
  final String source;
  final String? videoId;
  final String title;
  final String artistDisplay;
  final List<MusicArtistRef> artists;
  final String? albumId;
  final String? albumTitle;
  final int durationMs;
  final String? thumbnailUrl;
  final int? bestPartMs;
  final bool isLiked;

  Duration get duration => Duration(milliseconds: durationMs);
  bool get isLocal => source == 'local';

  /// Effective YouTube video ID (`videoId` or `id` for YouTube-sourced tracks).
  String? get effectiveVideoId =>
      isLocal ? null : (videoId ?? (id.isNotEmpty ? id : null));

  MusicTrack copyWith({
    String? title,
    String? artistDisplay,
    List<MusicArtistRef>? artists,
    String? albumId,
    String? albumTitle,
    int? durationMs,
    String? thumbnailUrl,
    int? bestPartMs,
    bool? isLiked,
  }) {
    return MusicTrack(
      id: id,
      source: source,
      videoId: videoId,
      title: title ?? this.title,
      artistDisplay: artistDisplay ?? this.artistDisplay,
      artists: artists ?? this.artists,
      albumId: albumId ?? this.albumId,
      albumTitle: albumTitle ?? this.albumTitle,
      durationMs: durationMs ?? this.durationMs,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      bestPartMs: bestPartMs ?? this.bestPartMs,
      isLiked: isLiked ?? this.isLiked,
    );
  }
}

class MusicAlbumRef {
  const MusicAlbumRef({
    required this.id,
    required this.title,
    required this.artistDisplay,
    this.artistId,
    this.year,
    this.thumbnailUrl,
  });

  final String id;
  final String title;
  final String artistDisplay;
  final String? artistId;
  final int? year;
  final String? thumbnailUrl;
}

class MusicPlaylistRef {
  const MusicPlaylistRef({
    required this.id,
    required this.title,
    this.subtitle = '',
    this.thumbnailUrl,
  });

  final String id;
  final String title;
  final String subtitle;
  final String? thumbnailUrl;
}

/// Polymorphic shelf item returned by YouTube Music Home & Explore carousels.
class HomeShelfItem {
  const HomeShelfItem({
    required this.title,
    required this.subtitle,
    this.thumbnailUrl,
    this.track,
    this.album,
    this.playlist,
    this.artist,
  });

  final String title;
  final String subtitle;
  final String? thumbnailUrl;
  final MusicTrack? track;
  final MusicAlbumRef? album;
  final MusicPlaylistRef? playlist;
  final MusicArtistRef? artist;

  bool get isPlayableTrack => track != null;
}

class HomeShelf {
  const HomeShelf({
    required this.title,
    required this.items,
    this.strapline,
  });

  final String title;
  final List<HomeShelfItem> items;
  final String? strapline;

  /// True when every item in the shelf is a direct playable song/track
  /// (rendered as a compact 4-row horizontal Song Mixes pager like YT Music).
  bool get isTrackListShelf =>
      items.length >= 4 && items.every((i) => i.track != null);
}

class HomeFeedPage {
  const HomeFeedPage({
    required this.shelves,
    this.continuation,
  });

  final List<HomeShelf> shelves;
  final String? continuation;
}

class ExploreCategoryTile {
  const ExploreCategoryTile({
    required this.title,
    required this.browseId,
    this.params,
    this.colorValue,
  });

  final String title;
  final String browseId;
  final String? params;
  final int? colorValue;
}

class ExploreMoodsGenresData {
  const ExploreMoodsGenresData({
    this.moods = const [],
    this.genres = const [],
  });

  final List<ExploreCategoryTile> moods;
  final List<ExploreCategoryTile> genres;
}

enum SearchFilter {
  all('All', null),
  songs('Songs', 'EgWKAQIIAWoKEAkQBRAKEAMQBA%3D%3D'),
  videos('Videos', 'EgWKAQIQAWoKEAkQBRAKEAMQBA%3D%3D'),
  albums('Albums', 'EgWKAQIYAWoKEAkQBRAKEAMQBA%3D%3D'),
  artists('Artists', 'EgWKAQIgAWoKEAkQBRAKEAMQBA%3D%3D'),
  playlists('Playlists', 'EgeKAQQoAEABagoQAxAEEAkQBRAK');

  const SearchFilter(this.label, this.innertubeParam);
  final String label;
  final String? innertubeParam;
}

class SearchResults {
  const SearchResults({
    this.songs = const [],
    this.albums = const [],
    this.artists = const [],
    this.playlists = const [],
  });

  final List<MusicTrack> songs;
  final List<MusicAlbumRef> albums;
  final List<MusicArtistRef> artists;
  final List<MusicPlaylistRef> playlists;

  bool get isEmpty =>
      songs.isEmpty && albums.isEmpty && artists.isEmpty && playlists.isEmpty;
}

class AlbumDetail {
  const AlbumDetail({
    required this.id,
    required this.title,
    required this.artistDisplay,
    this.year,
    this.thumbnailUrl,
    this.tracks = const [],
  });

  final String id;
  final String title;
  final String artistDisplay;
  final int? year;
  final String? thumbnailUrl;
  final List<MusicTrack> tracks;
}

class ArtistDetail {
  const ArtistDetail({
    required this.id,
    required this.name,
    this.description = '',
    this.subscribers = '',
    this.thumbnailUrl,
    this.topSongs = const [],
    this.albums = const [],
    this.playlists = const [],
    this.relatedArtists = const [],
  });

  final String id;
  final String name;
  final String description;
  final String subscribers;
  final String? thumbnailUrl;
  final List<MusicTrack> topSongs;
  final List<MusicAlbumRef> albums;
  final List<MusicPlaylistRef> playlists;
  final List<MusicArtistRef> relatedArtists;
}
