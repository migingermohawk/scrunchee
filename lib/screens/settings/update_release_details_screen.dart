import 'dart:io';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../focus/focusable_button.dart';
import '../../i18n/strings.g.dart';
import '../../services/apk_update_installer_service.dart';
import '../../services/linux_update_installer_service.dart';
import '../../services/update_service.dart';
import '../../services/windows_installer_update_service.dart';
import '../../theme/mono_tokens.dart';
import '../../utils/app_logger.dart';
import '../../utils/formatters.dart';
import '../../utils/snackbar_helper.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/release_notes_text.dart';
import '../../widgets/settings_page.dart';
import '../../focus/input_mode_tracker.dart';

/// Full release details for an available update — reached from the
/// "View Release Notes" action on the small update-available dialog.
///
/// Unifies Install/Skip/View Release Page in one place regardless of how the
/// check was triggered (manual tap vs. auto-check on startup), fixing the
/// previous inconsistency where "Skip this version" only existed on the
/// startup dialog. TV-navigable via [FocusableButton], same as the rest of
/// this app's settings screens.
class UpdateReleaseDetailsScreen extends StatefulWidget {
  final Map<String, dynamic> updateInfo;

  const UpdateReleaseDetailsScreen({super.key, required this.updateInfo});

  /// Lets a test on Linux see the page as Windows shows it.
  @visibleForTesting
  static bool debugActAsWindows = false;

  @override
  State<UpdateReleaseDetailsScreen> createState() => _UpdateReleaseDetailsScreenState();
}

class _UpdateReleaseDetailsScreenState extends State<UpdateReleaseDetailsScreen> {
  bool _installing = false;
  double _downloadProgress = 0;

  List<dynamic> get _assets => widget.updateInfo['assets'] as List<dynamic>? ?? const [];

  Map<String, dynamic>? get _apkAsset => ApkUpdateInstallerService.findApkAsset(_assets);

  Map<String, dynamic>? get _windowsAsset => ApkUpdateInstallerService.findWindowsInstallerAsset(_assets);

  Map<String, dynamic>? get _linuxUpdateAsset => LinuxUpdateInstallerService.findUpdateAsset(_assets);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t2 = tokens(context);
    final info = widget.updateInfo;
    final latestVersion = info['latestVersion'] as String;
    final currentVersion = info['currentVersion'] as String;
    final releaseName = info['releaseName'] as String;
    final releaseNotes = info['releaseNotes'] as String;
    final publishedAt = info['publishedAt'] as String?;
    final canInstallHere = Platform.isAndroid && _apkAsset != null;
    final isWindows = Platform.isWindows || UpdateReleaseDetailsScreen.debugActAsWindows;
    final canDownloadWindowsInstaller = isWindows && _windowsAsset != null;
    final canInstallLinux = Platform.isLinux && !isWindows && _linuxUpdateAsset != null;

    return SettingsPage(
      title: Text(t.update.releaseDetailsTitle),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: .start,
            children: [
              Text(releaseName, style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(
                t.update.currentVersion(version: currentVersion),
                style: theme.textTheme.bodyMedium?.copyWith(color: t2.textMuted),
              ),
              if (publishedAt != null && publishedAt.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  t.update.releasedOn(date: formatFullDate(publishedAt)),
                  style: theme.textTheme.bodyMedium?.copyWith(color: t2.textMuted),
                ),
              ],
              const SizedBox(height: 24),
              if (releaseNotes.isNotEmpty) ReleaseNotesText(releaseNotes),
              const SizedBox(height: 32),
              if (_installing)
                _buildDownloadProgress(theme)
              else
                _buildActions(context, latestVersion, canInstallHere, canDownloadWindowsInstaller, canInstallLinux),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDownloadProgress(ThemeData theme) {
    return Column(
      crossAxisAlignment: .stretch,
      children: [
        Text(t.update.downloading, style: theme.textTheme.bodyMedium),
        const SizedBox(height: 8),
        LinearProgressIndicator(value: _downloadProgress > 0 ? _downloadProgress : null),
      ],
    );
  }

  Widget _buildActions(
    BuildContext context,
    String latestVersion,
    bool canInstallHere,
    bool canDownloadWindowsInstaller,
    bool canInstallLinux,
  ) {
    // The first button takes focus when the page opens. Flutter scrolls a focused
    // widget into view, which on a phone or with a mouse left the page opened at
    // the very bottom, with the release name and the start of the notes above the
    // visible area. Scroll to the button only for a D-pad or keyboard, where the
    // focused button has to be visible.
    final scrollToFocus = InputModeTracker.isKeyboardMode(context);
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        if (canInstallHere)
          FocusableButton(
            autofocus: true,
            autoScroll: scrollToFocus,
            useBackgroundFocus: true,
            onPressed: () => _handleInstall(context),
            child: FilledButton.icon(
              onPressed: () => _handleInstall(context),
              icon: const AppIcon(Symbols.system_update_rounded, fill: 1),
              label: Text(t.update.install),
            ),
          ),
        if (canDownloadWindowsInstaller)
          FocusableButton(
            autofocus: true,
            autoScroll: scrollToFocus,
            useBackgroundFocus: true,
            onPressed: _handleInstallWindows,
            child: FilledButton.icon(
              onPressed: _handleInstallWindows,
              icon: const AppIcon(Symbols.system_update_rounded, fill: 1),
              label: Text(t.update.install),
            ),
          ),
        if (canInstallLinux)
          FocusableButton(
            autofocus: true,
            autoScroll: scrollToFocus,
            useBackgroundFocus: true,
            onPressed: _handleInstallLinux,
            child: FilledButton.icon(
              onPressed: _handleInstallLinux,
              icon: const AppIcon(Symbols.system_update_rounded, fill: 1),
              label: Text(t.update.install),
            ),
          ),
        FocusableButton(
          useBackgroundFocus: true,
          onPressed: () => _handleSkip(latestVersion),
          child: OutlinedButton.icon(
            onPressed: () => _handleSkip(latestVersion),
            icon: const AppIcon(Symbols.visibility_off_rounded, fill: 1),
            label: Text(t.update.skipVersion),
          ),
        ),
        FocusableButton(
          useBackgroundFocus: true,
          onPressed: _handleViewReleasePage,
          child: OutlinedButton.icon(
            onPressed: _handleViewReleasePage,
            icon: const AppIcon(Symbols.open_in_new_rounded, fill: 1),
            label: Text(t.update.viewReleasePage),
          ),
        ),
      ],
    );
  }

  Future<void> _handleSkip(String latestVersion) async {
    await UpdateService.skipVersion(latestVersion);
    if (mounted) Navigator.pop(context);
  }

  /// CON-01, SEC-05: downloads the installer inside the app (through
  /// Scrunchee Sync when the server has it, as Android does), checks it
  /// against the release's `.sha256`, then opens it. The installer closes
  /// Scrunchee before replacing it.
  Future<void> _handleInstallWindows() async {
    final installer = _windowsAsset;
    if (installer == null) return;
    setState(() {
      _installing = true;
      _downloadProgress = 0;
    });
    try {
      final checksum = WindowsInstallerUpdateService.findChecksumAsset(_assets, installer['name'] as String? ?? '');
      final path = await WindowsInstallerUpdateService.downloadVerified(
        installer,
        checksum,
        headers: await UpdateService.assetDownloadHeaders(),
        onProgress: (progress) {
          if (mounted) setState(() => _downloadProgress = progress);
        },
      );
      await WindowsInstallerUpdateService.launch(path);
      if (mounted) showAppSnackBar(context, t.update.installerOpened);
    } on UpdateInstallerRejected catch (e) {
      appLogger.e('Windows update refused: ${e.reason}');
      if (mounted) {
        showErrorSnackBar(context, e.reason == 'no_checksum' ? t.update.installerNoChecksum : t.update.installRejected);
      }
    } catch (e, st) {
      appLogger.e('Windows update failed', error: e, stackTrace: st);
      if (mounted) showErrorSnackBar(context, t.update.installFailed);
    } finally {
      if (mounted) setState(() => _installing = false);
    }
  }

  /// BACKLOG-AB32: downloads the Linux `.AppImage` (when running as an
  /// AppImage) or portable `.tar.gz` inside the app (through Scrunchee Sync
  /// when the server has it), checks its `.sha256`, stages the update in the
  /// user's writable folder, spawns the atomic swap-and-relaunch script, and
  /// exits so the new version starts.
  Future<void> _handleInstallLinux() async {
    final asset = _linuxUpdateAsset;
    if (asset == null) return;
    if (!await LinuxUpdateInstallerService.canSelfUpdate()) {
      if (mounted) showErrorSnackBar(context, t.update.linuxNotWritable);
      return;
    }
    if (!mounted) return;
    setState(() {
      _installing = true;
      _downloadProgress = 0;
    });
    try {
      final checksum = WindowsInstallerUpdateService.findChecksumAsset(_assets, asset['name'] as String? ?? '');
      final downloadedPath = await LinuxUpdateInstallerService.downloadVerified(
        asset,
        checksum,
        headers: await UpdateService.assetDownloadHeaders(),
        onProgress: (progress) {
          if (mounted) setState(() => _downloadProgress = progress);
        },
      );
      if (LinuxUpdateInstallerService.isAppImage) {
        final staged = await LinuxUpdateInstallerService.stageAppImage(downloadedPath);
        await LinuxUpdateInstallerService.applyStagedAppImage(
          targetFile: staged.targetFile,
          stagedFile: staged.stagedFile,
        );
      } else {
        final staged = await LinuxUpdateInstallerService.stageArchive(downloadedPath);
        await LinuxUpdateInstallerService.applyStagedUpdate(
          installDir: staged.installDir,
          stagingRoot: staged.stagingRoot,
          bundleRoot: staged.bundleRoot,
        );
      }
      if (mounted) showAppSnackBar(context, t.update.linuxRestarting);
      await Future<void>.delayed(const Duration(milliseconds: 250));
      exit(0);
    } on UpdateInstallerRejected catch (e) {
      appLogger.e('Linux update refused: ${e.reason}');
      if (mounted) {
        final msg = switch (e.reason) {
          'no_checksum' => t.update.installerNoChecksum,
          'not_writable' => t.update.linuxNotWritable,
          _ => t.update.installRejected,
        };
        showErrorSnackBar(context, msg);
      }
    } catch (e, st) {
      appLogger.e('Linux update failed', error: e, stackTrace: st);
      if (mounted) showErrorSnackBar(context, t.update.installFailed);
    } finally {
      if (mounted) setState(() => _installing = false);
    }
  }

  Future<void> _handleViewReleasePage() async {
    final url = Uri.parse(widget.updateInfo['releaseUrl'] as String);
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _handleInstall(BuildContext context) async {
    final asset = _apkAsset;
    if (asset == null) return;

    final canInstall = await ApkUpdateInstallerService.canRequestInstall();
    if (!mounted) return;
    if (!canInstall) {
      await _promptInstallPermission(context);
      return;
    }

    setState(() {
      _installing = true;
      _downloadProgress = 0;
    });

    try {
      final headers = await UpdateService.assetDownloadHeaders();
      await ApkUpdateInstallerService.downloadAndInstall(
        asset,
        headers: headers,
        onProgress: (progress) {
          if (mounted) setState(() => _downloadProgress = progress);
        },
      );
    } on UpdateApkRejected catch (e) {
      // SEC-01: not this app, not its key, or not the release's file.
      appLogger.e('Update install refused: ${e.reason}');
      if (mounted) showErrorSnackBar(context, t.update.installRejected);
    } catch (e, st) {
      // Was previously swallowed with no logging at all, making a real
      // on-device failure impossible to diagnose from a bug report.
      appLogger.e('Update install failed', error: e, stackTrace: st);
      if (mounted) showErrorSnackBar(context, t.update.installFailed);
    } finally {
      if (mounted) setState(() => _installing = false);
    }
  }

  Future<void> _promptInstallPermission(BuildContext context) async {
    showAppSnackBar(context, t.update.installPermissionNeeded);
    await ApkUpdateInstallerService.openInstallPermissionSettings();
  }
}
