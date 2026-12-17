import 'package:drift/drift.dart';

/// 1. ARTISTS table (normalized multi-artist entity).
class Artists extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get thumbnailUrl => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// 2. ALBUMS table.
class Albums extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get artistId => text().nullable().references(Artists, #id)();
  TextColumn get thumbnailUrl => text().nullable()();
  IntColumn get year => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// 3. TRACKS table.
/// Uses unified string `id` (`<youtubeVideoId>` for `source='youtube'`,
/// `local:<hash>` for `source='local'`), nullable `videoId`, and no duplicated
/// `isLocal`/`localPath` columns.
class Tracks extends Table {
  TextColumn get id => text()();
  TextColumn get source => text().withDefault(const Constant('youtube'))();
  TextColumn get videoId => text().nullable()();
  TextColumn get title => text()();
  TextColumn get artistDisplay => text()();
  TextColumn get albumId => text().nullable().references(Albums, #id)();
  IntColumn get durationMs => integer().withDefault(const Constant(0))();
  TextColumn get thumbnailUrl => text().nullable()();
  IntColumn get bestPartMs => integer().nullable()();
  BoolColumn get isLiked => boolean().withDefault(const Constant(false))();
  DateTimeColumn get likedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// 4. TRACK_ARTISTS join table (multi-artist support with ordering).
class TrackArtists extends Table {
  TextColumn get trackId =>
      text().references(Tracks, #id, onDelete: KeyAction.cascade)();
  TextColumn get artistId =>
      text().references(Artists, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {trackId, artistId};
}

/// 5. LOCAL_FILES table (scanned device MP3/M4A/FLAC files).
class LocalFiles extends Table {
  TextColumn get trackId =>
      text().references(Tracks, #id, onDelete: KeyAction.cascade)();
  TextColumn get localPath => text()();
  IntColumn get fileSizeBytes => integer().withDefault(const Constant(0))();
  DateTimeColumn get modifiedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {trackId};
}

/// 6. PLAYLISTS table.
class Playlists extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get coverUrl => text().nullable()();
  TextColumn get sourceUrl => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

/// 7. PLAYLIST_TRACKS table with surrogate `id PK` so the same track can appear
/// in a playlist more than once.
class PlaylistTracks extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get playlistId =>
      integer().references(Playlists, #id, onDelete: KeyAction.cascade)();
  TextColumn get trackId =>
      text().references(Tracks, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer().withDefault(const Constant(0))();
  DateTimeColumn get addedAt => dateTime().withDefault(currentDateAndTime)();
}

/// 8. LISTENING_HISTORY table (drives Recently Played, Ranks, and Daily Mix).
class ListeningHistory extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get trackId =>
      text().references(Tracks, #id, onDelete: KeyAction.cascade)();
  IntColumn get listenDurationMs => integer().withDefault(const Constant(0))();
  DateTimeColumn get playedAt => dateTime().withDefault(currentDateAndTime)();
}

/// 9. DOWNLOADS table (stores offline audio + offline `artworkPath`).
class Downloads extends Table {
  TextColumn get trackId =>
      text().references(Tracks, #id, onDelete: KeyAction.cascade)();
  TextColumn get filePath => text()();
  TextColumn get artworkPath => text().nullable()();
  IntColumn get fileSizeBytes => integer().withDefault(const Constant(0))();
  TextColumn get quality => text().withDefault(const Constant('high'))();
  TextColumn get status => text().withDefault(const Constant('queued'))();
  RealColumn get progress => real().withDefault(const Constant(0.0))();
  DateTimeColumn get downloadedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {trackId};
}

/// 10. LYRICS_CACHE table (retains synced lyrics offline for downloaded tracks).
class LyricsCache extends Table {
  TextColumn get trackId =>
      text().references(Tracks, #id, onDelete: KeyAction.cascade)();
  TextColumn get syncedContent => text().nullable()();
  TextColumn get formatType => text().withDefault(const Constant('lrc'))();
  TextColumn get plainLyrics => text().nullable()();
  TextColumn get source => text()();
  DateTimeColumn get cachedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {trackId};
}

/// 11. QUEUE_STATE table (singleton row `id = 1` for session restore on launch).
class QueueStateTable extends Table {
  @override
  String get tableName => 'queue_state';

  IntColumn get id => integer()();
  TextColumn get queueTrackIdsJson => text().withDefault(const Constant('[]'))();
  IntColumn get currentIndex => integer().withDefault(const Constant(0))();
  IntColumn get positionMs => integer().withDefault(const Constant(0))();
  BoolColumn get shuffleEnabled =>
      boolean().withDefault(const Constant(false))();
  TextColumn get repeatMode => text().withDefault(const Constant('off'))();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

/// 12. SEARCH_HISTORY table.
class SearchHistory extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get query => text()();
  DateTimeColumn get searchedAt => dateTime().withDefault(currentDateAndTime)();
}
