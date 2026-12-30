import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path_provider/path_provider.dart';

import '../utils/app_logger.dart';
import 'windows_installer_update_service.dart' show UpdateInstallerRejected, WindowsInstallerUpdateService;

/// Non-root in-app self-updater for Linux portable installs (BACKLOG-AB32).
///
/// Mirrors Android's and Windows's verified in-app update flow:
/// 1. Downloads `scrunchee-linux-{x64,arm64}-<version>.tar.gz` inside the app
///    (through Scrunchee Sync's `proxyDownloadUrl` or with authenticated
///    headers) and verifies its byte size and `.sha256` checksum asset.
/// 2. Validates every archive entry (rejecting absolute paths, `..` traversal
///    and symlinks escaping the bundle) and extracts into a hidden staging
///    folder inside the running app's own install directory (same filesystem).
/// 3. Spawns a detached POSIX `/bin/sh` helper that waits for this process to
///    exit, swaps the bundle entries in place with rollback on error, clears
///    inherited loader env vars, and relaunches `scrunchee.sh`.
class LinuxUpdateInstallerService {
  LinuxUpdateInstallerService._();

  static const String updatesFolder = 'updates';
  static const String stagingPrefix = '.scrunchee-update-';
  static const int _maxChecksumBytes = 4096;

  static String get _linuxArchSuffix => Abi.current() == Abi.linuxArm64 ? 'arm64' : 'x64';

  /// Overrides [appImagePath] in tests so AppImage mode can be exercised.
  @visibleForTesting
  static String? debugAppImagePathOverride;

  /// Path to the running `.AppImage` file when launched from an AppImage,
  /// or null for a portable `.tar.gz` / system install.
  static String? get appImagePath {
    final override = debugAppImagePathOverride;
    if (override != null) return override.isEmpty ? null : override;
    final env = Platform.environment['APPIMAGE'];
    return (env == null || env.isEmpty) ? null : env;
  }

  /// Whether the running Linux process is packaged as an AppImage.
  static bool get isAppImage => appImagePath != null;

  /// Finds the portable `.tar.gz` release asset for this Linux machine's
  /// architecture (`x64` or `arm64`), never matching `.tar.gz.sha256`.
  static Map<String, dynamic>? findPortableAsset(List<dynamic> assets, {String? archSuffix}) {
    final arch = archSuffix ?? _linuxArchSuffix;
    for (final asset in assets) {
      if (asset is! Map) continue;
      final name = (asset['name'] as String? ?? '').toLowerCase();
      if (name.contains('linux') && name.contains(arch) && name.endsWith('.tar.gz')) {
        return Map<String, dynamic>.from(asset);
      }
    }
    return null;
  }

  /// Finds the `.AppImage` release asset for this Linux machine's architecture
  /// (`x64` or `arm64`), never matching `.AppImage.sha256`.
  static Map<String, dynamic>? findAppImageAsset(List<dynamic> assets, {String? archSuffix}) {
    final arch = archSuffix ?? _linuxArchSuffix;
    for (final asset in assets) {
      if (asset is! Map) continue;
      final name = (asset['name'] as String? ?? '').toLowerCase();
      if (name.contains('linux') && name.contains(arch) && name.endsWith('.appimage')) {
        return Map<String, dynamic>.from(asset);
      }
    }
    return null;
  }

  /// Picks the matching Linux self-update asset for the current packaging
  /// mode (`.AppImage` when running as an AppImage, `.tar.gz` otherwise).
  static Map<String, dynamic>? findUpdateAsset(List<dynamic> assets, {String? archSuffix}) =>
      isAppImage ? findAppImageAsset(assets, archSuffix: archSuffix) : findPortableAsset(assets, archSuffix: archSuffix);

  /// Plain `.tar.gz` filename check so the release asset name cannot traverse
  /// outside the temporary `updates/` folder.
  @visibleForTesting
  static bool isSafeArchiveName(String name) =>
      name.length <= 200 && !name.contains('..') && RegExp(r'^[A-Za-z0-9][A-Za-z0-9._+-]*\.tar\.gz$').hasMatch(name);

  /// Plain `.AppImage` filename check (case-insensitive extension).
  @visibleForTesting
  static bool isSafeAppImageName(String name) =>
      name.length <= 200 &&
      !name.contains('..') &&
      RegExp(r'^[A-Za-z0-9][A-Za-z0-9._+-]*\.[Aa]pp[Ii]mage$').hasMatch(name);

  static bool _isSafeUpdateName(String name) => isSafeArchiveName(name) || isSafeAppImageName(name);

  /// Overrides [defaultInstallDirectory] in widget tests so both writable and
  /// non-writable install folders can be exercised deterministically.
  @visibleForTesting
  static Directory? debugInstallDirectoryOverride;

  /// The directory containing the running `scrunchee` binary.
  static Directory defaultInstallDirectory() =>
      debugInstallDirectoryOverride ?? File(Platform.resolvedExecutable).parent;

  /// Whether [installDir] (defaults to the running AppImage's parent folder or
  /// [defaultInstallDirectory]) is writable by the current non-root user.
  static Future<bool> canSelfUpdate({Directory? installDir}) async {
    final appImg = installDir == null ? appImagePath : null;
    final dir = installDir ?? (appImg != null ? File(appImg).parent : defaultInstallDirectory());
    try {
      if (!dir.existsSync()) return false;
      if (appImg != null && !File(appImg).existsSync()) return false;
      final probe = File('${dir.path}/.scrunchee-write-probe-$pid-${DateTime.now().microsecondsSinceEpoch}');
      probe.writeAsBytesSync(const [0], flush: true);
      probe.deleteSync();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Validates `tar -tzf` [entries] and `tar -tvzf` [verboseLines] before
  /// extracting anything to disk. Returns a rejection reason, or null if safe.
  @visibleForTesting
  static String? validateArchiveEntries(List<String> entries, {List<String> verboseLines = const []}) {
    final nonEmpty = entries.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (nonEmpty.isEmpty) return 'empty_archive';

    for (final raw in nonEmpty) {
      if (raw.contains('\u0000') || raw.startsWith('/') || raw.startsWith(r'\')) {
        return 'unsafe_archive_path';
      }
      final cleaned = raw.startsWith('./') ? raw.substring(2) : raw;
      final segments = cleaned.split('/').where((s) => s.isNotEmpty).toList();
      if (segments.any((s) => s == '..')) {
        return 'unsafe_archive_path';
      }
    }

    for (final line in verboseLines) {
      final trimmed = line.trimLeft();
      if (trimmed.isEmpty) continue;
      final kind = trimmed[0];
      // Block device/FIFO special entries outright; only regular files, dirs,
      // and in-tree symlinks/hardlinks (such as libmpv.so.2 -> libmpv.so.2.5.0)
      // belong in a Linux app bundle.
      if (kind != '-' && kind != 'd' && kind != 'l' && kind != 'h') {
        return 'unsafe_archive_entry_type';
      }
      if (kind == 'l' || kind == 'h') {
        final marker = kind == 'l' ? ' -> ' : ' link to ';
        final idx = trimmed.lastIndexOf(marker);
        if (idx == -1) return 'unsafe_archive_link';
        final target = trimmed.substring(idx + marker.length).trim();
        if (target.isEmpty || target.startsWith('/') || target.startsWith(r'\')) {
          return 'unsafe_archive_link';
        }
        if (target.split('/').any((s) => s == '..')) {
          return 'unsafe_archive_link';
        }
      }
    }
    return null;
  }

  /// Downloads [archive] through Scrunchee Sync's `proxyDownloadUrl` (or
  /// `downloadUrl` with [headers]) and checks its size and [checksum] asset
  /// before returning the verified `.tar.gz` path.
  static Future<String> downloadVerified(
    Map<String, dynamic> archive,
    Map<String, dynamic>? checksum, {
    Map<String, String> headers = const {},
    void Function(double progress)? onProgress,
    Directory? directory,
  }) async {
    final name = archive['name'] as String? ?? '';
    if (!_isSafeUpdateName(name)) throw const UpdateInstallerRejected('bad_name');
    if (checksum == null) throw const UpdateInstallerRejected('no_checksum');

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final checksumBytes = await _get(client, _urlOf(checksum), headers, maxBytes: _maxChecksumBytes);
      final expected = WindowsInstallerUpdateService.parseChecksum(
        utf8.decode(checksumBytes, allowMalformed: true),
        name,
      );
      if (expected == null) throw const UpdateInstallerRejected('bad_checksum_file');

      final dir = directory ?? Directory('${(await getTemporaryDirectory()).path}/$updatesFolder');
      await dir.create(recursive: true);
      await deleteDownloadedArchives(directory: dir);
      final file = File('${dir.path}/$name');
      final expectedSize = archive['size'] is int ? archive['size'] as int : 0;

      appLogger.i('Linux update: downloading $name');
      final request = await client.getUrl(Uri.parse(_urlOf(archive)));
      headers.forEach(request.headers.set);
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw HttpException('archive download answered ${response.statusCode}');
      }

      final digestSink = _DigestSink();
      final hasher = crypto.sha256.startChunkedConversion(digestSink);
      final out = file.openWrite();
      var received = 0;
      final total = expectedSize > 0 ? expectedSize : response.contentLength;
      try {
        await for (final chunk in response) {
          hasher.add(chunk);
          out.add(chunk);
          received += chunk.length;
          if (total > 0) onProgress?.call((received / total).clamp(0.0, 1.0));
        }
      } catch (_) {
        await out.close();
        await _deleteQuietly(file);
        rethrow;
      }
      await out.close();
      hasher.close();

      String? problem;
      if (expectedSize > 0 && received != expectedSize) {
        problem = 'size $received bytes, the release says $expectedSize';
      } else if (digestSink.value.toString() != expected) {
        problem = 'checksum_mismatch';
      }
      if (problem != null) {
        appLogger.e('Linux update: refused $name, $problem');
        await _deleteQuietly(file);
        throw UpdateInstallerRejected(problem);
      }
      appLogger.i('Linux update: $name matches its checksum');
      return file.path;
    } finally {
      client.close(force: true);
    }
  }

  /// Validates and extracts [archivePath] into a hidden staging directory
  /// inside [installDir] (same filesystem so `mv` is atomic).
  static Future<({Directory installDir, Directory stagingRoot, Directory bundleRoot})> stageArchive(
    String archivePath, {
    Directory? installDir,
  }) async {
    final dir = installDir ?? defaultInstallDirectory();
    if (!await canSelfUpdate(installDir: dir)) {
      throw const UpdateInstallerRejected('not_writable');
    }

    final listRes = await Process.run('tar', ['-tzf', archivePath]);
    final verboseRes = await Process.run('tar', ['-tvzf', archivePath]);
    if (listRes.exitCode != 0 || verboseRes.exitCode != 0) {
      throw const UpdateInstallerRejected('bad_archive');
    }
    final problem = validateArchiveEntries(
      const LineSplitter().convert(listRes.stdout as String? ?? ''),
      verboseLines: const LineSplitter().convert(verboseRes.stdout as String? ?? ''),
    );
    if (problem != null) {
      appLogger.e('Linux update: refused archive entries ($problem)');
      throw UpdateInstallerRejected(problem);
    }

    final stagingRoot = Directory('${dir.path}/$stagingPrefix$pid-${DateTime.now().microsecondsSinceEpoch}');
    final extractDir = Directory('${stagingRoot.path}/extract');
    await extractDir.create(recursive: true);

    try {
      final extractRes = await Process.run('tar', ['-xzf', archivePath, '-C', extractDir.path]);
      if (extractRes.exitCode != 0) {
        throw const UpdateInstallerRejected('bad_archive');
      }

      final nested = Directory('${extractDir.path}/scrunchee');
      final bundleRoot =
          await nested.exists() && await File('${nested.path}/scrunchee').exists() ? nested : extractDir;

      final binary = File('${bundleRoot.path}/scrunchee');
      final dataDir = Directory('${bundleRoot.path}/data');
      final libDir = Directory('${bundleRoot.path}/lib');
      if (!await binary.exists() || !await dataDir.exists() || !await libDir.exists()) {
        throw const UpdateInstallerRejected('bad_archive');
      }

      for (final executable in ['scrunchee', 'scrunchee.sh', 'install-desktop.sh']) {
        final f = File('${bundleRoot.path}/$executable');
        if (await f.exists()) {
          await Process.run('chmod', ['0755', f.path]);
        }
      }

      return (installDir: dir, stagingRoot: stagingRoot, bundleRoot: bundleRoot);
    } catch (_) {
      await _deleteDirQuietly(stagingRoot);
      rethrow;
    }
  }

  /// POSIX `/bin/sh` script that swaps only Scrunchee's bundle entries inside
  /// `$INSTALL_DIR` (leaving any unrelated user files untouched), rolls back if
  /// any move fails, and optionally relaunches `scrunchee.sh`.
  @visibleForTesting
  static const String swapScript = r'''
set -eu
WAIT_PID="$1"
INSTALL_DIR="$2"
STAGING_ROOT="$3"
BUNDLE_ROOT="$4"
RELAUNCH="$5"

if [ -n "$WAIT_PID" ] && [ "$WAIT_PID" != "0" ]; then
  i=0
  while kill -0 "$WAIT_PID" 2>/dev/null && [ "$i" -lt 150 ]; do
    sleep 0.1
    i=$((i + 1))
  done
fi

BACKUP_DIR="$STAGING_ROOT/backup"
mkdir -p "$BACKUP_DIR"

KNOWN="scrunchee scrunchee.sh install-desktop.sh com.migingermohawk.scrunchee.desktop scrunchee.png data lib share"

rollback() {
  for bpath in "$BACKUP_DIR"/*; do
    [ -e "$bpath" ] || [ -L "$bpath" ] || continue
    bitem="$(basename "$bpath")"
    rm -rf "$INSTALL_DIR/$bitem" 2>/dev/null || true
    mv "$bpath" "$INSTALL_DIR/$bitem" 2>/dev/null || true
  done
}

for item in $KNOWN; do
  if [ -e "$INSTALL_DIR/$item" ] || [ -L "$INSTALL_DIR/$item" ]; then
    mv "$INSTALL_DIR/$item" "$BACKUP_DIR/$item" || { rollback; exit 1; }
  fi
done

for path in "$BUNDLE_ROOT"/*; do
  [ -e "$path" ] || [ -L "$path" ] || continue
  item="$(basename "$path")"
  if [ -e "$INSTALL_DIR/$item" ] || [ -L "$INSTALL_DIR/$item" ]; then
    mv "$INSTALL_DIR/$item" "$BACKUP_DIR/$item" || { rollback; exit 1; }
  fi
done

for path in "$BUNDLE_ROOT"/*; do
  [ -e "$path" ] || [ -L "$path" ] || continue
  item="$(basename "$path")"
  if ! mv "$path" "$INSTALL_DIR/$item"; then
    for placed in "$BUNDLE_ROOT"/* "$BACKUP_DIR"/*; do
      [ -e "$placed" ] || [ -L "$placed" ] || continue
      pitem="$(basename "$placed")"
      rm -rf "$INSTALL_DIR/$pitem" 2>/dev/null || true
    done
    rollback
    exit 1
  fi
done

rm -rf "$STAGING_ROOT" 2>/dev/null || true

if [ "$RELAUNCH" = "1" ]; then
  unset LD_LIBRARY_PATH GDK_PIXBUF_MODULE_FILE GIO_MODULE_DIR GTK_IM_MODULE_FILE GTK_PATH GSETTINGS_SCHEMA_DIR
  if [ -x "$INSTALL_DIR/scrunchee.sh" ]; then
    exec "$INSTALL_DIR/scrunchee.sh" >/dev/null 2>&1
  elif [ -x "$INSTALL_DIR/scrunchee" ]; then
    exec "$INSTALL_DIR/scrunchee" >/dev/null 2>&1
  fi
fi
''';

  /// Applies a staged update created by [stageArchive].
  ///
  /// When [detach] is true (production), starts the swapper detached waiting on
  /// [waitForPid] (defaults to [pid]) so the caller can exit cleanly and let
  /// the swapper replace the files and relaunch Scrunchee. When [detach] is
  /// false (tests), runs the swapper synchronously and checks its exit code.
  static Future<void> applyStagedUpdate({
    required Directory installDir,
    required Directory stagingRoot,
    required Directory bundleRoot,
    int? waitForPid,
    bool relaunch = true,
    bool detach = true,
  }) async {
    final args = <String>[
      '-c',
      swapScript,
      'scrunchee-updater',
      '${waitForPid ?? (detach ? pid : 0)}',
      installDir.path,
      stagingRoot.path,
      bundleRoot.path,
      relaunch ? '1' : '0',
    ];
    if (detach) {
      await Process.start('/bin/sh', args, mode: ProcessStartMode.detached);
      return;
    }
    final res = await Process.run('/bin/sh', args);
    if (res.exitCode != 0) {
      throw ProcessException('/bin/sh', args, '${res.stderr}', res.exitCode);
    }
  }

  /// Cleans up old downloaded `.tar.gz` update archives and any leftover
  /// `.scrunchee-update-*` staging directories. Never throws.
  static Future<void> cleanupLeftovers({Directory? updatesDir, Directory? installDir}) async {
    await deleteDownloadedArchives(directory: updatesDir);
    try {
      final dir = installDir ?? defaultInstallDirectory();
      if (!await dir.exists()) return;
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! Directory) continue;
        final name = entity.uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull ?? '';
        if (name.startsWith(stagingPrefix)) await _deleteDirQuietly(entity);
      }
    } catch (e) {
      appLogger.w('Linux update: staging cleanup failed', error: e);
    }
  }

  /// Stages a downloaded `.AppImage` beside [targetAppImage] (same filesystem
  /// so `mv -f` is atomic) and marks it executable.
  static Future<({File targetFile, File stagedFile})> stageAppImage(
    String downloadedPath, {
    File? targetAppImage,
  }) async {
    final targetPath = targetAppImage?.path ?? appImagePath;
    if (targetPath == null || targetPath.isEmpty) {
      throw const UpdateInstallerRejected('not_appimage');
    }
    final target = File(targetPath);
    if (!await canSelfUpdate(installDir: target.parent)) {
      throw const UpdateInstallerRejected('not_writable');
    }
    final baseName = target.uri.pathSegments.where((s) => s.isNotEmpty).last;
    final staged = File('${target.parent.path}/.$baseName.new.$pid-${DateTime.now().microsecondsSinceEpoch}');
    try {
      await File(downloadedPath).copy(staged.path);
      final chmodRes = await Process.run('chmod', ['0755', staged.path]);
      if (chmodRes.exitCode != 0) {
        throw const UpdateInstallerRejected('bad_archive');
      }
      return (targetFile: target, stagedFile: staged);
    } catch (_) {
      await _deleteQuietly(staged);
      rethrow;
    }
  }

  /// POSIX `/bin/sh` script that waits for the running AppImage to exit (so
  /// FUSE releases the file), atomically replaces `$TARGET_FILE` with
  /// `$STAGED_FILE`, clears AppImage/loader env vars, and relaunches it.
  @visibleForTesting
  static const String appImageSwapScript = r'''
set -eu
WAIT_PID="$1"
TARGET_FILE="$2"
STAGED_FILE="$3"
RELAUNCH="$4"

if [ -n "$WAIT_PID" ] && [ "$WAIT_PID" != "0" ]; then
  i=0
  while kill -0 "$WAIT_PID" 2>/dev/null && [ "$i" -lt 150 ]; do
    sleep 0.1
    i=$((i + 1))
  done
fi

chmod 0755 "$STAGED_FILE" 2>/dev/null || true
mv -f "$STAGED_FILE" "$TARGET_FILE"

if [ "$RELAUNCH" = "1" ]; then
  unset APPIMAGE APPDIR ARGV0 OWD LD_LIBRARY_PATH GDK_PIXBUF_MODULE_FILE GIO_MODULE_DIR GTK_IM_MODULE_FILE GTK_PATH GSETTINGS_SCHEMA_DIR
  exec "$TARGET_FILE" >/dev/null 2>&1
fi
''';

  /// Applies a staged AppImage created by [stageAppImage].
  static Future<void> applyStagedAppImage({
    required File targetFile,
    required File stagedFile,
    int? waitForPid,
    bool relaunch = true,
    bool detach = true,
  }) async {
    final args = <String>[
      '-c',
      appImageSwapScript,
      'scrunchee-appimage-updater',
      '${waitForPid ?? (detach ? pid : 0)}',
      targetFile.path,
      stagedFile.path,
      relaunch ? '1' : '0',
    ];
    if (detach) {
      await Process.start('/bin/sh', args, mode: ProcessStartMode.detached);
      return;
    }
    final res = await Process.run('/bin/sh', args);
    if (res.exitCode != 0) {
      throw ProcessException('/bin/sh', args, '${res.stderr}', res.exitCode);
    }
  }

  /// Deletes old `scrunchee-linux-*.tar.gz` and `*.AppImage` files in the temp `updates/` folder.
  static Future<void> deleteDownloadedArchives({Directory? directory}) async {
    try {
      final dir = directory ?? Directory('${(await getTemporaryDirectory()).path}/$updatesFolder');
      if (!await dir.exists()) return;
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last.toLowerCase();
        if (name.contains('linux') && (name.endsWith('.tar.gz') || name.endsWith('.appimage'))) {
          await _deleteQuietly(entity);
        }
      }
    } catch (e) {
      appLogger.w('Linux update: old archive cleanup failed', error: e);
    }
  }

  static String _urlOf(Map<String, dynamic> asset) =>
      (asset['proxyDownloadUrl'] as String?) ?? asset['downloadUrl'] as String? ?? '';

  static Future<List<int>> _get(
    HttpClient client,
    String url,
    Map<String, String> headers, {
    required int maxBytes,
  }) async {
    final request = await client.getUrl(Uri.parse(url));
    headers.forEach(request.headers.set);
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw HttpException('checksum download answered ${response.statusCode}');
    }
    final bytes = <int>[];
    await for (final chunk in response) {
      bytes.addAll(chunk);
      if (bytes.length > maxBytes) throw const UpdateInstallerRejected('bad_checksum_file');
    }
    return bytes;
  }

  static Future<void> _deleteQuietly(File file) async {
    try {
      await file.delete();
    } catch (_) {}
  }

  static Future<void> _deleteDirQuietly(Directory dir) async {
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }
}

class _DigestSink implements Sink<crypto.Digest> {
  crypto.Digest? _value;

  crypto.Digest get value => _value!;

  @override
  void add(crypto.Digest data) => _value = data;

  @override
  void close() {}
}
