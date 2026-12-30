import 'dart:async';

import 'package:flutter/material.dart';

import '../../connection/connection.dart';
import '../../focus/focusable_button.dart';
import '../../focus/focusable_text_field.dart';
import '../../i18n/strings.g.dart';
import '../../mixins/controller_disposer_mixin.dart';
import '../../services/jellyfin_auth_service.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/loading_indicator_box.dart';
import 'package:material_symbols_icons/symbols.dart';
import '../../widgets/app_popup.dart';

/// Result of [JellyfinPasswordDialog] — either a plain password to try
/// (`AuthenticateByName`), an already-completed Quick Connect connection, or
/// `null` (dialog cancelled). Matches `JellyfinPasswordPrompt`'s return
/// shape in `jellyfin_user_switch.dart`.
typedef JellyfinPasswordDialogResult = ({String? password, JellyfinConnection? quickConnectConnection});

/// Password entry for a password-protected Jellyfin virtual-user profile,
/// with an inline Quick Connect fallback — mirrors [PinEntryDialog]'s role
/// for Plex Home, but Jellyfin users need a real password (or Quick
/// Connect), not a 4-digit PIN, so this reuses standard text-field input
/// instead of a bespoke keypad.
class JellyfinPasswordDialog extends StatefulWidget {
  final String userName;
  final String baseUrl;
  final List<String>? baseUrls;
  final String loginUsername;
  final String deviceId;
  final JellyfinConnectionAuthService authService;
  final String? errorMessage;

  const JellyfinPasswordDialog({
    super.key,
    required this.userName,
    required this.baseUrl,
    this.baseUrls,
    required this.loginUsername,
    required this.deviceId,
    required this.authService,
    this.errorMessage,
  });

  @override
  State<JellyfinPasswordDialog> createState() => _JellyfinPasswordDialogState();
}

class _JellyfinPasswordDialogState extends State<JellyfinPasswordDialog> with ControllerDisposerMixin {
  late final _passwordController = createTextEditingController();
  final _passwordFocus = FocusNode(debugLabel: 'JellyfinPasswordField');
  final _submitFocus = FocusNode(debugLabel: 'JellyfinPasswordSubmit');
  final _quickConnectFocus = FocusNode(debugLabel: 'JellyfinPasswordQuickConnect');

  bool _checkingQuickConnect = true;
  bool _quickConnectEnabled = false;
  bool _quickConnectBusy = false;
  JellyfinQuickConnectInitiation? _qcInitiation;
  bool _qcCancelled = false;
  int _qcAttemptId = 0;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _passwordFocus.requestFocus());
    unawaited(_checkQuickConnect());
  }

  @override
  void dispose() {
    _qcCancelled = true;
    _passwordFocus.dispose();
    _submitFocus.dispose();
    _quickConnectFocus.dispose();
    super.dispose();
  }

  bool get _isCurrentRoute => mounted && ModalRoute.of(context)?.isCurrent == true;

  Future<void> _checkQuickConnect() async {
    final enabled = await widget.authService.isQuickConnectEnabled(widget.baseUrl);
    if (!mounted) return;
    setState(() {
      _quickConnectEnabled = enabled;
      _checkingQuickConnect = false;
    });
  }

  void _submitPassword() {
    if (_completed || !_isCurrentRoute) return;
    _completed = true;
    Navigator.of(
      context,
    ).pop<JellyfinPasswordDialogResult>((password: _passwordController.text, quickConnectConnection: null));
  }

  void _cancel() {
    if (_completed || !_isCurrentRoute) return;
    _completed = true;
    Navigator.of(context).pop<JellyfinPasswordDialogResult>();
  }

  Future<void> _startQuickConnect() async {
    final attemptId = ++_qcAttemptId;
    setState(() {
      _quickConnectBusy = true;
      _qcCancelled = false;
    });
    try {
      final initiation = await widget.authService.initiateQuickConnect(
        baseUrl: widget.baseUrl,
        deviceId: widget.deviceId,
      );
      if (!mounted || attemptId != _qcAttemptId) return;
      setState(() {
        _qcInitiation = initiation;
        _quickConnectBusy = false;
      });

      final connection = await widget.authService.authenticateByQuickConnect(
        baseUrl: widget.baseUrl,
        baseUrls: widget.baseUrls,
        secret: initiation.secret,
        deviceId: widget.deviceId,
        shouldCancel: () => _qcCancelled || attemptId != _qcAttemptId,
      );
      if (!mounted || attemptId != _qcAttemptId) return;
      if (connection == null) {
        setState(() => _qcInitiation = null);
        return;
      }
      if (_completed || !_isCurrentRoute) return;
      _completed = true;
      Navigator.of(context).pop<JellyfinPasswordDialogResult>((password: null, quickConnectConnection: connection));
    } catch (_) {
      if (!mounted || attemptId != _qcAttemptId) return;
      setState(() {
        _qcInitiation = null;
        _quickConnectBusy = false;
      });
    }
  }

  void _cancelQuickConnect() {
    setState(() {
      _qcCancelled = true;
      _qcInitiation = null;
      _quickConnectBusy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppPopupContent(
      title: Row(
        children: [
          AppIcon(Symbols.lock_outline_rounded, fill: 1, size: 24, color: theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(child: Text(widget.userName, overflow: .ellipsis)),
        ],
      ),
      content: _qcInitiation != null ? _buildQuickConnectPanel(theme) : _buildPasswordPanel(theme),
      actions: [
        FocusableButton(
          onPressed: _qcInitiation != null ? _cancelQuickConnect : _cancel,
          child: TextButton(
            onPressed: _qcInitiation != null ? _cancelQuickConnect : _cancel,
            child: Text(t.common.cancel),
          ),
        ),
        if (_qcInitiation == null)
          FocusableButton(
            focusNode: _submitFocus,
            onPressed: _submitPassword,
            child: FilledButton(onPressed: _submitPassword, child: Text(t.common.ok)),
          ),
      ],
    );
  }

  Widget _buildPasswordPanel(ThemeData theme) {
    return Column(
      mainAxisSize: .min,
      crossAxisAlignment: .start,
      children: [
        FocusableTextFormField(
          controller: _passwordController,
          focusNode: _passwordFocus,
          obscureText: true,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _submitPassword(),
          decoration: InputDecoration(
            labelText: t.addServer.password,
            prefixIcon: const AppIcon(Symbols.lock_rounded, fill: 1),
          ),
        ),
        if (widget.errorMessage != null) ...[
          const SizedBox(height: 8),
          Text(widget.errorMessage!, style: TextStyle(color: theme.colorScheme.error, fontSize: 12)),
        ],
        if (!_checkingQuickConnect && _quickConnectEnabled) ...[
          const SizedBox(height: 16),
          FocusableButton(
            focusNode: _quickConnectFocus,
            onPressed: _quickConnectBusy ? null : _startQuickConnect,
            child: OutlinedButton.icon(
              onPressed: _quickConnectBusy ? null : _startQuickConnect,
              icon: _quickConnectBusy
                  ? const LoadingIndicatorBox()
                  : const AppIcon(Symbols.tap_and_play_rounded, fill: 1),
              label: Text(t.auth.useQuickConnect),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildQuickConnectPanel(ThemeData theme) {
    final initiation = _qcInitiation!;
    return Column(
      mainAxisSize: .min,
      crossAxisAlignment: .center,
      children: [
        Text(t.auth.quickConnectInstructions, textAlign: .center),
        const SizedBox(height: 16),
        Text(initiation.code, style: theme.textTheme.headlineMedium?.copyWith(fontWeight: .bold, letterSpacing: 4)),
      ],
    );
  }
}

/// Shows [JellyfinPasswordDialog] and returns the entered password / Quick
/// Connect result, or `null` if cancelled.
Future<JellyfinPasswordDialogResult?> showJellyfinPasswordDialog(
  BuildContext context, {
  required String userName,
  required String baseUrl,
  List<String>? baseUrls,
  required String loginUsername,
  required String deviceId,
  required JellyfinConnectionAuthService authService,
  String? errorMessage,
}) {
  return showAppPopup<JellyfinPasswordDialogResult>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: false,
    builder: (context) => JellyfinPasswordDialog(
      userName: userName,
      baseUrl: baseUrl,
      baseUrls: baseUrls,
      loginUsername: loginUsername,
      deviceId: deviceId,
      authService: authService,
      errorMessage: errorMessage,
    ),
  );
}
