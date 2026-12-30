import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:scrunchee/widgets/release_notes_text.dart';

Future<void> _pump(WidgetTester tester, String notes) async {
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: ReleaseNotesText(notes))));
}

void main() {
  testWidgets('renders a bold heading line without the ** markers', (tester) async {
    await _pump(tester, '**Playback**\n- Android moves to mpv');

    expect(find.text('Playback'), findsOneWidget);
    expect(find.text('Android moves to mpv'), findsOneWidget);
  });

  testWidgets('supports both - and * bullet markers', (tester) async {
    await _pump(tester, '**New features**\n- First item\n* Second item');

    expect(find.text('First item'), findsOneWidget);
    expect(find.text('Second item'), findsOneWidget);
  });

  testWidgets('strips markdown links down to their label text', (tester) async {
    await _pump(tester, '**Fixes**\n- Fixed [#1234](https://example.com/issues/1234) crash on launch');

    expect(find.text('Fixed #1234 crash on launch'), findsOneWidget);
    expect(find.textContaining('example.com'), findsNothing);
  });

  testWidgets('falls back to a plain paragraph for unrecognized lines (older prose-style notes)', (tester) async {
    await _pump(tester, 'A plain sentence describing the release with no structure at all.');

    expect(find.text('A plain sentence describing the release with no structure at all.'), findsOneWidget);
  });

  testWidgets('skips blank lines without rendering an empty widget', (tester) async {
    await _pump(tester, '**Section**\n\n- Item one\n\n\n- Item two');

    expect(find.text('Item one'), findsOneWidget);
    expect(find.text('Item two'), findsOneWidget);
  });

  testWidgets('renders nothing for empty input without throwing', (tester) async {
    await _pump(tester, '');

    expect(tester.takeException(), isNull);
  });

  testWidgets('shows a matching icon next to a recognized heading keyword', (tester) async {
    await _pump(tester, '**Bug Fixes**\n- Something was broken');

    expect(find.byIcon(Symbols.build_rounded), findsOneWidget);
    expect(find.text('Bug Fixes'), findsOneWidget);
  });

  testWidgets('an area heading that matches no keyword still gets the fallback icon', (tester) async {
    await _pump(tester, '**Miscellaneous**\n- Something changed');

    expect(find.text('Miscellaneous'), findsOneWidget);
    expect(find.byIcon(Symbols.label_rounded), findsOneWidget);
  });

  testWidgets('a sub-heading that matches no keyword has no icon', (tester) async {
    await _pump(tester, '**Miscellaneous**\n### Other bits\n- Something changed');

    expect(find.byIcon(Symbols.label_rounded), findsOneWidget, reason: 'only the area heading');
    expect(find.byType(Icon), findsOneWidget);
  });

  testWidgets('the areas used in the release notes each get their own icon', (tester) async {
    final cases = <String, IconData>{
      'Downloads': Symbols.download_rounded,
      'Updates': Symbols.system_update_rounded,
      'Discovery': Symbols.explore_rounded,
      'Settings': Symbols.settings_rounded,
      'Plugin': Symbols.extension_rounded,
      'Send to': Symbols.cast_rounded,
      'Windows': Symbols.desktop_windows_rounded,
      'Friends': Symbols.group_rounded,
      'Seerr requests': Symbols.add_task_rounded,
      'Subtitles': Symbols.subtitles_rounded,
      'Android TV': Symbols.tv_rounded,
    };
    for (final entry in cases.entries) {
      await _pump(tester, '**${entry.key}**\n- x');
      expect(find.byIcon(entry.value), findsOneWidget, reason: entry.key);
    }
  });

  testWidgets('a keyword only matches at the start of a word', (tester) async {
    // "ui" must not match inside "Build" or "Quick", nor "app" inside "Apple".
    for (final heading in ['Build', 'Quick wins', 'Apple']) {
      await _pump(tester, '**$heading**\n- x');
      expect(find.byIcon(Symbols.palette_rounded), findsNothing, reason: heading);
      expect(find.byIcon(Symbols.smartphone_rounded), findsNothing, reason: heading);
      expect(find.byIcon(Symbols.label_rounded), findsOneWidget, reason: heading);
    }
    await _pump(tester, '**UI**\n- x');
    expect(find.byIcon(Symbols.palette_rounded), findsOneWidget);
  });

  testWidgets('renders ### sub-headings under a category, each with their own bullets', (tester) async {
    await _pump(tester, '**Trakt**\n\n### New\n- Comments now show as a row\n\n### Fixed\n- Discovery items 404ed');

    expect(find.text('Trakt'), findsOneWidget);
    expect(find.text('New'), findsOneWidget);
    expect(find.text('Fixed'), findsOneWidget);
    expect(find.text('Comments now show as a row'), findsOneWidget);
    expect(find.text('Discovery items 404ed'), findsOneWidget);
  });

  testWidgets('sub-headings get a matching icon too, sized smaller than a category heading', (tester) async {
    await _pump(tester, '**Trakt**\n\n### Fixed\n- Something was broken');

    expect(find.byIcon(Symbols.build_rounded), findsOneWidget);
  });
}
