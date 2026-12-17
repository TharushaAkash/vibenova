/// Audio quality tier selected per network type (Wi-Fi vs Mobile Data).
enum AudioQualityTier {
  high,
  medium,
  low,
}

/// Removes HTTP headers whose values contain CR, LF, NUL, or comma characters
/// that libmpv's `http-header-fields` rejects to prevent header splitting.
Map<String, String> sanitizeMpvHeaders(Map<String, String> headers) {
  final sanitized = <String, String>{};
  for (final entry in headers.entries) {
    final k = entry.key;
    final v = entry.value;
    if (k.isEmpty || v.isEmpty) continue;
    final badKey =
        k.contains('\r') || k.contains('\n') || k.contains('\x00') || k.contains(',');
    final badVal =
        v.contains('\r') || v.contains('\n') || v.contains('\x00') || v.contains(',');
    if (!badKey && !badVal) {
      sanitized[k] = v;
    }
  }
  return sanitized;
}

/// Resolved playable audio stream with metadata and expiry timestamp.
class ResolvedAudioStream {
  const ResolvedAudioStream({
    required this.videoId,
    required this.url,
    required this.mimeType,
    required this.bitrateKbps,
    required this.sourceName,
    required this.qualityTier,
    this.expiresAt,
    this.title,
    this.artist,
    this.duration,
    this.thumbnailUrl,
    this.headers = const {},
  });

  final String videoId;
  final String url;
  final String mimeType;
  final int bitrateKbps;
  final String sourceName;
  final AudioQualityTier qualityTier;
  final DateTime? expiresAt;
  final String? title;
  final String? artist;
  final Duration? duration;
  final String? thumbnailUrl;
  final Map<String, String> headers;

  /// Returns true when the stream URL is within [refreshLeadTime] of expiring.
  bool isExpiredOrNearExpiry({
    DateTime? now,
    Duration refreshLeadTime = const Duration(minutes: 10),
  }) {
    final expiry = expiresAt;
    if (expiry == null) return false;
    final current = now ?? DateTime.now().toUtc();
    return !current.add(refreshLeadTime).isBefore(expiry);
  }
}

/// Parses the YouTube `expire` Unix-seconds query parameter from a stream URL.
DateTime? parseStreamExpire(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return null;
  final raw = uri.queryParameters['expire'];
  if (raw == null || raw.isEmpty) return null;
  final seconds = int.tryParse(raw);
  if (seconds == null || seconds <= 0) return null;
  return DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
}

/// Swappable abstraction over any YouTube audio stream extractor.
abstract class StreamSource {
  String get name;

  Future<ResolvedAudioStream?> resolve(
    String videoId, {
    required AudioQualityTier quality,
  });

  void dispose();
}
