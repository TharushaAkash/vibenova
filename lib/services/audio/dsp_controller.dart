import 'dart:async';
import 'dart:math' as math;

import 'package:mpv_audio_kit/mpv_audio_kit.dart';

/// Result of probing whether a DSP filter/capability is supported by the
/// running `libmpv` binary on Android or Windows.
class MpvFilterProbeResult {
  const MpvFilterProbeResult({
    required this.filterName,
    required this.supported,
    required this.detail,
  });

  final String filterName;
  final bool supported;
  final String detail;
}

/// Sound Effects preset matching `ss/Screenshot_20261211_203928_hidara.jpg`.
enum SoundFxPreset {
  flat('Flat'),
  bassBoost('Bass boost'),
  slowedReverb('Slowed + reverb'),
  nightcore('Nightcore'),
  vocal('Vocal clarity'),
  spatial8d('8D Spatial'),
  concertHall('Concert Hall'),
  lofiChill('Lo-Fi Chill'),
  clubEdm('Club / EDM'),
  studioCrisp('Studio Crisp');

  const SoundFxPreset(this.label);
  final String label;
}

/// Pure, unit-testable DSP math and effect-chain builder for `mpv_audio_kit`.
///
/// `mpv_audio_kit` assigns labels to every typed [AudioEffect] and updates
/// runtime-tunable parameters live via `af-command` without resetting the `af`
/// graph.
class DspFilterBuilder {
  /// Standard 10-band graphic equalizer center frequencies (Hz).
  static const List<double> eqFrequenciesHz = [
    31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000,
  ];

  static const List<String> eqLabels = [
    '31', '62', '125', '250', '500', '1K', '2K', '4K', '8K', '16K',
  ];

  /// Converts semitones (`-12` to `+12`) to a linear pitch multiplier.
  static double semitonesToPitchRatio(double semitones) {
    return math.pow(2.0, semitones / 12.0).toDouble();
  }

  /// Converts 8D rotation period (`2..20` seconds per turn) to `apulsator` Hz.
  static double turnSecondsToHz(double turnSeconds) {
    return 1.0 / turnSeconds.clamp(2.0, 20.0);
  }

  /// Builds the neutral-initialized typed effects list so slider moves update
  /// parameters live via `af-command` with zero dropouts.
  static List<AudioEffect> buildActiveEffects({
    required double spatial8dAmount,
    required double spatial8dTurnSeconds,
    required double bassEqDb,
    required bool slowedReverb,
    List<double>? eqBandsDb,
    double reverbAmount = 0.0,
    double driveAmount = 0.0,
    double stereoWidth = 0.0,
  }) {
    if (slowedReverb) {
      return const [
        AechoEffect(
          inGain: 0.8,
          outGain: 0.88,
          delays: '60',
          decays: '0.4',
        ),
      ];
    }

    final bands = List<double>.from(
      eqBandsDb ?? <double>[bassEqDb, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    );
    // Warm drive adds subtle harmonic punch in upper-bass & presence bands.
    if (driveAmount > 0.01) {
      bands[2] = (bands[2] + driveAmount * 3.5).clamp(-12.0, 12.0);
      bands[5] = (bands[5] + driveAmount * 4.0).clamp(-12.0, 12.0);
      bands[6] = (bands[6] + driveAmount * 3.0).clamp(-12.0, 12.0);
    }
    // Stereo width adds airy sheen in upper-mids & highs.
    if (stereoWidth > 0.01) {
      bands[7] = (bands[7] + stereoWidth * 3.0).clamp(-12.0, 12.0);
      bands[8] = (bands[8] + stereoWidth * 4.0).clamp(-12.0, 12.0);
      bands[9] = (bands[9] + stereoWidth * 3.5).clamp(-12.0, 12.0);
    }

    final effects = <AudioEffect>[
      ApulsatorEffect(
        hz: turnSecondsToHz(spatial8dTurnSeconds),
        amount: spatial8dAmount.clamp(0.0, 1.0),
      ),
      for (var i = 0; i < eqFrequenciesHz.length; i++)
        EqualizerEffect(
          frequency: eqFrequenciesHz[i],
          width: 1.0,
          gain: (i < bands.length ? bands[i] : 0.0).clamp(-12.0, 12.0),
        ),
    ];

    if (reverbAmount > 0.02) {
      final decay = (0.15 + reverbAmount * 0.45).clamp(0.15, 0.65);
      final delayMs = (35 + (reverbAmount * 55).round()).clamp(35, 95);
      effects.add(
        AechoEffect(
          inGain: 0.85,
          outGain: 0.9,
          delays: '$delayMs',
          decays: decay.toStringAsFixed(2),
        ),
      );
    }

    return effects;
  }
}

/// Manages `libmpv` filter probing and glitch-free debounced DSP on
/// `mpv_audio_kit` (works identically on Android and Windows).
class VibeNovaDspController {
  VibeNovaDspController(this._player);

  final Player _player;
  final Map<String, Timer> _debounceTimers = {};
  Map<String, MpvFilterProbeResult> _probeResults = {};

  bool _masterEnabled = false;
  bool _slowedReverbActive = false;
  bool _nightcoreActive = false;
  SoundFxPreset _activePreset = SoundFxPreset.flat;
  double _pitchSemitones = 0.0;
  double _speed = 1.0;
  double _linkedRate = 1.0;
  double _reverbAmount = 0.0;
  double _driveAmount = 0.0;
  double _stereoWidth = 0.0;
  double _spatial8dAmount = 0.0;
  double _spatial8dTurnSeconds = 10.0;
  double _bassEqDb = 0.0;
  final List<double> _eqBandsDb = List<double>.filled(10, 0.0);

  bool get masterEnabled => _masterEnabled;
  bool get slowedReverbActive => _slowedReverbActive;
  bool get nightcoreActive => _nightcoreActive;
  SoundFxPreset get activePreset => _activePreset;
  double get pitchSemitones => _pitchSemitones;
  double get speed => _speed;
  double get linkedRate => _linkedRate;
  double get reverbAmount => _reverbAmount;
  double get driveAmount => _driveAmount;
  double get stereoWidth => _stereoWidth;
  double get spatial8dAmount => _spatial8dAmount;
  double get spatial8dTurnSeconds => _spatial8dTurnSeconds;
  double get bassEqDb => _bassEqDb;
  List<double> get eqBandsDb => List<double>.unmodifiable(_eqBandsDb);
  Map<String, MpvFilterProbeResult> get probeResults =>
      Map.unmodifiable(_probeResults);

  /// Probes all required DSP capabilities against the live `mpv_audio_kit`
  /// `libmpv` v0.42+ binary.
  Future<Map<String, MpvFilterProbeResult>> probeAllFilters() async {
    final results = <String, MpvFilterProbeResult>{};

    // 1. Test typed FFmpeg effects: apulsator, equalizer, aecho.
    final effectProbes = <String, AudioEffect>{
      'apulsator': const ApulsatorEffect(hz: 0.125, amount: 0.5),
      'equalizer': const EqualizerEffect(frequency: 60.0, width: 1.0, gain: 0.0),
      'aecho': const AechoEffect(
        inGain: 0.8,
        outGain: 0.88,
        delays: '60',
        decays: '0.4',
      ),
    };

    for (final entry in effectProbes.entries) {
      results[entry.key] = await _probeEffect(entry.key, entry.value);
    }

    // 2. Test scaletempo2 (mpv native speed with pitch correction).
    try {
      await _player.setPitchCorrection(true);
      await _player.setRate(1.05);
      await _player.setRate(1.0);
      results['scaletempo2'] = const MpvFilterProbeResult(
        filterName: 'scaletempo2',
        supported: true,
        detail: 'OK (mpv pitchCorrection + speed)',
      );
    } catch (e) {
      results['scaletempo2'] = MpvFilterProbeResult(
        filterName: 'scaletempo2',
        supported: false,
        detail: 'FAILED ($e)',
      );
    }

    // 3. Test mpv 0.42 native independent pitch property (via built-in scaletempo2).
    try {
      await _player.setPitch(1.05);
      await _player.setPitch(1.0);
      results['pitch (mpv native)'] = const MpvFilterProbeResult(
        filterName: 'pitch (mpv native)',
        supported: true,
        detail: 'OK (mpv v0.42 native independent pitch via scaletempo2)',
      );
    } catch (e) {
      results['pitch (mpv native)'] = MpvFilterProbeResult(
        filterName: 'pitch (mpv native)',
        supported: false,
        detail: 'FAILED ($e)',
      );
    }

    // 4. Test asetrate (used for linked Slowed+Reverb / Nightcore presets).
    results['asetrate'] = await _probeEffect(
      'asetrate',
      const AsetrateEffect(),
    );

    await _player.setAudioEffects(const []);
    _probeResults = results;

    if (_masterEnabled) {
      await _applyMasterState();
    }
    return results;
  }

  Future<MpvFilterProbeResult> _probeEffect(
    String name,
    AudioEffect effect,
  ) async {
    final errors = <String>[];
    final sub = _player.stream.log.listen((log) {
      final lower = log.text.toLowerCase();
      if (log.level == LogLevel.error ||
          log.level == LogLevel.fatal ||
          lower.contains('no such filter') ||
          lower.contains('cannot find') ||
          lower.contains('disabling filter')) {
        errors.add('[${log.prefix}] ${log.text}');
      }
    });

    try {
      await _player.setAudioEffects([effect]);
      await Future<void>.delayed(const Duration(milliseconds: 180));
      final af = await _player.getRawProperty('af') ?? '';
      await sub.cancel();

      final hasErr = errors.any((e) => e.toLowerCase().contains(name));
      final ok = !hasErr && af.isNotEmpty;
      return MpvFilterProbeResult(
        filterName: name,
        supported: ok,
        detail: ok
            ? 'OK (af="$af")'
            : 'FAILED (af="$af", logs=${errors.join("; ")})',
      );
    } catch (e) {
      await sub.cancel();
      return MpvFilterProbeResult(
        filterName: name,
        supported: false,
        detail: 'FAILED ($e)',
      );
    }
  }

  Future<void> setMasterEnabled(bool enabled) async {
    _masterEnabled = enabled;
    if (!enabled) {
      await resetToFlat(turnOffMaster: true);
      return;
    }
    await _applyMasterState();
  }

  Future<void> resetToFlat({bool turnOffMaster = false}) async {
    if (turnOffMaster) _masterEnabled = false;
    _slowedReverbActive = false;
    _nightcoreActive = false;
    _activePreset = SoundFxPreset.flat;
    _pitchSemitones = 0.0;
    _speed = 1.0;
    _linkedRate = 1.0;
    _reverbAmount = 0.0;
    _driveAmount = 0.0;
    _stereoWidth = 0.0;
    _spatial8dAmount = 0.0;
    _spatial8dTurnSeconds = 10.0;
    _bassEqDb = 0.0;
    for (var i = 0; i < _eqBandsDb.length; i++) {
      _eqBandsDb[i] = 0.0;
    }
    await _player.setAudioEffects(const []);
    await _player.setPitchCorrection(true);
    await _player.setRate(1.0);
    await _player.setPitch(1.0);
  }

  Future<void> applyPreset(SoundFxPreset preset) async {
    _activePreset = preset;
    _masterEnabled = preset != SoundFxPreset.flat;
    _slowedReverbActive = preset == SoundFxPreset.slowedReverb;
    _nightcoreActive = preset == SoundFxPreset.nightcore;
    _pitchSemitones = 0.0;
    _speed = 1.0;
    _linkedRate = preset == SoundFxPreset.slowedReverb
        ? 0.85
        : (preset == SoundFxPreset.nightcore ? 1.22 : 1.0);
    _reverbAmount = preset == SoundFxPreset.slowedReverb ? 0.55 : 0.0;
    _driveAmount = 0.0;
    _stereoWidth = preset == SoundFxPreset.spatial8d ? 0.45 : 0.0;
    _spatial8dAmount = preset == SoundFxPreset.spatial8d ? 0.85 : 0.0;
    for (var i = 0; i < _eqBandsDb.length; i++) {
      _eqBandsDb[i] = 0.0;
    }

    switch (preset) {
      case SoundFxPreset.flat:
        await resetToFlat(turnOffMaster: true);
        return;
      case SoundFxPreset.bassBoost:
        _eqBandsDb[0] = 7.0;
        _eqBandsDb[1] = 6.0;
        _eqBandsDb[2] = 3.5;
        _bassEqDb = 7.0;
        break;
      case SoundFxPreset.vocal:
        _eqBandsDb[4] = 2.0;
        _eqBandsDb[5] = 4.5;
        _eqBandsDb[6] = 4.0;
        _eqBandsDb[7] = 2.5;
        break;
      case SoundFxPreset.concertHall:
        _reverbAmount = 0.72;
        _stereoWidth = 0.65;
        _eqBandsDb[1] = 2.5;
        _eqBandsDb[7] = 2.5;
        break;
      case SoundFxPreset.lofiChill:
        _linkedRate = 0.94;
        _reverbAmount = 0.40;
        _driveAmount = 0.25;
        _eqBandsDb[7] = -3.0;
        _eqBandsDb[8] = -5.5;
        _eqBandsDb[9] = -7.0;
        break;
      case SoundFxPreset.clubEdm:
        _eqBandsDb[0] = 8.0;
        _eqBandsDb[1] = 6.5;
        _eqBandsDb[8] = 4.5;
        _eqBandsDb[9] = 4.0;
        _bassEqDb = 8.0;
        _driveAmount = 0.28;
        _stereoWidth = 0.50;
        break;
      case SoundFxPreset.studioCrisp:
        _eqBandsDb[1] = 2.0;
        _eqBandsDb[6] = 2.5;
        _eqBandsDb[8] = 4.0;
        _eqBandsDb[9] = 3.5;
        _stereoWidth = 0.35;
        break;
      case SoundFxPreset.slowedReverb:
      case SoundFxPreset.nightcore:
      case SoundFxPreset.spatial8d:
        break;
    }
    await _applyMasterState();
  }

  Future<void> _applyMasterState() async {
    if (_slowedReverbActive) {
      await _player.setPitch(1.0);
      await _player.setPitchCorrection(false);
      await _player.setRate(0.85);
      await _player.setAudioEffects(
        DspFilterBuilder.buildActiveEffects(
          spatial8dAmount: 0,
          spatial8dTurnSeconds: _spatial8dTurnSeconds,
          bassEqDb: 0,
          slowedReverb: true,
        ),
      );
      return;
    }

    if (_nightcoreActive) {
      await _player.setPitch(1.0);
      await _player.setPitchCorrection(false);
      await _player.setRate(1.22);
      await _player.setAudioEffects(const []);
      return;
    }

    final useLinked = (_linkedRate - 1.0).abs() > 0.01;
    if (useLinked) {
      await _player.setPitch(1.0);
      await _player.setPitchCorrection(false);
      await _player.setRate(_linkedRate);
    } else {
      await _player.setPitchCorrection(true);
      await _player.setRate(_speed);
      await _player.setPitch(
        DspFilterBuilder.semitonesToPitchRatio(_pitchSemitones),
      );
    }
    await _player.setAudioEffects(
      DspFilterBuilder.buildActiveEffects(
        spatial8dAmount: _spatial8dAmount,
        spatial8dTurnSeconds: _spatial8dTurnSeconds,
        bassEqDb: _bassEqDb,
        slowedReverb: false,
        eqBandsDb: _eqBandsDb,
        reverbAmount: _reverbAmount,
        driveAmount: _driveAmount,
        stereoWidth: _stereoWidth,
      ),
    );
  }

  /// Debounces slider updates (~75 ms) before issuing live `af-command` /
  /// property updates.
  void _debounced(String key, Future<void> Function() action) {
    _debounceTimers[key]?.cancel();
    _debounceTimers[key] = Timer(const Duration(milliseconds: 75), () {
      unawaited(action());
    });
  }

  void setPitchSemitones(double semitones) {
    _pitchSemitones = semitones.clamp(-12.0, 12.0);
    if (!_masterEnabled || _slowedReverbActive) return;
    _debounced('pitch', () async {
      await _player.setPitch(
        DspFilterBuilder.semitonesToPitchRatio(_pitchSemitones),
      );
    });
  }

  void setSpeed(double speed) {
    _speed = speed.clamp(0.5, 2.0);
    if (_slowedReverbActive) return;
    _debounced('speed', () async {
      await _player.setPitchCorrection(true);
      await _player.setRate(_speed);
    });
  }

  void setSpatial8dAmount(double amount) {
    _spatial8dAmount = amount.clamp(0.0, 1.0);
    if (!_masterEnabled || _slowedReverbActive) return;
    _debounced('8d_amount', () async {
      await _player.updateAudioEffects((fx) => [
            for (final e in fx)
              e is ApulsatorEffect
                  ? e.copyWith(amount: _spatial8dAmount)
                  : e,
          ]);
    });
  }

  void setSpatial8dTurnSeconds(double turnSeconds) {
    _spatial8dTurnSeconds = turnSeconds.clamp(2.0, 20.0);
    if (!_masterEnabled || _slowedReverbActive) return;
    _debounced('8d_hz', () async {
      await _player.updateAudioEffects((fx) => [
            for (final e in fx)
              e is ApulsatorEffect
                  ? e.copyWith(
                      hz: DspFilterBuilder.turnSecondsToHz(_spatial8dTurnSeconds),
                    )
                  : e,
          ]);
    });
  }

  void setEqBandDb(int bandIndex, double gainDb) {
    if (bandIndex < 0 || bandIndex >= _eqBandsDb.length) return;
    final clamped = gainDb.clamp(-12.0, 12.0);
    _eqBandsDb[bandIndex] = clamped;
    if (bandIndex == 0) _bassEqDb = clamped;
    if (!_masterEnabled || _slowedReverbActive || _nightcoreActive) return;

    final targetFreq = DspFilterBuilder.eqFrequenciesHz[bandIndex];
    _debounced('eq_$bandIndex', () async {
      await _player.updateAudioEffects((fx) => [
            for (final e in fx)
              (e is EqualizerEffect && (e.frequency - targetFreq).abs() < 1.0)
                  ? e.copyWith(gain: clamped)
                  : e,
          ]);
    });
  }

  void setBassEqDb(double gainDb) => setEqBandDb(0, gainDb);

  void setLinkedRate(double rate) {
    _linkedRate = rate.clamp(0.5, 1.5);
    _slowedReverbActive = false;
    _nightcoreActive = false;
    if (!_masterEnabled) return;
    _debounced('linked_rate', _applyMasterState);
  }

  void setReverbAmount(double amount) {
    _reverbAmount = amount.clamp(0.0, 1.0);
    if (!_masterEnabled) return;
    _debounced('reverb', _applyMasterState);
  }

  void setDriveAmount(double amount) {
    _driveAmount = amount.clamp(0.0, 1.0);
    if (!_masterEnabled) return;
    _debounced('drive', _applyMasterState);
  }

  void setStereoWidth(double amount) {
    _stereoWidth = amount.clamp(0.0, 1.0);
    if (!_masterEnabled) return;
    _debounced('stereo_width', _applyMasterState);
  }

  Future<void> setSlowedReverb(bool enabled) async {
    _slowedReverbActive = enabled;
    if (enabled && !_masterEnabled) {
      _masterEnabled = true;
    }
    await _applyMasterState();
  }

  void dispose() {
    for (final timer in _debounceTimers.values) {
      timer.cancel();
    }
    _debounceTimers.clear();
  }
}
