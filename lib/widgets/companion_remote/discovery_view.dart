import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../connection/connection_registry.dart';
import '../../focus/focusable_button.dart';
import '../../focus/focusable_text_field.dart';
import '../../focus/focusable_wrapper.dart';
import '../../i18n/strings.g.dart';
import '../../mixins/controller_disposer_mixin.dart';
import '../../mixins/mounted_set_state_mixin.dart';
import '../../models/plex/plex_home.dart';
import '../../profiles/active_plex_identity.dart';
import '../../profiles/active_profile_provider.dart';
import '../../profiles/plex_home_service.dart';
import '../../profiles/profile_connection_registry.dart';
import '../../providers/companion_remote_provider.dart';
import '../../services/settings_service.dart';
import '../../utils/app_logger.dart';
import '../loading_indicator_box.dart';

/// Discovers LAN hosts and provides UI to connect to them.
class DiscoveryView extends StatefulWidget {
  /// The title being sent, when opened from "Send to…" (Feature 57).
  final String? sendingTitle;

  const DiscoveryView({super.key, this.sendingTitle});

  @override
  State<DiscoveryView> createState() => _DiscoveryViewState();
}

class _DiscoveryViewState extends State<DiscoveryView> with ControllerDisposerMixin, MountedSetStateMixin {
  late final _hostAddressController = createTextEditingController();
  late final _manualCodeController = createTextEditingController();
  late final _pairCodeController = createTextEditingController();
  final _manualCodeFocusNode = FocusNode(debugLabel: 'CompanionManualCode');
  final _pairCodeFocusNode = FocusNode(debugLabel: 'CompanionPairCode');
  final _pairButtonFocusNode = FocusNode(debugLabel: 'CompanionPairButton');
  final _manualToggleFocusNode = FocusNode(debugLabel: 'CompanionManualToggle');
  final _hostAddressFocusNode = FocusNode(debugLabel: 'CompanionHostAddress');
  final _connectFocusNode = FocusNode(debugLabel: 'CompanionConnect');
  final _formKey = GlobalKey<FormState>();
  bool _isConnecting = false;
  String? _errorMessage;
  bool _showManualEntry = false;
  bool _cryptoReady = false;
  bool _initializing = true;

  late final CompanionRemoteProvider _provider;
  StreamSubscription<List<DiscoveredHost>>? _discoverySubscription;
  List<DiscoveredHost> _hosts = [];
  bool _isSearching = true;
  Timer? _searchTimeout;

  // Feature 77: devices showing a pairing code, the one being paired, and the
  // identity a just-paired device will be found with.
  StreamSubscription<List<PairingHost>>? _pairingSubscription;
  List<PairingHost> _pairingHosts = [];
  PairingHost? _selectedPairingHost;
  bool _isPairing = false;
  String? _awaitingContextId;
  String? _statusMessage;
  Timer? _awaitTimeout;

  @override
  void initState() {
    super.initState();
    _provider = context.read<CompanionRemoteProvider>();
    unawaited(_loadSavedManualHostAddress());
    // Devices showing a pairing code are listed whatever this device's
    // identities are, so pairing works on a phone with nothing set up yet.
    _startPairingDiscovery();
    _initCryptoAndDiscover();
  }

  Future<void> _loadSavedManualHostAddress() async {
    final settings = SettingsService.instanceOrNull ?? await SettingsService.getInstance();
    final hostAddress = settings.read(SettingsService.companionRemoteLastHostAddress);
    if (!mounted || hostAddress == null || _hostAddressController.text.isNotEmpty) return;
    setState(() {
      _hostAddressController.text = hostAddress;
      _showManualEntry = true;
    });
  }

  Future<void> _initCryptoAndDiscover() async {
    try {
      final connections = context.read<ConnectionRegistry>();
      final activeProfile = context.read<ActiveProfileProvider>();
      final profileConnections = context.read<ProfileConnectionRegistry>();
      final plexHome = context.read<PlexHomeService>();
      final identity = await resolveActivePlexIdentity(
        activeProfile: activeProfile,
        connections: connections,
        profileConnections: profileConnections,
      );
      if (!mounted) return;
      final home = await _resolveHome(identity?.account.id);
      if (!mounted) return;
      await _provider.ensureCryptoReady(
        home,
        connections: connections,
        activeProfile: activeProfile,
        profileConnections: profileConnections,
        identity: identity,
        plexHomeForConnection: plexHome.materializePlexHomeForConnection,
      );
    } catch (e) {
      appLogger.e('CompanionRemote: crypto init failed', error: e);
    }
    if (!mounted) return;

    // The "crypto init failed" card only surfaces once init has actually
    // finished — while it's running the section shows a loading state so we
    // don't flash an error at open, and a thrown init still resolves to a
    // stable (non-stuck) failure card.
    if (_provider.isCryptoReady) {
      setState(() {
        _cryptoReady = true;
        _initializing = false;
      });
      _startDiscovery();
    } else {
      setState(() {
        _cryptoReady = false;
        _initializing = false;
        _isSearching = false;
      });
    }
  }

  void _startPairingDiscovery() {
    _pairingSubscription?.cancel();
    _pairingHosts = List.of(_provider.currentPairingHosts);
    _pairingSubscription = _provider.discoverPairingHosts().listen((hosts) {
      if (!mounted) return;
      setState(() {
        _pairingHosts = hosts;
        final selected = _selectedPairingHost;
        if (selected != null && !hosts.any((h) => h.deviceId == selected.deviceId)) _selectedPairingHost = null;
      });
    });
  }

  /// Starts both kinds of discovery again (after pairing changed this
  /// device's identities, which stops discovery).
  void _restartDiscovery() {
    _discoverySubscription?.cancel();
    _discoverySubscription = null;
    _searchTimeout?.cancel();
    setState(() {
      _cryptoReady = _provider.isCryptoReady;
      _isSearching = _cryptoReady;
      _hosts = [];
    });
    if (_cryptoReady) _startDiscovery();
    _startPairingDiscovery();
  }

  String _pairingErrorMessage(Object error) {
    final pc = t.companionRemote.pairCode;
    if (error is! PairingException) return pc.failed;
    return switch (error.reason) {
      PairingFailure.wrongCode => pc.wrongCode,
      PairingFailure.closed => pc.notShowing,
      PairingFailure.timedOut => pc.timedOut,
      PairingFailure.network => pc.unreachable,
      PairingFailure.busy => pc.busy,
      PairingFailure.protocol => pc.failed,
    };
  }

  Future<void> _pairWithSelected() async {
    final host = _selectedPairingHost;
    final code = _pairCodeController.text.replaceAll(RegExp(r'\s'), '');
    if (host == null || code.length != 6 || _isPairing) return;
    setState(() {
      _isPairing = true;
      _errorMessage = null;
    });
    try {
      final contextId = await _provider.pairWith(host, code);
      if (!mounted) return;
      _pairCodeController.clear();
      setState(() {
        _selectedPairingHost = null;
        _awaitingContextId = contextId;
        _statusMessage = t.companionRemote.pairCode.pairedConnecting(name: host.name);
      });
      _awaitTimeout?.cancel();
      _awaitTimeout = Timer(const Duration(seconds: 20), () {
        setStateIfMounted(() {
          _awaitingContextId = null;
          _statusMessage = null;
        });
      });
      _restartDiscovery();
    } catch (e) {
      appLogger.w('CompanionRemote: pairing failed', error: e);
      if (!mounted) return;
      _pairCodeController.clear();
      setState(() => _errorMessage = _pairingErrorMessage(e));
    } finally {
      setStateIfMounted(() => _isPairing = false);
    }
  }

  Future<PlexHome?> _resolveHome(String? connectionId) {
    if (connectionId == null) return Future<PlexHome?>.value();
    return context.read<PlexHomeService>().materializePlexHomeForConnection(connectionId);
  }

  void _startDiscovery() {
    final stream = _provider.discoverHosts();
    if (stream == null) return;

    _discoverySubscription = stream.listen((hosts) {
      if (mounted) {
        setState(() {
          _hosts = hosts;
          if (hosts.isNotEmpty) _isSearching = false;
        });
        // A device just paired: connect as soon as it shows up with the new identity.
        final waitingFor = _awaitingContextId;
        if (waitingFor != null && !_isConnecting) {
          for (final host in hosts) {
            if (host.authContextId != waitingFor) continue;
            _awaitingContextId = null;
            _awaitTimeout?.cancel();
            setState(() => _statusMessage = null);
            unawaited(_connect(() => _provider.connectToDiscoveredHost(host)));
            break;
          }
        }
      }
    });

    _searchTimeout = Timer(const Duration(seconds: 10), () {
      if (mounted && _hosts.isEmpty) {
        setState(() => _isSearching = false);
      }
    });
  }

  @override
  void dispose() {
    _discoverySubscription?.cancel();
    _pairingSubscription?.cancel();
    _searchTimeout?.cancel();
    _awaitTimeout?.cancel();
    _provider.stopDiscovery();
    _manualCodeFocusNode.dispose();
    _pairCodeFocusNode.dispose();
    _pairButtonFocusNode.dispose();
    _manualToggleFocusNode.dispose();
    _hostAddressFocusNode.dispose();
    _connectFocusNode.dispose();
    super.dispose();
  }

  Future<void> _connect(Future<void> Function() action) async {
    setState(() {
      _isConnecting = true;
      _errorMessage = null;
    });

    try {
      _provider.stopDiscovery();
      await action();
    } catch (e) {
      appLogger.e('Failed to connect', error: e);
      if (!mounted) return;
      setState(() => _errorMessage = e is _ShownMessage ? e.message : _parseErrorMessage(e.toString()));
    } finally {
      setStateIfMounted(() => _isConnecting = false);
    }
  }

  Future<void> _saveManualHostAddress(String hostAddress) async {
    try {
      final settings = SettingsService.instanceOrNull ?? await SettingsService.getInstance();
      await settings.write(SettingsService.companionRemoteLastHostAddress, hostAddress);
    } catch (e) {
      appLogger.w('Failed to save companion remote host address', error: e);
    }
  }

  void _submitManualHost() {
    if (!_formKey.currentState!.validate()) return;
    final hostAddress = _hostAddressController.text.trim();
    final code = _manualCodeController.text.replaceAll(RegExp(r'\s'), '');
    unawaited(
      _connect(() async {
        if (code.isNotEmpty) {
          // Feature 77: pair first. The other device restarts with the new
          // key, so give it a moment before connecting.
          try {
            await _provider.pairWithAddresses([hostAddress], code);
          } catch (e) {
            _manualCodeController.clear();
            throw _ShownMessage(_pairingErrorMessage(e));
          }
          _manualCodeController.clear();
          await _connectManualWithRetry(hostAddress);
        } else {
          await _provider.connectToManualHost(hostAddress);
        }
        await _saveManualHostAddress(hostAddress);
      }),
    );
  }

  Future<void> _connectManualWithRetry(String hostAddress) async {
    for (var attempt = 0; ; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 1));
      try {
        await _provider.connectToManualHost(hostAddress);
        return;
      } catch (e) {
        if (attempt >= 2) rethrow;
      }
    }
  }

  String _parseErrorMessage(String error) {
    if (error.contains('timeout') || error.contains('Timed out')) {
      return t.companionRemote.pairing.connectionTimedOut;
    } else if (error.contains('Failed to connect')) {
      return t.companionRemote.pairing.sessionNotFound;
    } else if (error.contains('Authentication failed')) {
      return t.companionRemote.pairing.authFailed;
    }
    return t.companionRemote.pairing.failedToConnect(error: error.replaceAll('Exception: ', ''));
  }

  IconData _platformIcon(String platform) {
    switch (platform.toLowerCase()) {
      case 'macos':
        return Icons.desktop_mac;
      case 'windows':
        return Icons.desktop_windows;
      case 'linux':
        return Icons.computer;
      default:
        return Icons.devices;
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: .stretch,
        children: [
          if (widget.sendingTitle != null && widget.sendingTitle!.isNotEmpty) ...[
            Text(
              t.companionRemote.send.sending(title: widget.sendingTitle!),
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
          ],
          // Always visible: Send to only reaches devices signed in to this
          // account (BACKLOG-AA66 is the follow-up to lift that).
          Card(
            color: Theme.of(context).colorScheme.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: .start,
                children: [
                  Icon(Icons.info_outline, size: 20, color: Theme.of(context).colorScheme.onSecondaryContainer),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      t.companionRemote.send.notice,
                      style: TextStyle(color: Theme.of(context).colorScheme.onSecondaryContainer),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            t.companionRemote.pairing.discoveryDescription,
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),

          if (_statusMessage != null) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  children: [
                    const LoadingIndicatorBox(size: 20),
                    const SizedBox(width: 12),
                    Expanded(child: Text(_statusMessage!)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],

          if (_errorMessage != null) ...[
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  children: [
                    Icon(Icons.error_outline, color: Theme.of(context).colorScheme.onErrorContainer),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],

          _buildDiscoverySection(),

          if (_pairingHosts.isNotEmpty) ...[const SizedBox(height: 24), _buildPairingSection()],

          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 16),

          _buildManualEntrySection(),
        ],
      ),
    );
  }

  Widget _buildDiscoverySection() {
    if (_initializing) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            children: [
              const SizedBox(width: 32, height: 32, child: CircularProgressIndicator(strokeWidth: 3)),
              const SizedBox(height: 16),
              Text(t.companionRemote.pairing.searchingForDevices, style: Theme.of(context).textTheme.bodyMedium),
            ],
          ),
        ),
      );
    }

    if (!_cryptoReady) {
      // Nothing paired and no Scrunchee Sync key: pairing is the way in.
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            children: [
              const Icon(Icons.pin, size: 48, color: Colors.grey),
              const SizedBox(height: 12),
              Text(t.companionRemote.pairing.cryptoInitFailed, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(
                t.companionRemote.pairing.noDevicesHint,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    if (_isSearching && _hosts.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            children: [
              const SizedBox(width: 32, height: 32, child: CircularProgressIndicator(strokeWidth: 3)),
              const SizedBox(height: 16),
              Text(t.companionRemote.pairing.searchingForDevices, style: Theme.of(context).textTheme.bodyMedium),
            ],
          ),
        ),
      );
    }

    if (_hosts.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            children: [
              const Icon(Icons.devices_other, size: 48, color: Colors.grey),
              const SizedBox(height: 12),
              Text(
                t.companionRemote.pairing.noDevicesFound,
                style: Theme.of(context).textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                t.companionRemote.pairing.noDevicesHint,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: .start,
      children: [
        Text(t.companionRemote.pairing.availableDevices, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        ..._hosts.map(
          (host) => Card(
            child: ListTile(
              leading: Icon(_platformIcon(host.platform), size: 32),
              title: Text(host.name),
              subtitle: Text(host.platform),
              trailing: _isConnecting ? const LoadingIndicatorBox(size: 24) : const Icon(Icons.arrow_forward),
              onTap: _isConnecting ? null : () => _connect(() => _provider.connectToDiscoveredHost(host)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPairingSection() {
    final pc = t.companionRemote.pairCode;
    final selected = _selectedPairingHost;
    return Column(
      crossAxisAlignment: .stretch,
      children: [
        Text(pc.readyToPair, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(pc.readyToPairHint, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        for (final host in _pairingHosts)
          Card(
            child: ListTile(
              leading: Icon(_platformIcon(host.platform), size: 32),
              title: Text(host.name),
              subtitle: Text(host.platform),
              trailing: const Icon(Icons.pin),
              selected: selected?.deviceId == host.deviceId,
              onTap: _isPairing
                  ? null
                  : () {
                      setState(() {
                        _selectedPairingHost = host;
                        _errorMessage = null;
                      });
                      _pairCodeFocusNode.requestFocus();
                    },
            ),
          ),
        if (selected != null) ...[
          const SizedBox(height: 12),
          Text(pc.enterCode(name: selected.name)),
          const SizedBox(height: 8),
          FocusableTextFormField(
            controller: _pairCodeController,
            focusNode: _pairCodeFocusNode,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(letterSpacing: 6),
            decoration: InputDecoration(labelText: pc.codeLabel, border: const OutlineInputBorder()),
            enabled: !_isPairing,
            onChanged: (_) => setState(() {}),
            onFieldSubmitted: (_) => _pairWithSelected(),
            onNavigateDown: () => _pairButtonFocusNode.requestFocus(),
          ),
          const SizedBox(height: 12),
          FocusableButton(
            focusNode: _pairButtonFocusNode,
            onPressed: _isPairing ? null : _pairWithSelected,
            onNavigateUp: () => _pairCodeFocusNode.requestFocus(),
            child: FilledButton.icon(
              onPressed: _isPairing || _pairCodeController.text.length != 6 ? null : _pairWithSelected,
              icon: _isPairing ? const LoadingIndicatorBox(size: 16) : const Icon(Icons.link),
              label: Text(_isPairing ? pc.pairing : pc.pair),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildManualEntrySection() {
    return Column(
      crossAxisAlignment: .start,
      children: [
        FocusableWrapper(
          focusNode: _manualToggleFocusNode,
          useBackgroundFocus: true,
          disableScale: true,
          borderRadius: 8,
          onSelect: () => setState(() => _showManualEntry = !_showManualEntry),
          child: InkWell(
            canRequestFocus: false,
            borderRadius: const BorderRadius.all(Radius.circular(8)),
            onTap: () => setState(() => _showManualEntry = !_showManualEntry),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Icon(
                    _showManualEntry ? Icons.expand_less : Icons.expand_more,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    t.companionRemote.pairing.manualConnection,
                    style: Theme.of(
                      context,
                    ).textTheme.titleMedium?.copyWith(color: Theme.of(context).colorScheme.primary),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_showManualEntry) ...[
          const SizedBox(height: 16),
          Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: .stretch,
              children: [
                FocusableTextFormField(
                  controller: _hostAddressController,
                  focusNode: _hostAddressFocusNode,
                  decoration: InputDecoration(
                    labelText: t.companionRemote.session.hostAddress,
                    hintText: t.companionRemote.pairing.hostAddressHint,
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.computer),
                  ),
                  validator: (value) {
                    final hostAddress = value?.trim() ?? '';
                    if (hostAddress.isEmpty) {
                      return t.companionRemote.pairing.validationHostRequired;
                    }
                    if (hostAddress.split(':').length != 2) {
                      return t.companionRemote.pairing.validationHostFormat;
                    }
                    return null;
                  },
                  enabled: !_isConnecting,
                ),
                const SizedBox(height: 12),
                // Feature 77: pair by address too, where discovery can't get through.
                FocusableTextFormField(
                  controller: _manualCodeController,
                  focusNode: _manualCodeFocusNode,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                  decoration: InputDecoration(
                    labelText: t.companionRemote.pairCode.codeOptional,
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.pin),
                  ),
                  validator: (value) {
                    final code = value?.trim() ?? '';
                    return code.isEmpty || code.length == 6 ? null : t.companionRemote.pairCode.codeIncomplete;
                  },
                  enabled: !_isConnecting,
                ),
                const SizedBox(height: 16),
                FocusableButton(
                  focusNode: _connectFocusNode,
                  onPressed: _isConnecting ? null : _submitManualHost,
                  child: FilledButton.icon(
                    onPressed: _isConnecting ? null : _submitManualHost,
                    icon: _isConnecting ? const LoadingIndicatorBox(size: 16) : const Icon(Icons.link),
                    label: Text(_isConnecting ? t.companionRemote.pairing.connecting : t.common.connect),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// An error whose text is already what the person should read.
class _ShownMessage implements Exception {
  const _ShownMessage(this.message);
  final String message;
}
