import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart';

import '../../core/database/app_database.dart';
import '../../core/models/music_models.dart';
import '../stream/local_stream_proxy.dart';
import '../stream/stream_resolver.dart';
import '../stream/stream_source.dart';
import 'dsp_controller.dart';

/// Platform-agnostic playback core wrapping `mpv_audio_kit` (`libmpv` v0.42+),
/// [StreamResolver], [LocalStreamProxy], optional [AppDatabase], and
/// [VibeNovaDspController].
class VibeNovaPlayerCore {
  VibeNovaPlayerCore({
    StreamResolver? streamResolver,
    AppDatabase? database,
  })  : _database = database,
        _streamResolver = streamResolver ??
            StreamResolver(
              localPathLookup: database?.resolveLocalPlayablePath,
            ),
        player = Player(
          configuration: const PlayerConfiguration(
            logLevel: LogLevel.warn,
          ),
        ) {
    dsp = VibeNovaDspController(player);
    _errorSub = player.stream.error.listen((err) {
      debugPrint('VibeNovaPlayerCore mpv error: ${err.message}');
    });
    unawaited(_initDefaults());
  }

  final Player player;
  final AppDatabase? _database;
  final StreamResolver _streamResolver;
  final LocalStreamProxy _streamProxy = LocalStreamProxy();
  late final VibeNovaDspController dsp;
  StreamSubscription<PlayerError>? _errorSub;

  final StreamController<ResolvedAudioStream?> _currentStreamController =
      StreamController<ResolvedAudioStream?>.broadcast();
  ResolvedAudioStream? _currentStream;

  ResolvedAudioStream? get currentStream => _currentStream;
  Stream<ResolvedAudioStream?> get currentStreamChanges =>
      _currentStreamController.stream;

  Future<void> _initDefaults() async {
    await player.setGapless(Gapless.yes);
    await player.setPitchCorrection(true);
    // Harden libmpv HTTP buffering & stall recovery against transient drops.
    try {
      await player.setCache(
        const CacheSettings(
          mode: Cache.yes,
          pause: true,
          pauseWait: Duration(seconds: 2),
        ),
      );
      await player.setDemuxer(
        const DemuxerSettings(
          maxBytes: 32 * 1024 * 1024,
          maxBackBytes: 16 * 1024 * 1024,
          readahead: Duration(seconds: 60),
        ),
      );
    } catch (_) {}
  }

  /// Opens [stream] in `libmpv`, routing remote HTTP(S) YouTube streams
  /// through [LocalStreamProxy] so `googlevideo.com` serves HTTP 206 chunks
  /// cleanly on both Windows and Android.
  Future<void> _openResolvedStream(
    ResolvedAudioStream stream, {
    String? albumTitle,
  }) async {
    final isHttp = stream.url.startsWith('http://') ||
        stream.url.startsWith('https://');

    final String playbackUri = isHttp
        ? await _streamProxy.registerStream(
            stream.url,
            mimeType: stream.mimeType,
            headers: stream.headers,
          )
        : stream.url;

    await player.open(
      Media(
        playbackUri,
        extras: {
          'title': stream.title ?? stream.videoId,
          'artist': stream.artist ?? 'YouTube Music',
          if (albumTitle != null && albumTitle.isNotEmpty) 'album': albumTitle,
          if (stream.thumbnailUrl != null) 'art': stream.thumbnailUrl,
        },
      ),
      play: true,
    );
  }

  /// Resolves a rich [MusicTrack] (checking local files / downloads first),
  /// starts playback, publishes metadata to the OS media session, and logs
  /// the play event in Drift SQLite.
  Future<ResolvedAudioStream> playMusicTrack(
    MusicTrack track, {
    AudioQualityTier quality = AudioQualityTier.high,
    bool forceRefresh = false,
  }) async {
    final resolved = await _streamResolver.resolve(
      track.id,
      quality: quality,
      forceRefresh: forceRefresh,
    );
    final enriched = ResolvedAudioStream(
      videoId: track.id,
      url: resolved.url,
      mimeType: resolved.mimeType,
      bitrateKbps: resolved.bitrateKbps,
      sourceName: resolved.sourceName,
      qualityTier: resolved.qualityTier,
      expiresAt: resolved.expiresAt,
      title: track.title.isNotEmpty ? track.title : resolved.title,
      artist:
          track.artistDisplay.isNotEmpty ? track.artistDisplay : resolved.artist,
      duration: track.durationMs > 0 ? track.duration : resolved.duration,
      thumbnailUrl: track.thumbnailUrl ?? resolved.thumbnailUrl,
      headers: resolved.headers,
    );

    _currentStream = enriched;
    _currentStreamController.add(enriched);

    await _openResolvedStream(enriched, albumTitle: track.albumTitle);

    if (_database != null) {
      unawaited(() async {
        await _database.upsertMusicTrack(track);
        await _database.logListeningEvent(
          track.id,
          listenDurationMs: track.durationMs,
        );
      }());
    }

    return enriched;
  }

  /// Resolves raw [videoId] and starts ad-free direct audio playback.
  Future<ResolvedAudioStream> playYouTubeTrack(
    String videoId, {
    AudioQualityTier quality = AudioQualityTier.high,
  }) async {
    final resolved = await _streamResolver.resolve(videoId, quality: quality);
    _currentStream = resolved;
    _currentStreamController.add(resolved);

    await _openResolvedStream(resolved);

    if (_database != null) {
      final track = MusicTrack(
        id: videoId,
        videoId: videoId,
        title: resolved.title ?? videoId,
        artistDisplay: resolved.artist ?? 'YouTube Music',
        durationMs: resolved.duration?.inMilliseconds ?? 0,
        thumbnailUrl: resolved.thumbnailUrl,
      );
      unawaited(() async {
        await _database.upsertMusicTrack(track);
        await _database.logListeningEvent(
          track.id,
          listenDurationMs: track.durationMs,
        );
      }());
    }
    return resolved;
  }

  Future<void> prefetchTrack(
    String trackId, {
    required AudioQualityTier quality,
  }) =>
      _streamResolver.prefetch(trackId, quality: quality);

  void clearStreamCache() => _streamResolver.clearCache();

  Future<void> play() => player.play();
  Future<void> pause() => player.pause();
  Future<void> playOrPause() =>
      player.state.playback.playing ? player.pause() : player.play();
  Future<void> stop() => player.stop();
  Future<void> seek(Duration position) => player.seek(position);

  Future<void> dispose() async {
    await _errorSub?.cancel();
    dsp.dispose();
    _streamResolver.dispose();
    await _streamProxy.dispose();
    await _currentStreamController.close();
    await player.dispose();
  }
}
