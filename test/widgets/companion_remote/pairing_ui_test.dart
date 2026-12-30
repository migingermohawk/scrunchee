import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/providers/companion_remote_provider.dart';
import 'package:scrunchee/screens/settings/paired_devices_screen.dart';
import 'package:scrunchee/services/companion_remote/remote_pairing.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/widgets/companion_remote/discovery_view.dart';
import 'package:scrunchee/widgets/companion_remote/pairing_code_dialog.dart';

import '../../test_helpers/prefs.dart';

class _FakeProvider extends CompanionRemoteProvider {
  final pairingHosts = StreamController<List<PairingHost>>.broadcast();
  final List<String> codes = [];
  final List<String> unpaired = [];
  Object? pairError;
  PairingCodeSession? shownSession;

  @override
  Stream<List<DiscoveredHost>>? discoverHosts() => const Stream.empty();

  @override
  Stream<List<PairingHost>> discoverPairingHosts() => pairingHosts.stream;

  @override
  List<PairingHost> get currentPairingHosts => const [];

  @override
  Future<String> pairWith(PairingHost host, String code) async {
    codes.add(code);
    if (pairError != null) throw pairError!;
    return 'ctx-new';
  }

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

  @override
  Future<PairingCodeSession?> startPairing() async => shownSession = PairingCodeSession(
    host: const PairingIdentity(deviceId: 'tv', name: 'Living room TV', platform: 'Android TV'),
    onPaired: (_) async {},
  );

  @override
  Future<void> stopPairing() async {}

  @override
  List<String> get hostAddressesForDisplay => const ['192.0.2.20:48632'];

  @override
  Future<void> unpair(String id) async => unpaired.add(id);
}

final _tv = PairingHost(
  deviceId: 'tv',
  name: 'Living room TV',
  platform: 'Android TV',
  port: 48632,
  ips: ['192.0.2.20'],
);

void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  Future<void> pump(WidgetTester tester, _FakeProvider provider, Widget child) async {
    addTearDown(provider.dispose);
    await tester.pumpWidget(
      TranslationProvider(
        child: ChangeNotifierProvider<CompanionRemoteProvider>.value(
          value: provider,
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: Scaffold(body: child),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  group('phone: pairing from the device list', () {
    testWidgets('a device showing a code can be picked and paired with', (tester) async {
      final provider = _FakeProvider();
      await pump(tester, provider, const DiscoveryView());

      expect(find.text(t.companionRemote.pairCode.readyToPair), findsNothing);
      provider.pairingHosts.add([_tv]);
      await tester.pump();
      await tester.pump();
      expect(find.text(t.companionRemote.pairCode.readyToPair), findsOneWidget);

      await tester.ensureVisible(find.text('Living room TV'));
      await tester.tap(find.text('Living room TV'));
      await tester.pump();
      expect(find.text(t.companionRemote.pairCode.enterCode(name: 'Living room TV')), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextFormField, t.companionRemote.pairCode.codeLabel), '48a29 13');
      await tester.pump();
      await tester.ensureVisible(find.text(t.companionRemote.pairCode.pair));
      await tester.pump();
      await tester.tap(find.text(t.companionRemote.pairCode.pair));
      await tester.pump();
      await tester.pump();

      expect(provider.codes, ['482913']);
      expect(find.text(t.companionRemote.pairCode.pairedConnecting(name: 'Living room TV')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 21));
    });

    testWidgets('a wrong code says so', (tester) async {
      final provider = _FakeProvider()..pairError = const PairingException(PairingFailure.wrongCode);
      await pump(tester, provider, const DiscoveryView());
      provider.pairingHosts.add([_tv]);
      await tester.pump();
      await tester.pump();
      await tester.ensureVisible(find.text('Living room TV'));
      await tester.tap(find.text('Living room TV'));
      await tester.pump();
      await tester.enterText(find.widgetWithText(TextFormField, t.companionRemote.pairCode.codeLabel), '000000');
      await tester.pump();
      await tester.ensureVisible(find.text(t.companionRemote.pairCode.pair));
      await tester.pump();
      await tester.tap(find.text(t.companionRemote.pairCode.pair));
      await tester.pump();
      await tester.pump();

      expect(find.text(t.companionRemote.pairCode.wrongCode), findsOneWidget);
    });
  });

  group('TV/desktop: the code dialog', () {
    testWidgets('shows the code in two groups of three, the name and the address', (tester) async {
      final provider = _FakeProvider();
      await pump(tester, provider, const PairingCodeDialog());

      final code = provider.shownSession!.code;
      expect(find.text('${code.substring(0, 3)} ${code.substring(3)}'), findsOneWidget);
      expect(find.text(t.companionRemote.pairCode.instructions(name: 'Living room TV')), findsOneWidget);
      expect(find.text(t.companionRemote.pairCode.address(address: '192.0.2.20:48632')), findsOneWidget);

      provider.shownSession!.close();
      await tester.pump();
      await tester.pump();
      expect(find.text(t.companionRemote.pairCode.closed), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('Settings: paired devices', () {
    testWidgets('lists paired devices and removes one after confirming', (tester) async {
      await PairedDeviceStore.save(
        PairedDevice(
          id: 'pair-1',
          peerDeviceId: 'phone',
          name: 'Phone',
          platform: 'Android',
          secret: List<int>.filled(32, 1),
          pairedAt: DateTime.utc(2026, 11, 11),
        ),
      );
      final provider = _FakeProvider();
      await pump(tester, provider, const PairedDevicesScreen());
      await tester.pumpAndSettle();

      expect(find.text('Phone'), findsOneWidget);
      await tester.tap(find.text('Phone'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.companionRemote.pairCode.remove).last);
      await tester.pumpAndSettle();

      expect(provider.unpaired, ['pair-1']);
    });
  });
}
