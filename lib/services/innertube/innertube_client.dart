import 'package:dio/dio.dart';

import '../../core/models/music_models.dart';
import 'innertube_parsers.dart';

/// Direct client-side YouTube Music InnerTube API client (`$0`, no API keys,
/// real-time sync with newly released songs).
class InnerTubeClient {
  InnerTubeClient({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 15),
              ),
            );

  final Dio _dio;
  String? _visitorData;

  static const String _musicBase = 'https://music.youtube.com/youtubei/v1';
  static const String _webBase = 'https://www.youtube.com/youtubei/v1';
  static const String _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/133.0.0.0 Safari/537.36';

  Future<String?> _ensureVisitorData() async {
    if (_visitorData != null) return _visitorData;
    try {
      final resp = await _dio.post<Map<String, dynamic>>(
        '$_musicBase/visitor_id',
        queryParameters: {'prettyPrint': 'false'},
        options: Options(headers: _musicHeaders()),
        data: {'context': _webRemixContext()},
      );
      _visitorData =
          (resp.data?['responseContext'] as Map<String, dynamic>?)?['visitorData']
              as String?;
    } catch (_) {
      // Optional; continue cleanly if visitor_id fetch fails.
    }
    return _visitorData;
  }

  Map<String, String> _musicHeaders() => {
        'Content-Type': 'application/json',
        'User-Agent': _userAgent,
        'Origin': 'https://music.youtube.com',
        'Referer': 'https://music.youtube.com/',
        'X-YouTube-Client-Name': '67',
        'X-YouTube-Client-Version': '1.20250301.01.00',
        'X-Goog-Visitor-Id': ?_visitorData,
      };

  Map<String, dynamic> _webRemixContext() => {
        'client': {
          'clientName': 'WEB_REMIX',
          'clientVersion': '1.20250301.01.00',
          'hl': 'en',
          'gl': 'US',
          'visitorData': ?_visitorData,
        },
      };

  Future<Map<String, dynamic>> _postMusic(
    String endpoint,
    Map<String, dynamic> payload,
  ) async {
    await _ensureVisitorData();
    final resp = await _dio.post<Map<String, dynamic>>(
      '$_musicBase/$endpoint',
      queryParameters: {'prettyPrint': 'false'},
      options: Options(headers: _musicHeaders()),
      data: {
        'context': _webRemixContext(),
        ...payload,
      },
    );
    return resp.data ?? const {};
  }

  /// Fetches live YouTube Music Home feed shelves (`FEmusic_home`), supporting
  /// infinite scroll pagination via [continuation].
  Future<HomeFeedPage> getHomeFeedPage({String? continuation}) async {
    final payload = continuation != null && continuation.isNotEmpty
        ? <String, dynamic>{'continuation': continuation}
        : <String, dynamic>{'browseId': 'FEmusic_home'};
    final json = await _postMusic('browse', payload);
    return HomeFeedPage(
      shelves: InnerTubeParsers.parseHomeShelves(json),
      continuation: InnerTubeParsers.parseContinuationToken(json),
    );
  }

  /// Fetches the first page of live YouTube Music Home feed shelves.
  Future<List<HomeShelf>> getHomeFeed() async {
    final page = await getHomeFeedPage();
    return page.shelves;
  }

  /// Fetches live YouTube Music Explore shelves (`FEmusic_explore`).
  Future<List<HomeShelf>> getExploreFeed() async {
    final json = await _postMusic('browse', {'browseId': 'FEmusic_explore'});
    return InnerTubeParsers.parseHomeShelves(json);
  }

  /// Supplements anonymous `FEmusic_home` with signature YouTube Music Home
  /// shelves (`Quick picks`, `Trending songs for you`, `Forgotten favourites`,
  /// `Long listens`, `From the community`, `Covers and remixes`, `This year in music`).
  Future<List<HomeShelf>> getSupplementalHomeShelves({
    required Set<String> existingTitles,
    List<MusicTrack> recentTracks = const [],
  }) async {
    final out = <HomeShelf>[];
    final lower = existingTitles.map((e) => e.toLowerCase()).toList();
    bool missing(String kw) => !lower.any((t) => t.contains(kw));

    List<HomeShelfItem> tracksToItems(List<MusicTrack> list) => list
        .map(
          (t) => HomeShelfItem(
            title: t.title,
            subtitle: t.artistDisplay,
            thumbnailUrl: t.thumbnailUrl,
            track: t,
          ),
        )
        .toList();

    List<HomeShelfItem> playlistsToItems(List<MusicPlaylistRef> list) => list
        .map(
          (p) => HomeShelfItem(
            title: p.title,
            subtitle: p.subtitle.isNotEmpty ? p.subtitle : 'Playlist',
            thumbnailUrl: p.thumbnailUrl,
            playlist: p,
          ),
        )
        .toList();

    try {
      final explore = await getExploreFeed();
      final exploreTracks = explore
          .expand((s) => s.items.where((i) => i.isPlayableTrack))
          .toList();

      if (missing('quick picks') && exploreTracks.isNotEmpty) {
        out.add(
          HomeShelf(
            title: 'Quick picks',
            strapline: 'START RADIO FROM A SONG',
            items: exploreTracks.take(16).toList(),
          ),
        );
      }

      if (missing('trending')) {
        final res = await search('top trending songs 2026', filter: SearchFilter.songs);
        final items = res.songs.isNotEmpty
            ? tracksToItems(res.songs.take(12).toList())
            : exploreTracks.skip(4).take(12).toList();
        if (items.isNotEmpty) {
          out.add(
            HomeShelf(
              title: 'Trending songs for you',
              strapline: 'CHARTS & RISING',
              items: items,
            ),
          );
        }
      }

      if (missing('forgotten')) {
        final items = recentTracks.length >= 6
            ? tracksToItems(recentTracks.skip(4).take(10).toList())
            : tracksToItems(
                (await search('greatest throwback hits classics', filter: SearchFilter.songs))
                    .songs
                    .take(12)
                    .toList(),
              );
        if (items.isNotEmpty) {
          out.add(
            HomeShelf(
              title: 'Forgotten favourites',
              strapline: 'THROWBACKS & CLASSICS',
              items: items,
            ),
          );
        }
      }

      if (missing('long listens')) {
        final res = await search('full album mix dj set', filter: SearchFilter.playlists);
        if (res.playlists.isNotEmpty) {
          out.add(
            HomeShelf(
              title: 'Long listens',
              strapline: 'SESSIONS & MIXES',
              items: playlistsToItems(res.playlists.take(10).toList()),
            ),
          );
        }
      }

      if (missing('community')) {
        final res = await search('best community playlist hits', filter: SearchFilter.playlists);
        if (res.playlists.isNotEmpty) {
          out.add(
            HomeShelf(
              title: 'From the community',
              strapline: 'CURATED PLAYLISTS',
              items: playlistsToItems(res.playlists.take(10).toList()),
            ),
          );
        }
      }

      if (missing('covers') && missing('remix')) {
        final res = await search('acoustic covers and remixes', filter: SearchFilter.songs);
        if (res.songs.isNotEmpty) {
          out.add(
            HomeShelf(
              title: 'Covers and remixes',
              strapline: 'FRESH TAKES',
              items: tracksToItems(res.songs.take(12).toList()),
            ),
          );
        }
      }

      if (missing('this year')) {
        final res = await search('best hits of the year playlist', filter: SearchFilter.playlists);
        if (res.playlists.isNotEmpty) {
          out.add(
            HomeShelf(
              title: 'This year in music',
              strapline: 'YEAR IN REVIEW',
              items: playlistsToItems(res.playlists.take(10).toList()),
            ),
          );
        }
      }
    } catch (_) {}
    return out;
  }

  /// Fetches Moods & Moments and Genres category grids (`FEmusic_moods_and_genres`).
  Future<ExploreMoodsGenresData> getExploreMoodsAndGenres() async {
    final json =
        await _postMusic('browse', {'browseId': 'FEmusic_moods_and_genres'});
    return InnerTubeParsers.parseMoodsAndGenres(json);
  }

  /// Fetches shelves for any browse page (e.g. New Releases, Charts, or a Mood/Genre).
  Future<List<HomeShelf>> getBrowseShelves(
    String browseId, {
    String? params,
  }) async {
    final json = await _postMusic('browse', {
      'browseId': browseId,
      'params': ?params,
    });
    return InnerTubeParsers.parseHomeShelves(json);
  }

  /// Fetches instant live search suggestions for [query].
  Future<List<String>> getSearchSuggestions(String query) async {
    if (query.trim().isEmpty) return const [];
    final json = await _postMusic(
      'music/get_search_suggestions',
      {'input': query.trim()},
    );
    return InnerTubeParsers.parseSearchSuggestions(json);
  }

  /// Searches YouTube Music with an optional category [filter].
  /// When [filter] is [SearchFilter.all], fans out in parallel across Songs,
  /// Artists, Albums, and Playlists so `All` ALWAYS includes rich results from
  /// every category (never fewer songs than the Songs tab!).
  Future<SearchResults> search(
    String query, {
    SearchFilter filter = SearchFilter.all,
  }) async {
    final q = query.trim();
    if (q.isEmpty) return const SearchResults();
    if (filter != SearchFilter.all) {
      return _searchSingle(q, filter);
    }
    final results = await Future.wait([
      _searchSingle(q, SearchFilter.all).catchError((_) => const SearchResults()),
      _searchSingle(q, SearchFilter.artists).catchError((_) => const SearchResults()),
      _searchSingle(q, SearchFilter.songs).catchError((_) => const SearchResults()),
      _searchSingle(q, SearchFilter.albums).catchError((_) => const SearchResults()),
      _searchSingle(q, SearchFilter.playlists).catchError((_) => const SearchResults()),
    ]);
    final seenSongs = <String>{};
    final seenArtists = <String>{};
    final seenAlbums = <String>{};
    final seenPlaylists = <String>{};

    final songs = [
      ...results[0].songs,
      ...results[2].songs,
    ].where((t) => seenSongs.add(t.id)).take(18).toList();
    final artists = [
      ...results[0].artists,
      ...results[1].artists,
    ].where((a) => seenArtists.add(a.id)).take(8).toList();
    final albums = [
      ...results[0].albums,
      ...results[3].albums,
    ].where((a) => seenAlbums.add(a.id)).take(10).toList();
    final playlists = [
      ...results[0].playlists,
      ...results[4].playlists,
    ].where((p) => seenPlaylists.add(p.id)).take(10).toList();

    return SearchResults(
      songs: songs,
      artists: artists,
      albums: albums,
      playlists: playlists,
    );
  }

  Future<SearchResults> _searchSingle(String q, SearchFilter filter) async {
    final json = await _postMusic('search', {
      'query': q,
      'params': ?filter.innertubeParam,
    });
    return InnerTubeParsers.parseSearchResults(json);
  }

  /// Fetches an Album page and its tracklist.
  Future<AlbumDetail?> getAlbum(String browseId) async {
    final json = await _postMusic('browse', {'browseId': browseId});
    return InnerTubeParsers.parseAlbumDetail(browseId, json);
  }

  /// Fetches a YouTube Music Playlist (`VLRDCLAK...`, `VLPL...`, or `PL...`)
  /// and returns its header + tracklist.
  Future<AlbumDetail?> getPlaylist(String playlistId) async {
    final browseId =
        playlistId.startsWith('VL') ? playlistId : 'VL$playlistId';
    final json = await _postMusic('browse', {'browseId': browseId});
    return InnerTubeParsers.parseAlbumDetail(browseId, json);
  }

  /// Fetches a full YouTube Music Artist page (Top Songs, Albums & Singles,
  /// Featured Playlists, Fans Might Also Like, Subscribers & About).
  Future<ArtistDetail?> getArtist(String browseId) async {
    final json = await _postMusic('browse', {'browseId': browseId});
    final parsed = InnerTubeParsers.parseArtistDetail(browseId, json);
    if (parsed == null) return null;

    // Enrich sparse artist pages (common on YT Music) in parallel with search
    // so Desktop Artist UI always has rich Songs, Albums, Playlists & Related Artists.
    if (parsed.name.isNotEmpty &&
        (parsed.topSongs.length < 10 ||
            parsed.albums.isEmpty ||
            parsed.playlists.isEmpty)) {
      try {
        final extras = await Future.wait([
          if (parsed.topSongs.length < 10)
            _searchSingle(parsed.name, SearchFilter.songs)
                .catchError((_) => const SearchResults())
          else
            Future.value(const SearchResults()),
          if (parsed.albums.isEmpty)
            _searchSingle(parsed.name, SearchFilter.albums)
                .catchError((_) => const SearchResults())
          else
            Future.value(const SearchResults()),
          if (parsed.playlists.isEmpty)
            _searchSingle(parsed.name, SearchFilter.playlists)
                .catchError((_) => const SearchResults())
          else
            Future.value(const SearchResults()),
        ]);
        final seenSongs = <String>{};
        final mergedSongs = [
          ...parsed.topSongs,
          ...extras[0].songs,
        ].where((t) => seenSongs.add(t.id)).take(20).toList();

        final seenAlb = <String>{};
        final mergedAlbums = [
          ...parsed.albums,
          ...extras[1].albums,
        ].where((a) => seenAlb.add(a.id)).take(14).toList();

        final seenPl = <String>{};
        final mergedPlaylists = [
          ...parsed.playlists,
          ...extras[2].playlists,
        ].where((p) => seenPl.add(p.id)).take(12).toList();

        return ArtistDetail(
          id: parsed.id,
          name: parsed.name,
          description: parsed.description,
          subscribers: parsed.subscribers,
          thumbnailUrl: parsed.thumbnailUrl,
          topSongs: mergedSongs,
          albums: mergedAlbums,
          playlists: mergedPlaylists,
          relatedArtists: parsed.relatedArtists,
        );
      } catch (_) {}
    }
    return parsed;
  }

  /// Fetches Up Next / Autoplay Radio tracks seeded by [videoId].
  Future<List<MusicTrack>> getNextRadio(String videoId) async {
    final json = await _postMusic('next', {
      'videoId': videoId,
      'playlistId': 'RDAMVM$videoId',
      'isAudioOnly': true,
    });
    return InnerTubeParsers.parseNextRadio(json);
  }

  /// Fetches YouTube's `mostReplayed` heatmap peak timestamp (ms) via `WEB`
  /// `/next`. Returns `null` when missing or outside valid bounds (`<= 5s` or
  /// `>= duration - 5s`).
  Future<int?> getMostReplayedPeakMs(
    String videoId, {
    int? durationMs,
  }) async {
    try {
      await _ensureVisitorData();
      final resp = await _dio.post<Map<String, dynamic>>(
        '$_webBase/next',
        queryParameters: {'prettyPrint': 'false'},
        options: Options(
          headers: {
            'Content-Type': 'application/json',
            'User-Agent': _userAgent,
            'Origin': 'https://www.youtube.com',
          },
        ),
        data: {
          'videoId': videoId,
          'context': {
            'client': {
              'clientName': 'WEB',
              'clientVersion': '2.20250301.00.00',
              'hl': 'en',
              'gl': 'US',
              'visitorData': ?_visitorData,
            },
          },
        },
      );
      if (resp.data == null) return null;
      return InnerTubeParsers.parseMostReplayedPeakMs(
        resp.data!,
        durationMs: durationMs,
      );
    } catch (_) {
      return null;
    }
  }

  /// Finds the matching Official Music Video (OMV) ID for Best Part fallback
  /// Step 2 when an ATV song track lacks heatmap data.
  Future<String?> findOfficialMusicVideoId(String title, String artist) async {
    try {
      final results = await search(
        '$title $artist official video',
        filter: SearchFilter.videos,
      );
      return results.songs.isNotEmpty ? results.songs.first.effectiveVideoId : null;
    } catch (_) {
      return null;
    }
  }

  void dispose() {
    _dio.close();
  }
}
