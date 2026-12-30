import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../providers/companion_remote_provider.dart';
import '../../services/companion_remote/remote_pairing.dart';
import '../../utils/dialogs.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';

/// The devices paired by code for Send to & Remote (Feature 77), with Remove.
class PairedDevicesScreen extends StatefulWidget {
  const PairedDevicesScreen({super.key});

  @override
  State<PairedDevicesScreen> createState() => _PairedDevicesScreenState();
}

class _PairedDevicesScreenState extends State<PairedDevicesScreen> {
  List<PairedDevice>? _devices;
  StreamSubscription<void>? _changes;

  @override
  void initState() {
    super.initState();
    _changes = PairedDeviceStore.changes.listen((_) => _load());
    unawaited(_load());
  }

  @override
  void dispose() {
    _changes?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final devices = await PairedDeviceStore.load();
    if (mounted) setState(() => _devices = devices);
  }

  Future<void> _remove(PairedDevice device) async {
    final confirmed = await showDeleteConfirmation(
      context,
      title: t.companionRemote.pairCode.remove,
      message: t.companionRemote.pairCode.removeConfirm(name: device.name),
      confirmText: t.companionRemote.pairCode.remove,
    );
    if (!confirmed || !mounted) return;
    await context.read<CompanionRemoteProvider>().unpair(device.id);
  }

  IconData _icon(String platform) {
    final p = platform.toLowerCase();
    if (p.contains('tv')) return Symbols.tv_rounded;
    if (p.contains('android') || p.contains('ios')) return Symbols.phone_android_rounded;
    return Symbols.computer_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final devices = _devices;
    return SettingsPage(
      title: Text(t.companionRemote.pairCode.pairedDevices),
      children: [
        SettingsGroup(
          children: [
            if (devices == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (devices.isEmpty)
              ListTile(title: Text(t.companionRemote.pairCode.noPairedDevices))
            else
              for (final device in devices)
                SettingNavigationTile(
                  icon: _icon(device.platform),
                  title: device.name.isEmpty ? device.platform : device.name,
                  subtitle: device.platform,
                  trailingIcon: Symbols.delete_rounded,
                  onTap: () => _remove(device),
                ),
          ],
        ),
      ],
    );
  }
}
