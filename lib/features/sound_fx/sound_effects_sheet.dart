import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/providers/player_providers.dart';
import '../../core/settings/app_settings.dart';
import '../../services/audio/dsp_controller.dart';

/// Opens the Sound Effects modal sheet modeled after
/// `ss/Screenshot_20261211_203928_hidara.jpg`.
Future<void> showSoundEffectsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.black,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.86,
      minChildSize: 0.55,
      maxChildSize: 0.96,
      builder: (_, scrollController) => Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          Expanded(
            child: SoundEffectsBody(
              scrollController: scrollController,
              showHeader: true,
              onClose: () => Navigator.of(ctx).pop(),
            ),
          ),
        ],
      ),
    ),
  );
}

enum _SoundFxTab { spatial8d, tune, equalizer }

/// Reusable Sound Effects body shared between the mobile modal sheet and the
/// Desktop right side panel.
class SoundEffectsBody extends ConsumerStatefulWidget {
  const SoundEffectsBody({
    super.key,
    this.scrollController,
    this.showHeader = false,
    this.onClose,
  });

  final ScrollController? scrollController;
  final bool showHeader;
  final VoidCallback? onClose;

  @override
  ConsumerState<SoundEffectsBody> createState() => _SoundEffectsBodyState();
}

class _SoundEffectsBodyState extends ConsumerState<SoundEffectsBody>
    with SingleTickerProviderStateMixin {
  _SoundFxTab _tab = _SoundFxTab.tune;
  late final AnimationController _orbitController;

  @override
  void initState() {
    super.initState();
    _orbitController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    );
    _syncOrbitAnimation();
  }

  @override
  void dispose() {
    _orbitController.dispose();
    super.dispose();
  }

  void _syncOrbitAnimation() {
    final dsp = ref.read(playerCoreProvider)?.dsp;
    final active = dsp != null &&
        dsp.masterEnabled &&
        !dsp.slowedReverbActive &&
        !dsp.nightcoreActive &&
        dsp.spatial8dAmount > 0.01;
    final secs = (dsp?.spatial8dTurnSeconds ?? 10.0).clamp(2.0, 20.0);
    final newDuration = Duration(milliseconds: (secs * 1000).round());

    if (_orbitController.duration != newDuration) {
      _orbitController.duration = newDuration;
      if (active) {
        _orbitController.repeat();
      }
    }
    if (active && !_orbitController.isAnimating) {
      _orbitController.repeat();
    } else if (!active && _orbitController.isAnimating) {
      _orbitController.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final core = ref.watch(playerCoreProvider);
    final dsp = core?.dsp;
    final accent = ref.watch(appSettingsProvider).accent.color;

    _syncOrbitAnimation();

    if (dsp == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Audio DSP engine is inactive.',
            style: TextStyle(color: VibeColors.textSecondary),
          ),
        ),
      );
    }

    return ListView(
      controller: widget.scrollController,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        if (widget.showHeader) ...[
          Row(
            children: [
              Text('Sound effects',
                  style: Theme.of(context).textTheme.headlineMedium),
              const Spacer(),
              if (widget.onClose != null)
                IconButton(
                  onPressed: widget.onClose,
                  icon: const Icon(Icons.close_rounded),
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],

        // Master Switch + Reset to flat (matching ss/Screenshot_20261211_203928)
        Row(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Sound effects',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                Text(
                  dsp.masterEnabled ? 'On • ${dsp.activePreset.label}' : 'Off',
                  style: const TextStyle(
                    color: VibeColors.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
            const Spacer(),
            TextButton(
              onPressed: () async {
                await dsp.resetToFlat(turnOffMaster: true);
                if (mounted) setState(() {});
              },
              child: const Text(
                'Reset to flat',
                style: TextStyle(color: VibeColors.textSecondary),
              ),
            ),
            const SizedBox(width: 4),
            Switch(
              value: dsp.masterEnabled,
              onChanged: (v) async {
                await dsp.setMasterEnabled(v);
                if (mounted) setState(() {});
              },
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Preset Pills Wrap (all effects always visible & clickable without horizontal lock on desktop!)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final preset in SoundFxPreset.values)
              Builder(
                builder: (_) {
                  final selected = dsp.activePreset == preset &&
                      (preset == SoundFxPreset.flat
                          ? !dsp.masterEnabled
                          : dsp.masterEnabled);
                  return GestureDetector(
                    onTap: () async {
                      await dsp.applyPreset(preset);
                      if (preset == SoundFxPreset.spatial8d) {
                        _tab = _SoundFxTab.spatial8d;
                      }
                      if (mounted) setState(() {});
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color:
                            selected ? Colors.white : VibeColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: selected
                              ? Colors.white
                              : VibeColors.borderSubtle,
                        ),
                      ),
                      child: Text(
                        preset.label,
                        style: TextStyle(
                          color: selected ? Colors.black : Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
        const SizedBox(height: 16),

        // 3-way Segmented Control: 8D | Tune | Equalizer (clean dark pill matching ss/sound effect.jpg)
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: VibeColors.surface,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              for (final item in const [
                (_SoundFxTab.spatial8d, '8D'),
                (_SoundFxTab.tune, 'Tune'),
                (_SoundFxTab.equalizer, 'Equalizer'),
              ])
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _tab = item.$1),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: _tab == item.$1
                            ? const Color(0xFF2B2B32)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Center(
                        child: Text(
                          item.$2,
                          style: TextStyle(
                            color: _tab == item.$1
                                ? Colors.white
                                : VibeColors.textSecondary,
                            fontSize: 14,
                            fontWeight: _tab == item.$1
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 22),

        // Active Tab Body
        switch (_tab) {
          _SoundFxTab.spatial8d => _build8dTab(dsp, accent),
          _SoundFxTab.tune => _buildTuneTab(dsp, accent),
          _SoundFxTab.equalizer => _buildEqualizerTab(dsp, accent),
        },
      ],
    );
  }

  Widget _build8dTab(VibeNovaDspController dsp, Color accent) {
    final is8dOn = dsp.masterEnabled &&
        !dsp.slowedReverbActive &&
        !dsp.nightcoreActive &&
        dsp.spatial8dAmount > 0.01;

    return Column(
      children: [
        // Interactive Circular 8D Head Visualizer (tap to toggle 8D On/Off)
        GestureDetector(
          key: const Key('spatial_8d_circle'),
          onTap: () async {
            if (!dsp.masterEnabled) {
              await dsp.setMasterEnabled(true);
            }
            if (is8dOn) {
              dsp.setSpatial8dAmount(0.0);
            } else {
              if (dsp.slowedReverbActive || dsp.nightcoreActive) {
                await dsp.applyPreset(SoundFxPreset.spatial8d);
              } else {
                dsp.setSpatial8dAmount(0.85);
              }
            }
            if (mounted) setState(() {});
          },
          child: SizedBox(
            width: 210,
            height: 210,
            child: AnimatedBuilder(
              animation: _orbitController,
              builder: (_, _) {
                final angle = _orbitController.value * 2 * math.pi - math.pi / 2;
                return CustomPaint(
                  painter: _Spatial8dPainter(
                    angle: angle,
                    isActive: is8dOn,
                    depth: dsp.spatial8dAmount,
                    accent: accent,
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Made for headphones. Tap the circle to turn 8D on or off.',
          textAlign: TextAlign.center,
          style: TextStyle(color: VibeColors.textSecondary, fontSize: 12.5),
        ),
        const SizedBox(height: 20),

        _sliderRow(
          label: '8D',
          valueLabel: dsp.spatial8dAmount <= 0.01
              ? 'Off'
              : '${(dsp.spatial8dAmount * 100).round()}%',
          value: dsp.spatial8dAmount,
          min: 0.0,
          max: 1.0,
          onChanged: (v) async {
            if (!dsp.masterEnabled && v > 0.01) {
              await dsp.setMasterEnabled(true);
            }
            dsp.setSpatial8dAmount(v);
            if (mounted) setState(() {});
          },
        ),
        const SizedBox(height: 12),
        _sliderRow(
          label: 'Speed of the turn',
          valueLabel: '${dsp.spatial8dTurnSeconds.round()} s a turn',
          value: dsp.spatial8dTurnSeconds,
          min: 2.0,
          max: 20.0,
          onChanged: (v) {
            dsp.setSpatial8dTurnSeconds(v);
            setState(() {});
          },
        ),
        if (is8dOn) ...[
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: VibeColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: accent.withValues(alpha: 0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.spatial_audio_off_rounded,
                        color: accent, size: 18),
                    const SizedBox(width: 8),
                    const Text(
                      '8D Spatial Engine Settings',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final mode in const [
                      ('Studio Orbit', 0.85, 10.0, 0.25, 0.55),
                      ('Slow Dreamy', 0.75, 16.0, 0.45, 0.70),
                      ('Fast Club', 0.95, 5.0, 0.20, 0.65),
                      ('Deep Hall', 0.80, 12.0, 0.65, 0.85),
                    ])
                      ActionChip(
                        backgroundColor: VibeColors.surfaceElevated,
                        side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.12)),
                        label: Text(
                          mode.$1,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed: () async {
                          if (!dsp.masterEnabled) {
                            await dsp.setMasterEnabled(true);
                          }
                          dsp.setSpatial8dAmount(mode.$2);
                          dsp.setSpatial8dTurnSeconds(mode.$3);
                          dsp.setReverbAmount(mode.$4);
                          dsp.setStereoWidth(mode.$5);
                          if (mounted) setState(() {});
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                _sliderRow(
                  label: 'Room depth (Reverb)',
                  valueLabel: '${(dsp.reverbAmount * 100).round()}%',
                  value: dsp.reverbAmount,
                  min: 0.0,
                  max: 1.0,
                  onChanged: (v) {
                    dsp.setReverbAmount(v);
                    setState(() {});
                  },
                ),
                const SizedBox(height: 10),
                _sliderRow(
                  label: 'Spatial stage width',
                  valueLabel: '${(dsp.stereoWidth * 100).round()}%',
                  value: dsp.stereoWidth,
                  min: 0.0,
                  max: 1.0,
                  onChanged: (v) {
                    dsp.setStereoWidth(v);
                    setState(() {});
                  },
                ),
                const SizedBox(height: 10),
                _sliderRow(
                  label: 'Sub-bass warmth',
                  valueLabel:
                      '${dsp.bassEqDb > 0 ? "+" : ""}${dsp.bassEqDb.toStringAsFixed(1)} dB',
                  value: dsp.bassEqDb,
                  min: -6.0,
                  max: 10.0,
                  onChanged: (v) {
                    dsp.setBassEqDb(v);
                    setState(() {});
                  },
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildTuneTab(VibeNovaDspController dsp, Color accent) {
    final disabled = dsp.slowedReverbActive || dsp.nightcoreActive;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sliderRow(
          label: 'Slowed / sped up',
          valueLabel: '${dsp.linkedRate.toStringAsFixed(2)}×',
          value: dsp.linkedRate,
          min: 0.5,
          max: 1.5,
          onChanged: (v) async {
            if (!dsp.masterEnabled) await dsp.setMasterEnabled(true);
            dsp.setLinkedRate(v);
            if (mounted) setState(() {});
          },
        ),
        const SizedBox(height: 10),
        _sliderRow(
          label: 'Speed',
          valueLabel: '${dsp.speed.toStringAsFixed(2)}×, same pitch',
          value: dsp.speed,
          min: 0.5,
          max: 2.0,
          onChanged: disabled
              ? null
              : (v) async {
                  if (!dsp.masterEnabled) await dsp.setMasterEnabled(true);
                  dsp.setSpeed(v);
                  if (mounted) setState(() {});
                },
        ),
        const SizedBox(height: 10),
        _sliderRow(
          label: 'Pitch',
          valueLabel:
              '${dsp.pitchSemitones >= 0 && dsp.pitchSemitones != 0 ? "+" : ""}${dsp.pitchSemitones.round()} semitones',
          value: dsp.pitchSemitones,
          min: -12.0,
          max: 12.0,
          onChanged: disabled
              ? null
              : (v) async {
                  if (!dsp.masterEnabled) await dsp.setMasterEnabled(true);
                  dsp.setPitchSemitones(v);
                  if (mounted) setState(() {});
                },
        ),
        const SizedBox(height: 10),
        _sliderRow(
          label: 'Reverb',
          valueLabel: '${(dsp.reverbAmount * 100).round()}%',
          value: dsp.reverbAmount,
          min: 0.0,
          max: 1.0,
          onChanged: (v) async {
            if (!dsp.masterEnabled) await dsp.setMasterEnabled(true);
            dsp.setReverbAmount(v);
            if (mounted) setState(() {});
          },
        ),
        const SizedBox(height: 10),
        _sliderRow(
          label: 'Bass boost',
          valueLabel:
              '${dsp.bassEqDb > 0 ? "+" : ""}${dsp.bassEqDb.toStringAsFixed(1)} dB',
          value: dsp.bassEqDb,
          min: -12.0,
          max: 12.0,
          onChanged: disabled
              ? null
              : (v) async {
                  if (!dsp.masterEnabled) await dsp.setMasterEnabled(true);
                  dsp.setBassEqDb(v);
                  if (mounted) setState(() {});
                },
        ),
        const SizedBox(height: 10),
        _sliderRow(
          label: 'Drive',
          valueLabel: '${(dsp.driveAmount * 100).round()}%',
          value: dsp.driveAmount,
          min: 0.0,
          max: 1.0,
          onChanged: disabled
              ? null
              : (v) async {
                  if (!dsp.masterEnabled) await dsp.setMasterEnabled(true);
                  dsp.setDriveAmount(v);
                  if (mounted) setState(() {});
                },
        ),
        const SizedBox(height: 10),
        _sliderRow(
          label: 'Stereo width',
          valueLabel: '${(dsp.stereoWidth * 100).round()}%',
          value: dsp.stereoWidth,
          min: 0.0,
          max: 1.0,
          onChanged: disabled
              ? null
              : (v) async {
                  if (!dsp.masterEnabled) await dsp.setMasterEnabled(true);
                  dsp.setStereoWidth(v);
                  if (mounted) setState(() {});
                },
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'Slowed + reverb',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          subtitle: const Text(
            '0.85× linked pitch/speed with lush echo tail',
            style: TextStyle(color: VibeColors.textSecondary, fontSize: 12),
          ),
          value: dsp.slowedReverbActive,
          onChanged: (v) async {
            await dsp.setSlowedReverb(v);
            if (mounted) setState(() {});
          },
        ),
      ],
    );
  }

  Widget _buildEqualizerTab(VibeNovaDspController dsp, Color accent) {
    final bands = dsp.eqBandsDb;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '10-Band Graphic Equalizer (-12 dB to +12 dB)',
          style: TextStyle(color: VibeColors.textSecondary, fontSize: 12),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 220,
          child: Row(
            children: [
              for (var i = 0; i < DspFilterBuilder.eqLabels.length; i++)
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        '${bands[i] >= 0 ? "+" : ""}${bands[i].round()}',
                        style: const TextStyle(
                          color: VibeColors.textMuted,
                          fontSize: 10,
                        ),
                      ),
                      Expanded(
                        child: RotatedBox(
                          quarterTurns: 3,
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 3,
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 5,
                              ),
                              overlayShape: const RoundSliderOverlayShape(
                                overlayRadius: 11,
                              ),
                            ),
                            child: Slider(
                              value: bands[i],
                              min: -12.0,
                              max: 12.0,
                              onChanged: (v) async {
                                if (!dsp.masterEnabled) {
                                  await dsp.setMasterEnabled(true);
                                }
                                dsp.setEqBandDb(i, v);
                                if (mounted) setState(() {});
                              },
                            ),
                          ),
                        ),
                      ),
                      Text(
                        DspFilterBuilder.eqLabels[i],
                        style: const TextStyle(
                          color: VibeColors.textSecondary,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _sliderRow({
    required String label,
    required String valueLabel,
    required double value,
    required double min,
    required double max,
    required ValueChanged<double>? onChanged,
  }) {
    return Column(
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const Spacer(),
            Text(
              valueLabel,
              style: const TextStyle(
                color: VibeColors.textSecondary,
                fontSize: 13,
              ),
            ),
          ],
        ),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _Spatial8dPainter extends CustomPainter {
  _Spatial8dPainter({
    required this.angle,
    required this.isActive,
    required this.depth,
    required this.accent,
  });

  final double angle;
  final bool isActive;
  final double depth;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final orbitRadius = size.width * 0.42;

    // Outer orbit ring
    final ringPaint = Paint()
      ..color = isActive
          ? accent.withValues(alpha: 0.45)
          : Colors.white.withValues(alpha: 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawCircle(center, orbitRadius, ringPaint);

    // Subtle inner head silhouette + nose pointer + ears (matching screenshot!)
    final headFill = Paint()
      ..color = isActive
          ? accent.withValues(alpha: 0.22)
          : Colors.white.withValues(alpha: 0.12);
    canvas.drawCircle(center, 24, headFill);
    canvas.drawCircle(center + const Offset(-24, 0), 4.5, headFill);
    canvas.drawCircle(center + const Offset(24, 0), 4.5, headFill);

    final nosePath = Path()
      ..moveTo(center.dx - 6, center.dy - 22)
      ..lineTo(center.dx, center.dy - 31)
      ..lineTo(center.dx + 6, center.dy - 22)
      ..close();
    canvas.drawPath(nosePath, headFill);

    // Orbiting sound-source dot
    final dotCenter = Offset(
      center.dx + orbitRadius * math.cos(angle),
      center.dy + orbitRadius * math.sin(angle),
    );
    if (isActive) {
      canvas.drawCircle(
        dotCenter,
        14,
        Paint()..color = accent.withValues(alpha: 0.25),
      );
    }
    canvas.drawCircle(
      dotCenter,
      8,
      Paint()..color = isActive ? accent : Colors.white.withValues(alpha: 0.28),
    );
  }

  @override
  bool shouldRepaint(covariant _Spatial8dPainter oldDelegate) =>
      oldDelegate.angle != angle ||
      oldDelegate.isActive != isActive ||
      oldDelegate.depth != depth ||
      oldDelegate.accent != accent;
}
