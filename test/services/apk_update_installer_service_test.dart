import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:scrunchee/services/apk_update_installer_service.dart';

class _TempPathProvider extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _TempPathProvider(this.temp);

  final Directory temp;

  @override
  Future<String?> getTemporaryPath() async => temp.path;
}

void main() {
  // 2026-10-13 real-device report: old update APKs were never deleted and
  // filled a TV's storage until installs failed with "App not installed".
  group('ApkUpdateInstallerService.deleteDownloadedUpdates', () {
    test('deletes old update APKs and leaves everything else alone', () async {
      final dir = await Directory.systemTemp.createTemp('apk_cleanup_test');
      addTearDown(() => dir.delete(recursive: true));
      final oldArm64 = File('${dir.path}/scrunchee-android-arm64-v8a-0.53.1+303.apk')..writeAsStringSync('x');
      final oldArmv7 = File('${dir.path}/scrunchee-android-armeabi-v7a-0.53.1+302.apk')..writeAsStringSync('x');
      final unrelatedApk = File('${dir.path}/something-else.apk')..writeAsStringSync('x');
      final otherFile = File('${dir.path}/scrunchee-android-notes.txt')..writeAsStringSync('x');
      final nested = Directory('${dir.path}/scrunchee-android-dir.apk')..createSync();

      await ApkUpdateInstallerService.deleteDownloadedUpdates(directory: dir);

      expect(oldArm64.existsSync(), isFalse);
      expect(oldArmv7.existsSync(), isFalse);
      expect(unrelatedApk.existsSync(), isTrue);
      expect(otherFile.existsSync(), isTrue);
      expect(nested.existsSync(), isTrue);
    });

    test('SEC-07: cleans the updates folder and, for older downloads, the cache folder itself', () async {
      final temp = await Directory.systemTemp.createTemp('apk_cleanup_default');
      addTearDown(() => temp.delete(recursive: true));
      final previous = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _TempPathProvider(temp);
      addTearDown(() => PathProviderPlatform.instance = previous);
      final updates = Directory('${temp.path}/${ApkUpdateInstallerService.updatesFolder}')..createSync();
      final current = File('${updates.path}/scrunchee-android-arm64-v8a-0.86.1+436.apk')..writeAsStringSync('x');
      final older = File('${temp.path}/scrunchee-android-arm64-v8a-0.80.1+390.apk')..writeAsStringSync('x');
      final other = File('${updates.path}/notes.txt')..writeAsStringSync('x');

      await ApkUpdateInstallerService.deleteDownloadedUpdates();

      expect(current.existsSync(), isFalse);
      expect(older.existsSync(), isFalse);
      expect(other.existsSync(), isTrue);
    });

    test('a missing directory is a no-op, not an error', () async {
      final dir = Directory(
        '${Directory.systemTemp.path}/apk_cleanup_missing_${DateTime.now().microsecondsSinceEpoch}',
      );
      await ApkUpdateInstallerService.deleteDownloadedUpdates(directory: dir);
    });
  });

  group('ApkUpdateInstallerService.findApkAsset (arm64-v8a device)', () {
    test('finds the Android APK among mixed-platform assets', () {
      final assets = [
        {'name': 'scrunchee-linux-x64.tar.gz', 'downloadUrl': 'https://example.com/linux.tar.gz', 'size': 1},
        {'name': 'scrunchee-android-arm64.apk', 'downloadUrl': 'https://example.com/app.apk', 'size': 2},
      ];
      final asset = ApkUpdateInstallerService.findApkAsset(assets, abi: Abi.androidArm64);
      expect(asset, isNotNull);
      expect(asset!['name'], 'scrunchee-android-arm64.apk');
    });

    test('finds the real CI-published arm64-v8a APK among other ABIs', () {
      final assets = [
        {'name': 'scrunchee-android-armeabi-v7a.apk', 'downloadUrl': 'https://example.com/v7a.apk', 'size': 1},
        {'name': 'scrunchee-android-arm64-v8a.apk', 'downloadUrl': 'https://example.com/arm64.apk', 'size': 2},
        {'name': 'scrunchee-android-x86_64.apk', 'downloadUrl': 'https://example.com/x86_64.apk', 'size': 3},
      ];
      final asset = ApkUpdateInstallerService.findApkAsset(assets, abi: Abi.androidArm64);
      expect(asset!['name'], 'scrunchee-android-arm64-v8a.apk');
    });

    // BACKLOG-H8: CI-published filenames gained a version segment before the
    // extension — confirms the contains()/endsWith() matching still works
    // rather than just reasoning about it.
    test('still matches a versioned filename (BACKLOG-H8)', () {
      final assets = [
        {'name': 'scrunchee-android-armeabi-v7a-0.30.0.apk', 'downloadUrl': 'https://example.com/v7a.apk', 'size': 1},
        {'name': 'scrunchee-android-arm64-v8a-0.30.0.apk', 'downloadUrl': 'https://example.com/arm64.apk', 'size': 2},
      ];
      final asset = ApkUpdateInstallerService.findApkAsset(assets, abi: Abi.androidArm64);
      expect(asset!['name'], 'scrunchee-android-arm64-v8a-0.30.0.apk');
    });

    test('matches case-insensitively', () {
      final assets = [
        {'name': 'Scrunchee-Android-ARM64.APK', 'downloadUrl': 'https://example.com/app.apk', 'size': 1},
      ];
      expect(ApkUpdateInstallerService.findApkAsset(assets, abi: Abi.androidArm64), isNotNull);
    });

    test('returns null when no Android APK is present', () {
      final assets = [
        {'name': 'scrunchee-linux-x64.tar.gz', 'downloadUrl': 'https://example.com/linux.tar.gz', 'size': 1},
      ];
      expect(ApkUpdateInstallerService.findApkAsset(assets, abi: Abi.androidArm64), isNull);
    });

    test('returns null for a non-arm64 android apk', () {
      final assets = [
        {'name': 'scrunchee-android-armeabi-v7a.apk', 'downloadUrl': 'https://example.com/v7a.apk', 'size': 1},
      ];
      expect(ApkUpdateInstallerService.findApkAsset(assets, abi: Abi.androidArm64), isNull);
    });

    test('returns null for an empty asset list', () {
      expect(ApkUpdateInstallerService.findApkAsset(const [], abi: Abi.androidArm64), isNull);
    });

    test('ignores non-apk android assets and malformed entries', () {
      final assets = [
        'not a map',
        {'name': 'android-notes.txt', 'downloadUrl': 'https://example.com/notes.txt', 'size': 1},
        {'name': 'scrunchee-android-arm64.apk', 'downloadUrl': 'https://example.com/app.apk', 'size': 2},
      ];
      final asset = ApkUpdateInstallerService.findApkAsset(assets, abi: Abi.androidArm64);
      expect(asset!['name'], 'scrunchee-android-arm64.apk');
    });

    test('defaults to Abi.current(), which is never androidArm on the machine running this suite', () {
      final assets = [
        {'name': 'scrunchee-android-armeabi-v7a.apk', 'downloadUrl': 'https://example.com/v7a.apk', 'size': 1},
        {'name': 'scrunchee-android-arm64-v8a.apk', 'downloadUrl': 'https://example.com/arm64.apk', 'size': 2},
      ];
      final asset = ApkUpdateInstallerService.findApkAsset(assets);
      expect(asset!['name'], 'scrunchee-android-arm64-v8a.apk');
    });
  });

  // BACKLOG-Y9 phase 3 follow-up (2026-09-20, real device report): a real
  // 32-bit-only Android TV got "App not installed" from the in-app updater
  // because findApkAsset always matched the arm64-v8a asset regardless of
  // the running device's own ABI.
  group('ApkUpdateInstallerService.findApkAsset (armeabi-v7a device)', () {
    test("matches this app's own -armv7- naming convention", () {
      final assets = [
        {
          'name': 'scrunchee-android-arm64-v8a-0.52.0+208.apk',
          'downloadUrl': 'https://example.com/arm64.apk',
          'size': 1,
        },
        {'name': 'scrunchee-android-armv7-0.52.0+208.apk', 'downloadUrl': 'https://example.com/armv7.apk', 'size': 2},
      ];
      final asset = ApkUpdateInstallerService.findApkAsset(assets, abi: Abi.androidArm);
      expect(asset!['name'], 'scrunchee-android-armv7-0.52.0+208.apk');
    });

    test('also matches build.yml\'s CI "-armeabi-v7a-" naming convention', () {
      final assets = [
        {'name': 'scrunchee-android-armeabi-v7a-0.30.0.apk', 'downloadUrl': 'https://example.com/v7a.apk', 'size': 1},
        {'name': 'scrunchee-android-arm64-v8a-0.30.0.apk', 'downloadUrl': 'https://example.com/arm64.apk', 'size': 2},
      ];
      final asset = ApkUpdateInstallerService.findApkAsset(assets, abi: Abi.androidArm);
      expect(asset!['name'], 'scrunchee-android-armeabi-v7a-0.30.0.apk');
    });

    test('never matches the arm64-v8a asset, even when no 32-bit asset exists', () {
      final assets = [
        {
          'name': 'scrunchee-android-arm64-v8a-0.52.0+208.apk',
          'downloadUrl': 'https://example.com/arm64.apk',
          'size': 1,
        },
      ];
      expect(ApkUpdateInstallerService.findApkAsset(assets, abi: Abi.androidArm), isNull);
    });

    test('matches case-insensitively', () {
      final assets = [
        {'name': 'Scrunchee-Android-ARMV7-0.52.0.APK', 'downloadUrl': 'https://example.com/armv7.apk', 'size': 1},
      ];
      expect(ApkUpdateInstallerService.findApkAsset(assets, abi: Abi.androidArm), isNotNull);
    });
  });

  group('ApkUpdateInstallerService.findWindowsInstallerAsset', () {
    test('finds the Windows installer among mixed-platform assets', () {
      final assets = [
        {'name': 'scrunchee-android-arm64.apk', 'downloadUrl': 'https://example.com/app.apk', 'size': 1},
        {'name': 'scrunchee-windows-installer.exe', 'downloadUrl': 'https://example.com/setup.exe', 'size': 2},
      ];
      final asset = ApkUpdateInstallerService.findWindowsInstallerAsset(assets);
      expect(asset!['name'], 'scrunchee-windows-installer.exe');
    });

    test('returns null when no Windows installer is present', () {
      final assets = [
        {'name': 'scrunchee-linux-x64.tar.gz', 'downloadUrl': 'https://example.com/linux.tar.gz', 'size': 1},
      ];
      expect(ApkUpdateInstallerService.findWindowsInstallerAsset(assets), isNull);
    });

    // BACKLOG-H8: same versioned-filename check as the APK matcher above.
    test('still matches a versioned filename (BACKLOG-H8)', () {
      final assets = [
        {'name': 'scrunchee-windows-installer-0.30.0.exe', 'downloadUrl': 'https://example.com/setup.exe', 'size': 2},
      ];
      final asset = ApkUpdateInstallerService.findWindowsInstallerAsset(assets);
      expect(asset!['name'], 'scrunchee-windows-installer-0.30.0.exe');
    });
  });

  group('ApkUpdateInstallerService.findLinuxAssets (BACKLOG-H1 §2)', () {
    // Real shape published by linux/packaging/build-packages.py + build.yml:
    // scrunchee-linux-{x64,arm64}-<version>.{tar.gz,deb,rpm,pkg.tar.zst}
    final mixedRelease = [
      {'name': 'scrunchee-android-arm64-v8a-1.2.3.apk', 'downloadUrl': 'https://example.com/app.apk', 'size': 1},
      {'name': 'scrunchee-windows-installer-1.2.3.exe', 'downloadUrl': 'https://example.com/setup.exe', 'size': 2},
      {'name': 'scrunchee-linux-x64-1.2.3.tar.gz', 'downloadUrl': 'https://example.com/x64.tar.gz', 'size': 3},
      {'name': 'scrunchee-linux-x64-1.2.3.deb', 'downloadUrl': 'https://example.com/x64.deb', 'size': 4},
      {'name': 'scrunchee-linux-x64-1.2.3.rpm', 'downloadUrl': 'https://example.com/x64.rpm', 'size': 5},
      {
        'name': 'scrunchee-linux-x64-1.2.3.pkg.tar.zst',
        'downloadUrl': 'https://example.com/x64.pkg.tar.zst',
        'size': 6,
      },
      {'name': 'scrunchee-linux-arm64-1.2.3.tar.gz', 'downloadUrl': 'https://example.com/arm64.tar.gz', 'size': 7},
      {'name': 'scrunchee-linux-arm64-1.2.3.deb', 'downloadUrl': 'https://example.com/arm64.deb', 'size': 8},
    ];

    test('returns every x64 Linux package format, ignoring arm64, .sha256 checksums, and other platforms', () {
      final withSha = [
        ...mixedRelease,
        {'name': 'scrunchee-linux-x64-1.2.3.tar.gz.sha256', 'downloadUrl': 'https://example.com/sum', 'size': 9},
      ];
      final assets = ApkUpdateInstallerService.findLinuxAssets(withSha, archSuffix: 'x64');
      expect(
        assets.map((a) => a['name']),
        unorderedEquals(<String>[
          'scrunchee-linux-x64-1.2.3.tar.gz',
          'scrunchee-linux-x64-1.2.3.deb',
          'scrunchee-linux-x64-1.2.3.rpm',
          'scrunchee-linux-x64-1.2.3.pkg.tar.zst',
        ]),
      );
    });

    test('returns only arm64 Linux packages when arch is arm64', () {
      final assets = ApkUpdateInstallerService.findLinuxAssets(mixedRelease, archSuffix: 'arm64');
      expect(
        assets.map((a) => a['name']),
        unorderedEquals(<String>['scrunchee-linux-arm64-1.2.3.tar.gz', 'scrunchee-linux-arm64-1.2.3.deb']),
      );
    });

    test('returns an empty list when no Linux asset is present', () {
      final assets = [
        {'name': 'scrunchee-android-arm64-v8a-1.2.3.apk', 'downloadUrl': 'https://example.com/app.apk', 'size': 1},
      ];
      expect(ApkUpdateInstallerService.findLinuxAssets(assets, archSuffix: 'x64'), isEmpty);
    });

    test('matches case-insensitively and ignores malformed entries', () {
      final assets = [
        'not a map',
        {'name': 'Scrunchee-Linux-X64-1.2.3.DEB', 'downloadUrl': 'https://example.com/x64.deb', 'size': 1},
      ];
      final result = ApkUpdateInstallerService.findLinuxAssets(assets, archSuffix: 'x64');
      expect(result, hasLength(1));
      expect(result.first['name'], 'Scrunchee-Linux-X64-1.2.3.DEB');
    });
  });

  // SEC-01: the download must be the file the release describes.
  group('sizeMismatch', () {
    test('the size the release gives passes', () {
      expect(ApkUpdateInstallerService.sizeMismatch(87654321, 87654321), isNull);
    });

    test('a different size is refused', () {
      expect(ApkUpdateInstallerService.sizeMismatch(1234, 87654321), contains('87654321'));
    });

    test('a release without a size is left to the signature check', () {
      expect(ApkUpdateInstallerService.sizeMismatch(1234, null), isNull);
      expect(ApkUpdateInstallerService.sizeMismatch(1234, 0), isNull);
    });
  });

  group('isSafeApkFileName', () {
    test('the release asset names pass', () {
      expect(ApkUpdateInstallerService.isSafeApkFileName('scrunchee-android-arm64-v8a-0.86.1+436.apk'), isTrue);
      expect(ApkUpdateInstallerService.isSafeApkFileName('scrunchee-android-armv7-0.86.1+436.apk'), isTrue);
    });

    test('paths and odd names are refused', () {
      for (final name in [
        '../scrunchee-android-arm64.apk',
        'updates/scrunchee-android-arm64.apk',
        r'..\scrunchee-android-arm64.apk',
        '.scrunchee-android-arm64.apk',
        'scrunchee android arm64.apk',
        'scrunchee-android-arm64.apk.exe',
        '',
      ]) {
        expect(ApkUpdateInstallerService.isSafeApkFileName(name), isFalse, reason: name);
      }
    });
  });
}
