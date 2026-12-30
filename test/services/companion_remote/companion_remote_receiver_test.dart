import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/models/companion_remote/remote_command.dart';
import 'package:scrunchee/services/companion_remote/companion_remote_receiver.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final receiver = CompanionRemoteReceiver.instance;
  final oldScreen = Object();
  final newScreen = Object();

  tearDown(() {
    receiver.releaseNavigation(oldScreen);
    receiver.releaseNavigation(newScreen);
    receiver.onStop = null;
  });

  test('UI-05: Home, tabs and search do nothing while the player is open; Stop closes it', () {
    final calls = <String>[];
    receiver.claimNavigation(newScreen);
    receiver.onHome = () => calls.add('home');
    receiver.onTabLibraries = () => calls.add('libraries');
    receiver.onTabNext = () => calls.add('next tab');
    receiver.onSearchAction = (_) => calls.add('search');
    receiver.onStop = () => calls.add('stop'); // The player is open.

    for (final type in [
      RemoteCommandType.home,
      RemoteCommandType.tabLibraries,
      RemoteCommandType.tabNext,
      RemoteCommandType.search,
    ]) {
      receiver.handleCommand(RemoteCommand(type: type), null);
    }
    expect(calls, isEmpty);

    receiver.handleCommand(const RemoteCommand(type: RemoteCommandType.stop), null);
    expect(calls, ['stop']);

    receiver.onStop = null; // The player closed.
    receiver.handleCommand(const RemoteCommand(type: RemoteCommandType.home), null);
    expect(calls, ['stop', 'home']);
  });

  test('a disposed main screen leaves the next one\'s shortcuts in place (profile switch)', () {
    receiver.claimNavigation(oldScreen);
    receiver.onTabLibraries = () {};

    // The next profile's main screen is built before the old one is disposed.
    var libraries = 0;
    receiver.claimNavigation(newScreen);
    receiver.onTabLibraries = () => libraries++;
    receiver.releaseNavigation(oldScreen);

    receiver.handleCommand(const RemoteCommand(type: RemoteCommandType.tabLibraries), null);
    expect(libraries, 1);
  });

  test('the owning screen clears its shortcuts', () {
    receiver.claimNavigation(newScreen);
    receiver.onTabSearch = () {};
    receiver.onHome = () {};
    receiver.releaseNavigation(newScreen);
    expect(receiver.onTabSearch, isNull);
    expect(receiver.onHome, isNull);
  });

  test('Discovery and Home are separate commands', () {
    var home = 0;
    var discovery = 0;
    receiver.claimNavigation(newScreen);
    receiver.onTabDiscover = () => home++;
    receiver.onTabDiscovery = () => discovery++;

    receiver.handleCommand(const RemoteCommand(type: RemoteCommandType.tabDiscovery), null);
    expect((home, discovery), (0, 1));
  });

  test('tabDiscovery is appended, so earlier commands keep their wire index', () {
    expect(RemoteCommandType.playMedia.index, RemoteCommandType.values.length - 2);
    expect(RemoteCommandType.tabDiscovery.index, RemoteCommandType.values.length - 1);
    final json = const RemoteCommand(type: RemoteCommandType.tabDiscovery).toJson();
    expect(RemoteCommand.fromJson(json).type, RemoteCommandType.tabDiscovery);
  });
}
