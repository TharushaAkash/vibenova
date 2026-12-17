import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/glass_widgets.dart';
import '../../app/theme.dart';
import '../../core/models/music_models.dart';
import '../../core/providers/player_providers.dart';
import '../../core/settings/app_settings.dart';
import '../../services/audio/queue_controller.dart';
import '../../services/lyrics/lyrics_provider.dart';
import '../details/collection_page.dart';
import '../details/collection_sheet.dart';

/// Live YouTube Music Search with debounced InnerTube suggestions, persistent
/// Drift `SEARCH_HISTORY`, category filters (`All`, `Songs`, `Albums`,
/// `Artists`, `Playlists`), and direct network-aware ad-free playback.
class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final TextEditingController _controller = TextEditingController();
  Timer? _suggestDebounce;

  SearchFilter _filter = SearchFilter.all;
  bool _searching = false;
  String? _loadingTrackId;
  String? _error;
  int _searchSeq = 0;
  List<String> _history = const [];
  SearchResults? _results;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void dispose() {
    _suggestDebounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    final db = ref.read(appDatabaseProvider);
    if (db == null) return;
    final items = await db.getSearchHistory();
    if (mounted) setState(() => _history = items);
  }

  void _onQueryChanged(String value) {
    _suggestDebounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      _searchSeq++;
      setState(() {
        _searching = false;
        _results = null;
        _error = null;
      });
      return;
    }

    // Live rich search as-you-type (artwork, title, artist, duration — no
    // plain text-only suggestion list on top).
    _suggestDebounce = Timer(const Duration(milliseconds: 320), () {
      unawaited(_executeSearch(trimmed, saveToHistory: false));
    });
  }

  Future<void> _runSearch(String rawQuery) async {
    _suggestDebounce?.cancel();
    final query = rawQuery.trim();
    if (query.isEmpty) return;

    // Allow pasting a direct YouTube watch URL or 11-char ID as a shortcut.
    final directId = _extractDirectVideoId(query);
    if (directId != null) {
      await _playDirectId(directId);
      return;
    }

    _controller.text = query;
    _controller.selection = TextSelection.fromPosition(
      TextPosition(offset: query.length),
    );
    await _executeSearch(query, saveToHistory: true);
  }

  Future<void> _executeSearch(
    String query, {
    required bool saveToHistory,
  }) async {
    final client = ref.read(innerTubeClientProvider);
    if (client == null) return;

    final seq = ++_searchSeq;
    setState(() {
      _searching = true;
      _error = null;
    });

    if (saveToHistory) {
      final db = ref.read(appDatabaseProvider);
      if (db != null) {
        unawaited(db.addSearchHistory(query).then((_) => _loadHistory()));
      }
    }

    try {
      final res = await client.search(query, filter: _filter);
      if (mounted && seq == _searchSeq) {
        setState(() => _results = res);
      }
    } catch (e) {
      if (mounted && seq == _searchSeq) {
        setState(() => _error = 'Search failed. Check your connection ($e)');
      }
    } finally {
      if (mounted && seq == _searchSeq) {
        setState(() => _searching = false);
      }
    }
  }

  String? _extractDirectVideoId(String input) {
    final uri = Uri.tryParse(input);
    if (uri != null && uri.hasScheme) {
      if (uri.queryParameters.containsKey('v')) {
        return uri.queryParameters['v']!;
      }
      if (uri.host.contains('youtu.be') && uri.pathSegments.isNotEmpty) {
        return uri.pathSegments.first;
      }
    }
    return null;
  }

  Future<void> _playDirectId(String videoId) async {
    final track = MusicTrack(
      id: videoId,
      videoId: videoId,
      title: videoId == '4NRXx6U8ABQ'
          ? 'Blinding Lights'
          : (videoId == 'K4DyBUG242c' ? 'On & On (feat. Daniel Levi)' : videoId),
      artistDisplay: videoId == '4NRXx6U8ABQ'
          ? 'The Weeknd'
          : (videoId == 'K4DyBUG242c' ? 'Cartoon, Jéja' : 'YouTube Music'),
      thumbnailUrl: 'https://i.ytimg.com/vi/$videoId/hqdefault.jpg',
    );
    await ref
        .read(queueControllerProvider.notifier)
        .playSingle(track, sourceLabel: 'Search');
  }

  Future<void> _playTrack(MusicTrack track, List<MusicTrack> allSongs) async {
    setState(() => _loadingTrackId = track.id);
    try {
      final idx = allSongs.indexWhere((t) => t.id == track.id);
      await ref.read(queueControllerProvider.notifier).playTrackList(
            allSongs.isEmpty ? [track] : allSongs,
            startIndex: idx < 0 ? 0 : idx,
            sourceLabel: 'Search',
          );
    } finally {
      if (mounted) setState(() => _loadingTrackId = null);
    }
  }

  String _fmtDuration(int ms) {
    if (ms <= 0) return '';
    final d = Duration(milliseconds: ms);
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final accent = ref.watch(appSettingsProvider).accent.color;
    final isDesktop = MediaQuery.sizeOf(context).width >= kDesktopBreakpoint;

    const filterChoices = [
      SearchFilter.all,
      SearchFilter.songs,
      SearchFilter.artists,
      SearchFilter.albums,
      SearchFilter.playlists,
    ];

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          20,
          isDesktop ? 24 : 16,
          20,
          isDesktop ? 28 : 165,
        ),
        children: [
          Text('Search', style: Theme.of(context).textTheme.headlineLarge),
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            textInputAction: TextInputAction.search,
            onChanged: _onQueryChanged,
            onSubmitted: _runSearch,
            decoration: InputDecoration(
              hintText: 'Songs, artists, albums, or YouTube Music link',
              hintStyle: const TextStyle(color: VibeColors.textMuted),
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: VibeColors.textSecondary,
              ),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_searching)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  else if (_controller.text.isNotEmpty)
                    IconButton(
                      onPressed: () {
                        _controller.clear();
                        _onQueryChanged('');
                      },
                      icon: const Icon(
                        Icons.close_rounded,
                        color: VibeColors.textSecondary,
                      ),
                    ),
                  IconButton(
                    tooltip: 'AI Song Search (Identify from lyrics)',
                    onPressed: () => _openAiSongSearchDialog(accent),
                    icon: Icon(Icons.graphic_eq_rounded, color: accent),
                  ),
                ],
              ),
              filled: true,
              fillColor: VibeColors.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: const BorderSide(color: VibeColors.borderSubtle),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: const BorderSide(color: VibeColors.borderSubtle),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide(color: accent, width: 1.4),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final f in filterChoices)
                Builder(
                  builder: (_) {
                    final selected = _filter == f;
                    return Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        hoverColor: Colors.white.withValues(alpha: 0.12),
                        splashColor: Colors.white.withValues(alpha: 0.16),
                        onTap: () {
                          setState(() => _filter = f);
                          if (_controller.text.trim().isNotEmpty) {
                            _runSearch(_controller.text);
                          }
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? Colors.white
                                : VibeColors.surfaceElevated,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: selected
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: 0.14),
                            ),
                          ),
                          child: Text(
                            f.label,
                            style: TextStyle(
                              color: selected ? Colors.black : Colors.white,
                              fontSize: 13,
                              fontWeight: selected
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 14),
            Text(
              _error!,
              style: const TextStyle(color: Colors.redAccent, fontSize: 13),
            ),
          ],

          // Live Rich Search Results (artwork + details as-you-type & on submit)
          if (_results != null) ..._buildResults(_results!, accent),

          // Search History when idle
          if (_results == null && _history.isNotEmpty) ...[
            Row(
              children: [
                const OledSectionLabel('Recent Searches'),
                const Spacer(),
                TextButton(
                  onPressed: () async {
                    await ref.read(appDatabaseProvider)?.clearSearchHistory();
                    await _loadHistory();
                  },
                  child: const Text('Clear'),
                ),
              ],
            ),
            OledSectionCard(
              children: [
                for (var i = 0; i < _history.length; i++) ...[
                  if (i > 0) const Divider(),
                  ListTile(
                    dense: true,
                    leading: const Icon(
                      Icons.history_rounded,
                      size: 19,
                      color: VibeColors.textSecondary,
                    ),
                    title: Text(_history[i]),
                    onTap: () => _runSearch(_history[i]),
                  ),
                ],
              ],
            ),
          ],

          // Quick Play Samples when search is completely empty
          if (_results == null) ...[
            const OledSectionLabel('Quick Play Samples'),
            OledSectionCard(
              children: [
                ListTile(
                  leading: const SettingsIconBadge(
                    icon: Icons.music_note_rounded,
                    color: Color(0xFFF26E35),
                  ),
                  title: const Text('Blinding Lights'),
                  subtitle: const Text(
                    'The Weeknd • 4NRXx6U8ABQ',
                    style: TextStyle(color: VibeColors.textSecondary, fontSize: 12),
                  ),
                  trailing: Icon(Icons.play_circle_fill_rounded, color: accent),
                  onTap: () => _playDirectId('4NRXx6U8ABQ'),
                ),
                const Divider(),
                ListTile(
                  leading: const SettingsIconBadge(
                    icon: Icons.music_note_rounded,
                    color: Color(0xFF4EA8FF),
                  ),
                  title: const Text('On & On (feat. Daniel Levi)'),
                  subtitle: const Text(
                    'Cartoon, Jéja • K4DyBUG242c',
                    style: TextStyle(color: VibeColors.textSecondary, fontSize: 12),
                  ),
                  trailing: Icon(Icons.play_circle_fill_rounded, color: accent),
                  onTap: () => _playDirectId('K4DyBUG242c'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildResults(SearchResults res, Color accent) {
    if (res.isEmpty) {
      return const [
        SizedBox(height: 28),
        Center(
          child: Text(
            'No results found.',
            style: TextStyle(color: VibeColors.textSecondary),
          ),
        ),
      ];
    }

    final topArtist = res.artists.isNotEmpty ? res.artists.first : null;
    final queryLower = _controller.text.trim().toLowerCase();
    final showTopArtistHero = topArtist != null &&
        (_filter == SearchFilter.artists ||
            (_filter == SearchFilter.all &&
                (topArtist.name.toLowerCase().contains(queryLower) ||
                    queryLower.contains(topArtist.name.toLowerCase()))));

    return [
      if (showTopArtistHero) ...[
        const OledSectionLabel('Top result'),
        InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () => openCollectionPage(
            context,
            kind: CollectionKind.artist,
            browseId: topArtist.id,
            title: topArtist.name,
            subtitle: 'Artist',
            thumbnailUrl: topArtist.thumbnailUrl,
          ),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  accent.withValues(alpha: 0.22),
                  VibeColors.surface,
                ],
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 38,
                  backgroundColor: VibeColors.surfaceElevated,
                  backgroundImage: topArtist.thumbnailUrl != null
                      ? CachedNetworkImageProvider(topArtist.thumbnailUrl!)
                      : null,
                  child: topArtist.thumbnailUrl == null
                      ? const Icon(Icons.person_rounded, size: 36)
                      : null,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        topArtist.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Artist • Tap to view top songs, albums & playlists',
                        style: TextStyle(
                          color: VibeColors.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Builder(
                  builder: (_) {
                    final following = ref
                        .watch(appSettingsProvider)
                        .isFollowingArtist(topArtist.id);
                    return FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: following
                            ? Colors.white.withValues(alpha: 0.16)
                            : Colors.white,
                        foregroundColor: following ? Colors.white : Colors.black,
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 10,
                        ),
                      ),
                      onPressed: () => ref
                          .read(appSettingsProvider.notifier)
                          .toggleFollowArtist(topArtist.id),
                      child: Text(
                        following ? 'Following' : 'Follow',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ],
      if (res.songs.isNotEmpty) ...[
        const OledSectionLabel('Songs'),
        OledSectionCard(
          children: [
            for (var i = 0; i < res.songs.length; i++) ...[
              if (i > 0) const Divider(),
              ListTile(
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: res.songs[i].thumbnailUrl != null
                      ? CachedNetworkImage(
                          imageUrl: res.songs[i].thumbnailUrl!,
                          width: 48,
                          height: 48,
                          fit: BoxFit.cover,
                          errorWidget: (_, _, _) => _thumbFallback(),
                        )
                      : _thumbFallback(),
                ),
                title: Text(
                  res.songs[i].title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  res.songs[i].artistDisplay,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: VibeColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
                trailing: _loadingTrackId == res.songs[i].id
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        _fmtDuration(res.songs[i].durationMs),
                        style: const TextStyle(
                          color: VibeColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                onTap: () => _playTrack(res.songs[i], res.songs),
              ),
            ],
          ],
        ),
      ],
      if (res.albums.isNotEmpty) ...[
        const OledSectionLabel('Albums'),
        OledSectionCard(
          children: [
            for (var i = 0; i < res.albums.length; i++) ...[
              if (i > 0) const Divider(),
              ListTile(
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: res.albums[i].thumbnailUrl != null
                      ? CachedNetworkImage(
                          imageUrl: res.albums[i].thumbnailUrl!,
                          width: 48,
                          height: 48,
                          fit: BoxFit.cover,
                          errorWidget: (_, _, _) => _thumbFallback(),
                        )
                      : _thumbFallback(),
                ),
                title: Text(
                  res.albums[i].title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  res.albums[i].artistDisplay,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: VibeColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
                onTap: () => openCollectionPage(
                  context,
                  kind: CollectionKind.album,
                  browseId: res.albums[i].id,
                  title: res.albums[i].title,
                  subtitle: res.albums[i].artistDisplay,
                  thumbnailUrl: res.albums[i].thumbnailUrl,
                ),
              ),
            ],
          ],
        ),
      ],
      if (res.artists.isNotEmpty) ...[
        const OledSectionLabel('Artists'),
        OledSectionCard(
          children: [
            for (var i = 0; i < res.artists.length; i++) ...[
              if (i > 0) const Divider(),
              ListTile(
                leading: CircleAvatar(
                  radius: 24,
                  backgroundColor: VibeColors.surfaceElevated,
                  backgroundImage: res.artists[i].thumbnailUrl != null
                      ? CachedNetworkImageProvider(res.artists[i].thumbnailUrl!)
                      : null,
                  child: res.artists[i].thumbnailUrl == null
                      ? const Icon(Icons.person_rounded)
                      : null,
                ),
                title: Text(res.artists[i].name),
                trailing: Builder(
                  builder: (_) {
                    final following = ref
                        .watch(appSettingsProvider)
                        .isFollowingArtist(res.artists[i].id);
                    return OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: following
                            ? Colors.white.withValues(alpha: 0.14)
                            : Colors.white,
                        foregroundColor: following ? Colors.white : Colors.black,
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                      ),
                      onPressed: () => ref
                          .read(appSettingsProvider.notifier)
                          .toggleFollowArtist(res.artists[i].id),
                      child: Text(
                        following ? 'Following' : 'Follow',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    );
                  },
                ),
                onTap: () => openCollectionPage(
                  context,
                  kind: CollectionKind.artist,
                  browseId: res.artists[i].id,
                  title: res.artists[i].name,
                  subtitle: 'Artist',
                  thumbnailUrl: res.artists[i].thumbnailUrl,
                ),
              ),
            ],
          ],
        ),
      ],
      if (res.playlists.isNotEmpty) ...[
        const OledSectionLabel('Playlists'),
        OledSectionCard(
          children: [
            for (var i = 0; i < res.playlists.length; i++) ...[
              if (i > 0) const Divider(),
              ListTile(
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: res.playlists[i].thumbnailUrl != null
                      ? CachedNetworkImage(
                          imageUrl: res.playlists[i].thumbnailUrl!,
                          width: 48,
                          height: 48,
                          fit: BoxFit.cover,
                          errorWidget: (_, _, _) => _thumbFallback(),
                        )
                      : _thumbFallback(),
                ),
                title: Text(
                  res.playlists[i].title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  res.playlists[i].subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: VibeColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
                onTap: () => openCollectionPage(
                  context,
                  kind: CollectionKind.playlist,
                  browseId: res.playlists[i].id,
                  title: res.playlists[i].title,
                  subtitle: res.playlists[i].subtitle,
                  thumbnailUrl: res.playlists[i].thumbnailUrl,
                ),
              ),
            ],
          ],
        ),
      ],
    ];
  }

  Future<List<int>?> _recordWindowsMicWav({int seconds = 7}) async {
    if (!Platform.isWindows) return null;
    final tmpPath =
        '${Directory.systemTemp.path}\\vibenova_song_search_${DateTime.now().millisecondsSinceEpoch}.wav';
    final psScript = '''
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Text;
public class VibeMicRec {
  [DllImport("winmm.dll", EntryPoint="mciSendStringW", CharSet=CharSet.Unicode)]
  public static extern int mciSendString(string cmd, StringBuilder ret, int retLen, IntPtr hwnd);
}
"@
[VibeMicRec]::mciSendString("open new Type waveaudio Alias viberec", \$null, 0, [IntPtr]::Zero) | Out-Null
[VibeMicRec]::mciSendString("set viberec bitspersample 16 channels 1 samplespersec 16000", \$null, 0, [IntPtr]::Zero) | Out-Null
[VibeMicRec]::mciSendString("record viberec", \$null, 0, [IntPtr]::Zero) | Out-Null
Start-Sleep -Seconds $seconds
[VibeMicRec]::mciSendString("stop viberec", \$null, 0, [IntPtr]::Zero) | Out-Null
[VibeMicRec]::mciSendString("save viberec `"$tmpPath`"", \$null, 0, [IntPtr]::Zero) | Out-Null
[VibeMicRec]::mciSendString("close viberec", \$null, 0, [IntPtr]::Zero) | Out-Null
''';
    try {
      await Process.run('powershell', [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        psScript,
      ]);
      final file = File(tmpPath);
      if (file.existsSync()) {
        final bytes = await file.readAsBytes();
        try {
          await file.delete();
        } catch (_) {}
        return bytes;
      }
    } catch (_) {}
    return null;
  }

  Future<void> _openAiSongSearchDialog(Color accent) async {
    final snippetCtrl = TextEditingController();
    final gemini = GeminiAiLyricsProvider();
    bool busy = false;
    bool listeningMic = false;
    String status = 'Listen to playing music with your mic, or type remembered lyrics';
    MusicTrack? matched;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF121218),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: accent.withValues(alpha: 0.4)),
          ),
          title: Row(
            children: [
              Icon(Icons.graphic_eq_rounded, color: accent),
              const SizedBox(width: 10),
              const Text('Song Search (Audio & Lyrics)'),
            ],
          ),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Samsung-style Audio Mic Orb for Desktop!
                if (Platform.isWindows) ...[
                  GestureDetector(
                    onTap: busy
                        ? null
                        : () async {
                            setDialogState(() {
                              busy = true;
                              listeningMic = true;
                              matched = null;
                              status =
                                  'Listening to playing music via microphone (7s)...';
                            });
                            final wavBytes =
                                await _recordWindowsMicWav(seconds: 7);
                            if (!ctx.mounted) return;
                            setDialogState(() {
                              listeningMic = false;
                              status = wavBytes != null && wavBytes.length > 4000
                                  ? 'Analyzing audio with Gemini AI...'
                                  : 'Microphone capture failed. Check Windows Mic permission.';
                            });
                            if (wavBytes == null || wavBytes.length <= 4000) {
                              setDialogState(() => busy = false);
                              return;
                            }
                            final guess = await gemini
                                .identifySongFromAudioWav(wavBytes);
                            if (!ctx.mounted) return;
                            if (guess == null || guess.isEmpty) {
                              setDialogState(() {
                                busy = false;
                                status =
                                    'Could not identify the audio. Play louder near mic and try again.';
                              });
                              return;
                            }
                            final client = ref.read(innerTubeClientProvider);
                            final res = client != null
                                ? await client.search(
                                    guess,
                                    filter: SearchFilter.songs,
                                  )
                                : null;
                            final found = res?.songs.firstOrNull;
                            if (!ctx.mounted) return;
                            setDialogState(() {
                              busy = false;
                              matched = found;
                              status = found != null
                                  ? 'Match found: $guess'
                                  : 'Heard "$guess", no playable match found.';
                            });
                          },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 240),
                      width: listeningMic ? 98 : 88,
                      height: listeningMic ? 98 : 88,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [
                            accent,
                            const Color(0xFFFF4E78),
                            const Color(0xFF9C7CFF),
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: accent.withValues(
                              alpha: listeningMic ? 0.65 : 0.30,
                            ),
                            blurRadius: listeningMic ? 28 : 14,
                            spreadRadius: listeningMic ? 6 : 1,
                          ),
                        ],
                      ),
                      child: Center(
                        child: listeningMic
                            ? const Icon(
                                Icons.graphic_eq_rounded,
                                color: Colors.white,
                                size: 42,
                              )
                            : const Icon(
                                Icons.mic_rounded,
                                color: Colors.white,
                                size: 40,
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    listeningMic
                        ? 'Listening now...'
                        : 'Tap mic to identify playing song',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Text(
                  status,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: VibeColors.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: snippetCtrl,
                  decoration: const InputDecoration(
                    hintText: 'Or type lyrics: "I said ooh I\'m blinded by the lights"',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (busy && !listeningMic) ...[
                  const SizedBox(height: 14),
                  CircularProgressIndicator(color: accent),
                ],
                if (matched != null) ...[
                  const SizedBox(height: 14),
                  ListTile(
                    tileColor: VibeColors.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    leading: matched!.thumbnailUrl != null
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: CachedNetworkImage(
                              imageUrl: matched!.thumbnailUrl!,
                              width: 44,
                              height: 44,
                              fit: BoxFit.cover,
                            ),
                          )
                        : _thumbFallback(),
                    title: Text(matched!.title, maxLines: 1),
                    subtitle: Text(matched!.artistDisplay, maxLines: 1),
                    trailing: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: Colors.black,
                      ),
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        unawaited(_playTrack(matched!, [matched!]));
                      },
                      child: const Text('Play'),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Close'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: Colors.black,
              ),
              onPressed: busy
                  ? null
                  : () async {
                      final text = snippetCtrl.text.trim();
                      if (text.isEmpty) return;
                      setDialogState(() {
                        busy = true;
                        matched = null;
                        status = 'Identifying song from lyrics...';
                      });
                      final guess =
                          await gemini.identifySongFromSnippet(text);
                      final q = (guess != null && guess.isNotEmpty)
                          ? guess
                          : text;
                      final client = ref.read(innerTubeClientProvider);
                      final res = client != null
                          ? await client.search(q, filter: SearchFilter.songs)
                          : null;
                      final found = res?.songs.firstOrNull;
                      if (!ctx.mounted) return;
                      setDialogState(() {
                        busy = false;
                        matched = found;
                        status = found != null
                            ? 'Match found: $q'
                            : 'No match found. Try a longer lyric line.';
                      });
                    },
              child: const Text('Identify Lyrics'),
            ),
          ],
        ),
      ),
    );
    snippetCtrl.dispose();
  }

  Widget _thumbFallback() {
    return Container(
      width: 48,
      height: 48,
      color: VibeColors.surfaceElevated,
      child: const Icon(Icons.music_note_rounded, color: Colors.white54),
    );
  }
}
