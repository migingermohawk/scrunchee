import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../mixins/mounted_set_state_mixin.dart';
import '../../providers/companion_remote_provider.dart';
import '../../services/companion_remote/companion_remote_host_controller.dart';
import '../../services/companion_remote/companion_remote_visibility.dart';
import '../../services/settings_service.dart';
import '../../utils/dialogs.dart';
import '../../focus/focusable_button.dart';
import '../../focus/key_event_utils.dart';
import '../app_popup.dart';
import 'pairing_code_dialog.dart';

class RemoteSessionDialog extends StatefulWidget {
  const RemoteSessionDialog({super.key});

  @override
  State<RemoteSessionDialog> createState() => _RemoteSessionDialogState();

  static Future<void> show(BuildContext context) {
    return showAppPopup<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const RemoteSessionDialog(),
    );
  }
}

class _RemoteSessionDialogState extends State<RemoteSessionDialog> with MountedSetStateMixin {
  bool _isStarting = false;
  String? _errorMessage;
  final _closeFocusNode = FocusNode(debugLabel: 'RemoteSessionDialog.close');
  final _toggleFocusNode = FocusNode(debugLabel: 'RemoteSessionDialog.toggle');
  final _minimizeFocusNode = FocusNode(debugLabel: 'RemoteSessionDialog.minimize');
  final _pairFocusNode = FocusNode(debugLabel: 'RemoteSessionDialog.pair');
  final _errorCloseFocusNode = FocusNode(debugLabel: 'RemoteSessionDialog.errorClose');
  final _errorRetryFocusNode = FocusNode(debugLabel: 'RemoteSessionDialog.errorRetry');

  @override
  void dispose() {
    _closeFocusNode.dispose();
    _toggleFocusNode.dispose();
    _minimizeFocusNode.dispose();
    _pairFocusNode.dispose();
    _errorCloseFocusNode.dispose();
    _errorRetryFocusNode.dispose();
    super.dispose();
  }

  Future<void> _startServer() async {
    setState(() {
      _isStarting = true;
      _errorMessage = null;
    });

    try {
      final settings = await SettingsService.getInstance();
      await settings.write(CompanionRemoteHost.activePref, true);
      if (!mounted) return;
      final started = await startCompanionRemoteHost(context);
      if (!mounted) return;
      final provider = context.read<CompanionRemoteProvider>();
      setState(() {
        _isStarting = false;
        _errorMessage = started ? null : provider.session?.errorMessage ?? t.companionRemote.pairing.cryptoInitFailed;
      });
    } catch (e) {
      setStateIfMounted(() {
        _isStarting = false;
        _errorMessage = e.toString();
      });
    }
  }

  Future<void> _stopServer() async {
    final settings = await SettingsService.getInstance();
    await settings.write(CompanionRemoteHost.activePref, false);
    if (!mounted) return;
    await context.read<CompanionRemoteProvider>().stopHostServer();
  }

  Future<void> _toggleServer() async {
    final provider = context.read<CompanionRemoteProvider>();
    if (provider.isHostServerRunning) {
      await _stopServer();
    } else {
      await _startServer();
    }
  }

  void _close() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      onKeyEvent: (node, event) => handleBackKeyNavigation(context, event),
      child: Consumer<CompanionRemoteProvider>(
        builder: (context, provider, child) {
          if (_isStarting) {
            return Material(
              type: MaterialType.transparency,
              child: Padding(
                padding: const EdgeInsets.all(32.0),
                child: Column(
                  mainAxisSize: .min,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    Text(t.companionRemote.session.startingServer, style: Theme.of(context).textTheme.titleMedium),
                  ],
                ),
              ),
            );
          }

          if (_errorMessage != null) {
            return AppPopupContent(
              title: Text(t.common.error),
              content: Column(
                mainAxisSize: .min,
                crossAxisAlignment: .start,
                children: [
                  Text(t.companionRemote.session.failedToCreate),
                  const SizedBox(height: 8),
                  Text(_errorMessage!, style: const TextStyle(fontFamily: 'monospace')),
                ],
              ),
              actions: [
                FocusableButton(
                  autofocus: true,
                  focusNode: _errorCloseFocusNode,
                  onPressed: _close,
                  onBack: _close,
                  onNavigateRight: () => _errorRetryFocusNode.requestFocus(),
                  useBackgroundFocus: true,
                  child: TextButton(onPressed: _close, child: Text(t.common.close)),
                ),
                FocusableButton(
                  focusNode: _errorRetryFocusNode,
                  onPressed: _startServer,
                  onBack: _close,
                  onNavigateLeft: () => _errorCloseFocusNode.requestFocus(),
                  useBackgroundFocus: true,
                  child: TextButton(onPressed: _startServer, child: Text(t.common.retry)),
                ),
              ],
            );
          }

          return Material(
            type: MaterialType.transparency,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: .min,
                  crossAxisAlignment: .stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.phone_android, size: 32),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: .start,
                            children: [
                              Text(t.companionRemote.title, style: Theme.of(context).textTheme.headlineSmall),
                              // UI-24: whether it is receiving is said once, in the card below.
                              if (provider.connectedDevice case final device?) ...[
                                const SizedBox(height: 4),
                                Text(
                                  t.companionRemote.connectedTo(name: device.name),
                                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.green),
                                ),
                              ],
                            ],
                          ),
                        ),
                        FocusableButton(
                          focusNode: _closeFocusNode,
                          onPressed: _close,
                          onBack: _close,
                          onNavigateDown: () => _toggleFocusNode.requestFocus(),
                          useBackgroundFocus: true,
                          child: IconButton(icon: const Icon(Icons.close), onPressed: _close),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    _buildServerStatus(context, provider),

                    if (provider.connectedDevice != null) ...[
                      const SizedBox(height: 16),
                      _buildConnectedDevice(context, provider),
                    ],

                    const SizedBox(height: 24),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        // Feature 77: show a code for a phone to pair with.
                        FocusableButton(
                          focusNode: _pairFocusNode,
                          onPressed: () => PairingCodeDialog.show(context),
                          onBack: _close,
                          onNavigateUp: () => _closeFocusNode.requestFocus(),
                          onNavigateRight: () => _toggleFocusNode.requestFocus(),
                          useBackgroundFocus: true,
                          child: TextButton.icon(
                            onPressed: () => PairingCodeDialog.show(context),
                            icon: const Icon(Icons.pin),
                            label: Text(t.companionRemote.pairCode.title),
                          ),
                        ),
                        FocusableButton(
                          autofocus: true,
                          focusNode: _toggleFocusNode,
                          onPressed: _toggleServer,
                          onBack: _close,
                          onNavigateUp: () => _closeFocusNode.requestFocus(),
                          onNavigateLeft: () => _pairFocusNode.requestFocus(),
                          onNavigateRight: () => _minimizeFocusNode.requestFocus(),
                          useBackgroundFocus: true,
                          // UI-24: starting is what you came here for, so it is the filled
                          // button; once receiving, Close is.
                          child: provider.isHostServerRunning
                              ? TextButton.icon(
                                  onPressed: _toggleServer,
                                  icon: const Icon(Icons.stop),
                                  label: Text(t.companionRemote.session.stopServer),
                                )
                              : FilledButton.icon(
                                  onPressed: _toggleServer,
                                  icon: const Icon(Icons.play_arrow),
                                  label: Text(t.companionRemote.session.startServer),
                                ),
                        ),
                        FocusableButton(
                          focusNode: _minimizeFocusNode,
                          onPressed: _close,
                          onBack: _close,
                          onNavigateUp: () => _closeFocusNode.requestFocus(),
                          onNavigateLeft: () => _toggleFocusNode.requestFocus(),
                          useBackgroundFocus: true,
                          child: provider.isHostServerRunning
                              ? FilledButton(onPressed: _close, child: Text(t.common.close))
                              : TextButton(onPressed: _close, child: Text(t.common.close)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildServerStatus(BuildContext context, CompanionRemoteProvider provider) {
    final isRunning = provider.isHostServerRunning;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(shape: BoxShape.circle, color: isRunning ? Colors.green : Colors.grey),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: .start,
                children: [
                  Text(
                    isRunning ? t.companionRemote.session.serverRunning : t.companionRemote.session.serverStopped,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isRunning
                        ? t.companionRemote.session.serverRunningDescription
                        : t.companionRemote.session.serverStoppedDescription,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConnectedDevice(BuildContext context, CompanionRemoteProvider provider) {
    final device = provider.connectedDevice!;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            const Icon(Icons.check_circle, color: Colors.green, size: 48),
            const SizedBox(height: 8),
            Text(t.companionRemote.session.connected, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(device.name, style: Theme.of(context).textTheme.bodyLarge),
            Text(device.platform, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            Text(
              t.companionRemote.session.usePhoneToControl,
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
