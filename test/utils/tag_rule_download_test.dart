import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/providers/download_provider.dart';
import 'package:scrunchee/services/tag_rules.dart';
import 'package:scrunchee/utils/tag_rule_download.dart';

/// BACKLOG-AA89: asking before a download a rule warns about, refusing one it
/// blocks, and telling the person which titles of a list were left out.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const warn = TagRule(id: 'w', name: 'Slow', tags: ['slow'], download: TagRuleDownload.warn);
  const block = TagRule(id: 'b', name: 'Stream', tags: ['stream'], download: TagRuleDownload.block);
  const blockWithMessage = TagRule(
    id: 'm',
    name: 'Cloud',
    tags: ['cloud'],
    download: TagRuleDownload.block,
    message: 'Watch this one online.',
  );
  final rules = [warn, block, blockWithMessage];

  MediaItem item(String id, String title, List<String> labels) =>
      MediaItem(id: id, backend: MediaBackend.jellyfin, kind: MediaKind.movie, title: title, labels: labels);

  setUp(() => LocaleSettings.setLocaleSync(AppLocale.en));

  Future<T?> run<T>(WidgetTester tester, Future<T?> Function(BuildContext) action) async {
    T? result;
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) =>
                  ElevatedButton(onPressed: () async => result = await action(context), child: const Text('go')),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('a title no rule mentions goes straight through', (tester) async {
    final result = await run<bool>(tester, (c) => confirmTagRuleDownload(c, item('1', 'A', ['x']), rules: rules));
    expect(result, isTrue);
  });

  testWidgets('a blocked title is refused with the rule message', (tester) async {
    bool? result;
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async =>
                    result = await confirmTagRuleDownload(context, item('1', 'A', ['cloud']), rules: rules),
                child: const Text('go'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(result, isFalse);
    expect(find.text('Watch this one online.'), findsOneWidget);
  });

  testWidgets('a warned title asks first and goes ahead only if confirmed', (tester) async {
    bool? result;
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async =>
                    result = await confirmTagRuleDownload(context, item('1', 'A', ['slow']), rules: rules),
                child: const Text('go'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text(t.downloads.tagRuleWarnTitle), findsOneWidget);
    await tester.tap(find.text(t.downloads.tagRuleWarnConfirm));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('a list with blocked titles says how many and which, and carries on with the rest if told to', (
    tester,
  ) async {
    final items = [
      item('1', 'Alpha', ['stream']),
      item('2', 'Beta', []),
      item('3', 'Gamma', ['stream']),
    ];
    List<MediaItem>? result;
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async => result = await filterTagRuleDownloads(context, items, rules: rules),
                child: const Text('go'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.textContaining('2 of 3 can\'t be downloaded: Alpha, Gamma'), findsOneWidget);
    expect(find.textContaining(t.downloads.tagRuleAskAdmin), findsOneWidget);
    await tester.tap(find.text(t.downloads.tagRuleContinueWithRest));
    await tester.pumpAndSettle();
    expect(result!.map((i) => i.id), ['2']);
  });

  testWidgets('cancelling a list with blocked titles downloads nothing', (tester) async {
    final items = [
      item('1', 'Alpha', ['stream']),
      item('2', 'Beta', []),
    ];
    List<MediaItem>? result = [];
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async => result = await filterTagRuleDownloads(context, items, rules: rules),
                child: const Text('go'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.common.cancel));
    await tester.pumpAndSettle();
    expect(result, isNull);
  });

  testWidgets('a list with nothing blocked comes back untouched, with no dialog', (tester) async {
    final items = [
      item('1', 'Alpha', []),
      item('2', 'Beta', ['x']),
    ];
    final result = await run<List<MediaItem>>(tester, (c) => filterTagRuleDownloads(c, items, rules: rules));
    expect(result, items);
  });

  test('the blocked-download exception says the rule message, or names the rule', () {
    expect(const TagRuleDownloadBlockedException(blockWithMessage).message, 'Watch this one online.');
    expect(const TagRuleDownloadBlockedException(block).message, t.downloads.tagRuleBlocked(name: 'Stream'));
  });
}
