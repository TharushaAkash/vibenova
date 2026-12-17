import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibenova/app/app.dart';
import 'package:vibenova/app/theme.dart';
import 'package:vibenova/core/settings/app_settings.dart';
import 'package:vibenova/services/stream/stream_source.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('LiteModeDetector heuristics', () {
    test('auto-enables for lowRamDevice flag or <= 4 GB RAM', () {
      expect(
        LiteModeDetector.shouldAutoEnable(isLowRamDevice: true),
        isTrue,
      );
      expect(
        LiteModeDetector.shouldAutoEnable(
          totalRamBytes: 3 * 1024 * 1024 * 1024,
        ),
        isTrue,
      );
      expect(
        LiteModeDetector.shouldAutoEnable(
          totalRamBytes: 8 * 1024 * 1024 * 1024,
        ),
        isFalse,
      );
    });

    test('auto-enables when startup frame timing exceeds 24 ms jank ceiling',
        () {
      expect(LiteModeDetector.shouldAutoEnable(avgFrameMs: 28.5), isTrue);
      expect(LiteModeDetector.shouldAutoEnable(avgFrameMs: 14.2), isFalse);
    });

    test('manual On/Off preference overrides auto detection', () {
      expect(
        LiteModeDetector.resolveEffective(
          preference: LiteModePreference.on,
          autoDetectedLowEnd: false,
        ),
        isTrue,
      );
      expect(
        LiteModeDetector.resolveEffective(
          preference: LiteModePreference.off,
          autoDetectedLowEnd: true,
        ),
        isFalse,
      );
      expect(
        LiteModeDetector.resolveEffective(
          preference: LiteModePreference.auto,
          autoDetectedLowEnd: true,
        ),
        isTrue,
      );
    });
  });

  group('Theme & AppSettingsNotifier persistence', () {
    test('exposes all 7 accent swatches and builds OLED black theme', () {
      expect(VibeAccentColor.values.length, 7);
      final theme = buildVibeNovaTheme(VibeAccentColor.teal.color);
      expect(theme.scaffoldBackgroundColor, const Color(0xFF000000));
      expect(theme.colorScheme.primary, VibeAccentColor.teal.color);
    });

    test('persists accent swatch, Lite Mode, and separate Wi-Fi/Mobile quality',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(appSettingsProvider.notifier);
      await notifier.setAccent(VibeAccentColor.lavender);
      await notifier.setLiteModePreference(LiteModePreference.on);
      await notifier.setWifiQuality(AudioQualityTier.high);
      await notifier.setMobileQuality(AudioQualityTier.low);

      // Re-create container with same SharedPreferences to verify reload.
      final reloaded = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(reloaded.dispose);

      final loadedState = reloaded.read(appSettingsProvider);
      expect(loadedState.accent, VibeAccentColor.lavender);
      expect(loadedState.liteModePref, LiteModePreference.on);
      expect(loadedState.effectiveLiteMode, isTrue);
      expect(loadedState.wifiQuality, AudioQualityTier.high);
      expect(loadedState.mobileQuality, AudioQualityTier.low);
    });
  });

  group('Adaptive VibeNovaShell responsive layout', () {
    testWidgets('renders mobile floating pill nav & detached search at 390px',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: const VibeNovaApp(enableStartupProbes: false),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('vibenova_mobile_shell')), findsOneWidget);
      expect(
        find.byKey(const Key('mobile_detached_search_button')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('desktop_sidebar')), findsNothing);

      // Tap detached Search button and verify route switches to Search tab.
      await tester.tap(find.byKey(const Key('mobile_detached_search_button')));
      await tester.pumpAndSettle();
      expect(find.text('QUICK PLAY SAMPLES'), findsOneWidget);
    });

    testWidgets('renders desktop sidebar & bottom player bar at 1280px',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: const VibeNovaApp(enableStartupProbes: false),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('vibenova_desktop_shell')), findsOneWidget);
      expect(find.byKey(const Key('desktop_sidebar')), findsOneWidget);
      expect(find.byKey(const Key('desktop_player_bar')), findsOneWidget);
      expect(find.byKey(const Key('vibenova_mobile_shell')), findsNothing);
    });
  });
}
