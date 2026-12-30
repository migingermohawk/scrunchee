import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../focus/focusable_button.dart';
import '../../focus/key_event_utils.dart';
import '../../i18n/strings.g.dart';
import '../../providers/companion_remote_provider.dart';
import '../app_popup.dart';

/// Shows a pairing code on this TV or desktop (Feature 77), for a phone to
/// type. Pairing stops when the dialog closes.
class PairingCodeDialog extends StatefulWidget {
  const PairingCodeDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showAppPopup<void>(context: context, barrierDismissible: false, builder: (_) => const PairingCodeDialog());
  }

  @override
  State<PairingCodeDialog> createState() => _PairingCodeDialogState();
}

class _PairingCodeDialogState extends State<PairingCodeDialog> {
  late final CompanionRemoteProvider _provider;
  final _closeFocusNode = FocusNode(debugLabel: 'PairingCodeDialog.close');
  PairingCodeSession? _session;
  StreamSubscription<void>? _sessionSub;
  Timer? _ticker;
  bool _starting = true;
  bool _startFailed = false;

  @override
  void initState() {
    super.initState();
    _provider = context.read<CompanionRemoteProvider>();
    unawaited(_start());
  }

  Future<void> _start() async {
    final session = await _provider.startPairing();
    if (!mounted) {
      if (session != null) unawaited(_provider.stopPairing());
      return;
    }
    setState(() {
      _starting = false;
      _session = session;
      _startFailed = session == null;
    });
    if (session == null) return;
    _sessionSub = session.changes.listen((_) {
      if (mounted) setState(() {});
    });
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _sessionSub?.cancel();
    _closeFocusNode.dispose();
    if (_session != null) unawaited(_provider.stopPairing());
    super.dispose();
  }

  void _close() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = _session;
    final paired = session?.paired;

    final Widget body;
    if (_starting) {
      body = const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (_startFailed || session == null) {
      body = Text(t.companionRemote.pairCode.startFailed);
    } else if (paired != null) {
      body = Column(
        mainAxisSize: .min,
        children: [
          const Icon(Icons.check_circle, color: Colors.green, size: 48),
          const SizedBox(height: 12),
          Text(t.companionRemote.pairCode.paired(name: paired.name), style: theme.textTheme.titleMedium),
        ],
      );
    } else if (!session.isOpen) {
      body = Text(t.companionRemote.pairCode.closed);
    } else {
      final seconds = session.expiresAt.difference(DateTime.now()).inSeconds.clamp(0, 999);
      final addresses = _provider.hostAddressesForDisplay;
      body = Column(
        mainAxisSize: .min,
        crossAxisAlignment: .stretch,
        children: [
          Text(t.companionRemote.pairCode.instructions(name: session.host.name), textAlign: TextAlign.center),
          const SizedBox(height: 24),
          Semantics(
            label: session.code.split('').join(' '),
            child: Text(
              '${session.code.substring(0, 3)} ${session.code.substring(3)}',
              textAlign: TextAlign.center,
              style: theme.textTheme.displayMedium?.copyWith(
                fontWeight: FontWeight.w600,
                letterSpacing: 6,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            t.companionRemote.pairCode.expiresIn(seconds: seconds),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
          if (addresses.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              t.companionRemote.pairCode.address(address: addresses.first),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      );
    }

    return Focus(
      canRequestFocus: false,
      onKeyEvent: (node, event) => handleBackKeyNavigation(context, event),
      child: AppPopupContent(
        title: Text(t.companionRemote.pairCode.title),
        content: ConstrainedBox(constraints: const BoxConstraints(minWidth: 280, maxWidth: 480), child: body),
        actions: [
          FocusableButton(
            autofocus: true,
            focusNode: _closeFocusNode,
            onPressed: _close,
            onBack: _close,
            useBackgroundFocus: true,
            child: FilledButton(onPressed: _close, child: Text(t.common.close)),
          ),
        ],
      ),
    );
  }
}
