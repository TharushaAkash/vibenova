import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'player_core.dart';

/// Windows media adapter connecting [VibeNovaPlayerCore] to native Windows SMTC
/// (via `mpv_audio_kit` — zero Rust dependency!), Win32 global media hotkeys,
/// and the Windows System Tray (`tray_manager` + `window_manager`).
class WindowsMediaAdapter {
  WindowsMediaAdapter(this._core);

  static const MethodChannel _channel =
      MethodChannel('com.vibenova.app/windows_media');

  final VibeNovaPlayerCore _core;
  final List<StreamSubscription<dynamic>> _subs = [];
  VoidCallback? onNext;
  VoidCallback? onPrevious;
  Window? _window;
  TrayIcon? _trayIcon;
  MenuItem? _playPauseItem;
  bool _trayReady = false;
  bool _quitting = false;

  bool get trayReady => _trayReady;

  static Future<WindowsMediaAdapter> init(VibeNovaPlayerCore core) async {
    final adapter = WindowsMediaAdapter(core);
    await adapter._setup();
    return adapter;
  }

  Future<void> _setup() async {
    if (!Platform.isWindows) return;

    // Enable native Windows SMTC (media flyout + artwork + transport buttons).
    try {
      await _core.player.setMediaSession(const MediaSession());
    } catch (e) {
      debugPrint('WindowsMediaAdapter: SMTC session warning: $e');
    }

    // Receive native Win32 global media-key events from `windows/runner`.
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'mediaPlayPause':
          await _core.playOrPause();
          break;
        case 'mediaPlay':
          await _core.play();
          break;
        case 'mediaPause':
          await _core.pause();
          break;
        case 'mediaStop':
          await _core.stop();
          break;
        case 'mediaNext':
          onNext?.call();
          break;
        case 'mediaPrev':
          onPrevious?.call();
          break;
      }
    });

    // Intercept window close so VibeNova minimizes to system tray while playing.
    try {
      _window = WindowManager.instance.getCurrent();
      _window?.title = 'VibeNova';
      _window?.minimumSize = const Size(900, 600).toNative();
      _window?.addListener((event) {
        if (event is WindowCloseRequestedEvent && !_quitting) {
          event.request.cancel();
          minimizeToTray();
        }
      });
    } catch (e) {
      debugPrint('WindowsMediaAdapter: WindowManager warning: $e');
    }

    // Initialize System Tray icon & context menu.
    try {
      final tray = TrayIcon.create();
      if (tray != null) {
        _trayIcon = tray;
        final icoPath =
            '${Directory.current.path}\\windows\\runner\\resources\\app_icon.ico';
        if (File(icoPath).existsSync()) {
          tray.icon = Image.fromFile(icoPath);
        }
        tray.setTooltip('VibeNova');

        tray.addListener((event) {
          if (event is TrayIconClickedEvent ||
              event is TrayIconDoubleClickedEvent) {
            restoreWindow();
          }
        });

        final menu = Menu.create();
        if (menu != null) {
          final showItem = MenuItem.createWithLabelAndType(
            'Show VibeNova',
            MenuItemType.normal,
          );
          showItem?.addListener((e) {
            if (e is MenuItemClickedEvent) restoreWindow();
          });
          if (showItem != null) menu.addItem(showItem);

          final playPauseItem = MenuItem.createWithLabelAndType(
            'Play / Pause',
            MenuItemType.normal,
          );
          playPauseItem?.addListener((e) {
            if (e is MenuItemClickedEvent) {
              unawaited(_core.playOrPause());
            }
          });
          _playPauseItem = playPauseItem;
          if (playPauseItem != null) menu.addItem(playPauseItem);

          menu.addSeparator();

          final quitItem = MenuItem.createWithLabelAndType(
            'Quit VibeNova',
            MenuItemType.normal,
          );
          quitItem?.addListener((e) {
            if (e is MenuItemClickedEvent) {
              unawaited(quitApp());
            }
          });
          if (quitItem != null) menu.addItem(quitItem);

          tray.setContextMenu(menu);
          tray.setContextMenuTrigger(ContextMenuTrigger.rightClicked);
        }

        tray.setVisible(true);
        _trayReady = true;
      }
    } catch (e) {
      debugPrint('WindowsMediaAdapter: Tray init warning: $e');
    }

    _subs.add(
      _core.currentStreamChanges.listen((resolved) {
        if (resolved == null) return;
        _trayIcon?.setTooltip(
          'VibeNova — ${resolved.title ?? resolved.videoId}',
        );
      }),
    );

    _subs.add(
      _core.player.stream.playing.listen((playing) {
        _playPauseItem?.label = playing ? 'Pause' : 'Play';
      }),
    );
  }

  void minimizeToTray() {
    if (!Platform.isWindows) return;
    _window?.hide();
  }

  void restoreWindow() {
    if (!Platform.isWindows) return;
    _window?.show();
    _window?.focus();
  }

  Future<void> quitApp() async {
    _quitting = true;
    await dispose();
    await _core.dispose();
    _window?.close();
    exit(0);
  }

  Future<void> dispose() async {
    _channel.setMethodCallHandler(null);
    for (final sub in _subs) {
      await sub.cancel();
    }
    _subs.clear();
    await _core.player.setMediaSession(null);
    _trayIcon?.setVisible(false);
    _trayIcon?.dispose();
  }
}
