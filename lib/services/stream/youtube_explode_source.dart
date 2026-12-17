import 'dart:async';

import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import 'stream_source.dart';

/// Primary swappable [StreamSource] backed by `youtube_explode_dart`.
class YoutubeExplodeStreamSource implements StreamSource {
  YoutubeExplodeStreamSource({YoutubeExplode? client})
      : _yt = client ?? YoutubeExplode();

  final YoutubeExplode _yt;

  @override
  String get name => 'youtube_explode_dart';

  @override
  Future<ResolvedAudioStream?> resolve(
    String videoId, {
    required AudioQualityTier quality,
  }) async {
    final results = await Future.wait([
      _yt.videos.get(videoId).timeout(const Duration(seconds: 6)),
      _yt.videos.streamsClient
          .getManifest(
            videoId,
            ytClients: [
              YoutubeApiClient.androidVr,
              YoutubeApiClient.ios,
            ],
          )
          .timeout(const Duration(seconds: 6)),
    ]);

    final video = results[0] as Video;
    final manifest = results[1] as StreamManifest;

    final audioStreams = manifest.audioOnly.toList();
    if (audioStreams.isEmpty) return null;

    audioStreams.sort(
      (a, b) => a.bitrate.bitsPerSecond.compareTo(b.bitrate.bitsPerSecond),
    );

    final AudioOnlyStreamInfo selected = switch (quality) {
      AudioQualityTier.low => audioStreams.first,
      AudioQualityTier.medium => _pickClosestBitrate(audioStreams, 130000),
      AudioQualityTier.high => audioStreams.last,
    };

    final url = selected.url.toString();
    return ResolvedAudioStream(
      videoId: videoId,
      url: url,
      mimeType: selected.codec.mimeType,
      bitrateKbps: (selected.bitrate.bitsPerSecond / 1000).round(),
      sourceName: name,
      qualityTier: quality,
      expiresAt: parseStreamExpire(url),
      title: video.title,
      artist: video.author,
      duration: video.duration,
      thumbnailUrl: video.thumbnails.highResUrl,
    );
  }

  AudioOnlyStreamInfo _pickClosestBitrate(
    List<AudioOnlyStreamInfo> streams,
    int targetBps,
  ) {
    return streams.reduce((best, candidate) {
      final bestDiff = (best.bitrate.bitsPerSecond - targetBps).abs();
      final candidateDiff = (candidate.bitrate.bitsPerSecond - targetBps).abs();
      return candidateDiff < bestDiff ? candidate : best;
    });
  }

  @override
  void dispose() {
    _yt.close();
  }
}
