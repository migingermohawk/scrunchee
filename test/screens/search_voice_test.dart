import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/screens/search_screen.dart';
import 'package:scrunchee/services/search/voice_search.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:material_symbols_icons/symbols.dart';
import '../test_helpers/prefs.dart';

class _FakeVoiceSearch implements VoiceSearch {
  bool available = true;
  int starts = 0;
  int stops = 0;
  void Function(String words, bool isFinal)? onWords;
  VoidCallback? onDone;

  @override
  Future<void> start({
    required void Function(String words, bool isFinal) onWords,
    required VoidCallback onDone,
    required VoidCallback onUnavailable,
    String? prompt,
  }) async {
    starts++;
    if (!available) {
      onUnavailable();
      onDone();
      return;
    }
    this.onWords = onWords;
    this.onDone = onDone;
  }

  @override
  Future<void> stop() async {
    stops++;
    final done = onDone;
    onDone = null;
    done?.call();
  }
}

// Feature 47 / BACKLOG-AA30: the mic button on the Search field.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _FakeVoiceSearch voice;
  late VoiceSearch original;

  setUpAll(() {
    LocaleSettings.setLocaleSync(AppLocale.en);
    original = VoiceSearch.instance;
  });

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    voice = _FakeVoiceSearch();
    VoiceSearch.instance = voice;
    VoiceSearch.debugPlatformSupportedOverride = true;
  });

  tearDown(() {
    VoiceSearch.instance = original;
    VoiceSearch.debugPlatformSupportedOverride = null;
  });

  Future<void> pumpSearch(WidgetTester tester) async {
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(theme: monoTheme(dark: true), home: const SearchScreen()),
      ),
    );
    await tester.pump();
  }

  testWidgets('spoken words fill the field; tapping again stops listening', (tester) async {
    await pumpSearch(tester);

    await tester.tap(find.byTooltip(t.search.voiceSearch));
    await tester.pump();
    expect(voice.starts, 1);
    expect(find.text(t.search.listening), findsOneWidget);

    voice.onWords!('show me halloween', false);
    await tester.pump();
    voice.onWords!('show me halloween movies', true);
    await tester.pump();
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'show me halloween movies');

    await tester.tap(find.byTooltip(t.search.voiceSearch));
    await tester.pump();
    expect(voice.stops, 1);
    expect(find.text(t.search.listening), findsNothing);
    await tester.pump(const Duration(seconds: 1)); // let the search debounce settle
  });

  testWidgets('no recogniser: a snackbar says so and the mic resets', (tester) async {
    voice.available = false;
    await pumpSearch(tester);

    await tester.tap(find.byTooltip(t.search.voiceSearch));
    await tester.pump();
    expect(find.text(t.search.voiceUnavailable), findsOneWidget);
    expect(find.byIcon(Symbols.mic_none_rounded), findsOneWidget);
  });

  testWidgets('D-pad right from the field reaches the mic', (tester) async {
    await pumpSearch(tester);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'SearchInput');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'SearchMic');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'SearchInput');
  });

  testWidgets('no mic where speech_to_text has no implementation (Linux)', (tester) async {
    VoiceSearch.debugPlatformSupportedOverride = false;
    await pumpSearch(tester);
    expect(find.byTooltip(t.search.voiceSearch), findsNothing);
  });
}
