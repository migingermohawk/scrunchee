import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/services/linux_update_installer_service.dart';
import 'package:scrunchee/services/windows_installer_update_service.dart';

const _name = 'scrunchee-linux-x64-0.86.6.tar.gz';

void main() {
  group('LinuxUpdateInstallerService.findPortableAsset', () {
    final assets = [
      {'name': 'scrunchee-android-arm64-v8a-0.86.6+441.apk', 'downloadUrl': 'a'},
      {'name': 'scrunchee-windows-installer-0.86.6.exe', 'downloadUrl': 'w'},
      {'name': _name, 'downloadUrl': 'lx'},
      {'name': '$_name.sha256', 'downloadUrl': 'lx-sum'},
      {'name': 'scrunchee-linux-x64-0.86.6.deb', 'downloadUrl': 'lx-deb'},
      {'name': 'scrunchee-linux-arm64-0.86.6.tar.gz', 'downloadUrl': 'la'},
    ];

    test('picks the matching-arch portable .tar.gz and never its .sha256 or a distro package', () {
      expect(LinuxUpdateInstallerService.findPortableAsset(assets, archSuffix: 'x64')?['name'], _name);
      expect(
        LinuxUpdateInstallerService.findPortableAsset(assets, archSuffix: 'arm64')?['name'],
        'scrunchee-linux-arm64-0.86.6.tar.gz',
      );
    });

    test('returns null when only .deb or .sha256 assets exist', () {
      final withoutTar = assets.where((a) => !(a['name'] as String).endsWith('.tar.gz')).toList();
      expect(LinuxUpdateInstallerService.findPortableAsset(withoutTar, archSuffix: 'x64'), isNull);
    });
  });

  group('LinuxUpdateInstallerService.findAppImageAsset and findUpdateAsset', () {
    final assets = [
      {'name': _name, 'downloadUrl': 'lx'},
      {'name': 'scrunchee-linux-x64-0.86.6.AppImage', 'downloadUrl': 'appimg'},
      {'name': 'scrunchee-linux-x64-0.86.6.AppImage.sha256', 'downloadUrl': 'appimg-sum'},
      {'name': 'scrunchee-linux-arm64-0.86.6.AppImage', 'downloadUrl': 'appimg-arm'},
    ];

    tearDown(() => LinuxUpdateInstallerService.debugAppImagePathOverride = null);

    test('picks matching-arch AppImage and never its .sha256', () {
      expect(
        LinuxUpdateInstallerService.findAppImageAsset(assets, archSuffix: 'x64')?['name'],
        'scrunchee-linux-x64-0.86.6.AppImage',
      );
      expect(
        LinuxUpdateInstallerService.findAppImageAsset(assets, archSuffix: 'arm64')?['name'],
        'scrunchee-linux-arm64-0.86.6.AppImage',
      );
    });

    test('findUpdateAsset selects AppImage when running from an AppImage and .tar.gz otherwise', () {
      LinuxUpdateInstallerService.debugAppImagePathOverride = '/home/user/Scrunchee.AppImage';
      expect(
        LinuxUpdateInstallerService.findUpdateAsset(assets, archSuffix: 'x64')?['name'],
        'scrunchee-linux-x64-0.86.6.AppImage',
      );
      LinuxUpdateInstallerService.debugAppImagePathOverride = '';
      expect(LinuxUpdateInstallerService.findUpdateAsset(assets, archSuffix: 'x64')?['name'], _name);
    });
  });

  test('archive and AppImage names must be plain filenames', () {
    expect(LinuxUpdateInstallerService.isSafeArchiveName(_name), isTrue);
    expect(LinuxUpdateInstallerService.isSafeArchiveName('scrunchee-linux-x64-0.86.6+441.tar.gz'), isTrue);
    expect(LinuxUpdateInstallerService.isSafeAppImageName('scrunchee-linux-x64-0.86.6.AppImage'), isTrue);
    for (final bad in ['../$_name', 'sub/x.tar.gz', 'x.tar.gz.sha256', '.x.tar.gz', 'x y.tar.gz', '']) {
      expect(LinuxUpdateInstallerService.isSafeArchiveName(bad), isFalse, reason: bad);
    }
    for (final bad in ['../x.AppImage', 'sub/x.AppImage', 'x.AppImage.sha256', '.x.AppImage', '']) {
      expect(LinuxUpdateInstallerService.isSafeAppImageName(bad), isFalse, reason: bad);
    }
  });

  group('validateArchiveEntries', () {
    test('accepts a normal bundle with in-folder shared-library symlinks', () {
      final entries = [
        'scrunchee/',
        'scrunchee/scrunchee',
        'scrunchee/scrunchee.sh',
        'scrunchee/data/icudtl.dat',
        'scrunchee/lib/libmpv.so.2.5.0',
        'scrunchee/lib/libmpv.so.2',
      ];
      final verbose = [
        'drwxr-xr-x 0/0               0 2026-12-28 00:00 scrunchee/',
        '-rwxr-xr-x 0/0            1024 2026-12-28 00:00 scrunchee/scrunchee',
        'lrwxrwxrwx 0/0               0 2026-12-28 00:00 scrunchee/lib/libmpv.so.2 -> libmpv.so.2.5.0',
      ];
      expect(LinuxUpdateInstallerService.validateArchiveEntries(entries, verboseLines: verbose), isNull);
    });

    test('rejects empty archives, absolute paths, .. traversal, and escaping symlinks', () {
      expect(LinuxUpdateInstallerService.validateArchiveEntries(const []), 'empty_archive');
      expect(LinuxUpdateInstallerService.validateArchiveEntries(const ['/etc/passwd']), 'unsafe_archive_path');
      expect(
        LinuxUpdateInstallerService.validateArchiveEntries(const ['scrunchee/../../outside']),
        'unsafe_archive_path',
      );
      expect(
        LinuxUpdateInstallerService.validateArchiveEntries(
          const ['scrunchee/evil'],
          verboseLines: const ['lrwxrwxrwx 0/0 0 2026-12-28 00:00 scrunchee/evil -> /etc/shadow'],
        ),
        'unsafe_archive_link',
      );
      expect(
        LinuxUpdateInstallerService.validateArchiveEntries(
          const ['scrunchee/evil'],
          verboseLines: const ['lrwxrwxrwx 0/0 0 2026-12-28 00:00 scrunchee/evil -> ../../outside'],
        ),
        'unsafe_archive_link',
      );
    });
  });

  group('canSelfUpdate', () {
    test('true for a writable user folder and false for a read-only or missing folder', () async {
      final writable = await Directory.systemTemp.createTemp('linux_writable_test');
      final readOnly = await Directory.systemTemp.createTemp('linux_ro_test');
      addTearDown(() async {
        await Process.run('chmod', ['0755', readOnly.path]);
        await writable.delete(recursive: true);
        await readOnly.delete(recursive: true);
      });
      await Process.run('chmod', ['0555', readOnly.path]);

      expect(await LinuxUpdateInstallerService.canSelfUpdate(installDir: writable), isTrue);
      // Root in containers bypasses 0555; this container runs as user `abc`.
      final uid = (await Process.run('id', ['-u'])).stdout.toString().trim();
      if (uid != '0') {
        expect(await LinuxUpdateInstallerService.canSelfUpdate(installDir: readOnly), isFalse);
      }
      expect(
        await LinuxUpdateInstallerService.canSelfUpdate(installDir: Directory('${writable.path}/does-not-exist')),
        isFalse,
      );
    });
  });

  group('downloadVerified', () {
    late HttpServer server;
    late Directory dir;
    late List<int> archiveBytes;
    late String checksumText;
    final seenHeaders = <String, String?>{};

    setUp(() async {
      seenHeaders.clear();
      archiveBytes = List<int>.generate(250000, (i) => (i * 11) % 251);
      checksumText = '${crypto.sha256.convert(archiveBytes)}  $_name\n';
      dir = await Directory.systemTemp.createTemp('linux_archive_test');
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        seenHeaders[request.uri.path] = request.headers.value('x-session');
        switch (request.uri.path) {
          case '/archive':
            request.response.add(archiveBytes);
          case '/checksum':
            request.response.write(checksumText);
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

    Map<String, dynamic> archive({int? size, String name = _name}) => {
      'name': name,
      'downloadUrl': url('/not-used'),
      'proxyDownloadUrl': url('/archive'),
      'size': size ?? archiveBytes.length,
    };

    Map<String, dynamic> checksum() => {'name': '$_name.sha256', 'downloadUrl': url('/checksum')};

    test('downloads through proxyDownloadUrl with auth headers, checks sha256, and clears older tarballs', () async {
      final old = File('${dir.path}/scrunchee-linux-x64-0.86.5.tar.gz')..writeAsStringSync('old');
      final other = File('${dir.path}/keep.txt')..writeAsStringSync(utf8.decode([107]));
      final progress = <double>[];

      final path = await LinuxUpdateInstallerService.downloadVerified(
        archive(),
        checksum(),
        headers: {'x-session': 'jellyfin-token'},
        onProgress: progress.add,
        directory: dir,
      );

      expect(await File(path).readAsBytes(), archiveBytes);
      expect(seenHeaders['/archive'], 'jellyfin-token');
      expect(progress.last, 1.0);
      expect(old.existsSync(), isFalse);
      expect(other.existsSync(), isTrue);
    });

    test('refuses missing checksum, bad name, wrong size, or checksum mismatch', () async {
      await expectLater(
        LinuxUpdateInstallerService.downloadVerified(archive(), null, directory: dir),
        throwsA(isA<UpdateInstallerRejected>().having((e) => e.reason, 'reason', 'no_checksum')),
      );
      await expectLater(
        LinuxUpdateInstallerService.downloadVerified(archive(name: '../evil.tar.gz'), checksum(), directory: dir),
        throwsA(isA<UpdateInstallerRejected>().having((e) => e.reason, 'reason', 'bad_name')),
      );
      await expectLater(
        LinuxUpdateInstallerService.downloadVerified(archive(size: 10), checksum(), directory: dir),
        throwsA(isA<UpdateInstallerRejected>().having((e) => e.reason, 'reason', contains('size'))),
      );
      checksumText = '${'00' * 32}  $_name\n';
      await expectLater(
        LinuxUpdateInstallerService.downloadVerified(archive(), checksum(), directory: dir),
        throwsA(isA<UpdateInstallerRejected>().having((e) => e.reason, 'reason', 'checksum_mismatch')),
      );
      expect(File('${dir.path}/$_name').existsSync(), isFalse);
    });
  });

  group('stageArchive and applyStagedUpdate', () {
    test('swaps bundle files in place, preserves unrelated user files, and cleans up staging', () async {
      final work = await Directory.systemTemp.createTemp('linux_swap_test');
      addTearDown(() => work.delete(recursive: true));

      // Existing v1 install with an unrelated user file beside it.
      final installDir = Directory('${work.path}/installed')..createSync();
      File('${installDir.path}/scrunchee').writeAsStringSync('binary-v1');
      File('${installDir.path}/scrunchee.sh').writeAsStringSync('#!/bin/sh\necho v1\n');
      (Directory('${installDir.path}/data')..createSync());
      File('${installDir.path}/data/version.txt').writeAsStringSync('v1');
      (Directory('${installDir.path}/lib')..createSync());
      File('${installDir.path}/lib/libapp.so').writeAsStringSync('libapp-v1');
      File('${installDir.path}/my-notes.txt').writeAsStringSync('keep me');

      // Build a real v2 portable .tar.gz with top-level `scrunchee/` folder and a relative .so symlink.
      final srcParent = Directory('${work.path}/pkg')..createSync();
      final srcBundle = Directory('${srcParent.path}/scrunchee')..createSync();
      File('${srcBundle.path}/scrunchee').writeAsStringSync('binary-v2');
      File('${srcBundle.path}/scrunchee.sh').writeAsStringSync('#!/bin/sh\necho v2\n');
      File('${srcBundle.path}/install-desktop.sh').writeAsStringSync('#!/bin/sh\necho desktop\n');
      (Directory('${srcBundle.path}/data')..createSync());
      File('${srcBundle.path}/data/version.txt').writeAsStringSync('v2');
      (Directory('${srcBundle.path}/lib')..createSync());
      File('${srcBundle.path}/lib/libmpv.so.2.5.0').writeAsStringSync('mpv-v2');
      Link('${srcBundle.path}/lib/libmpv.so.2').createSync('libmpv.so.2.5.0');

      final tarPath = '${work.path}/$_name';
      final tarRes = await Process.run('tar', ['-C', srcParent.path, '-czf', tarPath, 'scrunchee']);
      expect(tarRes.exitCode, 0);

      final staged = await LinuxUpdateInstallerService.stageArchive(tarPath, installDir: installDir);
      expect(staged.stagingRoot.existsSync(), isTrue);

      await LinuxUpdateInstallerService.applyStagedUpdate(
        installDir: staged.installDir,
        stagingRoot: staged.stagingRoot,
        bundleRoot: staged.bundleRoot,
        relaunch: false,
        detach: false,
      );

      expect(File('${installDir.path}/scrunchee').readAsStringSync(), 'binary-v2');
      expect(File('${installDir.path}/data/version.txt').readAsStringSync(), 'v2');
      expect(Link('${installDir.path}/lib/libmpv.so.2').targetSync(), 'libmpv.so.2.5.0');
      expect(File('${installDir.path}/lib/libapp.so').existsSync(), isFalse, reason: 'old lib/ replaced cleanly');
      expect(File('${installDir.path}/install-desktop.sh').existsSync(), isTrue);
      expect(File('${installDir.path}/my-notes.txt').readAsStringSync(), 'keep me');
      expect(staged.stagingRoot.existsSync(), isFalse);
    });

    test('rejects an archive that lacks a valid Scrunchee bundle layout and removes staging', () async {
      final work = await Directory.systemTemp.createTemp('linux_bad_bundle_test');
      addTearDown(() => work.delete(recursive: true));

      final installDir = Directory('${work.path}/installed')..createSync();
      final bogusSrc = Directory('${work.path}/bogus')..createSync();
      File('${bogusSrc.path}/README.txt').writeAsStringSync('not an app bundle');
      final tarPath = '${work.path}/$_name';
      await Process.run('tar', ['-C', bogusSrc.path, '-czf', tarPath, 'README.txt']);

      await expectLater(
        LinuxUpdateInstallerService.stageArchive(tarPath, installDir: installDir),
        throwsA(isA<UpdateInstallerRejected>().having((e) => e.reason, 'reason', 'bad_archive')),
      );
      final leftovers = installDir
          .listSync()
          .where((e) => e.uri.pathSegments.where((s) => s.isNotEmpty).last.startsWith('.scrunchee-update-'));
      expect(leftovers, isEmpty);
    });
  });

  group('stageAppImage and applyStagedAppImage', () {
    test('replaces the AppImage file atomically with 0755 permissions', () async {
      final work = await Directory.systemTemp.createTemp('linux_appimage_swap_test');
      addTearDown(() => work.delete(recursive: true));

      final target = File('${work.path}/scrunchee-linux-x64-0.86.6.AppImage')..writeAsStringSync('appimage-v1');
      final downloaded = File('${work.path}/downloaded.AppImage')..writeAsStringSync('appimage-v2');

      final staged = await LinuxUpdateInstallerService.stageAppImage(downloaded.path, targetAppImage: target);
      expect(staged.stagedFile.existsSync(), isTrue);

      await LinuxUpdateInstallerService.applyStagedAppImage(
        targetFile: staged.targetFile,
        stagedFile: staged.stagedFile,
        relaunch: false,
        detach: false,
      );

      expect(target.readAsStringSync(), 'appimage-v2');
      expect(staged.stagedFile.existsSync(), isFalse);
      final mode = (await Process.run('stat', ['-c', '%a', target.path])).stdout.toString().trim();
      expect(mode, '755');
    });
  });
}
