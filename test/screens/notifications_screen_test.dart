import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/providers/notifications_provider.dart';
import 'package:scrunchee/screens/notifications_screen.dart';
import 'package:scrunchee/services/request_notifications.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/widgets/focusable_tab_chip.dart';

import '../test_helpers/prefs.dart';

class _WithInbox extends NotificationsProvider {
  _WithInbox() : super(profileId: null);

  @override
  List<RequestNotification> get inbox => [
    RequestNotification(
      requestId: 1,
      tmdbId: 10,
      mediaType: DiscoverMediaKind.movie,
      title: 'Some Film',
      posterPath: null,
      stage: NotificationStage.available,
      updatedAt: DateTime(2026, 11, 6),
    ),
  ];
}

void main() {
  testWidgets('shows a title, a back button and the empty message', (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<NotificationsProvider>(
        create: (_) => NotificationsProvider(profileId: null),
        child: MaterialApp(
          theme: monoTheme(dark: true),
          home: const Scaffold(body: SizedBox()),
          onGenerateRoute: null,
        ),
      ),
    );
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.push(MaterialPageRoute<void>(builder: (_) => const NotificationsScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('Nothing new'), findsOneWidget);
    expect(find.text('Current'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);
    await tester.drag(find.byType(TabBarView), const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(find.text('No read notifications yet'), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
  });

  // TV feedback 2026-11-06: Down on the pills did nothing, so the remote could never reach the list.
  testWidgets('Down from the Current pill moves into the list', (tester) async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    await tester.pumpWidget(
      ChangeNotifierProvider<NotificationsProvider>(
        create: (_) => _WithInbox(),
        child: MaterialApp(theme: monoTheme(dark: true), home: const NotificationsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    tester.widget<FocusableTabChip>(find.byType(FocusableTabChip).first).focusNode!.requestFocus();
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();

    final focused = FocusManager.instance.primaryFocus!.context!;
    expect(focused.findAncestorWidgetOfExactType<ListTile>(), isNotNull);
  });
}
