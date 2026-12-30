import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/connection/connection.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/providers/multi_server_provider.dart';
import 'package:scrunchee/screens/discovery/seerr_request_cancel.dart';
import 'package:scrunchee/services/data_aggregation_service.dart';
import 'package:scrunchee/services/jellyfin_client.dart';
import 'package:scrunchee/services/multi_server_manager.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/widgets/overlay_sheet.dart';

import '../../test_helpers/prefs.dart';

/// SYNC-01 (BACKLOG-AB14): "Cancel and delete downloaded media" is only offered to a Jellyfin
/// administrator or a request manager; Scrunchee Sync refuses it for everyone else.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    LocaleSettings.setLocaleSync(AppLocale.en);
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  SeerrRequest request(RequestStatus status) => SeerrRequest(
    id: 7,
    media: DiscoverMediaItem(tmdbId: 70, title: 'Film', mediaType: DiscoverMediaKind.movie, requestStatus: status),
    status: status,
    approvalStatus: RequestApprovalStatus.approved,
    requestedAt: DateTime(2026, 12, 1),
  );

  group('who may manage other people\'s requests', () {
    test('an administrator may', () {
      expect(mayManageOthersRequestsFor(isAdministrator: true, profileId: 'profile-1'), isTrue);
      expect(mayManageOthersRequestsFor(isAdministrator: true, profileId: null), isTrue);
    });

    test('a request manager (CanManageRequests from the plugin) may', () async {
      await SettingsService.instance.write(SettingsService.canManageRequestsForProfile('profile-1'), true);
      expect(mayManageOthersRequestsFor(isAdministrator: false, profileId: 'profile-1'), isTrue);
    });

    test('someone who is neither may not', () async {
      await SettingsService.instance.write(SettingsService.canManageRequestsForProfile('profile-2'), true);
      expect(mayManageOthersRequestsFor(isAdministrator: false, profileId: 'profile-1'), isFalse);
      expect(mayManageOthersRequestsFor(isAdministrator: false, profileId: null), isFalse);
    });
  });

  group('the cancel sheet', () {
    Future<void> pumpChoices(WidgetTester tester, SeerrRequest request, {required bool mayDeleteMedia}) =>
        tester.pumpWidget(
          TranslationProvider(
            child: MaterialApp(
              home: Scaffold(
                body: SeerrRequestCancelChoices(request: request, mayDeleteMedia: mayDeleteMedia, onChoice: (_) {}),
              ),
            ),
          ),
        );

    testWidgets('a downloaded title offers delete to someone allowed to', (tester) async {
      for (final status in [RequestStatus.available, RequestStatus.partiallyAvailable]) {
        await pumpChoices(tester, request(status), mayDeleteMedia: true);
        expect(find.text(t.seerr.cancelRequest), findsOneWidget);
        expect(find.text(t.seerr.cancelAndDeleteMedia), findsOneWidget, reason: '$status');
      }
    });

    testWidgets('a downloaded title hides delete from someone who is not allowed to', (tester) async {
      await pumpChoices(tester, request(RequestStatus.available), mayDeleteMedia: false);
      expect(find.text(t.seerr.cancelRequest), findsOneWidget);
      expect(find.text(t.seerr.cancelAndDeleteMedia), findsNothing);
    });

    testWidgets('a title not downloaded yet only offers cancel, as before', (tester) async {
      for (final allowed in [true, false]) {
        await pumpChoices(tester, request(RequestStatus.processing), mayDeleteMedia: allowed);
        expect(find.text(t.seerr.cancelRequest), findsOneWidget);
        expect(find.text(t.seerr.cancelAndDeleteMedia), findsNothing);
      }
    });

    // The whole path: the sheet reads the signed-in person's administrator flag from the server's
    // client. A plain user with no profile session (so no request-manager flag) gets no delete.
    for (final admin in [true, false]) {
      testWidgets('opened for a downloaded title by ${admin ? 'an administrator' : 'a plain user'}', (tester) async {
        final manager = MultiServerManager();
        final client = JellyfinClient.forTesting(
          connection: JellyfinConnection(
            id: 'srv-1/user-1',
            baseUrl: 'https://jf.example.com',
            serverName: 'Server',
            serverMachineId: 'srv-1',
            userId: 'user-1',
            userName: 'Profile 1',
            accessToken: 'tok',
            deviceId: 'dev',
            isAdministrator: admin,
            createdAt: DateTime.fromMillisecondsSinceEpoch(0),
          ),
          httpClient: MockClient((_) async => http.Response('', 204)),
        );
        manager.debugRegisterJellyfinClientForTesting(client);
        final multiServer = MultiServerProvider(manager, DataAggregationService(manager));
        addTearDown(() {
          multiServer.dispose();
          manager.dispose();
          client.close();
        });

        late BuildContext screenContext;
        await tester.pumpWidget(
          TranslationProvider(
            child: ChangeNotifierProvider<MultiServerProvider>.value(
              value: multiServer,
              child: MaterialApp(
                theme: monoTheme(dark: true),
                home: Scaffold(
                  body: OverlaySheetHost(
                    child: Builder(
                      builder: (context) {
                        screenContext = context;
                        return const SizedBox.expand();
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        showSeerrRequestCancelSheet(screenContext, request(RequestStatus.available));
        await tester.pumpAndSettle();
        expect(find.text(t.seerr.cancelRequest), findsOneWidget);
        expect(find.text(t.seerr.cancelAndDeleteMedia), admin ? findsOneWidget : findsNothing);
      });
    }
  });
}
