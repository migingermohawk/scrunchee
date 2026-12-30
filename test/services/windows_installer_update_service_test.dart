import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/services/apk_update_installer_service.dart';
import 'package:scrunchee/services/windows_installer_update_service.dart';

const _name = 'scrunchee-windows-installer-0.86.2+440.exe';

void main() {
  group('the checksum file', () {
    final hex = 'ab' * 32;

    test('sha256sum format, a bare hash, and a binary-mode star are read', () {
      expect(WindowsInstallerUpdateService.parseChecksum('$hex  $_name\n', _name), hex);
      expect(WindowsInstallerUpdateService.parseChecksum(hex.toUpperCase(), _name), hex);
      expect(WindowsInstallerUpdateService.parseChecksum('$hex *$_name', _name), hex);
    });

    test('another file\'s checksum, or no checksum at all, is refused', () {
      expect(WindowsInstallerUpdateService.parseChecksum('$hex  other.exe', _name), isNull);
      expect(WindowsInstallerUpdateService.parseChecksum('not a hash  $_name', _name), isNull);
      expect(WindowsInstallerUpdateService.parseChecksum('', _name), isNull);
      expect(WindowsInstallerUpdateService.parseChecksum('${'ab' * 31}  $_name', _name), isNull);
    });

    test('is found beside the installer, and is never taken for the installer', () {
      final assets = [
        {'name': _name, 'downloadUrl': 'x'},
        {'name': '$_name.sha256', 'downloadUrl': 'y'},
        {'name': 'scrunchee-android-arm64-v8a-0.86.2+440.apk', 'downloadUrl': 'z'},
      ];
      expect(WindowsInstallerUpdateService.findChecksumAsset(assets, _name)?['downloadUrl'], 'y');
      expect(ApkUpdateInstallerService.findWindowsInstallerAsset(assets)?['name'], _name);
      expect(WindowsInstallerUpdateService.findChecksumAsset(assets.sublist(0, 1), _name), isNull);
    });
  });

  test('installer names must be plain .exe names', () {
    expect(WindowsInstallerUpdateService.isSafeInstallerName(_name), isTrue);
    for (final bad in ['../$_name', r'..\x.exe', 'sub/x.exe', 'x.exe.bat', '.x.exe', 'x y.exe', '']) {
      expect(WindowsInstallerUpdateService.isSafeInstallerName(bad), isFalse, reason: bad);
    }
  });

  group('downloadVerified', () {
    late HttpServer server;
    late Directory dir;
    late List<int> installerBytes;
    late String checksumText;
    final seenHeaders = <String, String?>{};

    setUp(() async {
      seenHeaders.clear();
      installerBytes = List<int>.generate(300000, (i) => (i * 7) % 251);
      checksumText = '${crypto.sha256.convert(installerBytes)}  $_name\n';
      dir = await Directory.systemTemp.createTemp('windows_installer_test');
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        seenHeaders[request.uri.path] = request.headers.value('x-session');
        switch (request.uri.path) {
          case '/installer':
            request.response.add(installerBytes);
          case '/checksum':
            request.response.write(checksumText);
          case '/huge-checksum':
            request.response.write('a' * 10000);
          default:
            request.response.statusCode = HttpStatus.notFound;
        }
        await request.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
      await dir.delete(recursive: true);
    });

    String url(String path) => 'http://127.0.0.1:${server.port}$path';

    Map<String, dynamic> installer({int? size, String name = _name}) => {
      'name': name,
      'downloadUrl': url('/not-used'),
      'proxyDownloadUrl': url('/installer'),
      'size': size ?? installerBytes.length,
    };

    Map<String, dynamic> checksum([String path = '/checksum']) => {'name': '$_name.sha256', 'downloadUrl': url(path)};

    test('a matching installer is downloaded through the plugin, with its headers, and kept', () async {
      final progress = <double>[];
      final path = await WindowsInstallerUpdateService.downloadVerified(
        installer(),
        checksum(),
        headers: {'x-session': 'jellyfin-session'},
        onProgress: progress.add,
        directory: dir,
      );
      expect(await File(path).readAsBytes(), installerBytes);
      expect(path, endsWith(_name));
      expect(seenHeaders['/installer'], 'jellyfin-session');
      expect(progress.last, 1.0);
    });

    test('a different file is refused and deleted', () async {
      checksumText = '${'00' * 32}  $_name\n';
      await expectLater(
        WindowsInstallerUpdateService.downloadVerified(installer(), checksum(), directory: dir),
        throwsA(isA<UpdateInstallerRejected>().having((e) => e.reason, 'reason', 'checksum_mismatch')),
      );
      expect(File('${dir.path}/$_name').existsSync(), isFalse);
    });

    test('a release without a checksum is not installed', () async {
      await expectLater(
        WindowsInstallerUpdateService.downloadVerified(installer(), null, directory: dir),
        throwsA(isA<UpdateInstallerRejected>().having((e) => e.reason, 'reason', 'no_checksum')),
      );
      expect(seenHeaders, isNot(contains('/installer')), reason: 'nothing is downloaded');
    });

    test('a checksum file for another installer, or one that is far too big, is refused', () async {
      checksumText = '${crypto.sha256.convert(installerBytes)}  other.exe\n';
      await expectLater(
        WindowsInstallerUpdateService.downloadVerified(installer(), checksum(), directory: dir),
        throwsA(isA<UpdateInstallerRejected>().having((e) => e.reason, 'reason', 'bad_checksum_file')),
      );
      await expectLater(
        WindowsInstallerUpdateService.downloadVerified(installer(), checksum('/huge-checksum'), directory: dir),
        throwsA(isA<UpdateInstallerRejected>().having((e) => e.reason, 'reason', 'bad_checksum_file')),
      );
    });

    test('a size other than the release says is refused and deleted', () async {
      await expectLater(
        WindowsInstallerUpdateService.downloadVerified(installer(size: 5), checksum(), directory: dir),
        throwsA(isA<UpdateInstallerRejected>().having((e) => e.reason, 'reason', contains('size'))),
      );
      expect(File('${dir.path}/$_name').existsSync(), isFalse);
    });

    test('a path for a name is refused before anything is downloaded', () async {
      await expectLater(
        WindowsInstallerUpdateService.downloadVerified(installer(name: '../evil.exe'), checksum(), directory: dir),
        throwsA(isA<UpdateInstallerRejected>().having((e) => e.reason, 'reason', 'bad_name')),
      );
      expect(seenHeaders, isEmpty);
    });

    test('an older installer left in the folder is cleared first', () async {
      final old = File('${dir.path}/scrunchee-windows-installer-0.86.1+436.exe')..writeAsStringSync('old');
      final other = File('${dir.path}/notes.txt')..writeAsStringSync(utf8.decode([110]));
      await WindowsInstallerUpdateService.downloadVerified(installer(), checksum(), directory: dir);
      expect(old.existsSync(), isFalse);
      expect(other.existsSync(), isTrue);
    });
  });
}
