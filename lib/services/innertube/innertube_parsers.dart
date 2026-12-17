import '../../core/models/music_models.dart';

/// Pure, unit-testable JSON parsers for YouTube Music `WEB_REMIX` InnerTube
/// responses and YouTube `mostReplayed` heatmap markers.
class InnerTubeParsers {
  /// Parses `"3:45"` or `"1:02:15"` duration labels into milliseconds.
  static int parseDurationMs(String? text) {
    if (text == null || text.trim().isEmpty) return 0;
    final parts = text.trim().split(':').map(int.tryParse).toList();
    if (parts.any((p) => p == null)) return 0;
    if (parts.length == 2) {
      return (parts[0]! * 60 + parts[1]!) * 1000;
    }
    if (parts.length == 3) {
      return (parts[0]! * 3600 + parts[1]! * 60 + parts[2]!) * 1000;
    }
    return 0;
  }

  /// Extracts the highest-resolution thumbnail URL from a standard InnerTube
  /// thumbnail container (`thumbnails: [{url, width, height}]`).
  static String? extractBestThumbnail(dynamic thumbnailNode) {
    if (thumbnailNode is! Map) return null;
    final list = (thumbnailNode['thumbnails'] as List?) ??
        ((thumbnailNode['musicThumbnailRenderer'] as Map?)?['thumbnail']
            as Map?)?['thumbnails'] as List?;
    if (list == null || list.isEmpty) return null;
    final last = list.last;
    if (last is! Map) return null;
    final raw = last['url'] as String?;
    if (raw == null || raw.isEmpty) return null;
    if (raw.startsWith('//')) return 'https:$raw';
    // Upscale tiny lh3.googleusercontent.com square thumbs cleanly to 544x544.
    return raw.replaceAll(RegExp(r'=w\d+-h\d+'), '=w544-h544');
  }

  /// Extracts concatenated display text from a `runs` array or `simpleText`.
  static String extractText(dynamic node) {
    if (node is! Map) return '';
    final simple = node['simpleText'];
    if (simple is String) return simple;
    final runs = node['runs'];
    if (runs is List) {
      return runs
          .whereType<Map>()
          .map((r) => (r['text'] as String?) ?? '')
          .join();
    }
    return '';
  }

  /// Parses `/music/get_search_suggestions` response into plain query strings.
  static List<String> parseSearchSuggestions(Map<String, dynamic> json) {
    final results = <String>[];
    final contents = json['contents'] as List? ?? const [];
    for (final section in contents.whereType<Map>()) {
      final renderer = section['searchSuggestionsSectionRenderer'] as Map?;
      final items = renderer?['contents'] as List? ?? const [];
      for (final item in items.whereType<Map>()) {
        final suggestion = item['searchSuggestionRenderer'] as Map?;
        if (suggestion != null) {
          final query =
              ((suggestion['navigationEndpoint'] as Map?)?['searchEndpoint']
                  as Map?)?['query'] as String? ??
              extractText(suggestion['suggestion']);
          if (query.trim().isNotEmpty) {
            results.add(query.trim());
          }
        }
      }
    }
    return results;
  }

  /// Parses categorized `/search` responses into [SearchResults].
  static SearchResults parseSearchResults(Map<String, dynamic> json) {
    final songs = <MusicTrack>[];
    final albums = <MusicAlbumRef>[];
    final artists = <MusicArtistRef>[];
    final playlists = <MusicPlaylistRef>[];

    final listRenderers = <Map<String, dynamic>>[];
    _collectByKey(json, 'musicResponsiveListItemRenderer', listRenderers);

    final seenSongIds = <String>{};
    final seenAlbumIds = <String>{};
    final seenArtistIds = <String>{};
    final seenPlaylistIds = <String>{};

    for (final item in listRenderers) {
      final parsed = _parseResponsiveListItem(item);
      if (parsed == null) continue;
      if (parsed.track != null && seenSongIds.add(parsed.track!.id)) {
        songs.add(parsed.track!);
      } else if (parsed.album != null && seenAlbumIds.add(parsed.album!.id)) {
        albums.add(parsed.album!);
      } else if (parsed.artist != null &&
          seenArtistIds.add(parsed.artist!.id)) {
        artists.add(parsed.artist!);
      } else if (parsed.playlist != null &&
          seenPlaylistIds.add(parsed.playlist!.id)) {
        playlists.add(parsed.playlist!);
      }
    }

    return SearchResults(
      songs: songs,
      albums: albums,
      artists: artists,
      playlists: playlists,
    );
  }

  /// Extracts the next continuation token from a `sectionListRenderer` or
  /// `sectionListContinuation` response for infinite scrolling on Home/Explore.
  static String? parseContinuationToken(Map<String, dynamic> json) {
    final continuations = <Map<String, dynamic>>[];
    _collectByKey(json, 'nextContinuationData', continuations);
    for (final c in continuations) {
      final token = c['continuation'] as String?;
      if (token != null && token.isNotEmpty) return token;
    }
    return null;
  }

  /// Parses `FEmusic_moods_and_genres` into Moods & Moments and Genres tile grids.
  static ExploreMoodsGenresData parseMoodsAndGenres(Map<String, dynamic> json) {
    final moods = <ExploreCategoryTile>[];
    final genres = <ExploreCategoryTile>[];

    final grids = <Map<String, dynamic>>[];
    _collectByKey(json, 'gridRenderer', grids);

    for (var gIdx = 0; gIdx < grids.length; gIdx++) {
      final grid = grids[gIdx];
      final headerTitle = extractText(
        (grid['header'] as Map?)?['gridHeaderRenderer']?['title'],
      ).toLowerCase();
      final items = grid['items'] as List? ?? const [];
      final target = headerTitle.contains('genre') || gIdx > 0 ? genres : moods;

      for (final item in items.whereType<Map>()) {
        final btn = item['musicNavigationButtonRenderer'] as Map?;
        if (btn == null) continue;
        final title = extractText(btn['buttonText']).trim();
        final endpoint =
            (btn['clickCommand'] as Map?)?['browseEndpoint'] as Map?;
        final browseId = endpoint?['browseId'] as String?;
        final params = endpoint?['params'] as String?;
        final colorVal = (btn['solid'] as Map?)?['leftStripeColor'] as int?;
        if (title.isNotEmpty && browseId != null && browseId.isNotEmpty) {
          target.add(
            ExploreCategoryTile(
              title: title,
              browseId: browseId,
              params: params,
              colorValue: colorVal,
            ),
          );
        }
      }
    }

    return ExploreMoodsGenresData(moods: moods, genres: genres);
  }

  /// Parses Home (`FEmusic_home`) and Explore (`FEmusic_explore`) shelves.
  static List<HomeShelf> parseHomeShelves(Map<String, dynamic> json) {
    final shelves = <HomeShelf>[];
    final carousels = <Map<String, dynamic>>[];
    _collectByKey(json, 'musicCarouselShelfRenderer', carousels);

    for (final carousel in carousels) {
      final header = carousel['header'] as Map?;
      final headerRenderer =
          header?['musicCarouselShelfBasicHeaderRenderer'] as Map?;
      final title = extractText(headerRenderer?['title']).trim();
      final strapline = extractText(headerRenderer?['strapline']).trim();
      final contents = carousel['contents'] as List? ?? const [];

      final items = <HomeShelfItem>[];
      for (final entry in contents.whereType<Map>()) {
        if (entry['musicTwoRowItemRenderer'] is Map) {
          final parsed = _parseTwoRowItem(
            Map<String, dynamic>.from(entry['musicTwoRowItemRenderer'] as Map),
          );
          if (parsed != null) items.add(parsed);
        } else if (entry['musicResponsiveListItemRenderer'] is Map) {
          final parsed = _parseResponsiveListItem(
            Map<String, dynamic>.from(
              entry['musicResponsiveListItemRenderer'] as Map,
            ),
          );
          if (parsed != null) items.add(parsed);
        }
      }

      if (title.isNotEmpty && items.isNotEmpty) {
        shelves.add(
          HomeShelf(
            title: title,
            items: items,
            strapline: strapline.isNotEmpty ? strapline : null,
          ),
        );
      }
    }
    return shelves;
  }

  /// Parses `/next` Up Next / Autoplay Radio response into a list of tracks.
  static List<MusicTrack> parseNextRadio(Map<String, dynamic> json) {
    final renderers = <Map<String, dynamic>>[];
    _collectByKey(json, 'playlistPanelVideoRenderer', renderers);

    final tracks = <MusicTrack>[];
    final seen = <String>{};
    for (final item in renderers) {
      final videoId = item['videoId'] as String?;
      if (videoId == null || videoId.isEmpty || !seen.add(videoId)) continue;

      final title = extractText(item['title']).trim();
      if (title.isEmpty) continue;

      final bylineRuns =
          ((item['longBylineText'] ?? item['shortBylineText']) as Map?)?['runs']
              as List? ??
          const [];
      final artists = <MusicArtistRef>[];
      String? albumId;
      String? albumTitle;

      for (final run in bylineRuns.whereType<Map>()) {
        final text = (run['text'] as String?)?.trim() ?? '';
        if (text.isEmpty || text == '•' || text == ',' || text == '&') continue;
        final browseEndpoint =
            ((run['navigationEndpoint'] as Map?)?['browseEndpoint']) as Map?;
        final browseId = browseEndpoint?['browseId'] as String?;
        final pageType =
            ((browseEndpoint?['browseEndpointContextSupportedConfigs']
                    as Map?)?['browseEndpointContextMusicConfig']
                as Map?)?['pageType'] as String?;
        if (browseId != null &&
            (pageType == 'MUSIC_PAGE_TYPE_ARTIST' ||
                browseId.startsWith('UC'))) {
          artists.add(MusicArtistRef(id: browseId, name: text));
        } else if (browseId != null &&
            (pageType == 'MUSIC_PAGE_TYPE_ALBUM' ||
                browseId.startsWith('MPREb_'))) {
          albumId = browseId;
          albumTitle = text;
        }
      }

      final artistDisplay = artists.isNotEmpty
          ? artists.map((a) => a.name).join(', ')
          : extractText(item['shortBylineText']).split('•').first.trim();
      final durationMs = parseDurationMs(extractText(item['lengthText']));
      final thumb = extractBestThumbnail(item['thumbnail']);

      tracks.add(
        MusicTrack(
          id: videoId,
          videoId: videoId,
          title: title,
          artistDisplay:
              artistDisplay.isNotEmpty ? artistDisplay : 'YouTube Music',
          artists: artists,
          albumId: albumId,
          albumTitle: albumTitle,
          durationMs: durationMs,
          thumbnailUrl: thumb,
        ),
      );
    }
    return tracks;
  }

  /// Parses an Album `/browse` response into [AlbumDetail].
  static AlbumDetail? parseAlbumDetail(
    String browseId,
    Map<String, dynamic> json,
  ) {
    final headers = <Map<String, dynamic>>[];
    _collectByKey(json, 'musicResponsiveHeaderRenderer', headers);
    _collectByKey(json, 'musicDetailHeaderRenderer', headers);
    final header = headers.isNotEmpty ? headers.first : const <String, dynamic>{};

    final title = extractText(header['title']).trim();
    final subtitle = extractText(header['subtitle']).trim();
    final thumb = extractBestThumbnail(header['thumbnail']);
    final yearMatch = RegExp(r'\b(19\d{2}|20\d{2})\b').firstMatch(subtitle);
    final year = yearMatch != null ? int.tryParse(yearMatch.group(1)!) : null;

    final listRenderers = <Map<String, dynamic>>[];
    _collectByKey(json, 'musicResponsiveListItemRenderer', listRenderers);

    final tracks = <MusicTrack>[];
    for (final item in listRenderers) {
      final parsed = _parseResponsiveListItem(
        item,
        fallbackArtist: subtitle.split('•').last.trim(),
        fallbackAlbumId: browseId,
        fallbackAlbumTitle: title,
        fallbackThumbnail: thumb,
      );
      if (parsed?.track != null) {
        tracks.add(parsed!.track!);
      }
    }

    if (title.isEmpty && tracks.isEmpty) return null;
    return AlbumDetail(
      id: browseId,
      title: title.isNotEmpty ? title : 'Album',
      artistDisplay: subtitle.isNotEmpty ? subtitle : 'Artist',
      year: year,
      thumbnailUrl: thumb,
      tracks: tracks,
    );
  }

  /// Parses an Artist `/browse` response into [ArtistDetail].
  static ArtistDetail? parseArtistDetail(
    String browseId,
    Map<String, dynamic> json,
  ) {
    final headers = <Map<String, dynamic>>[];
    _collectByKey(json, 'musicImmersiveHeaderRenderer', headers);
    _collectByKey(json, 'musicVisualHeaderRenderer', headers);
    final header = headers.isNotEmpty ? headers.first : const <String, dynamic>{};

    final name = extractText(header['title']).trim();
    final description = extractText(header['description']).trim();
    final thumb = extractBestThumbnail(header['thumbnail']);
    final subBtn = (header['subscriptionButton'] as Map?)?['subscribeButtonRenderer'] as Map?;
    final subscribers = extractText(subBtn?['longSubscriberCountText']).trim().isNotEmpty
        ? extractText(subBtn?['longSubscriberCountText']).trim()
        : extractText(subBtn?['shortSubscriberCountText']).trim();

    final searchStyle = parseSearchResults(json);
    final shelves = parseHomeShelves(json);
    final shelfAlbums = shelves
        .expand((s) => s.items)
        .map((i) => i.album)
        .whereType<MusicAlbumRef>()
        .toList();
    final shelfPlaylists = shelves
        .expand((s) => s.items)
        .map((i) => i.playlist)
        .whereType<MusicPlaylistRef>()
        .toList();
    final shelfRelated = shelves
        .expand((s) => s.items)
        .map((i) => i.artist)
        .whereType<MusicArtistRef>()
        .where((a) => a.id != browseId)
        .toList();

    final seenAlb = <String>{};
    final albums = [
      ...shelfAlbums,
      ...searchStyle.albums,
    ].where((a) => seenAlb.add(a.id)).toList();

    final seenPl = <String>{};
    final playlists = [
      ...shelfPlaylists,
      ...searchStyle.playlists,
    ].where((p) => seenPl.add(p.id)).toList();

    final seenRel = <String>{};
    final related = [
      ...shelfRelated,
      ...searchStyle.artists.where((a) => a.id != browseId),
    ].where((a) => seenRel.add(a.id)).toList();

    if (name.isEmpty && searchStyle.songs.isEmpty) return null;
    return ArtistDetail(
      id: browseId,
      name: name.isNotEmpty ? name : 'Artist',
      description: description,
      subscribers: subscribers,
      thumbnailUrl: thumb,
      topSongs: searchStyle.songs,
      albums: albums,
      playlists: playlists,
      relatedArtists: related,
    );
  }

  /// Extracts the highest-intensity `mostReplayed` heatmap peak timestamp (ms)
  /// from YouTube's `macroMarkersListEntity` / `heatMarkerRenderer` payload.
  ///
  /// Enforces the plan's validity bounds: rejects `<= 5000 ms` intro peaks and
  /// `>= durationMs - 5000 ms` outro peaks (returning `null` so the caller
  /// proceeds to the next Best Part fallback step).
  static int? parseMostReplayedPeakMs(
    Map<String, dynamic> json, {
    int? durationMs,
  }) {
    final heatMarkers = <Map<String, dynamic>>[];
    _collectByKey(json, 'heatMarkerRenderer', heatMarkers);

    // Also support newer `markers` array under `macroMarkersListEntity`.
    final entities = <Map<String, dynamic>>[];
    _collectByKey(json, 'macroMarkersListEntity', entities);
    for (final entity in entities) {
      final list = ((entity['markersList'] as Map?)?['markers']) as List?;
      if (list != null) {
        for (final m in list.whereType<Map>()) {
          if (m.containsKey('startMillis') && m.containsKey('intensityScoreNormalized')) {
            heatMarkers.add(Map<String, dynamic>.from(m));
          }
        }
      }
    }

    if (heatMarkers.isEmpty) return null;

    int? bestStartMs;
    double bestScore = -1.0;

    for (final marker in heatMarkers) {
      final rawStart = marker['timeRangeStartMillis'] ?? marker['startMillis'];
      final startMs = rawStart is num
          ? rawStart.toInt()
          : int.tryParse(rawStart?.toString() ?? '');
      final rawScore = marker['heatMarkerIntensityScoreNormalized'] ??
          marker['intensityScoreNormalized'];
      final score = rawScore is num
          ? rawScore.toDouble()
          : double.tryParse(rawScore?.toString() ?? '');

      if (startMs == null || score == null) continue;
      if (startMs <= 5000) continue;
      if (durationMs != null && durationMs > 10000 && startMs >= durationMs - 5000) {
        continue;
      }

      if (score > bestScore) {
        bestScore = score;
        bestStartMs = startMs;
      }
    }

    return bestStartMs;
  }

  // ── INTERNAL ITEM PARSERS ─────────────────────────────────────────────────

  static HomeShelfItem? _parseResponsiveListItem(
    Map<String, dynamic> item, {
    String? fallbackArtist,
    String? fallbackAlbumId,
    String? fallbackAlbumTitle,
    String? fallbackThumbnail,
  }) {
    final flexColumns = item['flexColumns'] as List? ?? const [];
    if (flexColumns.isEmpty) return null;

    final col0Text = ((flexColumns[0] as Map?)?['musicResponsiveListItemFlexColumnRenderer']
        as Map?)?['text'];
    final title = extractText(col0Text).trim();
    if (title.isEmpty) return null;

    final thumb = extractBestThumbnail(item['thumbnail']) ?? fallbackThumbnail;

    // Detect playable videoId from playlistItemData, overlay, or col0 runs.
    String? videoId = (item['playlistItemData'] as Map?)?['videoId'] as String?;
    videoId ??= (((((item['overlay'] as Map?)?['musicItemThumbnailOverlayRenderer']
            as Map?)?['content'] as Map?)?['musicPlayButtonRenderer']
        as Map?)?['playNavigationEndpoint'] as Map?)?['watchEndpoint'] is Map
        ? ((((((item['overlay'] as Map?)?['musicItemThumbnailOverlayRenderer']
                as Map?)?['content'] as Map?)?['musicPlayButtonRenderer']
            as Map?)?['playNavigationEndpoint'] as Map?)?['watchEndpoint']
            as Map)['videoId'] as String?
        : null;
    if (videoId == null && col0Text is Map) {
      final runs = col0Text['runs'] as List? ?? const [];
      for (final r in runs.whereType<Map>()) {
        final vid = ((r['navigationEndpoint'] as Map?)?['watchEndpoint']
            as Map?)?['videoId'] as String?;
        if (vid != null && vid.isNotEmpty) {
          videoId = vid;
          break;
        }
      }
    }

    // Parse secondary flex columns (col1 and fallback col2) for artists, album, and duration.
    dynamic col1Text;
    if (flexColumns.length > 1) {
      final col1Map = flexColumns[1] as Map?;
      final col1Renderer =
          col1Map?['musicResponsiveListItemFlexColumnRenderer'] as Map?;
      col1Text = col1Renderer?['text'];
    }
    String subtitleFull = extractText(col1Text).trim();
    if (flexColumns.length > 2) {
      final col2Map = flexColumns[2] as Map?;
      final col2Text =
          (col2Map?['musicResponsiveListItemFlexColumnRenderer'] as Map?)?['text'];
      final col2Str = extractText(col2Text).trim();
      if (col2Str.isNotEmpty) {
        subtitleFull = subtitleFull.isEmpty ? col2Str : '$subtitleFull • $col2Str';
      }
    }

    final artists = <MusicArtistRef>[];
    String? albumId = fallbackAlbumId;
    String? albumTitle = fallbackAlbumTitle;
    int durationMs = 0;

    for (var c = 1; c < flexColumns.length; c++) {
      final cText = ((flexColumns[c] as Map?)?['musicResponsiveListItemFlexColumnRenderer']
          as Map?)?['text'];
      if (cText is Map && cText['runs'] is List) {
        for (final run in (cText['runs'] as List).whereType<Map>()) {
          final txt = (run['text'] as String?)?.trim() ?? '';
          if (txt.isEmpty || txt == '•' || txt == '·' || txt == ',' || txt == '&') {
            continue;
          }

          final dur = parseDurationMs(txt);
          if (dur > 0) {
            durationMs = dur;
            continue;
          }

          final browseEndpoint =
              ((run['navigationEndpoint'] as Map?)?['browseEndpoint']) as Map?;
          final browseId = browseEndpoint?['browseId'] as String?;
          final pageType =
              ((browseEndpoint?['browseEndpointContextSupportedConfigs']
                      as Map?)?['browseEndpointContextMusicConfig']
                  as Map?)?['pageType'] as String?;

          if (browseId != null &&
              (pageType == 'MUSIC_PAGE_TYPE_ARTIST' ||
                  browseId.startsWith('UC'))) {
            if (!artists.any((a) => a.id == browseId)) {
              artists.add(MusicArtistRef(id: browseId, name: txt));
            }
          } else if (browseId != null &&
              (pageType == 'MUSIC_PAGE_TYPE_ALBUM' ||
                  browseId.startsWith('MPREb_'))) {
            albumId = browseId;
            albumTitle = txt;
          }
        }
      }
    }

    // Fixed column often carries track duration (e.g. album tracklists).
    if (durationMs == 0) {
      final fixedCols = item['fixedColumns'] as List? ?? const [];
      for (final fc in fixedCols.whereType<Map>()) {
        final t = extractText(
          (fc['musicResponsiveListItemFixedColumnRenderer'] as Map?)?['text'],
        );
        final dur = parseDurationMs(t);
        if (dur > 0) {
          durationMs = dur;
          break;
        }
      }
    }

    if (videoId != null && videoId.isNotEmpty) {
      final artistDisplay = artists.isNotEmpty
          ? artists.map((a) => a.name).join(', ')
          : _inferArtistFromSubtitle(subtitleFull, fallback: fallbackArtist);

      final track = MusicTrack(
        id: videoId,
        videoId: videoId,
        title: title,
        artistDisplay: artistDisplay,
        artists: artists,
        albumId: albumId,
        albumTitle: albumTitle,
        durationMs: durationMs,
        thumbnailUrl: thumb,
      );
      return HomeShelfItem(
        title: title,
        subtitle: artistDisplay,
        thumbnailUrl: thumb,
        track: track,
      );
    }

    // Non-track item: check navigationEndpoint for Album, Artist, or Playlist.
    final navBrowse =
        ((item['navigationEndpoint'] as Map?)?['browseEndpoint']) as Map?;
    final browseId = navBrowse?['browseId'] as String?;
    final pageType = ((navBrowse?['browseEndpointContextSupportedConfigs']
            as Map?)?['browseEndpointContextMusicConfig']
        as Map?)?['pageType'] as String?;

    if (browseId == null || browseId.isEmpty) return null;

    if (pageType == 'MUSIC_PAGE_TYPE_ALBUM' || browseId.startsWith('MPREb_')) {
      final yearMatch = RegExp(r'\b(19\d{2}|20\d{2})\b').firstMatch(subtitleFull);
      final album = MusicAlbumRef(
        id: browseId,
        title: title,
        artistDisplay: _inferArtistFromSubtitle(subtitleFull),
        year: yearMatch != null ? int.tryParse(yearMatch.group(1)!) : null,
        thumbnailUrl: thumb,
      );
      return HomeShelfItem(
        title: title,
        subtitle: subtitleFull,
        thumbnailUrl: thumb,
        album: album,
      );
    }

    if (pageType == 'MUSIC_PAGE_TYPE_ARTIST' || browseId.startsWith('UC')) {
      final artist = MusicArtistRef(
        id: browseId,
        name: title,
        thumbnailUrl: thumb,
      );
      return HomeShelfItem(
        title: title,
        subtitle: subtitleFull,
        thumbnailUrl: thumb,
        artist: artist,
      );
    }

    if (pageType == 'MUSIC_PAGE_TYPE_PLAYLIST' ||
        browseId.startsWith('VL') ||
        browseId.startsWith('PL')) {
      final playlist = MusicPlaylistRef(
        id: browseId,
        title: title,
        subtitle: subtitleFull,
        thumbnailUrl: thumb,
      );
      return HomeShelfItem(
        title: title,
        subtitle: subtitleFull,
        thumbnailUrl: thumb,
        playlist: playlist,
      );
    }

    return null;
  }

  static HomeShelfItem? _parseTwoRowItem(Map<String, dynamic> item) {
    final title = extractText(item['title']).trim();
    if (title.isEmpty) return null;
    final subtitle = extractText(item['subtitle']).trim();
    final thumb = extractBestThumbnail(item['thumbnailRenderer']);
    final nav = item['navigationEndpoint'] as Map?;

    final watchVideoId = (nav?['watchEndpoint'] as Map?)?['videoId'] as String?;
    if (watchVideoId != null && watchVideoId.isNotEmpty) {
      final artist = _inferArtistFromSubtitle(subtitle);
      return HomeShelfItem(
        title: title,
        subtitle: subtitle,
        thumbnailUrl: thumb,
        track: MusicTrack(
          id: watchVideoId,
          videoId: watchVideoId,
          title: title,
          artistDisplay: artist,
          thumbnailUrl: thumb,
        ),
      );
    }

    final browse = nav?['browseEndpoint'] as Map?;
    final browseId = browse?['browseId'] as String?;
    final pageType = ((browse?['browseEndpointContextSupportedConfigs']
            as Map?)?['browseEndpointContextMusicConfig']
        as Map?)?['pageType'] as String?;
    if (browseId == null || browseId.isEmpty) return null;

    if (pageType == 'MUSIC_PAGE_TYPE_ALBUM' || browseId.startsWith('MPREb_')) {
      return HomeShelfItem(
        title: title,
        subtitle: subtitle,
        thumbnailUrl: thumb,
        album: MusicAlbumRef(
          id: browseId,
          title: title,
          artistDisplay: _inferArtistFromSubtitle(subtitle),
          thumbnailUrl: thumb,
        ),
      );
    }

    if (pageType == 'MUSIC_PAGE_TYPE_ARTIST' || browseId.startsWith('UC')) {
      return HomeShelfItem(
        title: title,
        subtitle: subtitle,
        thumbnailUrl: thumb,
        artist: MusicArtistRef(id: browseId, name: title, thumbnailUrl: thumb),
      );
    }

    return HomeShelfItem(
      title: title,
      subtitle: subtitle,
      thumbnailUrl: thumb,
      playlist: MusicPlaylistRef(
        id: browseId,
        title: title,
        subtitle: subtitle,
        thumbnailUrl: thumb,
      ),
    );
  }

  static String _inferArtistFromSubtitle(String subtitle, {String? fallback}) {
    if (subtitle.isEmpty) return fallback ?? 'Artist';
    final yearRegex = RegExp(r'^\d{4}$');
    final playsRegex = RegExp(
      r'^[\d.,]+[KMBkmb]?\s*(plays?|views?|listeners?|subscribers?|songs?)$',
      caseSensitive: false,
    );
    final segments = subtitle
        .split(RegExp(r'[•·|]'))
        .map((s) => s.trim())
        .where(
          (s) =>
              s.isNotEmpty &&
              s != 'Song' &&
              s != 'Video' &&
              s != 'Episode' &&
              s != 'Album' &&
              s != 'Single' &&
              s != 'EP' &&
              s != 'Playlist' &&
              parseDurationMs(s) == 0 &&
              !yearRegex.hasMatch(s) &&
              !playsRegex.hasMatch(s) &&
              !s.toLowerCase().endsWith('plays') &&
              !s.toLowerCase().endsWith('views'),
        )
        .toList();
    if (segments.isNotEmpty) return segments.first;
    return fallback ?? 'Artist';
  }

  /// Recursively collects all Map values stored under [targetKey].
  static void _collectByKey(
    dynamic node,
    String targetKey,
    List<Map<String, dynamic>> out,
  ) {
    if (node is Map) {
      if (node.containsKey(targetKey) && node[targetKey] is Map) {
        out.add(Map<String, dynamic>.from(node[targetKey] as Map));
      }
      for (final value in node.values) {
        _collectByKey(value, targetKey, out);
      }
    } else if (node is List) {
      for (final item in node) {
        _collectByKey(item, targetKey, out);
      }
    }
  }
}
