import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Device hardware and Android OS metadata read via native MethodChannel.
class AndroidDeviceSpecs {
  const AndroidDeviceSpecs({
    this.totalRamBytes,
    this.isLowRamDevice = false,
    this.sdkInt = 0,
  });

  final int? totalRamBytes;
  final bool isLowRamDevice;
  final int sdkInt;

  double? get totalRamGb =>
      totalRamBytes == null ? null : totalRamBytes! / (1024 * 1024 * 1024);
}

/// Handles Android 13/14+ runtime `POST_NOTIFICATIONS`, battery optimisation
/// exclusion, and low-end RAM detection directly via native Kotlin MethodChannel
/// (zero `permission_handler` plugin/SDK-37 dependency).
class AndroidPlatformService {
  static const MethodChannel _channel =
      MethodChannel('com.vibenova.app/device_info');

  Future<AndroidDeviceSpecs> getDeviceSpecs() async {
    if (!Platform.isAndroid) return const AndroidDeviceSpecs();
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'getDeviceSpecs',
      );
      if (raw == null) return const AndroidDeviceSpecs();
      return AndroidDeviceSpecs(
        totalRamBytes: (raw['totalRamBytes'] as num?)?.toInt(),
        isLowRamDevice: (raw['lowRamDevice'] as bool?) ?? false,
        sdkInt: (raw['sdkInt'] as num?)?.toInt() ?? 0,
      );
    } catch (e) {
      debugPrint('AndroidPlatformService.getDeviceSpecs warning: $e');
      return const AndroidDeviceSpecs();
    }
  }

  /// Requests `POST_NOTIFICATIONS` at runtime on Android 13+ (API 33+).
  Future<bool> requestNotificationPermissionIfNeeded() async {
    if (!Platform.isAndroid) return true;
    try {
      return (await _channel.invokeMethod<bool>('requestNotifications')) ?? true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> isNotificationPermissionGranted() async {
    if (!Platform.isAndroid) return true;
    try {
      return (await _channel.invokeMethod<bool>('isNotificationGranted')) ??
          true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> isBatteryOptimizationIgnored() async {
    if (!Platform.isAndroid) return true;
    try {
      return (await _channel
              .invokeMethod<bool>('isBatteryOptimizationIgnored')) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Prompts the user to exclude VibeNova from Android battery optimisation so
  /// 30+ minute screen-off background playback is not killed by OEMs.
  Future<bool> requestIgnoreBatteryOptimizations() async {
    if (!Platform.isAndroid) return true;
    try {
      return (await _channel
              .invokeMethod<bool>('requestIgnoreBatteryOptimizations')) ??
          false;
    } catch (_) {
      return false;
    }
  }
}
