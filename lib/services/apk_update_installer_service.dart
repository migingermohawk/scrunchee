import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../utils/app_logger.dart';

/// Downloads and installs a Beta/Stable-channel Android APK update in-app,
/// via a native install intent (see MainActivity.kt's `apk_installer`
/// channel) — the only platform with a real in-app *install* step.
/// Windows/Linux have no equivalent (no cross-platform install API to call
/// into), so their `find*Asset(s)` helpers below only locate the right
/// release asset; the UI hands its URL to the OS instead of installing it
/// directly (see `update_release_details_screen.dart`).
class ApkUpdateInstallerService {
  ApkUpdateInstallerService._();

  static const _channel = MethodChannel('com.scrunchee/apk_installer');

  /// Finds the Android APK asset in a release's asset list matching *this
  /// device's* real ABI (as produced by `UpdateService._extractAssets`). CI
  /// (`build.yml`) publishes a bare `scrunchee-android-arm64-v8a.apk` per
  /// ABI, same as the Windows installer's raw `.exe` — so matching by name
  /// containing "android" and ending in ".apk" is enough, alongside an
  /// ABI-specific token.
  ///
  /// BACKLOG-Y9 phase 3 follow-up (2026-09-20, real device report): this
  /// used to always match the arm64-v8a asset unconditionally ("only
  /// arm64-v8a is targeted... not needed while arm64-v8a covers the devices
  /// this is tested on") — wrong once a real 32-bit-only Android TV entered
  /// the picture. Installing an arm64 APK on a 32-bit device fails with a
  /// bare, unhelpful "App not installed" (the Android installer's generic
  /// ABI-mismatch error), which is exactly what the in-app updater would
  /// silently hand that device. [abi] defaults to [Abi.current] but is
  /// overridable so tests can exercise both branches without needing to
  /// actually run on ARM32 hardware.
  ///
  /// Matches both this app's own asset-naming convention (`...-armv7-...`,
  /// see `feedback_build_both_android_abis` memory) and `build.yml`'s CI
  /// convention (`...-armeabi-v7a...`) for the 32-bit case, since a release
  /// can carry either depending on how it was published; `arm64` is
  /// excluded from the 32-bit match since `armeabi-v7a` never contains it
  /// but a stray "arm" substring check alone would be too loose.
  static Map<String, dynamic>? findApkAsset(List<dynamic> assets, {Abi? abi}) {
    final isArmv7 = (abi ?? Abi.current()) == Abi.androidArm;
    for (final asset in assets) {
      if (asset is! Map) continue;
      final name = (asset['name'] as String? ?? '').toLowerCase();
      if (!name.contains('android') || !name.endsWith('.apk')) continue;
      final matches = isArmv7
          ? !name.contains('arm64') && (name.contains('armv7') || name.contains('armeabi'))
          : name.contains('arm64');
      if (matches) return Map<String, dynamic>.from(asset);
    }
    return null;
  }

  /// Finds the Windows installer asset (`scrunchee-windows-installer.exe`
  /// per `build.yml`). Windows gets no native install flow — just a direct
  /// download link the OS/browser handles — so this is only used to decide
  /// whether that download button should show, not for any download logic.
  static Map<String, dynamic>? findWindowsInstallerAsset(List<dynamic> assets) {
    for (final asset in assets) {
      if (asset is! Map) continue;
      final name = (asset['name'] as String? ?? '').toLowerCase();
      if (name.contains('windows') && name.endsWith('.exe')) {
        return Map<String, dynamic>.from(asset);
      }
    }
    return null;
  }

  /// `Abi.current()` (`dart:ffi`, SDK-provided — no extra package needed)
  /// gives a real per-device answer instead of assuming x64: unlike Android
  /// (where only arm64-v8a devices are in use, per [findApkAsset]'s own
  /// note), `linux/packaging/build-packages.py` and `build.yml`'s
  /// `build-linux-arm64` job both actually publish real arm64 Linux
  /// packages alongside x64, so guessing wrong here would silently offer a
  /// non-matching-architecture download on real arm64 hardware (e.g. a
  /// Raspberry Pi).
  static String get _linuxArchSuffix => Abi.current() == Abi.linuxArm64 ? 'arm64' : 'x64';

  /// Finds this device's Linux release asset(s) (BACKLOG-H1 §2) — CI/
  /// `build-packages.py` publish `scrunchee-linux-{x64,arm64}-<version>.*`
  /// (`.tar.gz` plus `.deb`/`.rpm`/`.pkg.tar.zst`, per distro). No native
  /// install step, same reasoning as [findWindowsInstallerAsset]: Linux
  /// package formats are distro-specific in a way this app can't safely
  /// auto-select (a `.deb` on Fedora is just wrong), so this only picks the
  /// architecture, not the format — this returns every matching-arch asset
  /// found and the UI offers one button per format, same "hand the URL to
  /// the OS" flow Windows already uses. [archSuffix] defaults to the real
  /// device's arch ([_linuxArchSuffix]) but is overridable so tests don't
  /// depend on which architecture actually runs them (this same suite runs
  /// on both `build.yml`'s x64 and real-arm64 CI runners).
  static List<Map<String, dynamic>> findLinuxAssets(List<dynamic> assets, {String? archSuffix}) {
    final arch = archSuffix ?? _linuxArchSuffix;
    final matches = <Map<String, dynamic>>[];
    for (final asset in assets) {
      if (asset is! Map) continue;
      final name = (asset['name'] as String? ?? '').toLowerCase();
      if (name.endsWith('.sha256')) continue;
      if (name.contains('linux') && name.contains(arch)) {
        matches.add(Map<String, dynamic>.from(asset));
      }
    }
    return matches;
  }

  /// Whether this app is currently allowed to install packages it downloads.
  /// REQUEST_INSTALL_PACKAGES (API 26+) is a special permission granted
  /// per-app in system settings, not through the normal runtime-permission
  /// dialog — false here means [openInstallPermissionSettings] is needed
  /// before [downloadAndInstall] can succeed.
  static Future<bool> canRequestInstall() async {
    if (!Platform.isAndroid) return false;
    final result = await _channel.invokeMethod<bool>('canRequestInstall');
    return result ?? false;
  }

  /// Opens the system settings screen where the user grants this app
  /// permission to install packages.
  static Future<void> openInstallPermissionSettings() async {
    await _channel.invokeMethod('openInstallPermissionSettings');
  }

  /// Deletes update APKs a previous [downloadAndInstall] left in the app's
  /// temp/cache directory. Nothing ever removed them, so each update left
  /// ~80 MB behind; on an Android TV with little storage that built up until
  /// installs failed partway with the system's generic "App not installed"
  /// (real-device report 2026-10-13, `0.53.1+304` — clearing the app's cache
  /// fixed it). Called before each download and once at startup, so the APK
  /// that was just installed doesn't linger until the next update. Only
  /// top-level files named like this app's release assets (`android` +
  /// `.apk`) are touched, in [updatesFolder] and, for downloads from before
  /// SEC-07, the cache folder itself (or only in [directory], for tests).
  /// Never throws.
  static Future<void> deleteDownloadedUpdates({Directory? directory}) async {
    if (directory != null) return _deleteUpdatesIn(directory);
    try {
      final temp = await getTemporaryDirectory();
      await _deleteUpdatesIn(temp);
      await _deleteUpdatesIn(Directory('${temp.path}/$updatesFolder'));
    } catch (e) {
      appLogger.w('Update install: old download cleanup failed', error: e);
    }
  }

  /// The cache subfolder update APKs are downloaded to (SEC-07). The app's
  /// file-sharing rule (`file_provider_paths.xml`) shares this folder, not
  /// the whole cache, with the system installer.
  static const updatesFolder = 'updates';

  static Future<void> _deleteUpdatesIn(Directory dir) async {
    try {
      if (!await dir.exists()) return;
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last.toLowerCase();
        if (!name.endsWith('.apk') || !name.contains('android')) continue;
        try {
          await entity.delete();
          appLogger.i('Update install: deleted old download $name');
        } catch (e) {
          appLogger.w('Update install: could not delete old download $name', error: e);
        }
      }
    } catch (e) {
      appLogger.w('Update install: old download cleanup failed', error: e);
    }
  }

  /// Downloads [asset] (as returned by [findApkAsset]) to a temp file, then
  /// launches the native package installer on it. [onProgress] receives
  /// values in `0.0..1.0`. [headers] carries whatever auth the release check
  /// itself used (`UpdateService.assetDownloadHeaders`) — needed because the
  /// asset download is a separate HTTP request from the `releases/latest`
  /// API call, and a private repo's asset URLs 404 without it too. Throws if
  /// the download doesn't complete.
  static Future<void> downloadAndInstall(
    Map<String, dynamic> asset, {
    Map<String, String>? headers,
    void Function(double progress)? onProgress,
  }) async {
    // The plugin's copy when Forgejo goes through Scrunchee Sync (see UpdateService._extractAssets).
    final url = (asset['proxyDownloadUrl'] as String?) ?? asset['downloadUrl'] as String;
    final name = asset['name'] as String;
    // SEC-01: the release's file name becomes the local file name, so it must
    // be a plain APK name, not a path.
    if (!isSafeApkFileName(name)) {
      appLogger.e('Update install: refused the asset name "$name"');
      throw const UpdateApkRejected('bad_name');
    }

    final task = DownloadTask(
      url: url,
      filename: name,
      headers: headers ?? const {},
      baseDirectory: BaseDirectory.temporary,
      directory: updatesFolder,
      updates: Updates.statusAndProgress,
    );

    await deleteDownloadedUpdates();
    appLogger.i('Update install: starting download of $name from $url');

    final TaskStatusUpdate result;
    try {
      result = await FileDownloader().download(task, onProgress: onProgress);
    } catch (e, st) {
      appLogger.e('Update install: download threw', error: e, stackTrace: st);
      rethrow;
    }

    if (result.status != TaskStatus.complete) {
      appLogger.e(
        'Update install: download did not complete, status=${result.status} '
        'exception=${result.exception}',
      );
      throw Exception('Update download failed: ${result.status} (${result.exception})');
    }

    final filePath = await task.filePath();
    appLogger.i('Update install: download complete, filePath=$filePath, invoking native installApk');

    // SEC-01: the file must be the size the release says, before the native
    // side checks that it's this app, signed with this app's key.
    final sizeProblem = sizeMismatch(await File(filePath).length(), asset['size']);
    if (sizeProblem != null) {
      appLogger.e('Update install: refused the download, $sizeProblem');
      await _deleteQuietly(filePath);
      throw UpdateApkRejected(sizeProblem);
    }

    try {
      final warning = await _channel.invokeMethod<Object?>('installApk', {'filePath': filePath});
      // Set when the APK is this app but its signatures couldn't be read.
      if (warning is String) appLogger.w('Update install: $warning');
      appLogger.i('Update install: installApk method channel call returned');
    } on PlatformException catch (e, st) {
      if (e.code == 'APK_REJECTED') {
        appLogger.e('Update install: refused the download, ${e.message}');
        throw UpdateApkRejected(e.message ?? 'rejected');
      }
      appLogger.e(
        'Update install: installApk PlatformException code=${e.code} message=${e.message} details=${e.details}',
        error: e,
        stackTrace: st,
      );
      rethrow;
    }
  }

  /// Why a download of [actualBytes] doesn't match the release's [expectedSize]
  /// (SEC-01), or null when it does or the release doesn't say.
  @visibleForTesting
  static String? sizeMismatch(int actualBytes, Object? expectedSize) {
    if (expectedSize is! int || expectedSize <= 0) return null;
    return actualBytes == expectedSize ? null : 'size $actualBytes bytes, the release says $expectedSize';
  }

  /// Whether [name] is a plain file name ending in `.apk`: letters, digits,
  /// `.`, `_`, `+` and `-` only, so it can't point outside the download folder.
  @visibleForTesting
  static bool isSafeApkFileName(String name) =>
      name.length <= 200 && !name.contains('..') && RegExp(r'^[A-Za-z0-9][A-Za-z0-9._+-]*\.apk$').hasMatch(name);

  static Future<void> _deleteQuietly(String path) async {
    try {
      await File(path).delete();
    } catch (_) {
      // Left for deleteDownloadedUpdates on the next try.
    }
  }
}

/// The downloaded update was not installed because it isn't this app signed
/// with this app's key, or not the file the release describes (SEC-01).
class UpdateApkRejected implements Exception {
  const UpdateApkRejected(this.reason);

  /// For the log: `other_key`, `other_app`, `not_apk`, `too_small`, `bad_name`, a size mismatch, …
  final String reason;

  @override
  String toString() => 'UpdateApkRejected($reason)';
}
