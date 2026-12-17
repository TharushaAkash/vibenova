import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/settings/app_settings.dart';
import '../../services/jam/vibe_jam_service.dart';

/// Opens Spotify Connect–style Audio Output & VibeJam Hub on Desktop & Mobile.
Future<void> showVibeConnectDialog(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFF121216),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (ctx) => const _VibeConnectSheet(),
  );
}

/// Opens VibeJam (up to 5 listeners over Wi-Fi/LAN) modal sheet.
Future<void> showVibeJamDialog(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF121216),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: const _VibeJamSheet(),
    ),
  );
}

class _VibeConnectSheet extends ConsumerWidget {
  const _VibeConnectSheet();

  Future<void> _openWindowsSoundSettings() async {
    if (Platform.isWindows) {
      try {
        await Process.start('cmd', ['/c', 'start', 'ms-settings:sound']);
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accent = ref.watch(appSettingsProvider).accent.color;
    final jam = ref.watch(vibeJamProvider);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.devices_rounded, color: accent, size: 24),
                const SizedBox(width: 10),
                const Text(
                  'Connect',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(
                color: VibeColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: VibeColors.borderSubtle),
              ),
              child: ListTile(
                leading: Icon(Icons.computer_rounded, color: accent),
                title: Text(
                  Platform.isWindows ? 'This Windows PC' : 'This device',
                  style: TextStyle(
                    color: accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: const Text(
                  'Playing · High-fidelity mpv output',
                  style: TextStyle(color: VibeColors.textSecondary, fontSize: 12),
                ),
                trailing: Icon(Icons.volume_up_rounded, color: accent),
              ),
            ),
            const SizedBox(height: 10),
            if (Platform.isWindows)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _openWindowsSoundSettings,
                  icon: const Icon(Icons.speaker_group_rounded, size: 18),
                  label: const Text('Switch Windows Audio Output / Bluetooth'),
                ),
              ),
            const SizedBox(height: 14),
            InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                Navigator.of(context).pop();
                showVibeJamDialog(context);
              },
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      accent.withValues(alpha: 0.25),
                      VibeColors.surfaceElevated,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: accent.withValues(alpha: 0.45)),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: accent.withValues(alpha: 0.2),
                      child: Icon(Icons.groups_rounded, color: accent),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            jam.isActive
                                ? 'VibeJam Active (${jam.participants.length}/${VibeJamNotifier.maxUsers})'
                                : 'Start a VibeJam',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 15.5,
                            ),
                          ),
                          Text(
                            jam.isActive
                                ? 'Code: ${jam.code} · Cross-device with Android & PC'
                                : 'Listen together with up to 5 friends on Wi-Fi',
                            style: const TextStyle(
                              color: VibeColors.textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VibeJamSheet extends ConsumerStatefulWidget {
  const _VibeJamSheet();

  @override
  ConsumerState<_VibeJamSheet> createState() => _VibeJamSheetState();
}

class _VibeJamSheetState extends ConsumerState<_VibeJamSheet> {
  final TextEditingController _nameCtrl = TextEditingController(
    text: Platform.localHostname,
  );
  final TextEditingController _hostCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _hostCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = ref.watch(appSettingsProvider).accent.color;
    final jam = ref.watch(vibeJamProvider);
    final notifier = ref.read(vibeJamProvider.notifier);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.groups_rounded, color: accent, size: 26),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'VibeJam',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Live group session · Max ${VibeJamNotifier.maxUsers} listeners (PC & Android)',
                        style: TextStyle(
                          color: VibeColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (jam.errorMessage != null) ...[
              const SizedBox(height: 10),
              Text(
                jam.errorMessage!,
                style: const TextStyle(color: Colors.redAccent, fontSize: 13),
              ),
            ],
            const SizedBox(height: 14),
            if (!jam.isActive) ...[
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Your display name',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.black,
                  ),
                  onPressed: () => notifier.startHosting(_nameCtrl.text),
                  child: const Text(
                    'Start a Jam (Host)',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 10),
              TextField(
                controller: _hostCtrl,
                decoration: const InputDecoration(
                  labelText: 'Join friend\'s Host IP (e.g. 192.168.1.12)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: OutlinedButton(
                  onPressed: () =>
                      notifier.joinJam(_hostCtrl.text, _nameCtrl.text),
                  child: const Text('Join Jam'),
                ),
              ),
            ] else ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: VibeColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: accent.withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Code: ${jam.code}',
                            style: TextStyle(
                              color: accent,
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'Host: ${jam.hostAddress}',
                            style: const TextStyle(
                              color: VibeColors.textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copy invite',
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: jam.inviteText));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Jam invite copied!')),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Listeners (${jam.participants.length}/${VibeJamNotifier.maxUsers})',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              for (final p in jam.participants)
                ListTile(
                  dense: true,
                  leading: Icon(Icons.person_rounded, color: accent),
                  title: Text(p.name),
                  subtitle: Text(p.isHost ? 'Host' : 'Guest'),
                  trailing: (jam.role == JamRole.host && !p.isHost)
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => notifier.kickParticipant(p.id),
                        )
                      : null,
                ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.redAccent,
                  ),
                  onPressed: () => notifier.stopJam(),
                  child: Text(
                    jam.role == JamRole.host ? 'End Jam' : 'Leave Jam',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
