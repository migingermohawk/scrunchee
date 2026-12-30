import 'package:flutter/material.dart';

import '../i18n/strings.g.dart';
import '../screens/settings/update_release_details_screen.dart';
import '../widgets/dialog_action_button.dart';
import 'dialogs.dart';
import '../widgets/app_popup.dart';

/// Small "an update exists" notice. Skip/Install/View-Release-Page all live
/// on [UpdateReleaseDetailsScreen] (reached via "View Release Notes") rather
/// than here, so they're consistently available regardless of whether this
/// dialog was triggered by a manual check or the startup auto-check —
/// previously Skip only existed on the auto-check path.
Future<void> showUpdateAvailableDialog(
  BuildContext context,
  Map<String, dynamic> updateInfo, {
  required String title,
  required String dismissLabel,
}) {
  return showAppPopup<void>(
    context: context,
    builder: (dialogContext) {
      final latestVersion = updateInfo['latestVersion'] as String;

      return AppPopupContent(
        title: Text(title),
        content: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .start,
          children: [
            Text(
              t.update.versionAvailable(version: latestVersion),
              style: Theme.of(dialogContext).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              t.update.currentVersion(version: updateInfo['currentVersion']),
              style: Theme.of(dialogContext).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          DialogActionButton(onPressed: () => Navigator.pop(dialogContext), label: dismissLabel),
          DialogActionButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => UpdateReleaseDetailsScreen(updateInfo: updateInfo)),
              );
            },
            label: t.update.viewReleaseNotes,
            isPrimary: true,
          ),
        ],
      );
    },
  );
}
