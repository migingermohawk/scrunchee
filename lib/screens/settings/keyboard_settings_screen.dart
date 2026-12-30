import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../i18n/strings.g.dart';
import '../../services/keyboard_shortcuts_service.dart';
import '../../services/settings_service.dart' as settings;
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';
import 'keyboard_shortcuts_screen.dart';

/// Extracted from the main Settings screen (BACKLOG-I1) — see
/// `ConnectionsSettingsScreen`'s doc comment for the rationale. Only reached
/// when `KeyboardShortcutsService.isPlatformSupported()`, same gate the
/// original inline section used.
class KeyboardSettingsScreen extends StatefulWidget {
  const KeyboardSettingsScreen({super.key});

  @override
  State<KeyboardSettingsScreen> createState() => _KeyboardSettingsScreenState();
}

class _KeyboardSettingsScreenState extends State<KeyboardSettingsScreen> {
  KeyboardShortcutsService? _keyboardService;

  @override
  void initState() {
    super.initState();
    KeyboardShortcutsService.getInstance().then((s) {
      if (mounted) setState(() => _keyboardService = s);
    });
  }

  @override
  Widget build(BuildContext context) {
    return SettingsPage(
      title: Text(t.settings.keyboardShortcuts),
      children: [
        SettingsGroup(
          children: [
            SettingNavigationTile(
              icon: Symbols.keyboard_rounded,
              title: t.settings.videoPlayerControls,
              subtitle: t.settings.keyboardShortcutsDescription,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => KeyboardShortcutsScreen(keyboardService: _keyboardService!)),
                );
              },
            ),
            SettingSwitchTile(
              pref: settings.SettingsService.videoPlayerNavigationEnabled,
              icon: Symbols.gamepad_rounded,
              title: t.settings.videoPlayerNavigation,
              subtitle: t.settings.videoPlayerNavigationDescription,
            ),
          ],
        ),
      ],
    );
  }
}
