import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/audio/player_core.dart';
import '../../services/audio/windows_adapter.dart';
import '../../services/innertube/innertube_client.dart';
import '../../services/platform/android_platform_service.dart';
import '../../services/stream/stream_source.dart';
import '../database/app_database.dart';
import '../models/music_models.dart';
import '../network/network_quality_service.dart';

/// Holds the active [AppDatabase] injected from `main.dart`.
final appDatabaseProvider = Provider<AppDatabase?>((ref) => null);

/// Holds the active [VibeNovaPlayerCore] injected from `main.dart`.
/// Nullable so widget tests can render the adaptive shell without native libmpv.
final playerCoreProvider = Provider<VibeNovaPlayerCore?>((ref) => null);

final windowsAdapterProvider = Provider<WindowsMediaAdapter?>((ref) => null);

final platformAdapterLabelProvider =
    Provider<String>((ref) => 'Standalone PlayerCore');

final androidPlatformServiceProvider = Provider<AndroidPlatformService>(
  (ref) => AndroidPlatformService(),
);

final networkQualityServiceProvider = Provider<NetworkQualityService>(
  (ref) => NetworkQualityService(),
);

final innerTubeClientProvider = Provider<InnerTubeClient?>((ref) => null);

/// Live YouTube Music Home feed shelves (empty in offline/test mode when
/// `innerTubeClientProvider` is null).
final homeFeedProvider = FutureProvider<List<HomeShelf>>((ref) async {
  final client = ref.watch(innerTubeClientProvider);
  if (client == null) return const [];
  return client.getHomeFeed();
});

/// Live YouTube Music Explore shelves.
final exploreFeedProvider = FutureProvider<List<HomeShelf>>((ref) async {
  final client = ref.watch(innerTubeClientProvider);
  if (client == null) return const [];
  return client.getExploreFeed();
});

/// Live YouTube Music Explore Moods & Moments + Genres grids.
final exploreMoodsGenresProvider =
    FutureProvider<ExploreMoodsGenresData>((ref) async {
  final client = ref.watch(innerTubeClientProvider);
  if (client == null) return const ExploreMoodsGenresData();
  return client.getExploreMoodsAndGenres();
});

final currentStreamProvider = StreamProvider<ResolvedAudioStream?>((ref) {
  final core = ref.watch(playerCoreProvider);
  if (core == null) return const Stream.empty();
  return core.currentStreamChanges;
});

final isPlayingProvider = StreamProvider<bool>((ref) {
  final core = ref.watch(playerCoreProvider);
  if (core == null) return Stream.value(false);
  return core.player.stream.playing;
});

final isBufferingProvider = StreamProvider<bool>((ref) {
  final core = ref.watch(playerCoreProvider);
  if (core == null) return Stream.value(false);
  return core.player.stream.buffering;
});

final positionProvider = StreamProvider<Duration>((ref) {
  final core = ref.watch(playerCoreProvider);
  if (core == null) return Stream.value(Duration.zero);
  return core.player.stream.position;
});

final durationProvider = StreamProvider<Duration>((ref) {
  final core = ref.watch(playerCoreProvider);
  if (core == null) return Stream.value(Duration.zero);
  return core.player.stream.duration;
});
