import 'package:dio/dio.dart';

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.latestVersion,
    required this.releaseUrl,
    required this.notes,
  });

  final String latestVersion;
  final String releaseUrl;
  final String notes;
}

/// Free (`$0`) GitHub Releases update checker serving as VibeNova's hotfix
/// channel when YouTube changes stream extraction. Fails silently offline.
class GitHubUpdateService {
  GitHubUpdateService({
    this.repoSlug = 'vibenova/vibenova',
    this.currentVersion = '1.0.0',
    Dio? dio,
  }) : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 5),
                receiveTimeout: const Duration(seconds: 6),
              ),
            );

  final String repoSlug;
  final String currentVersion;
  final Dio _dio;

  /// Compares semantic versions (`1.2.0 > 1.1.9`).
  static bool isNewerVersion(String latestRaw, String currentRaw) {
    List<int> parse(String v) => v
        .replaceFirst(RegExp(r'^v', caseSensitive: false), '')
        .split('+')
        .first
        .split('-')
        .first
        .split('.')
        .map((p) => int.tryParse(p) ?? 0)
        .toList();

    final a = parse(latestRaw);
    final b = parse(currentRaw);
    final len = a.length > b.length ? a.length : b.length;
    for (int i = 0; i < len; i++) {
      final av = i < a.length ? a[i] : 0;
      final bv = i < b.length ? b[i] : 0;
      if (av != bv) return av > bv;
    }
    return false;
  }

  Future<AppUpdateInfo?> checkForUpdate() async {
    try {
      final resp = await _dio.get<Map<String, dynamic>>(
        'https://api.github.com/repos/$repoSlug/releases/latest',
        options: Options(headers: {'Accept': 'application/vnd.github+json'}),
      );
      final data = resp.data;
      if (data == null) return null;
      final tag = (data['tag_name'] as String?)?.trim();
      final htmlUrl = (data['html_url'] as String?)?.trim();
      final body = (data['body'] as String?)?.trim() ?? '';
      if (tag == null || htmlUrl == null) return null;
      if (!isNewerVersion(tag, currentVersion)) return null;
      return AppUpdateInfo(
        latestVersion: tag,
        releaseUrl: htmlUrl,
        notes: body,
      );
    } catch (_) {
      return null;
    }
  }
}
