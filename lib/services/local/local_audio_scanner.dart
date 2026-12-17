import 'dart:io';

import 'package:path/path.dart' as p;

import '../../core/database/app_database.dart';
import '../../core/models/music_models.dart';

/// Scans a local folder for audio files (`.mp3`, `.m4a`, `.flac`, `.ogg`,
/// `.opus`, `.wav`) and indexes them into Drift SQLite with deterministic
/// `local:<hash>` track IDs so they play seamlessly alongside YouTube tracks.
class LocalAudioScanner {
  static const Set<String> supportedExtensions = {
    '.mp3',
    '.m4a',
    '.flac',
    '.ogg',
    '.opus',
    '.wav',
    '.aac',
  };

  /// Deterministic FNV-1a 64-bit style hex ID in the form `local:<hash>`.
  static String buildLocalTrackId(String filePath, int fileSizeBytes) {
    final input = '${filePath.toLowerCase()}|$fileSizeBytes';
    int hash = 0x811c9dc5;
    for (final unit in input.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return 'local:${hash.toRadixString(16).padLeft(8, '0')}';
  }

  /// Parses `"Artist - Title.mp3"` or `"Title.mp3"` into `(title, artist)`.
  static ({String title, String artist}) parseFilenameMetadata(String filePath) {
    final base = p.basenameWithoutExtension(filePath).trim();
    final sepIdx = base.indexOf(' - ');
    if (sepIdx > 0 && sepIdx + 3 < base.length) {
      return (
        artist: base.substring(0, sepIdx).trim(),
        title: base.substring(sepIdx + 3).trim(),
      );
    }
    return (title: base.isEmpty ? 'Unknown Track' : base, artist: 'Local File');
  }

  /// Returns sensible default Music directories for the current OS.
  static List<String> defaultMusicDirectories() {
    if (Platform.isWindows) {
      final profile = Platform.environment['USERPROFILE'];
      if (profile != null && profile.isNotEmpty) {
        return [
          p.join(profile, 'Music'),
          p.join(profile, 'Downloads'),
        ];
      }
    } else if (Platform.isAndroid) {
      return [
        '/storage/emulated/0/Music',
        '/storage/emulated/0/Download',
      ];
    }
    return const [];
  }

  /// Scans [directoryPath] recursively and upserts all discovered audio files
  /// into [database]. Returns the count of indexed tracks.
  static Future<int> scanDirectory(
    String directoryPath,
    AppDatabase database,
  ) async {
    final dir = Directory(directoryPath);
    if (!await dir.exists()) return 0;

    int count = 0;
    try {
      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (entity is! File) continue;
        final ext = p.extension(entity.path).toLowerCase();
        if (!supportedExtensions.contains(ext)) continue;

        try {
          final stat = await entity.stat();
          final meta = parseFilenameMetadata(entity.path);
          final id = buildLocalTrackId(entity.path, stat.size);
          final track = MusicTrack(
            id: id,
            source: 'local',
            title: meta.title,
            artistDisplay: meta.artist,
          );
          await database.upsertLocalFile(
            track: track,
            localPath: entity.path,
            fileSizeBytes: stat.size,
            modifiedAt: stat.modified.toUtc(),
          );
          count++;
        } catch (_) {
          // Skip unreadable individual files cleanly.
        }
      }
    } catch (_) {
      // Directory access denied or scoped storage restriction.
    }
    return count;
  }
}
