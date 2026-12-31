import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../main.dart' show gitCommit, shownBuildNumber;
import '../utils/app_logger.dart';

/// Local, filesystem-based replacement for Sentry (BACKLOG-E19) — Sentry was
/// never actually wired to a real DSN in this fork, so this fills a real gap
/// rather than duplicating working coverage. Fills the same role Sentry's
/// `appRunner` zone + `beforeSend`/breadcrumbs used to: catch uncaught
/// errors, keep a short trail of recent activity leading up to one, and
/// persist a record to disk so it survives the process dying — unlike
/// `MemoryLogOutput` (`app_logger.dart`), which the Logs screen already uses
/// for live in-memory logs but loses everything on a real crash.
///
/// Known limitation, explicitly accepted (see BACKLOG-E19): this only
/// catches Dart-level uncaught exceptions. A native crash (e.g. a segfault
/// in libmpv/libass) kills the process before any Dart handler, including
/// this one, gets to run.
class CrashLogService {
  static CrashLogService? _instance;
  static CrashLogService get instance => _instance ??= CrashLogService._();
  CrashLogService._();

  /// Drop the cached singleton so the next [instance] call returns a fresh
  /// service. Test-only.
  @visibleForTesting
  static void resetForTesting() => _instance = null;

  static const int _maxBreadcrumbs = 30;
  static const int _maxRecords = 20;

  final ListQueue<String> _breadcrumbs = ListQueue<String>();
  Directory? _crashDir;
  String _deviceInfo = 'unknown device';
  bool _initialized = false;

  /// Resolves the on-disk crash-log directory and captures a device-info
  /// summary once at startup — not per-crash, since it can't change
  /// mid-session and crash handlers should do as little async/plugin work
  /// as possible. Both steps are independently best-effort: a failure in
  /// one must not block the other.
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    try {
      final supportDir = await getApplicationSupportDirectory();
      final dir = Directory(p.join(supportDir.path, 'crash_logs'));
      await dir.create(recursive: true);
      _crashDir = dir;
    } catch (e) {
      appLogger.w('CrashLogService: could not resolve crash-log directory; crash records will not persist', error: e);
    }

    try {
      _deviceInfo = await _describeDevice();
    } catch (e) {
      appLogger.w('CrashLogService: failed to gather device info', error: e);
    }
  }

  Future<String> _describeDevice() async {
    final packageInfo = await PackageInfo.fromPlatform();
    final commitSuffix = gitCommit.isNotEmpty ? ' ${gitCommit.substring(0, 7)}' : '';
    final buffer = StringBuffer(
      'Scrunchee v${packageInfo.version} (${shownBuildNumber(packageInfo.buildNumber)})$commitSuffix\n',
    );
    final deviceInfo = DeviceInfoPlugin();
    try {
      if (Platform.isAndroid) {
        final info = await deviceInfo.androidInfo;
        buffer.write(
          'Android ${info.version.release} (API ${info.version.sdkInt}) — ${info.manufacturer} ${info.model}',
        );
      } else if (Platform.isWindows) {
        final info = await deviceInfo.windowsInfo;
        buffer.write('Windows ${info.productName}');
      } else if (Platform.isLinux) {
        final info = await deviceInfo.linuxInfo;
        buffer.write('Linux ${info.versionId ?? info.id}');
      }
    } catch (_) {
      buffer.write('(device info unavailable)');
    }
    return buffer.toString();
  }

  /// Records a short trail entry (mirrors Sentry's breadcrumb concept) —
  /// kept in memory only, cheap enough to call frequently. Bundled into
  /// whatever crash record gets written next, then discarded either way.
  void recordBreadcrumb(String message, {String category = 'default', Map<String, Object?>? data}) {
    final suffix = (data == null || data.isEmpty) ? '' : ' ${jsonEncode(data)}';
    _breadcrumbs.addLast('[${DateTime.now().toIso8601String()}] [$category] $message$suffix');
    while (_breadcrumbs.length > _maxBreadcrumbs) {
      _breadcrumbs.removeFirst();
    }
  }

  /// Persists a crash record to disk — best-effort, and must never throw,
  /// since this is called directly from error handlers. Also mirrors the
  /// error into the regular in-memory log via [appLogger] so it's visible
  /// in the live Logs screen immediately, not just after a restart.
  ///
  /// [extra] carries optional structured context (e.g. the raw JSON that
  /// failed to parse) — mirrors Sentry's `withScope`/`setContexts` usage at
  /// the one call site that needed it. [at] is exposed only for tests that
  /// need distinct, controllable timestamps.
  void recordError(Object error, StackTrace? stack, {required bool fatal, Object? extra, DateTime? at}) {
    appLogger.e('${fatal ? "Fatal" : "Uncaught"} error', error: error, stackTrace: stack);

    // Still logged above (so it's visible in the live Logs view either way)
    // but not worth a persisted crash record — ported from Sentry's old
    // beforeSend drop-list, which classified these as environment noise,
    // not real app bugs.
    if (_isUnactionable(error)) return;

    final dir = _crashDir;
    if (dir == null) return;
    try {
      final now = at ?? DateTime.now();
      final fileName = 'crash_${now.toUtc().millisecondsSinceEpoch}.txt';
      final buffer = StringBuffer()
        ..writeln('Scrunchee Crash Report')
        ..writeln('Timestamp: ${now.toIso8601String()}')
        ..writeln('Fatal: $fatal')
        ..writeln(_deviceInfo)
        ..writeln();
      if (extra != null) {
        buffer
          ..writeln('Context:')
          ..writeln(_truncate(_describeExtra(extra), 2000))
          ..writeln();
      }
      if (_breadcrumbs.isNotEmpty) {
        buffer
          ..writeln('Recent activity:')
          ..writeln(_breadcrumbs.join('\n'))
          ..writeln();
      }
      buffer
        ..writeln('Error:')
        ..writeln(error.toString())
        ..writeln()
        ..writeln('Stack trace:')
        ..writeln(stack?.toString() ?? '(no stack trace)');

      File(p.join(dir.path, fileName)).writeAsStringSync(buffer.toString(), flush: true);
      _pruneOldRecords(dir);
    } catch (writeError) {
      appLogger.w('CrashLogService: failed to persist crash record', error: writeError);
    }
  }

  /// Known-benign error categories that aren't real app bugs — ported from
  /// Sentry's old `_beforeSend` drop-list (`main.dart`, pre-BACKLOG-E19).
  /// Matched on runtime type + stringified message since (unlike Sentry's
  /// structured `SentryException`) a plain caught [Object] carries no
  /// separate type/value fields to inspect directly.
  bool _isUnactionable(Object error) {
    final type = error.runtimeType.toString();
    final value = error.toString();
    final lowerValue = value.toLowerCase();

    // Windows file-lock errors from cache manager cleanup
    if (type == 'FileSystemException' && value.contains('plexImageCache') && value.contains('errno = 32')) {
      return true;
    }
    if (type == 'FileSystemException' &&
        (lowerValue.contains('cached_network_image_ce')) &&
        (lowerValue.contains('lock failed') || lowerValue.contains('writefrom failed'))) {
      return true;
    }
    // Linux without DBus/NetworkManager (this sandbox included)
    if (type == 'DBusServiceUnknownException' || value.contains('system_bus_socket')) return true;
    // Device out of disk space
    if (value.contains('SQLITE_FULL') ||
        value.contains('No space left on device') ||
        value.contains('errno = 112') ||
        value.contains('database or disk is full')) {
      return true;
    }
    // Native HTTP errors from CFNetwork (server errors, not actionable)
    if (type == 'HTTPClientError') return true;
    return false;
  }

  String _describeExtra(Object extra) {
    try {
      return jsonEncode(extra);
    } catch (_) {
      return extra.toString();
    }
  }

  String _truncate(String s, int maxLength) => s.length <= maxLength ? s : '${s.substring(0, maxLength)}… (truncated)';

  void _pruneOldRecords(Directory dir) {
    try {
      final files = dir.listSync().whereType<File>().where((f) => f.path.endsWith('.txt')).toList()
        ..sort((a, b) => b.path.compareTo(a.path));
      for (final f in files.skip(_maxRecords)) {
        f.deleteSync();
      }
    } catch (_) {
      // Best-effort pruning; a leftover extra file or two isn't worth surfacing.
    }
  }

  /// Persisted crash records, newest first.
  Future<List<File>> listRecords() async {
    final dir = _crashDir;
    if (dir == null || !await dir.exists()) return [];
    final files = (await dir.list().toList()).whereType<File>().where((f) => f.path.endsWith('.txt')).toList()
      ..sort((a, b) => b.path.compareTo(a.path));
    return files;
  }

  Future<void> deleteRecord(File file) async {
    try {
      await file.delete();
    } catch (e) {
      appLogger.w('CrashLogService: failed to delete crash record', error: e);
    }
  }

  Future<void> clearAllRecords() async {
    for (final f in await listRecords()) {
      await deleteRecord(f);
    }
  }
}
