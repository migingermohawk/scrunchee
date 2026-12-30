import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../i18n/strings.g.dart';
import '../profiles/active_profile_provider.dart';
import '../screens/settings/settings_utils.dart';
import '../services/request_labels.dart';
import '../services/settings_service.dart';
import 'app_icon.dart';
import 'settings_builder.dart';

class RequestLabelTiles extends StatelessWidget {
  const RequestLabelTiles({super.key});

  /// The two request button names (blank = the app's own wording).
  @override
  Widget build(BuildContext context) {
    return Consumer<ActiveProfileProvider>(
      builder: (context, activeProfile, _) {
        final profileId = activeProfile.activeId;
        Widget tile(StringPref pref, String title, String hint, String builtIn) {
          return SettingValueBuilder<String>(
            pref: pref,
            builder: (context, value, _) {
              return ListTile(
                leading: const AppIcon(Symbols.label_rounded, fill: 1),
                title: Text(title),
                subtitle: Text(value.trim().isEmpty ? builtIn : value),
                trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
                onTap: () => showTextValueDialog(
                  context,
                  pref: pref,
                  title: title,
                  description: t.settings.requestLabelsDescription,
                  hint: hint,
                  current: value,
                ),
              );
            },
          );
        }

        return Column(
          children: [
            tile(
              RequestLabels.normalPrefFor(profileId),
              t.settings.requestLabelNormal,
              t.settings.requestLabelHintNormal,
              t.seerr.request,
            ),
            tile(
              RequestLabels.altPrefFor(profileId),
              t.settings.requestLabelAlternative,
              t.settings.requestLabelHintAlternative,
              t.seerr.request4kLabel,
            ),
          ],
        );
      },
    );
  }
}
