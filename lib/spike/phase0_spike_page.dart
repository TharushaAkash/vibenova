import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../services/audio/dsp_controller.dart';
import '../services/audio/player_core.dart';
import '../services/audio/windows_adapter.dart';
import '../services/stream/stream_source.dart';

/// Minimal OLED Technical Spike screen verifying all 4 Phase 0 Gates on both
/// Android and Windows before Phase 1 begins.
class Phase0SpikePage extends StatefulWidget {
  const Phase0SpikePage({
    super.key,
    required this.core,
    this.windowsAdapter,
    required this.platformAdapterLabel,
  });

  final VibeNovaPlayerCore core;
  final WindowsMediaAdapter? windowsAdapter;
  final String platformAdapterLabel;

  @override
  State<Phase0SpikePage> createState() => _Phase0SpikePageState();
}

class _Phase0SpikePageState extends State<Phase0SpikePage> {
  static const Color _bg = Color(0xFF000000);
  static const Color _card = Color(0xFF141416);
  static const Color _accent = Color(0xFFF26E35);

  // Sample public YouTube Music track ID for instant one-tap testing.
  final TextEditingController _videoIdController =
      TextEditingController(text: '4NRXx6U8ABQ');

  AudioQualityTier _quality = AudioQualityTier.high;
  bool _resolving = false;
  bool _probing = false;
  String? _error;
  Duration? _resolveLatency;
  ResolvedAudioStream? _resolved;
  Map<String, MpvFilterProbeResult> _probeResults = {};

  bool _playing = false;
  bool _buffering = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  final List<StreamSubscription<dynamic>> _subs = [];

  @override
  void initState() {
    super.initState();
    final player = widget.core.player;
    _subs.add(player.stream.playing.listen((v) {
      if (mounted) setState(() => _playing = v);
    }));
    _subs.add(player.stream.buffering.listen((v) {
      if (mounted) setState(() => _buffering = v);
    }));
    _subs.add(player.stream.position.listen((v) {
      if (mounted) setState(() => _position = v);
    }));
    _subs.add(player.stream.duration.listen((v) {
      if (mounted) setState(() => _duration = v);
    }));
    _subs.add(player.stream.error.listen((err) {
      if (mounted) {
        setState(() => _error = 'libmpv: ${err.message}');
      }
    }));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _videoIdController.dispose();
    super.dispose();
  }

  Future<void> _resolveAndPlay() async {
    final raw = _videoIdController.text.trim();
    final videoId = _extractVideoId(raw);
    if (videoId.isEmpty) {
      setState(() => _error = 'Enter a valid YouTube video ID or URL');
      return;
    }

    setState(() {
      _resolving = true;
      _error = null;
    });

    final sw = Stopwatch()..start();
    try {
      final resolved = await widget.core.playYouTubeTrack(
        videoId,
        quality: _quality,
      );
      sw.stop();
      if (mounted) {
        setState(() {
          _resolved = resolved;
          _resolveLatency = sw.elapsed;
        });
      }
    } catch (e) {
      sw.stop();
      if (mounted) {
        setState(() => _error = 'Resolve failed (${sw.elapsedMilliseconds}ms): $e');
      }
    } finally {
      if (mounted) setState(() => _resolving = false);
    }
  }

  String _extractVideoId(String input) {
    final uri = Uri.tryParse(input);
    if (uri != null && uri.hasScheme) {
      if (uri.queryParameters.containsKey('v')) {
        return uri.queryParameters['v']!;
      }
      if (uri.host.contains('youtu.be') && uri.pathSegments.isNotEmpty) {
        return uri.pathSegments.first;
      }
    }
    return input;
  }

  Future<void> _runFilterProbe() async {
    setState(() => _probing = true);
    try {
      final results = await widget.core.dsp.probeAllFilters();
      if (mounted) setState(() => _probeResults = results);
    } finally {
      if (mounted) setState(() => _probing = false);
    }
  }

  String _fmt(Duration d) {
    final mins = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    final dsp = widget.core.dsp;
    final maxMs = _duration.inMilliseconds > 0
        ? _duration.inMilliseconds.toDouble()
        : 1.0;
    final posMs = _position.inMilliseconds.clamp(0, maxMs.toInt()).toDouble();

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: _accent.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.graphic_eq, color: _accent, size: 22),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'VibeNova — Phase 0 Spike',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '4-Gate Verification (Stream, media_kit, Background, libmpv DSP)',
                        style: TextStyle(color: Colors.white60, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // GATE 1: Stream Resolution
            _buildCard(
              title: 'Gate 1 — Ad-Free Stream Resolution',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _videoIdController,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'YouTube / YT Music Video ID or URL',
                      labelStyle: const TextStyle(color: Colors.white60),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.06),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _sampleChip('The Weeknd (Blinding Lights)', '4NRXx6U8ABQ'),
                      _sampleChip('NCS Electronic', 'K4DyBUG242c'),
                      _sampleChip('Sinhala / Periyamulla', 'dQw4w9WgXcQ'),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SegmentedButton<AudioQualityTier>(
                        segments: const [
                          ButtonSegment(
                            value: AudioQualityTier.low,
                            label: Text('Low'),
                          ),
                          ButtonSegment(
                            value: AudioQualityTier.medium,
                            label: Text('Med'),
                          ),
                          ButtonSegment(
                            value: AudioQualityTier.high,
                            label: Text('High'),
                          ),
                        ],
                        selected: {_quality},
                        onSelectionChanged: (s) =>
                            setState(() => _quality = s.first),
                      ),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: _accent,
                          foregroundColor: Colors.black,
                        ),
                        onPressed: _resolving ? null : _resolveAndPlay,
                        icon: _resolving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.black,
                                ),
                              )
                            : const Icon(Icons.play_arrow_rounded),
                        label: const Text('Resolve & Play'),
                      ),
                    ],
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                    ),
                  ],
                  if (_resolved != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      '${_resolved!.title ?? _resolved!.videoId} — ${_resolved!.artist ?? "Unknown"}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Source: ${_resolved!.sourceName}  •  '
                      '${_resolved!.mimeType} @ ${_resolved!.bitrateKbps} kbps  •  '
                      'Resolved in ${_resolveLatency?.inMilliseconds ?? 0} ms',
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                    Text(
                      'URL Expire (UTC): ${_resolved!.expiresAt?.toIso8601String() ?? "N/A"}',
                      style: const TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),

            // GATE 2: mpv_audio_kit Playback
            _buildCard(
              title: 'Gate 2 — mpv_audio_kit Playback',
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: _accent,
                          foregroundColor: Colors.black,
                        ),
                        onPressed: () => widget.core.playOrPause(),
                        icon: Icon(
                          _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.outlined(
                        onPressed: () => widget.core.stop(),
                        icon: const Icon(Icons.stop_rounded, color: Colors.white),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _buffering
                              ? 'Buffering...'
                              : (_playing ? 'Playing' : 'Paused / Idle'),
                          style: const TextStyle(color: Colors.white70),
                        ),
                      ),
                      Text(
                        '${_fmt(_position)} / ${_fmt(_duration)}',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    activeColor: _accent,
                    value: posMs,
                    max: maxMs,
                    onChanged: (v) =>
                        widget.core.seek(Duration(milliseconds: v.round())),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // GATE 3: Background Play
            _buildCard(
              title: 'Gate 3 — Background Playback Adapter',
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.platformAdapterLabel,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          Platform.isWindows
                              ? 'Close or click Minimize to Tray; audio keeps playing and Windows media keys control playback.'
                              : 'Lock screen or switch apps; Android foreground notification keeps audio playing.',
                          style: const TextStyle(
                            color: Colors.white60,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (Platform.isWindows && widget.windowsAdapter != null) ...[
                    const SizedBox(width: 12),
                    OutlinedButton.icon(
                      onPressed: () => widget.windowsAdapter!.minimizeToTray(),
                      icon: const Icon(Icons.minimize_rounded),
                      label: const Text('To Tray'),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),

            // GATE 4: libmpv Filter Probe & Live af-command DSP
            _buildCard(
              title: 'Gate 4 — libmpv Filter Probe & Glitch-Free DSP',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: _probing ? null : _runFilterProbe,
                        icon: _probing
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.science_rounded),
                        label: const Text('Probe libmpv Filters'),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Sound FX',
                            style: TextStyle(color: Colors.white70),
                          ),
                          const SizedBox(width: 8),
                          Switch(
                            activeThumbColor: _accent,
                            value: dsp.masterEnabled,
                            onChanged: (v) async {
                              await dsp.setMasterEnabled(v);
                              if (mounted) setState(() {});
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (_probeResults.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    ..._probeResults.values.map(
                      (r) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            Icon(
                              r.supported
                                  ? Icons.check_circle_rounded
                                  : Icons.cancel_rounded,
                              size: 16,
                              color: r.supported
                                  ? Colors.greenAccent
                                  : Colors.redAccent,
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 132,
                              child: Text(
                                r.filterName,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                r.detail,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white60,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const Divider(color: Colors.white12, height: 24),
                  _sliderRow(
                    label: 'Pitch (mpv native)',
                    valueLabel: '${dsp.pitchSemitones.toStringAsFixed(1)} st',
                    value: dsp.pitchSemitones,
                    min: -6,
                    max: 6,
                    enabled: dsp.masterEnabled && !dsp.slowedReverbActive,
                    onChanged: (v) {
                      dsp.setPitchSemitones(v);
                      setState(() {});
                    },
                  ),
                  _sliderRow(
                    label: 'Speed (scaletempo2)',
                    valueLabel: '${dsp.speed.toStringAsFixed(2)}x',
                    value: dsp.speed,
                    min: 0.5,
                    max: 2.0,
                    enabled: !dsp.slowedReverbActive,
                    onChanged: (v) {
                      dsp.setSpeed(v);
                      setState(() {});
                    },
                  ),
                  _sliderRow(
                    label: '8D Depth (apulsator)',
                    valueLabel: '${(dsp.spatial8dAmount * 100).round()}%',
                    value: dsp.spatial8dAmount,
                    min: 0,
                    max: 1,
                    enabled: dsp.masterEnabled && !dsp.slowedReverbActive,
                    onChanged: (v) {
                      dsp.setSpatial8dAmount(v);
                      setState(() {});
                    },
                  ),
                  _sliderRow(
                    label: 'Bass 60Hz (equalizer)',
                    valueLabel: '${dsp.bassEqDb.toStringAsFixed(1)} dB',
                    value: dsp.bassEqDb,
                    min: -12,
                    max: 12,
                    enabled: dsp.masterEnabled && !dsp.slowedReverbActive,
                    onChanged: (v) {
                      dsp.setBassEqDb(v);
                      setState(() {});
                    },
                  ),
                  const SizedBox(height: 6),
                  FilterChip(
                    selected: dsp.slowedReverbActive,
                    selectedColor: _accent.withValues(alpha: 0.28),
                    label: const Text('Slowed + Reverb (asetrate + aecho)'),
                    onSelected: (v) async {
                      await dsp.setSlowedReverb(v);
                      if (mounted) setState(() {});
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sampleChip(String label, String videoId) {
    return ActionChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      onPressed: () {
        _videoIdController.text = videoId;
        _resolveAndPlay();
      },
    );
  }

  Widget _sliderRow({
    required String label,
    required String valueLabel,
    required double value,
    required double min,
    required double max,
    required bool enabled,
    required ValueChanged<double> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 13)),
            const Spacer(),
            Text(
              valueLabel,
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
          ],
        ),
        Slider(
          activeColor: _accent,
          value: value.clamp(min, max),
          min: min,
          max: max,
          onChanged: enabled ? onChanged : null,
        ),
      ],
    );
  }

  Widget _buildCard({required String title, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}
