import 'package:mpv_audio_kit/mpv_audio_kit.dart';

import 'player_core.dart';

/// Android media adapter wiring [VibeNovaPlayerCore] to AndroidX Media3
/// foreground background playback (`MpvMediaSessionService`), lockscreen &
/// Bluetooth AVRCP controls, AudioFocus pause/resume, and headphone-unplug pause.
class AndroidMediaAdapter {
  AndroidMediaAdapter(this._core);

  final VibeNovaPlayerCore _core;

  static Future<AndroidMediaAdapter> init(VibeNovaPlayerCore core) async {
    final adapter = AndroidMediaAdapter(core);
    await core.player.setMediaSession(
      const MediaSession(
        interruptionPolicy: InterruptionPolicy.pauseAndResume,
      ),
    );
    return adapter;
  }

  Future<void> dispose() async {
    await _core.player.setMediaSession(null);
  }
}
