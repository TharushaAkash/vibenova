import 'package:connectivity_plus/connectivity_plus.dart';

import '../../services/stream/stream_source.dart';
import '../settings/app_settings.dart';

/// Resolves the active [AudioQualityTier] based on current network type
/// (Wi-Fi / Ethernet vs Mobile Data) so switching networks automatically picks
/// the configured tier for the next track.
class NetworkQualityService {
  NetworkQualityService({Connectivity? connectivity})
      : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  /// Returns `true` only when the active connection is exclusively mobile data
  /// (i.e., cellular without Wi-Fi or Ethernet).
  static bool isCellularOnly(List<ConnectivityResult> results) {
    final hasWifiOrEth = results.contains(ConnectivityResult.wifi) ||
        results.contains(ConnectivityResult.ethernet);
    if (hasWifiOrEth) return false;
    return results.contains(ConnectivityResult.mobile);
  }

  Future<bool> isOnMobileData() async {
    try {
      final results = await _connectivity.checkConnectivity();
      return isCellularOnly(results);
    } catch (_) {
      return false;
    }
  }

  Future<AudioQualityTier> resolveQualityForCurrentNetwork(
    AppSettingsState settings,
  ) async {
    final onMobile = await isOnMobileData();
    return onMobile ? settings.mobileQuality : settings.wifiQuality;
  }

  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      _connectivity.onConnectivityChanged;
}
