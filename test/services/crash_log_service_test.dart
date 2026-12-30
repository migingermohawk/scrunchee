import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:scrunchee/services/crash_log_service.dart';

/// In-test fake PathProviderPlatform that points all directories at a real
/// on-disk temp folder — same pattern as download_storage_service_test.dart.
class _FakePathProvider extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _FakePathProvider(this.root);

  final Directory root;
  String get _support => p.join(root.path, 'support');

  @override
  Future<String?> getApplicationSupportPath() async => _ensure(_support);

  String _ensure(String dir) {
    Directory(dir).createSync(recursive: true);
    return dir;
  }
}

void main() {
  late Directory tmpRoot;

  setUp(() async {
    CrashLogService.resetForTesting();
    tmpRoot = await Directory.systemTemp.createTemp('crash_log_test_');
    PathProviderPlatform.instance = _FakePathProvider(tmpRoot);
  });

  tearDown(() async {
    CrashLogService.resetForTesting();
    if (await tmpRoot.exists()) {
      await tmpRoot.delete(recursive: true);
    }
  });

  test('recordError persists a crash record to disk with error, stack trace and breadcrumbs', () async {
    final service = CrashLogService.instance;
    await service.initialize();

    service.recordBreadcrumb('Checking network connectivity', category: 'setup');
    service.recordBreadcrumb('Handing off to MainScreen', category: 'setup', data: {'servers': 2});
    service.recordError(StateError('boom'), StackTrace.current, fatal: true);

    final records = await service.listRecords();
    expect(records, hasLength(1));

    final content = await records.first.readAsString();
    expect(content, contains('Fatal: true'));
    expect(content, contains('Bad state: boom'));
    expect(content, contains('Checking network connectivity'));
    expect(content, contains('Handing off to MainScreen'));
    expect(content, contains('servers'));
  });

  test('recordError includes extra structured context when provided', () async {
    final service = CrashLogService.instance;
    await service.initialize();

    service.recordError(TypeError(), StackTrace.current, fatal: false, extra: {'title': 'Broken Item', 'id': 42});

    final records = await service.listRecords();
    final content = await records.first.readAsString();
    expect(content, contains('Context:'));
    expect(content, contains('Broken Item'));
  });

  test('recordError is a no-op that never throws when the crash directory failed to resolve', () async {
    PathProviderPlatform.instance = _ThrowingPathProvider();
    final service = CrashLogService.instance;
    await service.initialize();

    expect(() => service.recordError('unreachable', null, fatal: true), returnsNormally);
    expect(await service.listRecords(), isEmpty);
  });

  test('listRecords returns records newest first', () async {
    final service = CrashLogService.instance;
    await service.initialize();

    final base = DateTime(2026, 1, 1);
    service.recordError('first', null, fatal: false, at: base);
    service.recordError('second', null, fatal: false, at: base.add(const Duration(seconds: 1)));
    service.recordError('third', null, fatal: false, at: base.add(const Duration(seconds: 2)));

    final records = await service.listRecords();
    expect(records, hasLength(3));
    final contents = await Future.wait(records.map((f) => f.readAsString()));
    expect(contents[0], contains('third'));
    expect(contents[1], contains('second'));
    expect(contents[2], contains('first'));
  });

  test('old records beyond the cap are pruned, keeping the newest ones', () async {
    final service = CrashLogService.instance;
    await service.initialize();

    final base = DateTime(2026, 1, 1);
    for (var i = 0; i < 25; i++) {
      service.recordError('error $i', null, fatal: false, at: base.add(Duration(seconds: i)));
    }

    final records = await service.listRecords();
    expect(records, hasLength(20));
    final newestContent = await records.first.readAsString();
    expect(newestContent, contains('error 24'));
    final oldestContent = await records.last.readAsString();
    expect(oldestContent, contains('error 5'));
    // 25 records, each forced to disk: more than the usual 30 seconds when the disk is busy.
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('recordError drops known-unactionable errors (e.g. DBus unavailable) without persisting a record', () async {
    final service = CrashLogService.instance;
    await service.initialize();

    service.recordError(
      const SocketException(
        'Connection failed (OS Error: Connection refused, errno = 111), address = /var/run/dbus/system_bus_socket, port = 0',
      ),
      StackTrace.current,
      fatal: true,
    );

    expect(await service.listRecords(), isEmpty);
  });

  test('recordError still persists a genuine SocketException unrelated to DBus', () async {
    final service = CrashLogService.instance;
    await service.initialize();

    service.recordError(const SocketException('Connection refused'), StackTrace.current, fatal: true);

    expect(await service.listRecords(), hasLength(1));
  });

  test('deleteRecord removes a single record; clearAllRecords removes everything', () async {
    final service = CrashLogService.instance;
    await service.initialize();

    final base = DateTime(2026, 1, 1);
    service.recordError('a', null, fatal: false, at: base);
    service.recordError('b', null, fatal: false, at: base.add(const Duration(seconds: 1)));

    var records = await service.listRecords();
    expect(records, hasLength(2));

    await service.deleteRecord(records.first);
    records = await service.listRecords();
    expect(records, hasLength(1));

    await service.clearAllRecords();
    expect(await service.listRecords(), isEmpty);
  });
}

class _ThrowingPathProvider extends PathProviderPlatform with MockPlatformInterfaceMixin {
  @override
  Future<String?> getApplicationSupportPath() async => throw StateError('no filesystem access in this test');
}
