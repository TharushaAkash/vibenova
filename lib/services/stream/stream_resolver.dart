import 'dart:async';
import 'dart:io';

import 'innertube_stream_source.dart';
import 'stream_source.dart';
import 'youtube_explode_source.dart';

typedef LocalPathLookup = Future<String?> Function(String trackId);
typedef FileExistsCheck = Future<bool> Function(String path);

/// Cache key pairing a track ID with its requested network quality tier so
/// switching Wi-Fi <-> Mobile Data never serves a mismatched prefetched URL.
class _StreamCacheKey {
  const _StreamCacheKey(this.videoId, this.quality);

  final String videoId;
  final AudioQualityTier quality;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _StreamCacheKey &&
          other.videoId == videoId &&
          other.quality == quality;

  @override
  int get hashCode => Object.hash(videoId, quality);
}

/// Hardened stream resolver:
/// 1. Local completed download / scanned local audio file (offline-ready)
/// 2. `(trackId, qualityTier)` memory cache refreshed ~10 min before URL `expire`
/// 3. Ordered `InnerTubeChainStreamSource` (`IOS -> ANDROID_VR -> TV -> WEB_REMIX`)
/// 4. Swappable `YoutubeExplodeStreamSource` fallback
class StreamResolver {
  StreamResolver({
    List<StreamSource>? sources,
    LocalPathLookup? localPathLookup,
    FileExistsCheck? fileExistsCheck,
  })  : _sources = sources ??
            [
              InnerTubeChainStreamSource(),
              YoutubeExplodeStreamSource(),
            ],
        _fileExistsCheck = fileExistsCheck ?? ((p) => File(p).exists()) {
    _localPathLookup = localPathLookup;
  }

  final List<StreamSource> _sources;
  late final LocalPathLookup? _localPathLookup;
  final FileExistsCheck _fileExistsCheck;
  final Map<_StreamCacheKey, ResolvedAudioStream> _cache = {};

  Future<ResolvedAudioStream> resolve(
    String trackId, {
    AudioQualityTier quality = AudioQualityTier.high,
    bool forceRefresh = false,
  }) async {
    // Priority 1: Local offline download or scanned local audio file.
    final lookup = _localPathLookup;
    if (lookup != null) {
      try {
        final localPath = await lookup(trackId);
        if (localPath != null &&
            localPath.isNotEmpty &&
            await _fileExistsCheck(localPath)) {
          return ResolvedAudioStream(
            videoId: trackId,
            url: Uri.file(localPath).toString(),
            mimeType: _guessMimeType(localPath),
            bitrateKbps: 0,
            sourceName: 'local_file',
            qualityTier: quality,
          );
        }
      } catch (_) {
        // Never allow a local DB lookup error to block remote streaming.
      }
    }

    // Priority 2: Valid cached stream URL keyed by (trackId, qualityTier).
    final key = _StreamCacheKey(trackId, quality);
    if (!forceRefresh) {
      final cached = _cache[key];
      if (cached != null && !cached.isExpiredOrNearExpiry()) {
        return cached;
      }
    }

    // Priority 3 & 4: Ordered swappable remote StreamSources.
    final errors = <String>[];
    for (final source in _sources) {
      try {
        final stream = await source.resolve(trackId, quality: quality);
        if (stream != null) {
          _cache[key] = stream;
          return stream;
        }
        errors.add('${source.name}: returned null');
      } catch (e) {
        errors.add('${source.name}: $e');
      }
    }

    throw StateError(
      'Failed to resolve audio stream for $trackId (${errors.join(' | ')})',
    );
  }

  /// Proactively warms the `(trackId, quality)` cache for the upcoming track
  /// in the queue so transitions start in `< 1 s`.
  Future<void> prefetch(
    String trackId, {
    required AudioQualityTier quality,
  }) async {
    try {
      await resolve(trackId, quality: quality);
    } catch (_) {
      // Prefetch failures are non-fatal; playback will retry when needed.
    }
  }

  String _guessMimeType(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.opus') || lower.endsWith('.webm')) return 'audio/webm';
    if (lower.endsWith('.m4a') || lower.endsWith('.mp4')) return 'audio/mp4';
    if (lower.endsWith('.flac')) return 'audio/flac';
    if (lower.endsWith('.wav')) return 'audio/wav';
    return 'audio/mpeg';
  }

  void clearCache() => _cache.clear();

  void dispose() {
    for (final source in _sources) {
      source.dispose();
    }
  }
}
