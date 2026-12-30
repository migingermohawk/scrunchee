import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/models/companion_remote/play_media_request.dart';
import 'package:scrunchee/models/companion_remote/remote_command.dart';
import 'package:scrunchee/models/companion_remote/remote_session.dart';
import 'package:scrunchee/providers/companion_remote_provider.dart';
import 'package:scrunchee/screens/companion_remote/mobile_remote_screen.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';

import '../../test_helpers/prefs.dart';

class _FakeProvider extends CompanionRemoteProvider {
  final bool connected;
  final bool playing;
  final List<PlayMediaRequest> sent = [];
  final List<RemoteCommandType> commands = [];

  _FakeProvider({required this.connected, this.playing = false});

  @override
  bool get isPlayerActive => playing;

  @override
  void sendCommand(RemoteCommandType type, {Map<String, dynamic>? data}) => commands.add(type);

  @override
  bool get isConnected => connected;

  @override
  RemoteSessionStatus get status => connected ? RemoteSessionStatus.connected : RemoteSessionStatus.disconnected;

  @override
  RemoteDevice? get connectedDevice => connected
      ? RemoteDevice(id: 'tv', name: 'Living room TV', platform: 'android', connectedAt: DateTime(2026))
      : null;

  @override
  void sendPlayMedia(PlayMediaRequest request) => sent.add(request);

  @override
  Stream<List<DiscoveredHost>>? discoverHosts() => const Stream.empty();

  @override
  Future<bool> ensureCryptoReady(
    plexHome, {
    required connections,
    required activeProfile,
    required profileConnections,
    identity,
    account,
    plexHomeForConnection,
  }) async => false;
}

const _request = PlayMediaRequest(serverId: 'srv', itemId: 'item-1', positionMs: 90000, title: 'Coraline');

void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  Future<void> pump(WidgetTester tester, CompanionRemoteProvider provider, {PlayMediaRequest? request}) async {
    addTearDown(provider.dispose);
    await tester.pumpWidget(
      TranslationProvider(
        child: ChangeNotifierProvider<CompanionRemoteProvider>.value(
          value: provider,
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: MobileRemoteScreen(sendRequest: request),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('already connected: the title is sent once, to that device', (tester) async {
    final provider = _FakeProvider(connected: true);
    await pump(tester, provider, request: _request);

    expect(provider.sent.map((r) => r.itemId), ['item-1']);
    expect(provider.sent.single.positionMs, 90000);
    expect(find.text(t.companionRemote.send.title), findsOneWidget);
  });

  testWidgets('no request (the plain remote): nothing is sent', (tester) async {
    final provider = _FakeProvider(connected: true);
    await pump(tester, provider);
    expect(provider.sent, isEmpty);
  });

  testWidgets('not connected: the page says it only works for devices on your account and names the title', (
    tester,
  ) async {
    final provider = _FakeProvider(connected: false);
    await pump(tester, provider, request: _request);

    expect(provider.sent, isEmpty);
    expect(find.text(t.companionRemote.send.notice), findsOneWidget);
    expect(find.text(t.companionRemote.send.sending(title: 'Coraline')), findsOneWidget);
  });

  group('UI-05: Home while something plays on the other device', () {
    testWidgets('nothing playing: Home is there and goes Home', (tester) async {
      final provider = _FakeProvider(connected: true);
      await pump(tester, provider);

      await tester.tap(find.byIcon(Icons.home));
      await tester.pumpAndSettle();
      expect(provider.commands, [RemoteCommandType.home]);
    });

    testWidgets('playing: Home becomes Stop, which asks first', (tester) async {
      final provider = _FakeProvider(connected: true, playing: true);
      await pump(tester, provider);
      expect(find.byIcon(Icons.home), findsNothing);
      expect(find.text(t.companionRemote.remote.stop), findsOneWidget);

      await tester.tap(find.byIcon(Icons.stop));
      await tester.pumpAndSettle();
      expect(find.text(t.companionRemote.remote.stopConfirmTitle), findsOneWidget);
      expect(find.text(t.companionRemote.remote.stopConfirmMessage(name: 'Living room TV')), findsOneWidget);
      expect(provider.commands, isEmpty, reason: 'nothing is sent before the answer');

      await tester.tap(find.text(t.common.cancel));
      await tester.pumpAndSettle();
      expect(provider.commands, isEmpty);

      await tester.tap(find.byIcon(Icons.stop));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: find.byType(FilledButton), matching: find.text(t.companionRemote.remote.stop)),
      );
      await tester.pumpAndSettle();
      expect(provider.commands, [RemoteCommandType.stop]);
    });
  });
}
