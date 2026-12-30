import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/profiles/active_profile_provider.dart';
import 'package:scrunchee/providers/comments_provider.dart';
import 'package:scrunchee/screens/settings/scrob_tracker_settings_screen.dart';
import 'package:scrunchee/screens/settings/tracker_capability_settings.dart';
import 'package:scrunchee/screens/settings/tracker_settings_screen.dart';
import 'package:scrunchee/screens/settings/trackers_settings_screen.dart';
import 'package:scrunchee/screens/settings/trakt_settings_screen.dart';
import 'package:scrunchee/screens/settings/managed_by_plugin_settings_screen.dart';
import 'package:scrunchee/services/scrunch_sync_service.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/services/trackers/simkl/simkl_tracker.dart';
import 'package:scrunchee/services/trackers/tracker_constants.dart';
import 'package:scrunchee/theme/mono_theme.dart';

import '../../test_helpers/prefs.dart';

class _FakeActiveProfile extends ChangeNotifier implements ActiveProfileProvider {
  @override
  String? get activeId => 'p1';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _wrap(Widget child) => MultiProvider(
  providers: [
    ChangeNotifierProvider<ActiveProfileProvider>(create: (_) => _FakeActiveProfile()),
    ChangeNotifierProvider(create: (_) => CommentsProvider(profileId: 'p1')),
  ],
  child: MaterialApp(theme: monoTheme(dark: true), home: child),
);

void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  testWidgets('scrob page shows every capability control', (tester) async {
    await tester.pumpWidget(_wrap(const ScrobTrackerSettingsScreen()));
    await tester.pumpAndSettle();
    for (final label in ['Scrobble playback', 'Watch state', 'Ratings', 'Read comments', 'Post comments']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.textContaining('Off'), findsWidgets);
  });

  testWidgets('a tracker without comments gets no comment controls', (tester) async {
    await tester.pumpWidget(
      _wrap(
        Scaffold(
          body: ListView(children: [TrackerCapabilitySettings(tracker: SimklTracker.instance)]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Scrobble playback'), findsOneWidget);
    expect(find.text('Read comments'), findsNothing);
  });

  testWidgets('hidden while the plugin manages that tracker', (tester) async {
    await SettingsService.instance.write(SettingsService.scrunchManagedFieldsForProfile('p1'), [
      ScrunchManagedField.trackerCapabilities(TrackerService.simkl),
    ]);
    await tester.pumpWidget(
      _wrap(
        Scaffold(
          body: ListView(children: [TrackerCapabilitySettings(tracker: SimklTracker.instance)]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Scrobble playback'), findsNothing);
  });

  test('settings screens compile', () {
    expect([
      TrackersSettingsScreen,
      TraktSettingsScreen,
      TrackerSettingsScreen,
      ManagedByPluginSettingsScreen,
    ], hasLength(4));
  });
}
