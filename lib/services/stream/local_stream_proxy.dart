import 'dart:async';
import 'dart:io';

class _ProxyEntry {
  const _ProxyEntry({
    required this.targetUri,
    required this.headers,
    required this.totalLength,
    required this.mimeType,
  });

  final Uri targetUri;
  final Map<String, String> headers;
  final int? totalLength;
  final String mimeType;
}

/// Lightweight in-process `127.0.0.1` loopback Range proxy that pipes YouTube
/// `googlevideo.com` audio chunks through `dart:io`'s [HttpClient] into
/// `libmpv`, avoiding FFmpeg's direct HTTP 403 / TLS EOF failures on both
/// Windows and Android while preserving instant Range seeking and full-song
/// continuous playback without premature EOF.
class LocalStreamProxy {
  LocalStreamProxy({this.upstreamChunkBytes = 256 * 1024});

  /// Size of each upstream HTTP Range fetch to `googlevideo.com`.
  /// Bounded chunks prevent YouTube throttling while our loop feeds an
  /// unbroken byte stream to `libmpv` from `start` all the way to EOF.
  final int upstreamChunkBytes;

  HttpServer? _server;
  HttpClient? _httpClient;
  final Map<String, _ProxyEntry> _entries = {};
  final List<String> _entryOrder = [];
  int _counter = 0;

  bool get isRunning => _server != null;

  Future<void> _ensureStarted() async {
    if (_server != null) return;
    _httpClient = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..idleTimeout = const Duration(seconds: 30);
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server!.listen(_handleRequest);
  }

  /// Registers [remoteUrl] and returns a playable `http://127.0.0.1:<port>/...`
  /// URL for `libmpv`.
  Future<String> registerStream(
    String remoteUrl, {
    String mimeType = 'audio/webm',
    Map<String, String> headers = const {},
  }) async {
    await _ensureStarted();
    final targetUri = Uri.parse(remoteUrl);
    final totalLength = int.tryParse(targetUri.queryParameters['clen'] ?? '');

    final token = 's${++_counter}';
    _entries[token] = _ProxyEntry(
      targetUri: targetUri,
      headers: headers,
      totalLength: totalLength,
      mimeType: mimeType,
    );
    _entryOrder.add(token);

    // Keep last 8 stream tokens in memory.
    while (_entryOrder.length > 8) {
      final oldest = _entryOrder.removeAt(0);
      _entries.remove(oldest);
    }

    final ext = mimeType.contains('mp4') ? 'm4a' : 'webm';
    return 'http://127.0.0.1:${_server!.port}/$token.$ext';
  }

  /// Parses `Content-Range: bytes start-end/total` to discover exact file size
  /// when `clen` was not present in the URL query string.
  static int? parseTotalLengthFromContentRange(String? contentRange) {
    if (contentRange == null) return null;
    final slash = contentRange.lastIndexOf('/');
    if (slash < 0 || slash + 1 >= contentRange.length) return null;
    return int.tryParse(contentRange.substring(slash + 1).trim());
  }

  Future<void> _handleRequest(HttpRequest req) async {
    final seg = req.uri.pathSegments.isNotEmpty ? req.uri.pathSegments.first : '';
    final token = seg.split('.').first;
    final entry = _entries[token];
    if (entry == null) {
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
      return;
    }

    final client = _httpClient;
    if (client == null) {
      req.response.statusCode = HttpStatus.serviceUnavailable;
      await req.response.close();
      return;
    }

    final rangeHeader = req.headers.value(HttpHeaders.rangeHeader);
    int? totalLen = entry.totalLength;
    int start = 0;
    int? requestedEnd;

    if (rangeHeader != null && rangeHeader.startsWith('bytes=')) {
      final parts = rangeHeader.substring(6).split('-');
      start = int.tryParse(parts[0]) ?? 0;
      if (parts.length > 1 && parts[1].isNotEmpty) {
        requestedEnd = int.tryParse(parts[1]);
      }
    }

    if (totalLen != null && start >= totalLen) {
      req.response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
      req.response.headers
          .set(HttpHeaders.contentRangeHeader, 'bytes */$totalLen');
      await req.response.close();
      return;
    }

    // If total length is unknown, probe the first chunk to discover it via
    // Content-Range before writing response headers.
    HttpClientResponse? firstUpRes;
    try {
      final probeEnd = requestedEnd ?? (start + upstreamChunkBytes - 1);
      final clampedProbeEnd = (totalLen != null && probeEnd >= totalLen)
          ? totalLen - 1
          : probeEnd;
      firstUpRes = await _fetchChunkWithRetry(
        client,
        entry,
        start: start,
        end: clampedProbeEnd,
      );
      if (firstUpRes == null) {
        req.response.statusCode = HttpStatus.badGateway;
        await req.response.close();
        return;
      }

      totalLen ??= parseTotalLengthFromContentRange(
        firstUpRes.headers.value(HttpHeaders.contentRangeHeader),
      );

      final finalEnd = requestedEnd != null
          ? (totalLen != null && requestedEnd >= totalLen
              ? totalLen - 1
              : requestedEnd)
          : (totalLen != null ? totalLen - 1 : clampedProbeEnd);

      final totalResponseBytes = finalEnd - start + 1;

      // Write full continuous response headers for [start .. finalEnd].
      final isRangeReq = rangeHeader != null;
      req.response.bufferOutput = false;
      req.response.statusCode =
          isRangeReq ? HttpStatus.partialContent : HttpStatus.ok;
      req.response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
      req.response.headers.set(
        HttpHeaders.contentTypeHeader,
        firstUpRes.headers.value(HttpHeaders.contentTypeHeader) ??
            entry.mimeType,
      );
      if (totalLen != null) {
        req.response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-$finalEnd/$totalLen',
        );
      }
      req.response.headers.contentLength = totalResponseBytes;

      if (req.method == 'HEAD') {
        await firstUpRes.drain<void>();
        await req.response.close();
        return;
      }

      // Stream the first already-open upstream chunk immediately (unbuffered).
      int bytesSent = 0;
      await for (final data in firstUpRes) {
        req.response.add(data);
        bytesSent += data.length;
      }
      await req.response.flush();

      // Continuously fetch and pipe remaining bounded chunks until finalEnd!
      int cursor = start + bytesSent;
      while (cursor <= finalEnd) {
        final nextEnd = (cursor + upstreamChunkBytes - 1) <= finalEnd
            ? (cursor + upstreamChunkBytes - 1)
            : finalEnd;
        final chunkRes = await _fetchChunkWithRetry(
          client,
          entry,
          start: cursor,
          end: nextEnd,
          maxAttempts: 5,
        );
        if (chunkRes == null) {
          break;
        }
        int chunkBytes = 0;
        await for (final data in chunkRes) {
          req.response.add(data);
          chunkBytes += data.length;
        }
        await req.response.flush();
        if (chunkBytes == 0) {
          break;
        }
        cursor += chunkBytes;
      }

      await req.response.close();
    } catch (_) {
      // Client closed socket early (user sought or skipped track).
      try {
        await firstUpRes?.drain<void>();
      } catch (_) {}
      try {
        await req.response.close();
      } catch (_) {}
    }
  }

  Future<HttpClientResponse?> _fetchChunkWithRetry(
    HttpClient client,
    _ProxyEntry entry, {
    required int start,
    required int end,
    int maxAttempts = 3,
  }) async {
    for (int attempt = 0; attempt < maxAttempts; attempt++) {
      try {
        final upReq = await client.getUrl(entry.targetUri);
        upReq.headers.set(HttpHeaders.rangeHeader, 'bytes=$start-$end');
        for (final h in entry.headers.entries) {
          upReq.headers.set(h.key, h.value);
        }
        final upRes = await upReq.close();
        if (upRes.statusCode == HttpStatus.partialContent ||
            upRes.statusCode == HttpStatus.ok) {
          return upRes;
        }
        await upRes.drain<void>();
      } catch (_) {
        if (attempt + 1 < maxAttempts) {
          await Future<void>.delayed(Duration(milliseconds: 250 * (attempt + 1)));
        }
      }
    }
    return null;
  }

  Future<void> dispose() async {
    _entries.clear();
    _entryOrder.clear();
    await _server?.close(force: true);
    _server = null;
    _httpClient?.close(force: true);
    _httpClient = null;
  }
}
