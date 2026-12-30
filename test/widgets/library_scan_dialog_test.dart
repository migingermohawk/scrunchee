import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/services/scrunch_sync_client.dart';
import 'package:scrunchee/widgets/library_scan_dialog.dart';

void main() {
  setUp(() => LocaleSettings.setLocaleSync(AppLocale.en));

  ScrunchSyncClient fake(List<(int, Map<String, Object?>)> responses) {
    var i = 0;
    return ScrunchSyncClient(
      baseUrl: 'http://jf',
      accessToken: 't',
      deviceId: 'd',
      httpClient: MockClient((_) async {
        final (status, body) = responses[i < responses.length ? i++ : responses.length - 1];
        return http.Response(jsonEncode(body), status);
      }),
    );
  }

  Future<void> pump(WidgetTester tester, ScrunchSyncClient client) => tester.pumpWidget(
    TranslationProvider(
      child: MaterialApp(
        home: Scaffold(
          body: LibraryScanDialog(client: client, pollEvery: const Duration(milliseconds: 100)),
        ),
      ),
    ),
  );

  testWidgets('starts the scan, shows its progress, then that it finished (Feature 42 / AA18)', (tester) async {
    await pump(
      tester,
      fake([
        (200, {'State': 'running', 'Progress': 0, 'Started': true}),
        (200, {'State': 'running', 'Progress': 40, 'Started': false}),
        (200, {'State': 'idle', 'Started': false}),
      ]),
    );
    expect(find.text('Starting the scan…'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 10));
    expect(find.textContaining('Scanning your libraries'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 110));
    await tester.pump(const Duration(milliseconds: 10));
    expect(find.text('40%'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 110));
    await tester.pump(const Duration(milliseconds: 10));
    expect(find.textContaining('Scan finished'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a scan already running is followed, not restarted', (tester) async {
    await pump(
      tester,
      fake([
        (200, {'State': 'running', 'Progress': 70, 'Started': false}),
      ]),
    );
    await tester.pump(const Duration(milliseconds: 10));
    expect(find.textContaining('already running'), findsOneWidget);
    expect(find.text('70%'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('during a cooldown it says how long is left', (tester) async {
    await pump(
      tester,
      fake([
        (429, {'State': 'idle', 'CooldownSeconds': 241, 'Started': false}),
      ]),
    );
    await tester.pump(const Duration(milliseconds: 10));
    expect(find.textContaining('another in 5 min'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
