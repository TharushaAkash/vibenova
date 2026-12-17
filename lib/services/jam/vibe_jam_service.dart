import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/music_models.dart';
import '../../core/providers/player_providers.dart';
import '../audio/queue_controller.dart';

enum JamRole { none, host, guest }

class JamParticipant {
  const JamParticipant({
    required this.id,
    required this.name,
    this.isHost = false,
  });

  final String id;
  final String name;
  final bool isHost;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'isHost': isHost,
      };

  factory JamParticipant.fromJson(Map<String, dynamic> map) => JamParticipant(
        id: (map['id'] as String?) ?? '',
        name: (map['name'] as String?) ?? 'Listener',
        isHost: (map['isHost'] as bool?) ?? false,
      );
}

class VibeJamState {
  const VibeJamState({
    this.role = JamRole.none,
    this.code = '',
    this.hostAddress = '',
    this.participants = const [],
    this.myId = '',
    this.syncedTrackTitle,
    this.errorMessage,
  });

  final JamRole role;
  final String code;
  final String hostAddress;
  final List<JamParticipant> participants;
  final String myId;
  final String? syncedTrackTitle;
  final String? errorMessage;

  bool get isActive => role != JamRole.none;
  String get inviteText =>
      'Join my VibeNova Jam! Code: $code\nHost: $hostAddress\nvibenova://jam/$hostAddress/$code';

  VibeJamState copyWith({
    JamRole? role,
    String? code,
    String? hostAddress,
    List<JamParticipant>? participants,
    String? myId,
    String? syncedTrackTitle,
    String? errorMessage,
    bool clearError = false,
  }) {
    return VibeJamState(
      role: role ?? this.role,
      code: code ?? this.code,
      hostAddress: hostAddress ?? this.hostAddress,
      participants: participants ?? this.participants,
      myId: myId ?? this.myId,
      syncedTrackTitle: syncedTrackTitle ?? this.syncedTrackTitle,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Cross-platform Spotify Jam–style collaborative session (works between
/// Windows Desktop and Android Mobile over Wi-Fi/LAN!), strictly limited to
/// [maxUsers] = 5 listeners (1 Host + up to 4 Guests).
class VibeJamNotifier extends Notifier<VibeJamState> {
  static const int maxUsers = 5;
  static const int jamPort = 47821;
  static const int discoveryPort = 47822;

  HttpServer? _server;
  RawDatagramSocket? _udpHostSocket;
  Timer? _pollTimer;
  String? _lastSyncedVideoId;
  bool? _lastSyncedIsPlaying;
  int _consecutivePollFailures = 0;
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 4),
      receiveTimeout: const Duration(seconds: 5),
      headers: const {'Connection': 'close'},
    ),
  );

  @override
  VibeJamState build() {
    ref.onDispose(() {
      unawaited(stopJam());
      _dio.close();
    });
    return const VibeJamState();
  }

  Future<void> startHosting(String hostName) async {
    await stopJam();
    final cleanName = hostName.trim().isEmpty
        ? 'Desktop Host'
        : hostName.trim().substring(0, min(24, hostName.trim().length));
    final myId = _randomId(8);
    final ip = await _detectLocalIpv4() ?? '127.0.0.1';
    final hostAddr = '$ip:$jamPort';
    final code = _randomCode(6);

    try {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, jamPort);
      _server!.listen(_handleRequest);
      unawaited(_startUdpDiscoveryResponder(code, ip, cleanName));
      state = VibeJamState(
        role: JamRole.host,
        code: code,
        hostAddress: hostAddr,
        participants: [JamParticipant(id: myId, name: cleanName, isHost: true)],
        myId: myId,
      );
    } catch (e) {
      state = state.copyWith(errorMessage: 'Could not start Jam server: $e');
    }
  }

  Future<void> _startUdpDiscoveryResponder(
    String code,
    String hostIp,
    String hostName,
  ) async {
    try {
      _udpHostSocket?.close();
      final sock = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        discoveryPort,
        reuseAddress: true,
      );
      sock.broadcastEnabled = true;
      _udpHostSocket = sock;
      sock.listen((event) {
        if (event != RawSocketEvent.read) return;
        final dg = sock.receive();
        if (dg == null) return;
        final msg = utf8.decode(dg.data, allowMalformed: true).trim();
        if (msg.startsWith('VIBENOVA_FIND|')) {
          final wanted = msg.substring('VIBENOVA_FIND|'.length).trim().toUpperCase();
          if (wanted == 'ANY' || wanted == code.toUpperCase()) {
            final reply = 'VIBENOVA_HOST|$code|$hostIp|$jamPort|$hostName';
            sock.send(utf8.encode(reply), dg.address, dg.port);
          }
        }
      });
    } catch (_) {}
  }

  Future<String?> _discoverHostByCode(String code) async {
    final upper = code.toUpperCase();
    // Run fast UDP broadcast AND parallel TCP /24 subnet scan in parallel!
    // TCP subnet scan works even when routers/hotspots block UDP broadcasts.
    final udpFuture = _discoverByUdp(upper);
    final tcpFuture = _discoverByTcpSubnetScan(upper);
    final first = await Future.any([
      udpFuture.then((v) async => v ?? await tcpFuture),
      tcpFuture.then((v) async => v ?? await udpFuture),
    ]);
    return first;
  }

  Future<String?> _discoverByUdp(String upper) async {
    RawDatagramSocket? sock;
    try {
      sock = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      sock.broadcastEnabled = true;
      final completer = Completer<String?>();

      sock.listen((event) {
        if (event != RawSocketEvent.read || completer.isCompleted) return;
        final dg = sock?.receive();
        if (dg == null) return;
        final msg = utf8.decode(dg.data, allowMalformed: true).trim();
        if (msg.startsWith('VIBENOVA_HOST|')) {
          final parts = msg.split('|');
          if (parts.length >= 4 && parts[1].toUpperCase() == upper) {
            final ip = parts[2].trim();
            final port = parts[3].trim();
            if (ip.isNotEmpty) {
              completer.complete('$ip:${port.isEmpty ? jamPort : port}');
            }
          }
        }
      });

      final payload = utf8.encode('VIBENOVA_FIND|$upper');
      final targets = <InternetAddress>[InternetAddress('255.255.255.255')];
      final localIp = await _detectLocalIpv4();
      if (localIp != null) {
        final octets = localIp.split('.');
        if (octets.length == 4) {
          targets.add(
            InternetAddress('${octets[0]}.${octets[1]}.${octets[2]}.255'),
          );
        }
      }
      for (int attempt = 0; attempt < 2; attempt++) {
        if (completer.isCompleted) break;
        for (final t in targets) {
          try {
            sock.send(payload, t, discoveryPort);
          } catch (_) {}
        }
        await Future<void>.delayed(const Duration(milliseconds: 450));
      }
      if (!completer.isCompleted) {
        completer.complete(null);
      }
      return await completer.future;
    } catch (_) {
      return null;
    } finally {
      sock?.close();
    }
  }

  Future<String?> _discoverByTcpSubnetScan(String upper) async {
    try {
      String? found;

      Future<void> probeIp(String ip) async {
        if (found != null) return;
        Socket? s;
        try {
          s = await Socket.connect(
            ip,
            jamPort,
            timeout: const Duration(milliseconds: 480),
          );
          if (found != null) return;
          s.write(
            'GET /state HTTP/1.1\r\nHost: $ip\r\nConnection: close\r\n\r\n',
          );
          final chunks = <int>[];
          await for (final c in s.timeout(const Duration(milliseconds: 800))) {
            chunks.addAll(c);
            if (chunks.length > 8192) break;
          }
          final raw = utf8.decode(chunks, allowMalformed: true);
          final idx = raw.indexOf('{');
          if (idx >= 0) {
            final map = _asJsonMap(raw.substring(idx));
            final hostCode = (map?['code'] as String?)?.toUpperCase();
            if (hostCode == upper) {
              found = '$ip:$jamPort';
            }
          }
        } catch (_) {
        } finally {
          try {
            s?.destroy();
          } catch (_) {}
        }
      }

      // 1. Instant ARP neighbor cache probe (< 100ms, works across any subnet/hotspot!)
      if (Platform.isWindows) {
        try {
          final arp = await Process.run('arp', const ['-a']);
          final matches = RegExp(
            r'\b((?:192\.168|10\.\d{1,3}|172\.(?:1[6-9]|2\d|3[01]))\.\d{1,3}\.\d{1,3})\b',
          ).allMatches(arp.stdout.toString());
          final arpIps = matches
              .map((m) => m.group(1)!)
              .where((ip) => !ip.endsWith('.255') && !ip.endsWith('.0'))
              .toSet()
              .toList();
          if (arpIps.isNotEmpty) {
            await Future.wait(arpIps.map(probeIp));
            if (found != null) return found;
          }
        } catch (_) {}
      }

      // 2. Scan EVERY real LAN /24 subnet (Wi-Fi/Ethernet first, skipping WSL/VMware/VirtualBox!)
      final localIps = await _detectAllLocalIpv4s();
      final scannedPrefixes = <String>{};
      for (final localIp in localIps) {
        if (found != null) break;
        final octets = localIp.split('.');
        if (octets.length != 4) continue;
        final prefix = '${octets[0]}.${octets[1]}.${octets[2]}';
        if (!scannedPrefixes.add(prefix)) continue;

        for (int start = 1; start <= 254 && found == null; start += 64) {
          final end = min(254, start + 63);
          await Future.wait([
            for (int i = start; i <= end; i++) probeIp('$prefix.$i'),
          ]);
        }
      }
      return found;
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic>? _asJsonMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return null;
  }

  Future<void> joinJam(String rawHostInput, String guestName) async {
    final cleaned = rawHostInput
        .trim()
        .replaceFirst('vibenova://jam/', '')
        .split('/')
        .first
        .trim();
    if (cleaned.isEmpty) {
      state = state.copyWith(
        errorMessage: 'Enter a 6-character Jam Code or Host IP (e.g. 192.168.1.10)',
      );
      return;
    }

    state = state.copyWith(clearError: true);

    String targetAddr;
    final looksLikeIpOrHost = cleaned.contains('.') || cleaned.contains(':');
    if (!looksLikeIpOrHost) {
      final discovered = await _discoverHostByCode(cleaned);
      if (discovered == null) {
        state = state.copyWith(
          errorMessage:
              'Jam code "$cleaned" not found on this Wi-Fi. Make sure both devices are on the same Wi-Fi, or enter the Host IP.',
        );
        return;
      }
      targetAddr = discovered;
    } else {
      targetAddr = cleaned.contains(':') ? cleaned : '$cleaned:$jamPort';
    }

    final cleanName = guestName.trim().isEmpty
        ? 'Desktop Guest'
        : guestName.trim().substring(0, min(24, guestName.trim().length));
    final myId = _randomId(8);

    try {
      final resp = await _dio.post<dynamic>(
        'http://$targetAddr/join',
        data: jsonEncode(JamParticipant(id: myId, name: cleanName).toJson()),
        options: Options(
          contentType: 'application/json',
          headers: const {'Connection': 'close'},
          validateStatus: (_) => true,
        ),
      );
      if (resp.statusCode == 409) {
        state = state.copyWith(
          errorMessage: 'Jam is full ($maxUsers/$maxUsers users max)',
        );
        return;
      }
      final data = _asJsonMap(resp.data);
      if (resp.statusCode != 200 || data == null) {
        state = state.copyWith(errorMessage: 'Unable to connect to Jam host');
        return;
      }
      final parts = (data['participants'] as List? ?? const [])
          .whereType<Map>()
          .map((m) => JamParticipant.fromJson(Map<String, dynamic>.from(m)))
          .toList();
      final trackMap = _asJsonMap(data['currentTrack']);
      _lastSyncedVideoId = null;
      _lastSyncedIsPlaying = null;
      _consecutivePollFailures = 0;
      state = VibeJamState(
        role: JamRole.guest,
        code: (data['code'] as String?) ?? '',
        hostAddress: targetAddr,
        participants: parts,
        myId: myId,
        syncedTrackTitle: trackMap?['title'] as String?,
      );
      _applyHostPlaybackSync(data);
      _startGuestPolling(targetAddr);
    } catch (_) {
      state = state.copyWith(
        errorMessage:
            'Could not reach Jam host at $targetAddr. Check Wi-Fi / Firewall.',
      );
    }
  }

  void kickParticipant(String id) {
    if (state.role != JamRole.host) return;
    state = state.copyWith(
      participants:
          state.participants.where((p) => p.id != id || p.isHost).toList(),
    );
  }

  Future<void> stopJam({String? reason}) async {
    final prev = state;
    _pollTimer?.cancel();
    _pollTimer = null;
    if (prev.role == JamRole.guest &&
        prev.hostAddress.isNotEmpty &&
        reason == null) {
      try {
        await _dio.post<void>(
          'http://${prev.hostAddress}/leave',
          data: prev.myId,
          options: Options(
            headers: const {'Connection': 'close'},
            validateStatus: (_) => true,
          ),
        );
      } catch (_) {}
    }
    _udpHostSocket?.close();
    _udpHostSocket = null;
    await _server?.close(force: true);
    _server = null;
    _lastSyncedVideoId = null;
    _lastSyncedIsPlaying = null;
    _consecutivePollFailures = 0;
    state = VibeJamState(errorMessage: reason);
  }

  void _applyHostPlaybackSync(Map<String, dynamic> data) {
    final trackMap = _asJsonMap(data['currentTrack']);
    final vid = trackMap?['videoId'] as String?;
    final hostPlaying = (data['isPlaying'] as bool?) ?? false;
    final hostPosMs = (data['positionMs'] as num?)?.toInt() ?? 0;

    if (vid != null && vid.isNotEmpty && vid != _lastSyncedVideoId) {
      _lastSyncedVideoId = vid;
      _lastSyncedIsPlaying = hostPlaying;
      final track = MusicTrack(
        id: vid,
        videoId: vid,
        title: (trackMap?['title'] as String?) ?? 'Jam Track',
        artistDisplay: (trackMap?['artist'] as String?) ?? 'VibeJam',
        thumbnailUrl: trackMap?['thumbnailUrl'] as String?,
      );
      unawaited(() async {
        await ref
            .read(queueControllerProvider.notifier)
            .playSingle(track, sourceLabel: 'VibeJam · ${state.code}');
        if (hostPosMs > 2500) {
          await Future<void>.delayed(const Duration(milliseconds: 900));
          await ref
              .read(playerCoreProvider)
              ?.seek(Duration(milliseconds: hostPosMs));
        }
        if (!hostPlaying) {
          await ref.read(playerCoreProvider)?.pause();
        }
      }());
      return;
    }

    // Same track: sync play/pause & large seek jumps (> 4s drift)
    final core = ref.read(playerCoreProvider);
    if (core != null && vid != null && vid == _lastSyncedVideoId) {
      if (_lastSyncedIsPlaying != hostPlaying) {
        _lastSyncedIsPlaying = hostPlaying;
        if (hostPlaying) {
          unawaited(core.play());
        } else {
          unawaited(core.pause());
        }
      }
      final localMs = (ref.read(positionProvider).asData?.value ??
              Duration.zero)
          .inMilliseconds;
      if (hostPosMs > 0 && (localMs - hostPosMs).abs() > 4500) {
        unawaited(core.seek(Duration(milliseconds: hostPosMs)));
      }
    }
  }

  void _startGuestPolling(String targetAddr) {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(milliseconds: 1500), (_) async {
      if (state.role != JamRole.guest) return;
      try {
        final resp = await _dio.get<dynamic>(
          'http://$targetAddr/state?id=${state.myId}',
          options: Options(
            headers: const {'Connection': 'close'},
            validateStatus: (_) => true,
          ),
        );
        final data = _asJsonMap(resp.data);
        if (resp.statusCode != 200 || data == null) {
          _consecutivePollFailures++;
          if (_consecutivePollFailures >= 2) {
            await stopJam(reason: 'Host ended the Jam session');
          }
          return;
        }
        _consecutivePollFailures = 0;
        final parts = (data['participants'] as List? ?? const [])
            .whereType<Map>()
            .map((m) => JamParticipant.fromJson(Map<String, dynamic>.from(m)))
            .toList();
        if (!parts.any((p) => p.id == state.myId)) {
          await stopJam(reason: 'Removed from Jam by host');
          return;
        }
        final trackMap = _asJsonMap(data['currentTrack']);
        state = state.copyWith(
          participants: parts,
          syncedTrackTitle: trackMap?['title'] as String?,
          clearError: true,
        );
        _applyHostPlaybackSync(data);
      } catch (_) {
        _consecutivePollFailures++;
        if (_consecutivePollFailures >= 2) {
          await stopJam(reason: 'Host ended the Jam session');
        }
      }
    });
  }

  Future<void> _handleRequest(HttpRequest req) async {
    try {
      final path = req.uri.path;
      req.response.headers.contentType = ContentType.json;
      if (req.method == 'GET' && path == '/state') {
        req.response.statusCode = 200;
        req.response.write(jsonEncode(_buildStatePayload()));
      } else if (req.method == 'POST' && path == '/join') {
        final raw = await utf8.decoder.bind(req).join();
        if (raw.length > 16384) {
          req.response.statusCode = 413;
          req.response.write('{"error":"too large"}');
        } else {
          final guest = JamParticipant.fromJson(
            jsonDecode(raw) as Map<String, dynamic>,
          );
          final cur = state.participants;
          if (!cur.any((p) => p.id == guest.id) && cur.length >= maxUsers) {
            req.response.statusCode = 409;
            req.response.write('{"error":"Jam is full ($maxUsers/$maxUsers)"}');
          } else {
            if (!cur.any((p) => p.id == guest.id)) {
              state = state.copyWith(
                participants: [
                  ...cur,
                  JamParticipant(id: guest.id, name: guest.name),
                ].take(maxUsers).toList(),
              );
            }
            req.response.statusCode = 200;
            req.response.write(jsonEncode(_buildStatePayload()));
          }
        }
      } else if (req.method == 'POST' && path == '/leave') {
        final gid = (await utf8.decoder.bind(req).join()).trim();
        state = state.copyWith(
          participants:
              state.participants.where((p) => p.id != gid || p.isHost).toList(),
        );
        req.response.statusCode = 200;
        req.response.write('{"ok":true}');
      } else if (req.method == 'POST' && path == '/add') {
        final raw = await utf8.decoder.bind(req).join();
        final map = jsonDecode(raw) as Map<String, dynamic>;
        final vid = (map['videoId'] as String?) ?? '';
        if (vid.isNotEmpty) {
          final tr = MusicTrack(
            id: vid,
            videoId: vid,
            title: (map['title'] as String?) ?? 'Track',
            artistDisplay: (map['artist'] as String?) ?? 'Artist',
            thumbnailUrl: map['thumbnailUrl'] as String?,
          );
          ref.read(queueControllerProvider.notifier).addToQueue(tr);
        }
        req.response.statusCode = 200;
        req.response.write('{"ok":true}');
      } else {
        req.response.statusCode = 404;
        req.response.write('{"error":"not found"}');
      }
    } catch (_) {
      req.response.statusCode = 400;
    } finally {
      await req.response.close();
    }
  }

  Map<String, dynamic> _buildStatePayload() {
    final q = ref.read(queueControllerProvider);
    final isPlaying = ref.read(isPlayingProvider).asData?.value ?? false;
    final posMs =
        ref.read(positionProvider).asData?.value.inMilliseconds ??
            q.restoredPositionMs;
    final tr = q.currentTrack;
    return {
      'code': state.code,
      'hostAddress': state.hostAddress,
      'participants': state.participants.map((p) => p.toJson()).toList(),
      'currentTrack': tr == null
          ? null
          : {
              'videoId': tr.effectiveVideoId ?? tr.id,
              'title': tr.title,
              'artist': tr.artistDisplay,
              'thumbnailUrl': tr.thumbnailUrl,
            },
      'isPlaying': isPlaying,
      'positionMs': posMs,
      'queueSize': q.tracks.length,
    };
  }

  Future<List<String>> _detectAllLocalIpv4s() async {
    final wifiOrLan = <String>[];
    final otherPrivate = <String>[];
    try {
      final ifaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
      for (final iface in ifaces) {
        final nameLower = iface.name.toLowerCase();
        final isVirtual = nameLower.contains('vethernet') ||
            nameLower.contains('wsl') ||
            nameLower.contains('virtualbox') ||
            nameLower.contains('vmware') ||
            nameLower.contains('docker') ||
            nameLower.contains('hyper-v') ||
            nameLower.contains('loopback') ||
            nameLower.contains('bluetooth') ||
            nameLower.contains('tailscale') ||
            nameLower.contains('zerotier');
        final isPreferred = nameLower.contains('wi-fi') ||
            nameLower.contains('wifi') ||
            nameLower.contains('wlan') ||
            nameLower.contains('wireless') ||
            nameLower.contains('ethernet');
        for (final addr in iface.addresses) {
          if (addr.isLoopback) continue;
          final ip = addr.address;
          final isPrivate = ip.startsWith('192.168.') ||
              ip.startsWith('10.') ||
              ip.startsWith('172.');
          if (!isPrivate) continue;
          if (!isVirtual && isPreferred) {
            wifiOrLan.add(ip);
          } else if (!isVirtual) {
            otherPrivate.add(ip);
          }
        }
      }
    } catch (_) {}
    return [...wifiOrLan, ...otherPrivate].toSet().toList();
  }

  Future<String?> _detectLocalIpv4() async {
    final all = await _detectAllLocalIpv4s();
    return all.isNotEmpty ? all.first : null;
  }

  String _randomCode(int len) {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random();
    return List.generate(len, (_) => chars[r.nextInt(chars.length)]).join();
  }

  String _randomId(int len) {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final r = Random();
    return List.generate(len, (_) => chars[r.nextInt(chars.length)]).join();
  }
}

final vibeJamProvider = NotifierProvider<VibeJamNotifier, VibeJamState>(
  VibeJamNotifier.new,
);
