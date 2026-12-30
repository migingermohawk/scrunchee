import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path_provider/path_provider.dart';

import '../utils/app_logger.dart';

/// Beta and Prerelease updates on Windows (CON-01, SEC-05): the app downloads
/// the installer itself, through Scrunchee Sync when the server has it (as
/// Android does), checks it against the `.sha256` file published beside it
/// (`scripts/test_build.py`), and only then opens it. The installer closes
/// the running app itself (Inno Setup's default) before replacing it.
///
/// Stable updates on Windows go through WinSparkle, which checks its own
/// signature, so they don't come here.
class WindowsInstallerUpdateService {
  WindowsInstallerUpdateService._();

  /// The cache subfolder installers are downloaded to, as for APKs.
  static const updatesFolder = 'updates';

  /// The checksum file is one line; anything bigger isn't one.
  static const int _maxChecksumBytes = 4096;

  /// The `.sha256` asset published beside [installerName], or null.
  static Map<String, dynamic>? findChecksumAsset(List<dynamic> assets, String installerName) {
    final wanted = '${installerName.toLowerCase()}.sha256';
    for (final asset in assets) {
      if (asset is! Map) continue;
      if ((asset['name'] as String? ?? '').toLowerCase() == wanted) return Map<String, dynamic>.from(asset);
    }
    return null;
  }

  /// The SHA-256 in a checksum file (`<hex>  <name>`, as `sha256sum` writes
  /// it, or just `<hex>`), lower case, or null when it isn't one or names
  /// another file.
  @visibleForTesting
  static String? parseChecksum(String text, String installerName) {
    final line = const LineSplitter().convert(text.trim()).firstOrNull?.trim() ?? '';
    final parts = line.split(RegExp(r'\s+'));
    final hex = parts.first.toLowerCase();
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(hex)) return null;
    if (parts.length > 1) {
      final named = parts.sublist(1).join(' ').replaceFirst(RegExp(r'^\*'), '');
      if (named.toLowerCase() != installerName.toLowerCase()) return null;
    }
    return hex;
  }

  /// Whether [name] is a plain installer file name: letters, digits, `.`,
  /// `_`, `+` and `-`, ending in `.exe`, so it can't point outside the folder.
  @visibleForTesting
  static bool isSafeInstallerName(String name) =>
      name.length <= 200 && !name.contains('..') && RegExp(r'^[A-Za-z0-9][A-Za-z0-9._+-]*\.exe$').hasMatch(name);

  /// Downloads [installer] and checks it against [checksum] (both release
  /// assets, as `UpdateService` extracts them) and the release's size.
  /// Returns the checked file's path; throws [UpdateInstallerRejected] when
  /// the release has no checksum or the file doesn't match (the file is
  /// deleted), and other errors when the download fails.
  static Future<String> downloadVerified(
    Map<String, dynamic> installer,
    Map<String, dynamic>? checksum, {
    Map<String, String> headers = const {},
    void Function(double progress)? onProgress,
    Directory? directory,
  }) async {
    final name = installer['name'] as String? ?? '';
    if (!isSafeInstallerName(name)) throw const UpdateInstallerRejected('bad_name');
    if (checksum == null) throw const UpdateInstallerRejected('no_checksum');

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final checksumBytes = await _get(client, _urlOf(checksum), headers, maxBytes: _maxChecksumBytes);
      final expected = parseChecksum(utf8.decode(checksumBytes, allowMalformed: true), name);
      if (expected == null) throw const UpdateInstallerRejected('bad_checksum_file');

      final dir = directory ?? Directory('${(await getTemporaryDirectory()).path}/$updatesFolder');
      await dir.create(recursive: true);
      await deleteDownloadedInstallers(directory: dir);
      final file = File('${dir.path}/$name');
      final expectedSize = installer['size'] is int ? installer['size'] as int : 0;

      appLogger.i('Windows update: downloading $name');
      final request = await client.getUrl(Uri.parse(_urlOf(installer)));
      headers.forEach(request.headers.set);
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw HttpException('installer download answered ${response.statusCode}');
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
        appLogger.e('Windows update: refused $name, $problem');
        await _deleteQuietly(file);
        throw UpdateInstallerRejected(problem);
      }
      appLogger.i('Windows update: $name matches its checksum');
      return file.path;
    } finally {
      client.close(force: true);
    }
  }

  /// Opens the checked installer. It runs on its own and closes Scrunchee
  /// before replacing it.
  static Future<void> launch(String path) async {
    await Process.start(path, const [], mode: ProcessStartMode.detached);
  }

  /// Deletes installers an earlier download left in the updates folder (only
  /// top-level `.exe` files named like this app's, with "windows"). Never throws.
  static Future<void> deleteDownloadedInstallers({Directory? directory}) async {
    try {
      final dir = directory ?? Directory('${(await getTemporaryDirectory()).path}/$updatesFolder');
      if (!await dir.exists()) return;
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last.toLowerCase();
        if (name.endsWith('.exe') && name.contains('windows')) await _deleteQuietly(entity);
      }
    } catch (e) {
      appLogger.w('Windows update: old installer cleanup failed', error: e);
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
    } catch (_) {
      // Left for the next cleanup.
    }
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

/// The Windows installer wasn't opened: the release has no checksum, or the
/// download isn't the file it describes (CON-01, SEC-05).
class UpdateInstallerRejected implements Exception {
  const UpdateInstallerRejected(this.reason);

  /// For the log: `no_checksum`, `bad_checksum_file`, `checksum_mismatch`,
  /// `bad_name`, a size mismatch.
  final String reason;

  @override
  String toString() => 'UpdateInstallerRejected($reason)';
}
