import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'core/database/app_database.dart';
import 'core/providers/player_providers.dart';
import 'core/settings/app_settings.dart';
import 'services/audio/android_adapter.dart';
import 'services/audio/player_core.dart';
import 'services/audio/windows_adapter.dart';
import 'services/innertube/innertube_client.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MpvAudioKit.ensureInitialized();

  // Edge-to-edge translucent OLED system bars on Android.
  if (Platform.isAndroid) {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );
  }

  final prefs = await SharedPreferences.getInstance();
  final database = AppDatabase();
  final innerTube = InnerTubeClient();
  final core = VibeNovaPlayerCore(database: database);
  WindowsMediaAdapter? windowsAdapter;
  String adapterLabel = 'Standalone PlayerCore';

  if (Platform.isAndroid) {
    await AndroidMediaAdapter.init(core);
    adapterLabel =
        'AndroidMediaAdapter (Media3 Foreground Service + AudioFocus)';
  } else if (Platform.isWindows) {
    windowsAdapter = await WindowsMediaAdapter.init(core);
    adapterLabel =
        'WindowsMediaAdapter (Native SMTC + Win32 Keys + System Tray)';
  }

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(database),
        innerTubeClientProvider.overrideWithValue(innerTube),
        playerCoreProvider.overrideWithValue(core),
        windowsAdapterProvider.overrideWithValue(windowsAdapter),
        platformAdapterLabelProvider.overrideWithValue(adapterLabel),
      ],
      child: const VibeNovaApp(),
    ),
  );
}
