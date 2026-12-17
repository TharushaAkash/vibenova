import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers/player_providers.dart';
import '../core/settings/app_settings.dart';
import 'router.dart';
import 'theme.dart';

/// Root VibeNova widget connecting Riverpod settings, OLED accent theme,
/// GoRouter adaptive shell, Android low-RAM/permission probes, and first-launch
/// frame-jank auto Lite Mode detection.
class VibeNovaApp extends ConsumerStatefulWidget {
  const VibeNovaApp({
    super.key,
    this.enableStartupProbes = true,
  });

  /// Can be disabled in widget tests to avoid platform channel/frame-timing
  /// timers during headless test runs.
  final bool enableStartupProbes;

  @override
  ConsumerState<VibeNovaApp> createState() => _VibeNovaAppState();
}

class _VibeNovaAppState extends ConsumerState<VibeNovaApp> {
  final List<double> _startupFrameMs = [];
  bool _timingsHooked = false;

  @override
  void initState() {
    super.initState();
    if (widget.enableStartupProbes) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _runStartupChecks();
      });
    }
  }

  Future<void> _runStartupChecks() async {
    if (!mounted) return;

    // 1. Sample first 30 frame timings to auto-enable Lite Mode on laggy devices.
    _timingsHooked = true;
    SchedulerBinding.instance.addTimingsCallback(_onFrameTimings);

    // 2. Android hardware RAM detection + Android 13+ notification permission.
    if (Platform.isAndroid) {
      final androidSvc = ref.read(androidPlatformServiceProvider);
      final specs = await androidSvc.getDeviceSpecs();
      final lowEnd = LiteModeDetector.shouldAutoEnable(
        totalRamBytes: specs.totalRamBytes,
        isLowRamDevice: specs.isLowRamDevice,
      );
      if (lowEnd && mounted) {
        final ramText = specs.totalRamGb != null
            ? '${specs.totalRamGb!.toStringAsFixed(1)} GB RAM'
            : 'low-RAM device';
        ref.read(appSettingsProvider.notifier).reportAutoLiteDetection(
              isLowEnd: true,
              reason: ramText,
            );
      }
      if (specs.sdkInt >= 33) {
        await androidSvc.requestNotificationPermissionIfNeeded();
      }
    }
  }

  void _onFrameTimings(List<FrameTiming> timings) {
    for (final t in timings) {
      _startupFrameMs.add(t.totalSpan.inMicroseconds / 1000.0);
    }
    if (_startupFrameMs.length >= 30) {
      _detachTimings();
      final avgMs = _startupFrameMs.reduce((a, b) => a + b) /
          _startupFrameMs.length;
      if (LiteModeDetector.shouldAutoEnable(avgFrameMs: avgMs) && mounted) {
        ref.read(appSettingsProvider.notifier).reportAutoLiteDetection(
              isLowEnd: true,
              reason: 'avg frame ${avgMs.toStringAsFixed(1)} ms',
            );
      }
    }
  }

  void _detachTimings() {
    if (_timingsHooked) {
      _timingsHooked = false;
      SchedulerBinding.instance.removeTimingsCallback(_onFrameTimings);
    }
  }

  @override
  void dispose() {
    _detachTimings();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: 'VibeNova',
      debugShowCheckedModeBanner: false,
      theme: buildVibeNovaTheme(settings.accent.color),
      scrollBehavior: const _VibeNovaScrollBehavior(),
      routerConfig: router,
    );
  }
}

/// Enables smooth mouse-drag & trackpad scrolling across all horizontal
/// shelves, preset bars, and side panels on Windows/macOS/Linux desktop.
class _VibeNovaScrollBehavior extends MaterialScrollBehavior {
  const _VibeNovaScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
        PointerDeviceKind.unknown,
      };
}
