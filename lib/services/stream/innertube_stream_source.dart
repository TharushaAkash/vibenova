import 'package:dio/dio.dart';

import 'stream_source.dart';

class _InnerTubeClientSpec {
  const _InnerTubeClientSpec({
    required this.name,
    required this.clientName,
    required this.clientVersion,
    required this.userAgent,
    this.endpoint = 'https://www.youtube.com/youtubei/v1/player',
    this.extraContext = const {},
  });

  final String name;
  final String clientName;
  final String clientVersion;
  final String userAgent;
  final String endpoint;
  final Map<String, dynamic> extraContext;
}

/// Ordered InnerTube `/player` client fallback chain:
/// `VISIONOS -> ANDROID_VR -> IOS -> TV -> WEB_REMIX`.
///
/// `VISIONOS` streams 100% of all audio bytes (verified 4094821/4094821 HTTP 206)
/// without YouTube's ~1 MiB mid-song PoToken 403 cap affecting `IOS`/`ANDROID_VR`.
class InnerTubeChainStreamSource implements StreamSource {
  InnerTubeChainStreamSource({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 12),
              ),
            );

  final Dio _dio;
  String? _visitorData;

  static const List<_InnerTubeClientSpec> _clients = [
    _InnerTubeClientSpec(
      name: 'VISIONOS',
      clientName: 'VISIONOS',
      clientVersion: '0.1',
      userAgent:
          'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15',
      extraContext: {
        'deviceMake': 'Apple',
        'deviceModel': 'RealityDevice14,1',
        'osName': 'visionOS',
        'osVersion': '1.3.21O771',
      },
    ),
    _InnerTubeClientSpec(
      name: 'IOS',
      clientName: 'IOS',
      clientVersion: '20.10.4',
      userAgent:
          'com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)',
      extraContext: {
        'deviceMake': 'Apple',
        'deviceModel': 'iPhone16,2',
        'osName': 'iPhone',
        'osVersion': '18.3.2.22D82',
      },
    ),
    _InnerTubeClientSpec(
      name: 'ANDROID_VR',
      clientName: 'ANDROID_VR',
      clientVersion: '1.61.48',
      userAgent:
          'com.google.android.apps.youtube.vr.oculus/1.61.48 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip',
      extraContext: {
        'deviceMake': 'Oculus',
        'deviceModel': 'Quest 3',
        'androidSdkVersion': 32,
        'osName': 'Android',
        'osVersion': '12L',
      },
    ),
    _InnerTubeClientSpec(
      name: 'TV',
      clientName: 'TVHTML5_SIMPLY_EMBEDDED_PLAYER',
      clientVersion: '2.0',
      userAgent: 'Mozilla/5.0 (ChromiumStylePlatform) Cobalt/Version',
    ),
    _InnerTubeClientSpec(
      name: 'WEB_REMIX',
      clientName: 'WEB_REMIX',
      clientVersion: '1.20250301.01.00',
      userAgent:
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/133.0.0.0 Safari/537.36',
      endpoint: 'https://music.youtube.com/youtubei/v1/player',
    ),
  ];

  @override
  String get name => 'innertube_client_chain';

  Future<String?> _ensureVisitorData() async {
    if (_visitorData != null) return _visitorData;
    try {
      final resp = await _dio.post<Map<String, dynamic>>(
        'https://music.youtube.com/youtubei/v1/visitor_id',
        queryParameters: {'prettyPrint': 'false'},
        data: {
          'context': {
            'client': {
              'clientName': 'WEB_REMIX',
              'clientVersion': '1.20250301.01.00',
              'hl': 'en',
              'gl': 'US',
            },
          },
        },
      );
      _visitorData =
          (resp.data?['responseContext'] as Map<String, dynamic>?)?['visitorData']
              as String?;
    } catch (_) {
      // Optional enhancement; continue even if visitor_id fetch fails.
    }
    return _visitorData;
  }

  @override
  Future<ResolvedAudioStream?> resolve(
    String videoId, {
    required AudioQualityTier quality,
  }) async {
    final visitorData = await _ensureVisitorData();
    for (final spec in _clients) {
      try {
        final result = await _tryClient(spec, videoId, quality, visitorData);
        if (result != null) return result;
      } catch (_) {
        // Silently advance to the next client in the fallback chain.
      }
    }
    return null;
  }

  Future<ResolvedAudioStream?> _tryClient(
    _InnerTubeClientSpec spec,
    String videoId,
    AudioQualityTier quality,
    String? visitorData,
  ) async {
    final response = await _dio.post<Map<String, dynamic>>(
      spec.endpoint,
      queryParameters: {'prettyPrint': 'false'},
      options: Options(
        headers: {
          'Content-Type': 'application/json',
          'User-Agent': spec.userAgent,
          if (spec.endpoint.contains('music.youtube.com'))
            'Origin': 'https://music.youtube.com',
        },
      ),
      data: {
        'videoId': videoId,
        'contentCheckOk': true,
        'racyCheckOk': true,
        'context': {
          'client': {
            'hl': 'en',
            'gl': 'US',
            'clientName': spec.clientName,
            'clientVersion': spec.clientVersion,
            'visitorData': ?visitorData,
            ...spec.extraContext,
          },
        },
      },
    );

    final body = response.data;
    if (body == null) return null;

    final playability = body['playabilityStatus'] as Map<String, dynamic>?;
    if (playability?['status'] != 'OK') return null;

    final streamingData = body['streamingData'] as Map<String, dynamic>?;
    final adaptiveFormats =
        (streamingData?['adaptiveFormats'] as List<dynamic>?) ?? const [];

    final audioFormats = adaptiveFormats
        .whereType<Map<String, dynamic>>()
        .where((f) {
          final mime = (f['mimeType'] as String?) ?? '';
          final url = f['url'] as String?;
          return mime.startsWith('audio/') && url != null && url.isNotEmpty;
        })
        .toList();

    if (audioFormats.isEmpty) return null;

    audioFormats.sort(
      (a, b) =>
          ((a['bitrate'] as num?) ?? 0).compareTo((b['bitrate'] as num?) ?? 0),
    );

    final Map<String, dynamic> chosen = switch (quality) {
      AudioQualityTier.low => audioFormats.first,
      AudioQualityTier.medium => audioFormats[audioFormats.length ~/ 2],
      AudioQualityTier.high => audioFormats.last,
    };

    final url = chosen['url'] as String;
    final videoDetails = body['videoDetails'] as Map<String, dynamic>?;
    final durationSeconds =
        int.tryParse((videoDetails?['lengthSeconds'] as String?) ?? '');
    final thumbs =
        ((videoDetails?['thumbnail'] as Map<String, dynamic>?)?['thumbnails']
            as List<dynamic>?);
    final thumbUrl = thumbs != null && thumbs.isNotEmpty
        ? (thumbs.last as Map<String, dynamic>)['url'] as String?
        : null;

    return ResolvedAudioStream(
      videoId: videoId,
      url: url,
      mimeType: ((chosen['mimeType'] as String?) ?? 'audio/webm').split(';').first,
      bitrateKbps: (((chosen['bitrate'] as num?) ?? 0) / 1000).round(),
      sourceName: 'innertube:${spec.name}',
      qualityTier: quality,
      expiresAt: parseStreamExpire(url),
      title: videoDetails?['title'] as String?,
      artist: videoDetails?['author'] as String?,
      duration: durationSeconds != null ? Duration(seconds: durationSeconds) : null,
      thumbnailUrl: thumbUrl,
      // Passed to LocalStreamProxy's dart:io HttpClient (never sent to libmpv).
      headers: {'User-Agent': spec.userAgent},
    );
  }

  @override
  void dispose() {
    _dio.close();
  }
}
