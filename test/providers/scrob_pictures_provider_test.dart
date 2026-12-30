import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/models/comments/unified_comment.dart';
import 'package:scrunchee/providers/multi_server_provider.dart';
import 'package:scrunchee/providers/scrob_pictures_provider.dart';
import 'package:scrunchee/services/data_aggregation_service.dart';
import 'package:scrunchee/services/multi_server_manager.dart';
import 'package:scrunchee/services/scrob/scrob_picture_mode.dart';
import 'package:scrunchee/services/scrunch_sync_client.dart';
import 'package:scrunchee/services/settings_service.dart';

import '../test_helpers/prefs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ScrobPicturesProvider provider;

  ScrunchSyncClient plugin(Object body, {int status = 200}) => ScrunchSyncClient(
    baseUrl: 'http://jf.example.com',
    accessToken: 'tok',
    deviceId: 'dev',
    httpClient: MockClient((_) async => http.Response(jsonEncode(body), status)),
  );

  Future<ScrobPicturesProvider> build(ScrunchSyncClient client) async {
    final manager = MultiServerManager();
    final p = ScrobPicturesProvider(
      MultiServerProvider(manager, DataAggregationService(manager)),
      profileId: 'p1',
      client: () => client,
    );
    await Future<void>.delayed(Duration.zero);
    return p;
  }

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    provider = await build(
      plugin([
        {'ScrobUserId': 7, 'JellyfinUserId': 'abc', 'ImageTag': '123'},
      ]),
    );
  });

  tearDown(() => provider.dispose());

  Future<void> setMode(ScrobPictureMode mode) =>
      SettingsService.instance.write(SettingsService.scrobPictureModeForProfile('p1'), mode);

  test('Always (the default): a linked account shows its Jellyfin picture', () {
    expect(provider.mode, ScrobPictureMode.always);
    expect(
      provider.avatarFor(7, 'http://scrob/a.png'),
      'http://jf.example.com/Users/abc/Images/Primary?tag=123&api_key=tok',
    );
    expect(provider.avatarFor(7, null), startsWith('http://jf.example.com/Users/abc/'));
  });

  test('Only when Scrob has none: a Scrob picture is kept, a missing one is filled', () async {
    await setMode(ScrobPictureMode.missing);
    expect(provider.avatarFor(7, 'http://scrob/a.png'), 'http://scrob/a.png');
    expect(provider.avatarFor(7, null), startsWith('http://jf.example.com/Users/abc/'));
  });

  test('an unlinked account, or no id, keeps its Scrob picture', () {
    expect(provider.avatarFor(8, 'http://scrob/b.png'), 'http://scrob/b.png');
    expect(provider.avatarFor(8, null), isNull);
    expect(provider.avatarFor(null, 'http://scrob/b.png'), 'http://scrob/b.png');
  });

  test('Off shows Scrob pictures again, and notifies', () async {
    var notified = 0;
    provider.addListener(() => notified++);
    await setMode(ScrobPictureMode.off);
    expect(notified, greaterThan(0));
    expect(provider.avatarFor(7, 'http://scrob/a.png'), 'http://scrob/a.png');
    expect(provider.avatarFor(7, null), isNull);
  });

  test('an older plugin (no list): your own account still shows your Jellyfin picture', () async {
    final manager = MultiServerManager();
    final own = ScrobPicturesProvider(
      MultiServerProvider(manager, DataAggregationService(manager)),
      profileId: 'p1',
      client: () => plugin('', status: 404),
      ownLink: () async => const ScrunchScrobPictureLink(scrobUserId: 1, jellyfinUserId: 'me', imageTag: 't'),
    );
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(own.avatarFor(1, 'http://scrob/me.png'), 'http://jf.example.com/Users/me/Images/Primary?tag=t&api_key=tok');
    expect(own.avatarFor(7, 'http://scrob/a.png'), 'http://scrob/a.png');
    own.dispose();
  });

  test('no plugin answer: Scrob pictures everywhere', () async {
    final none = await build(plugin('', status: 404));
    expect(none.avatarFor(7, 'http://scrob/a.png'), 'http://scrob/a.png');
    none.dispose();
  });

  testWidgets('comments: only Scrob authors are swapped', (tester) async {
    UnifiedComment comment(CommentSource source) => UnifiedComment(
      source: source,
      id: '1',
      authorId: 7,
      displayName: 'x',
      avatarUrl: 'http://other/a.png',
      content: '',
      isSpoiler: false,
      createdAt: DateTime(2026),
    );
    late String? scrob;
    late String? trakt;
    await tester.pumpWidget(
      ChangeNotifierProvider<ScrobPicturesProvider>.value(
        value: provider,
        child: Builder(
          builder: (context) {
            scrob = commentAvatarUrl(context, comment(CommentSource.scrob));
            trakt = commentAvatarUrl(context, comment(CommentSource.trakt));
            return const SizedBox();
          },
        ),
      ),
    );
    expect(scrob, startsWith('http://jf.example.com/Users/abc/'));
    expect(trakt, 'http://other/a.png');
  });
}
