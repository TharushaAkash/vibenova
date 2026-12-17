import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';
import '../../core/models/music_models.dart';

/// Handles copying a track's YouTube Music URL to clipboard and launching the
/// user's companion **MP3-MP4 Downloader** app on Android & Windows.
///
/// If the companion app is not installed, displays a clean OLED prompt with
/// the official GitHub Releases download link.
class ExternalDownloaderService {
  static const String releaseUrl =
      'https://github.com/TharushaAkash/MP3-MP4-downloader/releases';

  static const MethodChannel _androidChannel =
      MethodChannel('com.vibenova.app/device_info');

  /// Opens an external HTTP(S) URL in the default system browser (Android & Windows).
  static Future<void> openBrowserUrl(String url) async {
    try {
      if (Platform.isWindows) {
        await Process.start('cmd', ['/c', 'start', '', url], runInShell: true);
      } else if (Platform.isAndroid) {
        await _androidChannel.invokeMethod<bool>('openUrl', {'url': url});
      }
    } catch (_) {}
  }

  /// Copies the song link, attempts to launch `MP3-MP4-downloader`, and if
  /// not installed shows a friendly dialog with the GitHub Releases link.
  static Future<void> handoffTrackDownload(
    BuildContext context,
    MusicTrack track,
  ) async {
    final vid = track.effectiveVideoId;
    final songUrl =
        vid != null ? 'https://music.youtube.com/watch?v=$vid' : track.title;

    await Clipboard.setData(ClipboardData(text: songUrl));

    bool launched = false;
    if (Platform.isAndroid) {
      try {
        launched = await _androidChannel.invokeMethod<bool>(
              'launchExternalDownloader',
              {'url': songUrl},
            ) ??
            false;
      } catch (_) {
        launched = false;
      }
    } else if (Platform.isWindows) {
      launched = await _tryLaunchWindowsDownloader();
    }

    if (!context.mounted) return;

    if (launched) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Song link copied & VeloGrab opened!'),
          backgroundColor: VibeColors.surfaceElevated,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // Companion app is not installed — show clean download prompt!
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: VibeColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Row(
          children: [
            Icon(Icons.download_for_offline_rounded, color: Color(0xFF2ED8C3)),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'VeloGrab Not Installed',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        content: const Text(
          'The song link has been copied to your clipboard.\n\n'
          'To download MP3/MP4 files, please install VeloGrab (MP3-MP4 Downloader) first.',
          style: TextStyle(
            color: VibeColors.textSecondary,
            fontSize: 13.5,
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              openBrowserUrl(releaseUrl);
            },
            icon: const Icon(Icons.open_in_new_rounded, size: 17),
            label: const Text('Download VeloGrab'),
          ),
        ],
      ),
    );
  }

  static Future<bool> _tryLaunchWindowsDownloader() async {
    final env = Platform.environment;
    final local = env['LOCALAPPDATA'];
    final pf = env['ProgramFiles'];
    final pf86 = env['ProgramFiles(x86)'];
    final user = env['USERPROFILE'];

    final candidates = <String>[
      // VeloGrab installs as `media_downloader.exe` (and also check `VeloGrab.exe`)
      if (local != null) '$local\\Programs\\VeloGrab\\media_downloader.exe',
      if (local != null) '$local\\Programs\\VeloGrab\\VeloGrab.exe',
      if (local != null) '$local\\VeloGrab\\media_downloader.exe',
      if (local != null) '$local\\VeloGrab\\VeloGrab.exe',
      if (pf != null) '$pf\\VeloGrab\\media_downloader.exe',
      if (pf != null) '$pf\\VeloGrab\\VeloGrab.exe',
      if (pf86 != null) '$pf86\\VeloGrab\\media_downloader.exe',
      if (pf86 != null) '$pf86\\VeloGrab\\VeloGrab.exe',
      if (user != null) '$user\\Desktop\\VeloGrab.exe',
      if (local != null)
        '$local\\Programs\\MP3-MP4-downloader\\MP3-MP4-downloader.exe',
      if (local != null)
        '$local\\Programs\\MP3-MP4-downloader\\media_downloader.exe',
      if (local != null) '$local\\MP3-MP4-downloader\\MP3-MP4-downloader.exe',
      if (pf != null) '$pf\\MP3-MP4-downloader\\MP3-MP4-downloader.exe',
      if (pf86 != null) '$pf86\\MP3-MP4-downloader\\MP3-MP4-downloader.exe',
      if (user != null) '$user\\Desktop\\MP3-MP4-downloader.exe',
    ];

    for (final path in candidates) {
      if (File(path).existsSync()) {
        try {
          await Process.start(path, const [], mode: ProcessStartMode.detached);
          return true;
        } catch (_) {}
      }
    }

    // Fallback 1: Desktop or Start Menu shortcut (`VeloGrab.lnk`)
    final shortcuts = <String>[
      if (user != null) '$user\\Desktop\\VeloGrab.lnk',
      if (env['APPDATA'] != null)
        '${env['APPDATA']}\\Microsoft\\Windows\\Start Menu\\Programs\\VeloGrab\\VeloGrab.lnk',
      if (env['APPDATA'] != null)
        '${env['APPDATA']}\\Microsoft\\Windows\\Start Menu\\Programs\\VeloGrab.lnk',
    ];
    for (final lnk in shortcuts) {
      if (File(lnk).existsSync()) {
        try {
          await Process.start(
            'cmd',
            ['/c', 'start', '', lnk],
            runInShell: true,
            mode: ProcessStartMode.detached,
          );
          return true;
        } catch (_) {}
      }
    }

    // Fallback 2: Query Windows Registry Uninstall key for custom install folder
    try {
      final res = await Process.run('powershell', [
        '-NoProfile',
        '-Command',
        r'''$k = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -match 'VeloGrab|MP3-MP4' } | Select-Object -First 1; if ($k.DisplayIcon) { Write-Output ($k.DisplayIcon -replace ',.*$','').Trim('"') }''',
      ]);
      final regPath = res.stdout.toString().trim();
      if (regPath.isNotEmpty && File(regPath).existsSync()) {
        await Process.start(regPath, const [], mode: ProcessStartMode.detached);
        return true;
      }
    } catch (_) {}

    return false;
  }
}
