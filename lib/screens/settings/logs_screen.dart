import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/services.dart';
import 'package:logger/logger.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../focus/focusable_action_bar.dart';
import '../../focus/key_event_utils.dart';
import '../../i18n/strings.g.dart';
import '../../mixins/mounted_set_state_mixin.dart';
import '../../main.dart' show gitCommit, shownBuildNumber;
import '../../services/crash_log_service.dart';
import '../../services/device_performance.dart';
import '../../services/forgejo_issue_service.dart';
import '../../utils/app_logger.dart';
import '../../utils/formatters.dart';
import '../../utils/platform_detector.dart';
import '../../utils/snackbar_helper.dart';
import '../../widgets/app_bar_back_button.dart';
import '../../widgets/desktop_app_bar.dart';
import '../../widgets/app_popup.dart';

class LogsScreen extends StatefulWidget {
  const LogsScreen({super.key});

  @override
  State<LogsScreen> createState() => _LogsScreenState();
}

class _LogsScreenState extends State<LogsScreen> with MountedSetStateMixin {
  List<LogEntry> _logs = [];
  String _deviceInfo = '';
  List<File> _crashRecords = [];
  final ScrollController _scrollController = ScrollController();
  // Reported 2026-09-09 (Android TV): "I can't actually click up to go to
  // the back button or any of the icons" - this screen hand-rolls its own
  // Focus+Scaffold instead of SettingsPage/FocusedScrollScaffold (needed a
  // custom sliver body), so it never got that shared scaffold's initial-
  // focus/back-button wiring. Fixed directly: the back button autofocuses
  // (the natural top-left D-pad starting point) and is wired to/from the
  // action row so LEFT/RIGHT moves between them instead of each being an
  // island only reachable by touch/mouse.
  final _backButtonFocusNode = FocusNode(debugLabel: 'LogsScreen back button');
  final _actionBarKey = GlobalKey<FocusableActionBarState>();

  @override
  void initState() {
    super.initState();
    _logs = MemoryLogOutput.getLogs();
    _loadDeviceInfo();
    _loadCrashRecords();
  }

  Future<void> _loadCrashRecords() async {
    final records = await CrashLogService.instance.listRecords();
    setStateIfMounted(() => _crashRecords = records);
  }

  Future<void> _loadDeviceInfo() async {
    final packageInfo = await PackageInfo.fromPlatform();
    final deviceInfo = DeviceInfoPlugin();
    final buffer = StringBuffer();
    final commitSuffix = gitCommit.isNotEmpty ? ' ${gitCommit.substring(0, 7)}' : '';
    buffer.writeln(
      '${t.app.title} v${packageInfo.version} (${shownBuildNumber(packageInfo.buildNumber)})$commitSuffix',
    );

    if (Platform.isAndroid) {
      final info = await deviceInfo.androidInfo;
      buffer.writeln('Android ${info.version.release} (API ${info.version.sdkInt})');
      buffer.writeln('${info.manufacturer} ${info.model}');
      if (TvDetectionService.isTVSync()) {
        final reasons = TvDetectionService.tvDetectionReasonsSync();
        final suffix = reasons.isEmpty ? '' : ' (${reasons.join(', ')})';
        buffer.writeln('TV mode: yes$suffix');
      }
      // Renderer + effects tier turn "did the reduced tier engage on this
      // device" into something answerable from any uploaded log (#1349).
      String renderer;
      try {
        renderer = await const MethodChannel('com.scrunchee/theme').invokeMethod<String>('getRenderer') ?? 'unknown';
      } catch (_) {
        renderer = 'unknown';
      }
      buffer.writeln('Renderer: $renderer');
    } else if (Platform.isLinux) {
      final info = await deviceInfo.linuxInfo;
      buffer.writeln('Linux ${info.versionId ?? info.id}');
    } else if (Platform.isWindows) {
      // Missing entirely before this - an uploaded/shared log carried zero
      // platform info on Windows (reported 2026-09-05, "we need to identify
      // the app platform its being sent from too").
      final info = await deviceInfo.windowsInfo;
      buffer.writeln('${info.productName} (build ${info.buildNumber}, ${info.displayVersion})');
      buffer.writeln(info.computerName);
    }

    buffer.writeln('Effects: ${DevicePerformance.describeSync()}');

    setStateIfMounted(() => _deviceInfo = buffer.toString().trimRight());
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _backButtonFocusNode.dispose();
    super.dispose();
  }

  void _loadLogs() {
    setState(() {
      _logs = MemoryLogOutput.getLogs();
    });
  }

  String _formatTime(DateTime time) {
    final hour = padNumber(time.hour, 2);
    final minute = padNumber(time.minute, 2);
    final second = padNumber(time.second, 2);
    final millisecond = padNumber(time.millisecond, 3);
    return '$hour:$minute:$second.$millisecond';
  }

  void _clearLogs() {
    setState(() {
      MemoryLogOutput.clearLogs();
      _logs = [];
    });
    showSuccessSnackBar(context, t.messages.logsCleared);
  }

  String _formatAllLogs() {
    final buffer = StringBuffer();
    if (_deviceInfo.isNotEmpty) {
      buffer.writeln(_deviceInfo);
      buffer.writeln('---');
    }
    bool isFirst = true;
    for (final log in _logs.reversed) {
      if (!isFirst) {
        buffer.write('\n');
      }
      isFirst = false;

      buffer.write('[${_formatTime(log.timestamp)}] [${log.level.name.toUpperCase()}] ${log.message}');
      if (log.error != null) {
        buffer.write('\nError: ${log.error}');
      }
      if (log.stackTrace != null) {
        buffer.write('\nStack trace:\n${log.stackTrace}');
      }
    }
    return buffer.toString();
  }

  void _copyAllLogs() {
    Clipboard.setData(ClipboardData(text: _formatAllLogs()));
    showSuccessSnackBar(context, t.messages.logsCopied);
  }

  Future<void> _shareAllLogs() async {
    try {
      // BACKLOG-E18, 2026-09-04: share_plus's native Windows share flyout
      // (DataTransferManager) is unreliable for this app - confirmed via a
      // real device it can silently show nothing at all, and the native
      // plugin never surfaces a failure back to Dart either way (it always
      // reports success), so there's no way to detect this and retry or
      // show a real error. Copying to clipboard instead is the one thing
      // that reliably works, and mirrors the already-working Copy button.
      if (Platform.isWindows) {
        Clipboard.setData(ClipboardData(text: _formatAllLogs()));
        if (!mounted) return;
        showSuccessSnackBar(context, t.messages.logsCopied);
        return;
      }
      // share_plus has no file-sharing support on Linux (text only), so
      // fall back to sharing the raw text there instead of a .txt attachment.
      if (Platform.isLinux) {
        await SharePlus.instance.share(ShareParams(text: _formatAllLogs()));
        return;
      }
      final packageInfo = await PackageInfo.fromPlatform();
      final dir = await getTemporaryDirectory();
      final file = File(
        p.join(dir.path, 'scrunchee-logs-${packageInfo.version}+${shownBuildNumber(packageInfo.buildNumber)}.txt'),
      );
      await file.writeAsString(_formatAllLogs());
      if (!mounted) return;
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)]));
    } catch (e) {
      if (!mounted) return;
      showErrorSnackBar(context, t.messages.errorLoading(error: e.toString()));
    }
  }

  Future<void> _uploadLogAsIssue() async {
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      await ForgejoIssueService.uploadLogAsIssue(
        // Platform in the title too, not just the body, so it's visible in
        // the issue list at a glance without opening each one (2026-09-05).
        title:
            'Log from Scrunchee v${packageInfo.version}+${shownBuildNumber(packageInfo.buildNumber)} (${Platform.operatingSystem})',
        body: _formatAllLogs(),
      );
      if (!mounted) return;
      showSuccessSnackBar(context, t.messages.logUploaded);
    } on ForgejoNotConfiguredException {
      if (!mounted) return;
      showErrorSnackBar(context, t.messages.forgejoNotConfigured);
    } catch (e) {
      if (!mounted) return;
      showErrorSnackBar(context, t.messages.errorLoading(error: e.toString()));
    }
  }

  String _crashRecordTimestamp(File file) {
    final epochMs = int.tryParse(p.basenameWithoutExtension(file.path).replaceFirst('crash_', ''));
    if (epochMs == null) return file.path;
    final time = DateTime.fromMillisecondsSinceEpoch(epochMs);
    return DateFormat.yMMMd(LocaleSettings.currentLocale.languageCode).add_Hms().format(time);
  }

  Future<void> _viewCrashRecord(File file) async {
    final content = await file.readAsString();
    if (!mounted) return;
    await showAppPopup<void>(
      context: context,
      builder: (dialogContext) => AppPopupContent(
        title: Text(t.logs.viewCrashReport),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: SelectableText(content, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              await _deleteCrashRecord(file);
            },
            child: Text(t.logs.deleteCrashReport),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              await _shareCrashRecord(file);
            },
            child: Text(t.logs.shareCrashReport),
          ),
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: Text(t.common.close)),
        ],
      ),
    );
  }

  Future<void> _shareCrashRecord(File file) async {
    try {
      // BACKLOG-E18 - see _shareAllLogs's comment for why Windows bypasses
      // share_plus's native flyout entirely rather than attempting it.
      if (Platform.isWindows) {
        Clipboard.setData(ClipboardData(text: await file.readAsString()));
        if (!mounted) return;
        showSuccessSnackBar(context, t.messages.logsCopied);
        return;
      }
      if (Platform.isLinux) {
        await SharePlus.instance.share(ShareParams(text: await file.readAsString()));
        return;
      }
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)]));
    } catch (e) {
      if (!mounted) return;
      showErrorSnackBar(context, t.messages.errorLoading(error: e.toString()));
    }
  }

  Future<void> _deleteCrashRecord(File file) async {
    await CrashLogService.instance.deleteRecord(file);
    if (!mounted) return;
    setState(() => _crashRecords.removeWhere((f) => f.path == file.path));
    showSuccessSnackBar(context, t.messages.crashReportDeleted);
  }

  Future<void> _clearCrashRecords() async {
    await CrashLogService.instance.clearAllRecords();
    if (!mounted) return;
    setState(() => _crashRecords = []);
    showSuccessSnackBar(context, t.messages.crashReportsCleared);
  }

  Color _getLevelColor(Level level) {
    switch (level) {
      case Level.error:
      case Level.fatal:
        return Colors.red;
      case Level.warning:
        return Colors.orange;
      case Level.info:
        return Colors.blue;
      case Level.debug:
      case Level.trace:
        return Colors.grey;
      default:
        return Colors.grey;
    }
  }

  void _scroll(double delta) {
    final pos = _scrollController.position;
    _scrollController.animateTo(
      (pos.pixels + delta).clamp(pos.minScrollExtent, pos.maxScrollExtent),
      duration: const Duration(milliseconds: 100),
      curve: Curves.easeOut,
    );
  }

  List<TextSpan> _buildLogSpans() {
    final spans = <TextSpan>[];
    if (_deviceInfo.isNotEmpty) {
      spans.add(
        TextSpan(
          text: '$_deviceInfo\n',
          style: TextStyle(color: Colors.grey.withValues(alpha: 0.6)),
        ),
      );
      spans.add(
        TextSpan(
          text: '---\n',
          style: TextStyle(color: Colors.grey.withValues(alpha: 0.3)),
        ),
      );
    }
    for (var i = 0; i < _logs.length; i++) {
      if (i > 0) spans.add(const TextSpan(text: '\n'));
      final log = _logs[i];
      final color = _getLevelColor(log.level);
      spans.add(
        TextSpan(
          text: '[${_formatTime(log.timestamp)}] ',
          style: TextStyle(color: color.withValues(alpha: 0.6)),
        ),
      );
      spans.add(
        TextSpan(
          text: '[${log.level.name.toUpperCase()}] ',
          style: TextStyle(color: color, fontWeight: .bold),
        ),
      );
      spans.add(TextSpan(text: log.message));
      if (log.error != null) {
        spans.add(
          TextSpan(
            text: '\n  Error: ${log.error}',
            style: TextStyle(color: color),
          ),
        );
      }
      if (log.stackTrace != null) {
        spans.add(
          TextSpan(
            text: '\n  ${log.stackTrace.toString().replaceAll('\n', '\n  ')}',
            style: TextStyle(color: Colors.grey.withValues(alpha: 0.7)),
          ),
        );
      }
    }
    return spans;
  }

  Widget _buildCrashReportsSliver(ThemeData theme) {
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      sliver: SliverToBoxAdapter(
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: theme.colorScheme.error.withValues(alpha: 0.4)),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${t.logs.crashReports} (${_crashRecords.length})',
                        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                    TextButton(onPressed: _clearCrashRecords, child: Text(t.logs.clearCrashReports)),
                  ],
                ),
              ),
              for (final file in _crashRecords)
                ListTile(
                  dense: true,
                  leading: Icon(Symbols.error_outline_rounded, color: theme.colorScheme.error),
                  title: Text(_crashRecordTimestamp(file)),
                  onTap: () => _viewCrashRecord(file),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Focus(
      canRequestFocus: false,
      onKeyEvent: (node, event) {
        final backResult = handleBackKeyNavigation(context, event);
        if (backResult != KeyEventResult.ignored) return backResult;
        if (event is KeyDownEvent || event is KeyRepeatEvent) {
          if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
            _scroll(80);
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
            _scroll(-80);
            return KeyEventResult.handled;
          }
        }
        return KeyEventResult.ignored;
      },
      child: PrimaryScrollController(
        controller: _scrollController,
        child: Scaffold(
          body: CustomScrollView(
            primary: true,
            slivers: [
              CustomAppBar(
                title: Text(t.screens.logs),
                pinned: true,
                leading: AppBarBackButton(
                  style: BackButtonStyle.plain,
                  autofocus: true,
                  focusNode: _backButtonFocusNode,
                  semanticLabel: MaterialLocalizations.of(context).backButtonTooltip,
                  onNavigateRight: () => _actionBarKey.currentState?.requestFocusOnFirst(),
                ),
                actions: [
                  FocusableActionBar(
                    key: _actionBarKey,
                    onNavigateLeft: () => _backButtonFocusNode.requestFocus(),
                    actions: [
                      FocusableAction(icon: Symbols.refresh_rounded, tooltip: t.common.refresh, onPressed: _loadLogs),
                      FocusableAction(
                        icon: Symbols.content_copy_rounded,
                        tooltip: t.logs.copyLogs,
                        onPressed: _logs.isNotEmpty ? _copyAllLogs : null,
                      ),
                      FocusableAction(
                        icon: Symbols.share_rounded,
                        tooltip: t.logs.shareLogs,
                        onPressed: _logs.isNotEmpty ? _shareAllLogs : null,
                      ),
                      // BACKLOG-E20/H2, 2026-09-04: always shown now that the
                      // Forgejo base URL/token default to the maintainer's
                      // own instance (no more ENABLE_DEV_CONFIG gate) —
                      // fails gracefully via ForgejoNotConfiguredException
                      // above if someone clears both settings.
                      FocusableAction(
                        icon: Symbols.cloud_upload_rounded,
                        tooltip: t.logs.uploadLog,
                        onPressed: _logs.isNotEmpty ? _uploadLogAsIssue : null,
                      ),
                      FocusableAction(
                        icon: Symbols.delete_outline_rounded,
                        tooltip: t.logs.clearLogs,
                        onPressed: _logs.isNotEmpty ? _clearLogs : null,
                      ),
                    ],
                  ),
                ],
              ),
              if (_crashRecords.isNotEmpty) _buildCrashReportsSliver(theme),
              if (_logs.isEmpty)
                SliverFillRemaining(child: Center(child: Text(t.messages.noLogsAvailable)))
              else
                SliverPadding(
                  padding: const EdgeInsets.all(12),
                  sliver: SliverToBoxAdapter(
                    child: SelectableText.rich(
                      TextSpan(
                        style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace', fontSize: 12, height: 1.5),
                        children: _buildLogSpans(),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
