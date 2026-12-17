import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/models/music_models.dart';
import '../../core/providers/player_providers.dart';
import '../../core/settings/app_settings.dart';
import '../audio/queue_controller.dart';
import '../lyrics/lyrics_provider.dart';
import '../stream/stream_resolver.dart';

enum DownloadJobStatus { downloading, completed, failed }

class DownloadJobState {
  const DownloadJobState({
    required this.trackId,
    required this.title,
    required this.progress,
    required this.status,
    this.error,
  });

  final String trackId;
  final String title;
  final double progress;
  final DownloadJobStatus status;
  final String? error;
}

/// Manages offline audio downloads into app-specific scoped storage, downloads
/// album artwork (`DOWNLOADS.artworkPath`), and proactively caches synced lyrics
/// into Drift `LYRICS_CACHE` so downloaded tracks work 100% offline.
class DownloadManager extends Notifier<Map<String, DownloadJobState>> {
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 30),
    ),
  );

  @override
  Map<String, DownloadJobState> build() {
    ref.onDispose(_dio.close);
    return const {};
  }

  bool isDownloading(String trackId) =>
      state[trackId]?.status == DownloadJobStatus.downloading;

  /// Downloads [track] (audio + cover artwork + synced lyrics) to app storage.
  Future<bool> downloadTrack(MusicTrack track) async {
    final db = ref.read(appDatabaseProvider);
    if (db == null) return false;
    if (isDownloading(track.id)) return false;

    final videoId = track.effectiveVideoId;
    if (videoId == null) return false;

    _setJob(
      DownloadJobState(
        trackId: track.id,
        title: track.title,
        progress: 0.02,
        status: DownloadJobStatus.downloading,
      ),
    );

    try {
      await db.upsertMusicTrack(track);

      final settings = ref.read(appSettingsProvider);
      final quality = await ref
          .read(networkQualityServiceProvider)
          .resolveQualityForCurrentNetwork(settings);

      final resolver = StreamResolver(
        localPathLookup: db.resolveLocalPlayablePath,
      );
      final resolved = await resolver.resolve(videoId, quality: quality);
      resolver.dispose();

      final supportDir = await getApplicationSupportDirectory();
      final audioDir = Directory(p.join(supportDir.path, 'vibenova_downloads'));
      final artDir = Directory(p.join(supportDir.path, 'vibenova_artwork'));
      await audioDir.create(recursive: true);
      await artDir.create(recursive: true);

      final ext = resolved.mimeType.contains('mp4') ? 'm4a' : 'webm';
      final safeId = track.id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final audioPath = p.join(audioDir.path, '$safeId.$ext');
      final audioFile = File(audioPath);

      // Stream audio in 512 KB bounded chunks so googlevideo serves 100% cleanly.
      final uri = Uri.parse(resolved.url);
      final totalLen = int.tryParse(uri.queryParameters['clen'] ?? '') ?? 0;
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 15);
      final sink = audioFile.openWrite();
      int received = 0;
      const chunkBytes = 512 * 1024;

      try {
        while (totalLen == 0 || received < totalLen) {
          final end = totalLen > 0 && (received + chunkBytes - 1) >= totalLen
              ? totalLen - 1
              : received + chunkBytes - 1;
          final req = await client.getUrl(uri);
          req.headers.set(HttpHeaders.rangeHeader, 'bytes=$received-$end');
          resolved.headers.forEach(req.headers.set);
          final res = await req.close();
          if (res.statusCode != HttpStatus.ok &&
              res.statusCode != HttpStatus.partialContent) {
            await res.drain<void>();
            throw HttpException('Upstream returned HTTP ${res.statusCode}');
          }
          int got = 0;
          await for (final chunk in res) {
            sink.add(chunk);
            got += chunk.length;
          }
          received += got;
          if (totalLen > 0) {
            _setJob(
              DownloadJobState(
                trackId: track.id,
                title: track.title,
                progress: (received / totalLen).clamp(0.05, 0.92),
                status: DownloadJobStatus.downloading,
              ),
            );
          }
          if (got == 0 || totalLen == 0) break;
        }
        await sink.flush();
      } finally {
        await sink.close();
        client.close(force: true);
      }

      if (received == 0) {
        if (await audioFile.exists()) await audioFile.delete();
        throw StateError('Downloaded 0 bytes');
      }

      // Download cover artwork for offline display (best-effort).
      String? artworkPath;
      final thumbUrl = track.thumbnailUrl ?? resolved.thumbnailUrl;
      if (thumbUrl != null && thumbUrl.startsWith('http')) {
        try {
          final targetArt = p.join(artDir.path, '$safeId.jpg');
          await _dio.download(thumbUrl, targetArt);
          if (await File(targetArt).exists()) {
            artworkPath = targetArt;
          }
        } catch (_) {}
      }

      // Proactively fetch & cache synced lyrics into Drift LYRICS_CACHE.
      try {
        final LyricsService lyricsSvc = ref.read(lyricsServiceProvider);
        await lyricsSvc.getLyrics(track);
      } catch (_) {}

      await db.upsertDownload(
        trackId: track.id,
        filePath: audioPath,
        artworkPath: artworkPath,
        fileSizeBytes: received,
        quality: quality.name,
        status: 'completed',
        progress: 1.0,
      );

      _setJob(
        DownloadJobState(
          trackId: track.id,
          title: track.title,
          progress: 1.0,
          status: DownloadJobStatus.completed,
        ),
      );
      return true;
    } catch (e) {
      _setJob(
        DownloadJobState(
          trackId: track.id,
          title: track.title,
          progress: 0.0,
          status: DownloadJobStatus.failed,
          error: '$e',
        ),
      );
      return false;
    }
  }

  Future<void> removeDownload(String trackId) async {
    final db = ref.read(appDatabaseProvider);
    if (db == null) return;
    final existing = await db.getDownload(trackId);
    if (existing != null) {
      try {
        final f = File(existing.filePath);
        if (await f.exists()) await f.delete();
      } catch (_) {}
      if (existing.artworkPath != null) {
        try {
          final af = File(existing.artworkPath!);
          if (await af.exists()) await af.delete();
        } catch (_) {}
      }
    }
    await db.deleteDownload(trackId);
    final updated = Map<String, DownloadJobState>.from(state)..remove(trackId);
    state = updated;
  }

  void _setJob(DownloadJobState job) {
    state = {...state, job.trackId: job};
  }
}

final downloadManagerProvider =
    NotifierProvider<DownloadManager, Map<String, DownloadJobState>>(
  DownloadManager.new,
);
