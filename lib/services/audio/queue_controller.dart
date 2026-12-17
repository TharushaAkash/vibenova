import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart'
    show
        MediaSessionCommandLike,
        MediaSessionCommandNext,
        MediaSessionCommandPrevious;

import '../../core/database/app_database.dart';
import '../../core/models/music_models.dart';
import '../../core/providers/player_providers.dart';
import '../../core/settings/app_settings.dart';
import '../best_part/best_part_resolver.dart';
import '../lyrics/lyrics_models.dart';
import '../lyrics/lyrics_provider.dart';

enum QueueRepeatMode { off, all, one }

class PlaybackQueueState {
  const PlaybackQueueState({
    this.tracks = const [],
    this.currentIndex = -1,
    this.sourceLabel = 'Songs',
    this.shuffleEnabled = false,
    this.repeatMode = QueueRepeatMode.off,
    this.autoplayRadioEnabled = true,
    this.isLoadingTrack = false,
    this.isCurrentLiked = false,
    this.currentLyrics,
    this.lyricsLoading = false,
    this.bestPartMs,
    this.sleepTimerRemaining,
    this.sleepAtEndOfTrack = false,
    this.lastErrorMessage,
    this.restoredPositionMs = 0,
  });

  final List<MusicTrack> tracks;
  final int currentIndex;
  final String sourceLabel;
  final bool shuffleEnabled;
  final QueueRepeatMode repeatMode;
  final bool autoplayRadioEnabled;
  final bool isLoadingTrack;
  final bool isCurrentLiked;
  final LyricsResult? currentLyrics;
  final bool lyricsLoading;
  final int? bestPartMs;
  final Duration? sleepTimerRemaining;
  final bool sleepAtEndOfTrack;
  final String? lastErrorMessage;
  final int restoredPositionMs;

  MusicTrack? get currentTrack =>
      (currentIndex >= 0 && currentIndex < tracks.length)
          ? tracks[currentIndex]
          : null;

  bool get hasQueue => tracks.isNotEmpty;
  bool get hasSleepTimer => sleepTimerRemaining != null || sleepAtEndOfTrack;

  /// Pure helper computing the next track index (or `null` when at end of queue).
  int? computeNextIndex({math.Random? random}) {
    if (tracks.isEmpty) return null;
    if (repeatMode == QueueRepeatMode.one && currentIndex >= 0) {
      return currentIndex;
    }
    if (shuffleEnabled && tracks.length > 1) {
      final rng = random ?? math.Random();
      int candidate = currentIndex;
      while (candidate == currentIndex) {
        candidate = rng.nextInt(tracks.length);
      }
      return candidate;
    }
    if (currentIndex + 1 < tracks.length) {
      return currentIndex + 1;
    }
    if (repeatMode == QueueRepeatMode.all) {
      return 0;
    }
    return null;
  }

  /// Pure helper computing the previous track index.
  int? computePreviousIndex() {
    if (tracks.isEmpty) return null;
    if (currentIndex > 0) return currentIndex - 1;
    if (repeatMode == QueueRepeatMode.all) return tracks.length - 1;
    return 0;
  }

  PlaybackQueueState copyWith({
    List<MusicTrack>? tracks,
    int? currentIndex,
    String? sourceLabel,
    bool? shuffleEnabled,
    QueueRepeatMode? repeatMode,
    bool? autoplayRadioEnabled,
    bool? isLoadingTrack,
    bool? isCurrentLiked,
    LyricsResult? currentLyrics,
    bool clearLyrics = false,
    bool? lyricsLoading,
    int? bestPartMs,
    bool clearBestPart = false,
    Duration? sleepTimerRemaining,
    bool clearSleepTimer = false,
    bool? sleepAtEndOfTrack,
    String? lastErrorMessage,
    bool clearError = false,
    int? restoredPositionMs,
  }) {
    return PlaybackQueueState(
      tracks: tracks ?? this.tracks,
      currentIndex: currentIndex ?? this.currentIndex,
      sourceLabel: sourceLabel ?? this.sourceLabel,
      shuffleEnabled: shuffleEnabled ?? this.shuffleEnabled,
      repeatMode: repeatMode ?? this.repeatMode,
      autoplayRadioEnabled: autoplayRadioEnabled ?? this.autoplayRadioEnabled,
      isLoadingTrack: isLoadingTrack ?? this.isLoadingTrack,
      isCurrentLiked: isCurrentLiked ?? this.isCurrentLiked,
      currentLyrics: clearLyrics ? null : (currentLyrics ?? this.currentLyrics),
      lyricsLoading: lyricsLoading ?? this.lyricsLoading,
      bestPartMs: clearBestPart ? null : (bestPartMs ?? this.bestPartMs),
      sleepTimerRemaining: clearSleepTimer
          ? null
          : (sleepTimerRemaining ?? this.sleepTimerRemaining),
      sleepAtEndOfTrack: sleepAtEndOfTrack ?? this.sleepAtEndOfTrack,
      lastErrorMessage:
          clearError ? null : (lastErrorMessage ?? this.lastErrorMessage),
      restoredPositionMs: restoredPositionMs ?? this.restoredPositionMs,
    );
  }
}

/// Manages the active playback queue, Autoplay Radio, 75%-mark prefetching,
/// Sleep Timer, Drift `QUEUE_STATE` session restore, synced lyrics, Best Part
/// resolution, and resilient error auto-skip.
class QueueController extends Notifier<PlaybackQueueState> {
  static const int _maxConsecutiveErrors = 3;

  final List<StreamSubscription<dynamic>> _subs = [];
  Timer? _sleepTicker;
  Timer? _sessionSaveDebounce;
  String? _prefetchedTrackId;
  int _consecutiveErrors = 0;
  int _midSongRecoveries = 0;
  bool _advancing = false;
  bool _recovering = false;
  bool _restoredOnce = false;

  @override
  PlaybackQueueState build() {
    ref.onDispose(_cleanup);
    _attachPlayerListeners();
    if (!_restoredOnce) {
      _restoredOnce = true;
      Future.microtask(restoreLastSession);
    }
    return const PlaybackQueueState();
  }

  void _cleanup() {
    _sleepTicker?.cancel();
    _sessionSaveDebounce?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
  }

  void _attachPlayerListeners() {
    final core = ref.read(playerCoreProvider);
    if (core == null) return;

    // 1. Auto-advance on genuine track completion; recover on premature EOF!
    _subs.add(
      core.player.stream.completed.listen((completed) {
        if (!completed || _advancing || _recovering) return;

        final pos = core.player.state.playback.position;
        final dur = core.player.state.playback.duration;
        final isPrematureEof = dur.inSeconds > 20 &&
            pos.inSeconds > 5 &&
            pos < dur - const Duration(seconds: 8);

        if (isPrematureEof &&
            _midSongRecoveries < 2 &&
            state.currentTrack != null) {
          unawaited(_recoverPrematureEof(pos));
          return;
        }

        if (state.sleepAtEndOfTrack) {
          cancelSleepTimer();
          unawaited(core.pause());
          return;
        }
        unawaited(skipNext(fromCompletion: true));
      }),
    );

    // 2. Prefetch next track at 75% progress & periodically persist position.
    _subs.add(
      core.player.stream.position.listen((pos) {
        final dur = core.player.state.playback.duration;
        if (dur.inMilliseconds > 15000 &&
            pos.inMilliseconds >= (dur.inMilliseconds * 0.75).round()) {
          _maybePrefetchNext();
        }
        _scheduleSessionSave(pos.inMilliseconds);
      }),
    );

    // 3. OS Media Session / Bluetooth / Windows SMTC transport commands.
    _subs.add(
      core.player.stream.mediaSessionCommands.listen((cmd) {
        switch (cmd) {
          case MediaSessionCommandNext():
            unawaited(skipNext());
            break;
          case MediaSessionCommandPrevious():
            unawaited(skipPrevious());
            break;
          case MediaSessionCommandLike():
            unawaited(toggleLikeCurrent());
            break;
          default:
            break;
        }
      }),
    );
  }

  void _maybePrefetchNext() {
    final nextIdx = state.computeNextIndex();
    if (nextIdx == null || nextIdx == state.currentIndex) return;
    final nextTrack = state.tracks[nextIdx];
    if (_prefetchedTrackId == nextTrack.id) return;
    _prefetchedTrackId = nextTrack.id;

    final core = ref.read(playerCoreProvider);
    if (core == null) return;
    final settings = ref.read(appSettingsProvider);
    unawaited(() async {
      final quality = await ref
          .read(networkQualityServiceProvider)
          .resolveQualityForCurrentNetwork(settings);
      await core.prefetchTrack(nextTrack.id, quality: quality);
    }());
  }

  /// Replaces the queue with [tracks] and starts playing at [startIndex].
  Future<void> playTrackList(
    List<MusicTrack> tracks, {
    int startIndex = 0,
    String sourceLabel = 'Songs',
  }) async {
    if (tracks.isEmpty) return;
    final safeIdx = startIndex.clamp(0, tracks.length - 1);
    _consecutiveErrors = 0;
    _prefetchedTrackId = null;

    state = state.copyWith(
      tracks: List<MusicTrack>.unmodifiable(tracks),
      currentIndex: safeIdx,
      sourceLabel: sourceLabel,
      clearError: true,
      restoredPositionMs: 0,
    );
    await _loadAndPlayIndex(safeIdx);
  }

  /// Plays a single track (and seeds autoplay radio if enabled).
  Future<void> playSingle(
    MusicTrack track, {
    String sourceLabel = 'Search',
  }) async {
    await playTrackList([track], startIndex: 0, sourceLabel: sourceLabel);
  }

  void playNext(MusicTrack track) {
    final list = List<MusicTrack>.from(state.tracks);
    if (list.isEmpty) {
      unawaited(playSingle(track));
      return;
    }
    final insertIdx = (state.currentIndex + 1).clamp(0, list.length);
    list.insert(insertIdx, track);
    state = state.copyWith(tracks: List<MusicTrack>.unmodifiable(list));
    _persistSessionNow();
  }

  void addToQueue(MusicTrack track) {
    final list = List<MusicTrack>.from(state.tracks)..add(track);
    state = state.copyWith(tracks: List<MusicTrack>.unmodifiable(list));
    _persistSessionNow();
  }

  void removeAt(int index) {
    if (index < 0 || index >= state.tracks.length) return;
    final list = List<MusicTrack>.from(state.tracks)..removeAt(index);
    int nextCurrent = state.currentIndex;
    if (list.isEmpty) {
      nextCurrent = -1;
      unawaited(ref.read(playerCoreProvider)?.stop());
    } else if (index < nextCurrent) {
      nextCurrent -= 1;
    } else if (index == nextCurrent) {
      nextCurrent = nextCurrent.clamp(0, list.length - 1);
      state = state.copyWith(
        tracks: List<MusicTrack>.unmodifiable(list),
        currentIndex: nextCurrent,
      );
      unawaited(_loadAndPlayIndex(nextCurrent));
      return;
    }
    state = state.copyWith(
      tracks: List<MusicTrack>.unmodifiable(list),
      currentIndex: nextCurrent,
    );
    _persistSessionNow();
  }

  /// Drag-and-drop reorder used by `ReorderableListView` in the Queue sheet.
  void reorder(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= state.tracks.length) return;
    if (newIndex > oldIndex) newIndex -= 1;
    if (newIndex < 0 || newIndex >= state.tracks.length) return;
    if (oldIndex == newIndex) return;

    final list = List<MusicTrack>.from(state.tracks);
    final moved = list.removeAt(oldIndex);
    list.insert(newIndex, moved);

    int newCurrent = state.currentIndex;
    if (oldIndex == state.currentIndex) {
      newCurrent = newIndex;
    } else if (oldIndex < state.currentIndex && newIndex >= state.currentIndex) {
      newCurrent -= 1;
    } else if (oldIndex > state.currentIndex && newIndex <= state.currentIndex) {
      newCurrent += 1;
    }

    state = state.copyWith(
      tracks: List<MusicTrack>.unmodifiable(list),
      currentIndex: newCurrent,
    );
    _persistSessionNow();
  }

  Future<void> jumpToIndex(int index) async {
    if (index < 0 || index >= state.tracks.length) return;
    _consecutiveErrors = 0;
    state = state.copyWith(currentIndex: index, clearError: true);
    await _loadAndPlayIndex(index);
  }

  Future<void> skipNext({bool fromCompletion = false}) async {
    if (_advancing) return;
    _advancing = true;
    try {
      int? nextIdx = state.computeNextIndex();

      // Autoplay Radio when reaching the end of the queue.
      if (nextIdx == null &&
          state.autoplayRadioEnabled &&
          state.currentTrack?.effectiveVideoId != null) {
        final appended = await _appendAutoplayRadio(
          state.currentTrack!.effectiveVideoId!,
        );
        if (appended > 0) {
          nextIdx = state.currentIndex + 1;
        }
      }

      if (nextIdx == null) {
        if (!fromCompletion) {
          await ref.read(playerCoreProvider)?.seek(Duration.zero);
        }
        return;
      }

      state = state.copyWith(currentIndex: nextIdx, clearError: true);
      await _loadAndPlayIndex(nextIdx);
    } finally {
      _advancing = false;
    }
  }

  Future<void> skipPrevious() async {
    final core = ref.read(playerCoreProvider);
    if (core != null && core.player.state.playback.position.inSeconds >= 3) {
      await core.seek(Duration.zero);
      return;
    }
    final prevIdx = state.computePreviousIndex();
    if (prevIdx == null) return;
    state = state.copyWith(currentIndex: prevIdx, clearError: true);
    await _loadAndPlayIndex(prevIdx);
  }

  Future<void> jumpToBestPart() async {
    final ms = state.bestPartMs;
    if (ms == null || ms <= 5000) return;
    await ref.read(playerCoreProvider)?.seek(Duration(milliseconds: ms));
  }

  void toggleShuffle() {
    state = state.copyWith(shuffleEnabled: !state.shuffleEnabled);
    _persistSessionNow();
  }

  void cycleRepeatMode() {
    final next = switch (state.repeatMode) {
      QueueRepeatMode.off => QueueRepeatMode.all,
      QueueRepeatMode.all => QueueRepeatMode.one,
      QueueRepeatMode.one => QueueRepeatMode.off,
    };
    state = state.copyWith(repeatMode: next);
    _persistSessionNow();
  }

  void toggleAutoplayRadio() {
    state = state.copyWith(autoplayRadioEnabled: !state.autoplayRadioEnabled);
  }

  Future<void> toggleLikeCurrent() async {
    final track = state.currentTrack;
    if (track == null) return;
    final db = ref.read(appDatabaseProvider);
    if (db == null) {
      state = state.copyWith(isCurrentLiked: !state.isCurrentLiked);
      return;
    }
    await db.upsertMusicTrack(track);
    final liked = await db.toggleTrackLike(track.id);
    state = state.copyWith(isCurrentLiked: liked);
  }

  /// Sets a countdown sleep timer or pauses at the end of the current track.
  void setSleepTimer(Duration? duration, {bool endOfTrack = false}) {
    _sleepTicker?.cancel();
    if (endOfTrack) {
      state = state.copyWith(
        clearSleepTimer: true,
        sleepAtEndOfTrack: true,
      );
      return;
    }
    if (duration == null || duration <= Duration.zero) {
      cancelSleepTimer();
      return;
    }

    state = state.copyWith(
      sleepTimerRemaining: duration,
      sleepAtEndOfTrack: false,
    );
    _sleepTicker = Timer.periodic(const Duration(seconds: 1), (timer) {
      final remaining = state.sleepTimerRemaining;
      if (remaining == null) {
        timer.cancel();
        return;
      }
      final next = remaining - const Duration(seconds: 1);
      if (next <= Duration.zero) {
        timer.cancel();
        state = state.copyWith(clearSleepTimer: true, sleepAtEndOfTrack: false);
        unawaited(ref.read(playerCoreProvider)?.pause());
      } else {
        state = state.copyWith(sleepTimerRemaining: next);
      }
    });
  }

  void cancelSleepTimer() {
    _sleepTicker?.cancel();
    state = state.copyWith(clearSleepTimer: true, sleepAtEndOfTrack: false);
  }

  void clearError() {
    if (state.lastErrorMessage != null) {
      state = state.copyWith(clearError: true);
    }
  }

  Future<void> _recoverPrematureEof(Duration resumePos) async {
    if (_recovering) return;
    final track = state.currentTrack;
    final core = ref.read(playerCoreProvider);
    if (track == null || core == null) return;

    _recovering = true;
    _midSongRecoveries += 1;
    try {
      final settings = ref.read(appSettingsProvider);
      final quality = await ref
          .read(networkQualityServiceProvider)
          .resolveQualityForCurrentNetwork(settings);
      await core.playMusicTrack(track, quality: quality, forceRefresh: true);
      await Future<void>.delayed(const Duration(milliseconds: 350));
      await core.seek(resumePos);
    } catch (_) {
      // If recovery fails, allow normal skip.
    } finally {
      _recovering = false;
    }
  }

  Future<void> _loadAndPlayIndex(int index) async {
    if (index < 0 || index >= state.tracks.length) return;
    final track = state.tracks[index];
    final core = ref.read(playerCoreProvider);
    _prefetchedTrackId = null;
    _midSongRecoveries = 0;

    state = state.copyWith(
      isLoadingTrack: true,
      clearLyrics: true,
      clearBestPart: true,
      lyricsLoading: true,
    );

    // Load persisted like state from Drift SQLite.
    final db = ref.read(appDatabaseProvider);
    if (db != null) {
      final dbTrack = await db.getTrackById(track.id);
      if (state.currentTrack?.id == track.id) {
        state = state.copyWith(isCurrentLiked: dbTrack?.isLiked ?? track.isLiked);
      }
    }

    if (core != null) {
      try {
        final settings = ref.read(appSettingsProvider);
        final quality = await ref
            .read(networkQualityServiceProvider)
            .resolveQualityForCurrentNetwork(settings);
        await core.playMusicTrack(track, quality: quality);
        _consecutiveErrors = 0;
        if (state.currentTrack?.id == track.id) {
          state = state.copyWith(isLoadingTrack: false, clearError: true);
        }
        _persistSessionNow();
      } catch (e) {
        _consecutiveErrors += 1;
        state = state.copyWith(
          isLoadingTrack: false,
          lastErrorMessage:
              'Skipped "${track.title}" (unavailable or network error)',
        );
        if (_consecutiveErrors < _maxConsecutiveErrors &&
            state.computeNextIndex() != null) {
          await Future<void>.delayed(const Duration(milliseconds: 350));
          await skipNext();
        }
        return;
      }
    } else {
      state = state.copyWith(isLoadingTrack: false);
    }

    // Fetch synced lyrics + 4-step Best Part asynchronously without blocking audio.
    unawaited(_fetchLyricsAndBestPart(track));
  }

  Future<void> _fetchLyricsAndBestPart(MusicTrack track) async {
    final lyricsSvc = ref.read(lyricsServiceProvider);
    final bestPartSvc = ref.read(bestPartResolverProvider);
    final lyricsPref = ref.read(appSettingsProvider).lyricsSource;

    final lyrics = await lyricsSvc.getLyrics(track, preference: lyricsPref);
    if (state.currentTrack?.id != track.id) return;
    state = state.copyWith(currentLyrics: lyrics, lyricsLoading: false);

    final bestMs = await bestPartSvc.resolve(track, lyrics: lyrics);
    if (state.currentTrack?.id != track.id) return;
    state = state.copyWith(bestPartMs: bestMs);
  }

  Future<int> _appendAutoplayRadio(String seedVideoId) async {
    final client = ref.read(innerTubeClientProvider);
    if (client == null) return 0;
    try {
      final radio = await client.getNextRadio(seedVideoId);
      final existingIds = state.tracks.map((t) => t.id).toSet();
      final fresh = radio.where((t) => !existingIds.contains(t.id)).toList();
      if (fresh.isEmpty) return 0;
      state = state.copyWith(
        tracks: List<MusicTrack>.unmodifiable([...state.tracks, ...fresh]),
      );
      _persistSessionNow();
      return fresh.length;
    } catch (_) {
      return 0;
    }
  }

  // ── SESSION PERSISTENCE & RESTORE (QUEUE_STATE) ───────────────────────────

  void _scheduleSessionSave(int positionMs) {
    if (_sessionSaveDebounce?.isActive == true) return;
    _sessionSaveDebounce = Timer(const Duration(seconds: 5), () {
      _persistSessionNow(positionMs: positionMs);
    });
  }

  void _persistSessionNow({int? positionMs}) {
    final db = ref.read(appDatabaseProvider);
    if (db == null || state.tracks.isEmpty) return;
    final pos = positionMs ??
        ref.read(playerCoreProvider)?.player.state.playback.position.inMilliseconds ??
        0;
    unawaited(
      db.saveQueueSession(
        SavedQueueSession(
          trackIds: state.tracks.map((t) => t.id).toList(),
          currentIndex: state.currentIndex.clamp(0, state.tracks.length - 1),
          positionMs: pos,
          shuffleEnabled: state.shuffleEnabled,
          repeatMode: state.repeatMode.name,
        ),
      ),
    );
  }

  /// Restores the last queue, current track, and seekbar position in PAUSED
  /// state on app relaunch (never blasts audio unexpectedly on startup).
  Future<void> restoreLastSession() async {
    final db = ref.read(appDatabaseProvider);
    if (db == null || state.tracks.isNotEmpty) return;
    try {
      final saved = await db.loadQueueSession();
      if (saved == null || saved.trackIds.isEmpty) return;

      final restoredTracks = <MusicTrack>[];
      for (final id in saved.trackIds) {
        final row = await db.getTrackById(id);
        if (row != null) {
          restoredTracks.add(
            MusicTrack(
              id: row.id,
              source: row.source,
              videoId: row.videoId,
              title: row.title,
              artistDisplay: row.artistDisplay,
              albumId: row.albumId,
              durationMs: row.durationMs,
              thumbnailUrl: row.thumbnailUrl,
              bestPartMs: row.bestPartMs,
              isLiked: row.isLiked,
            ),
          );
        }
      }
      if (restoredTracks.isEmpty) return;

      final idx = saved.currentIndex.clamp(0, restoredTracks.length - 1);
      final repeat = QueueRepeatMode.values.firstWhere(
        (m) => m.name == saved.repeatMode,
        orElse: () => QueueRepeatMode.off,
      );

      state = state.copyWith(
        tracks: List<MusicTrack>.unmodifiable(restoredTracks),
        currentIndex: idx,
        shuffleEnabled: saved.shuffleEnabled,
        repeatMode: repeat,
        isCurrentLiked: restoredTracks[idx].isLiked,
        bestPartMs: restoredTracks[idx].bestPartMs,
        restoredPositionMs: saved.positionMs,
      );
    } catch (_) {
      // Session restore errors fail silently on startup.
    }
  }
}

final lyricsServiceProvider = Provider<LyricsService>((ref) {
  return LyricsService(database: ref.watch(appDatabaseProvider));
});

final bestPartResolverProvider = Provider<BestPartResolver>((ref) {
  return BestPartResolver(
    innerTube: ref.watch(innerTubeClientProvider),
    database: ref.watch(appDatabaseProvider),
  );
});

final queueControllerProvider =
    NotifierProvider<QueueController, PlaybackQueueState>(
  QueueController.new,
);
