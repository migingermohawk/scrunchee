import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/focus/focusable_text_field.dart';
import 'package:scrunchee/focus/input_mode_tracker.dart';
import 'package:scrunchee/profiles/active_profile_provider.dart';
import 'package:scrunchee/profiles/profile.dart';
import 'package:scrunchee/profiles/profile_request_service_registry.dart';
import 'package:scrunchee/providers/comments_provider.dart';
import 'package:scrunchee/providers/libraries_provider.dart';
import 'package:scrunchee/providers/multi_server_provider.dart';
import 'package:scrunchee/providers/scrob_ratings_provider.dart';
import 'package:scrunchee/providers/scrob_recommendations_provider.dart';
import 'package:scrunchee/providers/seerr_provider.dart';
import 'package:scrunchee/providers/trackers_provider.dart';
import 'package:scrunchee/providers/trakt_account_provider.dart';
import 'package:scrunchee/screens/settings/settings_registry.dart';
import 'package:scrunchee/screens/settings/settings_screen.dart';
import 'package:scrunchee/screens/settings/settings_search_rows.dart';
import 'package:scrunchee/services/data_aggregation_service.dart';
import 'package:scrunchee/services/device_performance.dart';
import 'package:scrunchee/services/multi_server_manager.dart';
import 'package:scrunchee/connection/request_service_registry.dart';
import 'package:scrunchee/services/scrunch_sync_service.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/settings_target.dart';

import '../../test_helpers/prefs.dart';

class _FakeActiveProfile extends ChangeNotifier implements ActiveProfileProvider {
  @override
  String? get activeId => 'p1';

  @override
  Profile? get active => null;

  @override
  List<Profile> get profiles => const [];

  @override
  bool get hasMultipleProfiles => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

late AppDatabase _db;

SeerrProvider _seerr() =>
    SeerrProvider(registry: RequestServiceRegistry(_db), profileRegistry: ProfileRequestServiceRegistry(_db));

/// Seerr set up, which locks "Continue watching action" while its titles are in the hero.
class _SeerrOn extends SeerrProvider {
  _SeerrOn() : super(registry: RequestServiceRegistry(_db), profileRegistry: ProfileRequestServiceRegistry(_db));

  @override
  bool get isConfigured => true;
}

MultiServerProvider _multiServer() {
  final manager = MultiServerManager();
  return MultiServerProvider(manager, DataAggregationService(manager));
}

enum _Device { phone, desktop, tv }

const _sizes = {_Device.phone: Size(400, 760), _Device.desktop: Size(1000, 640), _Device.tv: Size(960, 540)};

void _useDevice(_Device device) {
  TvDetectionService.debugSetTVOverride(device == _Device.tv);
  PlatformDetector.debugSetIsDesktopOSOverride(device == _Device.desktop);
}

/// Turns on every switch another row hangs under, so those rows are on their page.
Future<void> _switchEverythingOn() async {
  final settings = SettingsService.instance;
  await settings.write(SettingsService.splashScreenEnabled, true);
  await settings.write(SettingsService.focusPopOut, true);
  await settings.write(SettingsService.showMediaSourceBadges, true);
  await settings.write(SettingsService.clockEnabled, true);
  await settings.write(SettingsService.includeSeerrInHeroForProfile('p1'), true);
  await settings.write(SettingsService.useExternalPlayer, true);
  // So the Server settings page (and its row) is offered.
  await settings.write(SettingsService.scrunchManagedFieldsForProfile('p1'), [ScrunchManagedField.homeRowOrder]);
}

Widget _app(_Device device, Widget home, {SeerrProvider? seerr}) => MultiProvider(
  providers: [
    ChangeNotifierProvider<ActiveProfileProvider>(create: (_) => _FakeActiveProfile()),
    ChangeNotifierProvider<SeerrProvider>(create: (_) => seerr ?? _seerr()),
    ChangeNotifierProvider<TraktAccountProvider>(create: (_) => TraktAccountProvider()),
    ChangeNotifierProvider<TrackersProvider>(create: (_) => TrackersProvider()),
    ChangeNotifierProvider<LibrariesProvider>(create: (_) => LibrariesProvider()),
    ChangeNotifierProvider<MultiServerProvider>(create: (_) => _multiServer()),
    ChangeNotifierProvider<CommentsProvider>(create: (_) => CommentsProvider()),
    ChangeNotifierProvider<ScrobRatingsProvider>(create: (_) => ScrobRatingsProvider()),
    ChangeNotifierProvider<ScrobRecommendationsProvider>(create: (_) => ScrobRecommendationsProvider()),
    Provider<RequestServiceRegistry>(create: (_) => RequestServiceRegistry(_db)),
    Provider<ProfileRequestServiceRegistry>(create: (_) => ProfileRequestServiceRegistry(_db)),
  ],
  child: InputModeTracker(
    child: MaterialApp(
      theme: monoTheme(
        dark: true,
      ).copyWith(platform: device == _Device.desktop ? TargetPlatform.linux : TargetPlatform.android),
      home: home,
    ),
  ),
);

/// Lets the page open, look for its row and finish scrolling and pulsing.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 60; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

SettingsTarget _target(WidgetTester tester) => tester.widget<SettingsTarget>(find.byType(SettingsTarget));

String? _focusedRowTitle() {
  String? title;
  FocusManager.instance.primaryFocus?.context?.visitAncestorElements((element) {
    final widget = element.widget;
    final label = switch (widget) {
      ListTile(:final title) => title,
      SwitchListTile(:final title) => title,
      _ => null,
    };
    if (label is Text) title = label.data;
    return title == null;
  });
  return title;
}

SettingsRowDef _row(String destination, String Function() title) =>
    settingsRowsByDestination[destination]!.firstWhere((r) => r.title() == title());

WidgetBuilder _pageOf(String destination, SettingsRowDef row) =>
    row.page ?? settingsAreas.expand((a) => a.destinations).firstWhere((d) => d.id == destination).builder;

/// Opens [row]'s page the way a search result does.
Future<void> _openFromSearch(WidgetTester tester, _Device device, String destination, SettingsRowDef row) async {
  tester.view.physicalSize = _sizes[device]!;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final page = SettingsTargetHost.wrap(row.title(), _pageOf(destination, row));
  // A new key for each page, so one row's page never carries over into the next.
  await tester.pumpWidget(
    _app(
      device,
      KeyedSubtree(
        key: UniqueKey(),
        child: Builder(builder: page),
      ),
    ),
  );
  await _settle(tester);
}

void main() {
  setUp(() async {
    _db = AppDatabase.forTesting(NativeDatabase.memory());
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  tearDown(() async {
    await _db.close();
    TvDetectionService.debugSetTVOverride(null);
    PlatformDetector.debugSetIsDesktopOSOverride(null);
    DevicePerformance.debugReset();
  });

  // The safety net: every setting search can offer here opens its page at that row.
  for (final device in _Device.values) {
    testWidgets('${device.name}: every searchable setting is found on its page', (tester) async {
      _useDevice(device);
      await _switchEverythingOn();
      await tester.pumpWidget(_app(device, const SizedBox()));
      final context = tester.element(find.byType(SizedBox).first);
      final rows = [
        for (final area in settingsAreas)
          for (final d in area.destinations)
            if (d.isAvailable(context) || d.id == 'updates')
              for (final row in settingsRowsByDestination[d.id] ?? const <SettingsRowDef>[])
                if (row.isAvailable == null || row.isAvailable!(context)) (d.id, row),
      ];
      expect(rows.length, greaterThan(80));

      final missing = <String>{};
      final offScreen = <String>[];
      for (final (destination, row) in rows) {
        await _openFromSearch(tester, device, destination, row);
        final name = '$destination/${row.title()}';
        final problem = tester.takeException();
        expect(problem, isNull, reason: name);
        final target = _target(tester);
        expect(target.done, isTrue, reason: name);
        if (!target.matched) {
          missing.add(name);
          continue;
        }
        final rect = tester.getRect(find.widgetWithText(ListTile, row.title()).first);
        if (rect.top < 0 || rect.bottom > _sizes[device]!.height) offScreen.add('$name $rect');
        if (device == _Device.tv && _focusedRowTitle() != row.title()) {
          offScreen.add('$name focus on ${_focusedRowTitle()}');
        }
      }
      expect(missing, isEmpty);
      expect(offScreen, isEmpty);
      debugPrint('${device.name}: opened ${rows.length} rows');
    });
  }

  testWidgets('a row far down a long page is scrolled to, clear of the header', (tester) async {
    _useDevice(_Device.tv);
    await _switchEverythingOn();
    final row = _row('display', () => 'Minimum duration');
    tester.view.physicalSize = _sizes[_Device.tv]!;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final page = SettingsTargetHost.wrap(row.title(), _pageOf('display', row));
    await tester.pumpWidget(_app(_Device.tv, Builder(builder: page)));
    // Built on the first frame, below the bottom of the screen: nothing is scrolled to find it.
    expect(tester.getRect(find.text(row.title(), skipOffstage: false)).top, greaterThan(540));
    await _settle(tester);

    final rect = tester.getRect(find.widgetWithText(ListTile, row.title()));
    final header = tester.getRect(find.byType(AppBar));
    expect(rect.top, greaterThan(header.bottom));
    expect(rect.bottom, lessThanOrEqualTo(540));
    expect(_focusedRowTitle(), row.title());
  });

  testWidgets('a row that is not on the page leaves it at the top, without ever scrolling', (tester) async {
    _useDevice(_Device.tv);
    // Splash screen is off, so its duration row is not shown.
    await SettingsService.instance.write(SettingsService.splashScreenEnabled, false);
    tester.view.physicalSize = _sizes[_Device.tv]!;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final row = _row('display', () => 'Minimum duration');
    final page = SettingsTargetHost.wrap(row.title(), _pageOf('display', row));
    await tester.pumpWidget(_app(_Device.tv, Builder(builder: page)));
    final position = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    final visited = <double>[];
    position.addListener(() => visited.add(position.pixels));
    await _settle(tester);

    expect(_target(tester).done, isTrue);
    expect(_target(tester).matched, isFalse);
    expect(visited.where((pixels) => pixels != 0), isEmpty);
    expect(position.pixels, 0);
    expect(_focusedRowTitle(), 'Language');
  });

  testWidgets('search offers a phone none of the rows only a TV or desktop shows', (tester) async {
    // The focus pop-out and "Receive from your phone" are not on a phone's pages.
    const queries = {'focus pop-out': 'Focus pop-out', 'receive from your phone': 'Receive from your phone'};
    for (final device in _Device.values) {
      _useDevice(device);
      await tester.pumpWidget(_app(device, KeyedSubtree(key: UniqueKey(), child: const SettingsScreen())));
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(SettingsScreen));
      for (final MapEntry(key: query, value: title) in queries.entries) {
        final titles = searchSettings(context, query).map((h) => h.row?.title());
        expect(titles.contains(title), device != _Device.phone, reason: '${device.name}: $title');
      }
    }
  });

  testWidgets('wide window: from a row opened by search, up the list, never behind the title bar', (tester) async {
    _useDevice(_Device.desktop);
    tester.view.physicalSize = const Size(1600, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final row = _row('seek', () => 'Maximum volume');
    final page = SettingsTargetHost.wrap(row.title(), _pageOf('seek', row));
    await tester.pumpWidget(_app(_Device.desktop, Builder(builder: page)));
    await _settle(tester);

    double bar() => tester.getRect(find.byType(AppBar)).bottom;
    expect(tester.getRect(find.widgetWithText(ListTile, row.title())).top, greaterThanOrEqualTo(bar()));

    // The first key puts focus on the row search opened; then up to the top.
    await tester.sendKeyEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await _settle(tester);
    for (var i = 0; i < 5; i++) {
      final focused = FocusManager.instance.primaryFocus!.rect;
      expect(focused.top, greaterThanOrEqualTo(bar()), reason: '$i: ${_focusedRowTitle()} $focused');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await _settle(tester);
    }
    expect(_focusedRowTitle(), 'Small skip duration');
  });

  testWidgets('a mouse or touch gets the row without focus, and the arrow keys then start on it', (tester) async {
    _useDevice(_Device.desktop);
    final row = _row('advanced', () => 'About');
    await _openFromSearch(tester, _Device.desktop, 'advanced', row);

    expect(_target(tester).matched, isTrue);
    expect(_focusedRowTitle(), isNull);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await _settle(tester);
    expect(_focusedRowTitle(), 'About');
  });

  testWidgets('a disabled row still takes focus, so the page does not jump back to the top', (tester) async {
    _useDevice(_Device.tv);
    await SettingsService.instance.write(SettingsService.includeSeerrInHeroForProfile('p1'), true);
    final row = _row('home_screen', () => 'Continue watching action');
    tester.view.physicalSize = _sizes[_Device.tv]!;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final page = SettingsTargetHost.wrap(row.title(), _pageOf('home_screen', row));
    await tester.pumpWidget(_app(_Device.tv, Builder(builder: page), seerr: _SeerrOn()));
    await _settle(tester);
    expect(_target(tester).matched, isTrue);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'SettingsTargetRow');
  });

  // The ring is a foreground decoration around the found row.
  double ringStrength(WidgetTester tester, String title) {
    final box = tester.widget<DecoratedBox>(
      find.ancestor(of: find.widgetWithText(ListTile, title), matching: find.byType(DecoratedBox)).first,
    );
    return (box.decoration as dynamic).visible as double;
  }

  const ringCases = {
    'pulses, then goes': (lowEnd: false, noAnimations: false),
    'shows without a pulse on low-end devices': (lowEnd: true, noAnimations: false),
    'shows without a pulse, just as long, with system animations off': (lowEnd: false, noAnimations: true),
  };
  for (final MapEntry(key: name, value: ringCase) in ringCases.entries) {
    testWidgets('the ring $name', (tester) async {
      final still = ringCase.lowEnd || ringCase.noAnimations;
      DevicePerformance.debugReset(
        override: ringCase.lowEnd ? VisualEffectsSetting.reduced : VisualEffectsSetting.full,
      );
      if (ringCase.noAnimations) {
        tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
          disableAnimations: true,
        );
        addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      }
      _useDevice(_Device.phone);
      final row = _row('seek', () => 'Rewind on resume');
      tester.view.physicalSize = _sizes[_Device.phone]!;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(_Device.phone, Builder(builder: SettingsTargetHost.wrap(row.title(), _pageOf('seek', row)))),
      );
      await tester.pump();

      final widths = <double>{};
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(ringStrength(tester, row.title()), greaterThan(0));
        final box = tester.widget<DecoratedBox>(
          find.ancestor(of: find.widgetWithText(ListTile, row.title()), matching: find.byType(DecoratedBox)).first,
        );
        widths.add((box.decoration as dynamic).width as double);
      }
      expect(widths.length, still ? 1 : greaterThan(3));

      await tester.pump(const Duration(seconds: 1));
      expect(ringStrength(tester, row.title()), 0);
    });
  }

  testWidgets('TV: a search result focuses the row, and Back returns to the results', (tester) async {
    _useDevice(_Device.tv);
    tester.view.physicalSize = _sizes[_Device.tv]!;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(_Device.tv, const SettingsScreen()));
    await tester.pumpAndSettle();
    // On TV the box is typed into with the on-screen keyboard; hand it the words directly.
    final box = tester.widget<FocusableTextField>(find.byType(FocusableTextField));
    box.controller!.text = 'rewind on';
    box.onChanged!('rewind on');
    await tester.pumpAndSettle();
    // The remote is on the result.
    Focus.of(tester.element(find.text('Rewind on resume'))).requestFocus();
    await tester.pumpAndSettle();
    expect(_focusedRowTitle(), 'Rewind on resume');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _settle(tester);
    expect(find.byType(SettingsTarget), findsOneWidget);
    expect(_focusedRowTitle(), 'Rewind on resume');

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsTarget), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'rewind on');
    expect(_focusedRowTitle(), 'Rewind on resume', reason: 'focus is back on the result');
  });

  testWidgets('a page opened without a target focuses its first row, as before', (tester) async {
    _useDevice(_Device.tv);
    tester.view.physicalSize = _sizes[_Device.tv]!;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final row = _row('seek', () => 'Rewind on resume');
    await tester.pumpWidget(_app(_Device.tv, Builder(builder: _pageOf('seek', row))));
    await _settle(tester);
    expect(find.byType(SettingsTarget), findsNothing);
    expect(_focusedRowTitle(), 'Small skip duration');
    expect(tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels, 0);
  });

  testWidgets('search matches what a setting does, after the settings named that way', (tester) async {
    _useDevice(_Device.phone);
    await tester.pumpWidget(_app(_Device.phone, const SettingsScreen()));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(SettingsScreen));

    // "season" is only in the description of this row, not in its name.
    final byDescription = searchSettings(context, 'season and episode number').map((h) => h.row?.title());
    expect(byDescription, ['Show episode number on cards']);

    final hits = searchSettings(context, 'trailer').where((h) => h.row != null).toList();
    bool named(SettingsSearchHit h) => h.row!.title().toLowerCase().contains('trailer');
    final names = hits.map(named).toList();
    expect(names.first, isTrue);
    expect(names, [...names.where((n) => n), ...names.where((n) => !n)]);
  });

  testWidgets('a description never finds a setting the plugin hides', (tester) async {
    _useDevice(_Device.phone);
    await tester.pumpWidget(_app(_Device.phone, const SettingsScreen()));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(SettingsScreen));
    final description = _row('auto_skip', () => 'Auto skip intro').description!();
    bool found() => searchSettings(context, description).any((h) => h.row?.title() == 'Auto skip intro');
    expect(found(), isTrue);

    await SettingsService.instance.write(SettingsService.scrunchManagedFieldsForProfile('p1'), [
      ScrunchManagedField.autoSkip,
    ]);
    expect(found(), isFalse);
  });
}
