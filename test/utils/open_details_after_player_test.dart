import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/screens/media_detail_screen.dart';
import 'package:scrunchee/utils/media_navigation_helper.dart';

class _Observer extends NavigatorObserver {
  final pushed = <String?>[];
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => pushed.add(route.settings.name);
}

/// Feature 73: leaving the player for a title's page never stacks a second copy of it.
void main() {
  final episode = MediaItem(
    id: 'ep-1',
    backend: MediaBackend.jellyfin,
    kind: MediaKind.episode,
    title: 'Pilot',
    grandparentId: 'show-1',
    serverId: 's',
  );

  test('a detail page route is named after the title it shows', () {
    final route = mediaDetailRoute(
      metadata: MediaItem(id: 'show-1', backend: MediaBackend.jellyfin, kind: MediaKind.show, title: 'Show'),
    );
    expect(route.settings.name, mediaDetailRouteName('show-1'));
  });

  testWidgets('when the show page is already underneath, nothing new is opened', (tester) async {
    final observer = _Observer();
    final navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: navKey, navigatorObservers: [observer], home: const Text('home')),
    );
    navKey.currentState!.push(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: mediaDetailRouteName('show-1')),
        builder: (_) => const Text('show page'),
      ),
    );
    await tester.pumpAndSettle();
    navKey.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Text('player')));
    await tester.pumpAndSettle();
    observer.pushed.clear();

    navKey.currentState!.pop();
    openDetailsAfterPlayer(navKey.currentState!, episode);
    await tester.pumpAndSettle();

    expect(observer.pushed, isEmpty);
    expect(find.text('show page'), findsOneWidget);
  });
}
