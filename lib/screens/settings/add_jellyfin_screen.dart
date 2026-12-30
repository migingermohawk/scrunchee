import 'dart:async';

import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:scrunchee/widgets/app_icon.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../connection/connection.dart';
import '../../exceptions/media_server_exceptions.dart';
import '../../focus/card_focus_scope.dart';
import '../../focus/focusable_button.dart';
import '../../focus/focusable_text_field.dart';
import '../../focus/focusable_wrapper.dart';
import '../../i18n/strings.g.dart';
import '../../mixins/controller_disposer_mixin.dart';
import '../../models/jellyfin/jellyfin_public_user.dart';
import '../../profiles/active_profile_binder.dart';
import '../../profiles/active_profile_provider.dart';
import '../../profiles/profile.dart';
import '../../profiles/profile_connection.dart';
import '../../profiles/profile_registry.dart';
import '../../services/image_cache_service.dart';
import '../../services/jellyfin_auth_service.dart';
import '../../services/jellyfin_endpoint_discovery.dart';
import '../../services/jellyfin_lan_discovery_service.dart';
import '../../services/storage_service.dart';
import '../../theme/mono_tokens.dart';
import '../../utils/app_logger.dart';
import '../../utils/device_identity.dart';
import '../../utils/initials_palette.dart';
import '../../utils/platform_detector.dart';
import '../../widgets/focused_scroll_scaffold.dart';
import '../../widgets/centred_sliver.dart';
import '../profile/profile_switch_screen.dart';
import 'async_form_state_mixin.dart';
import 'connection_persistence.dart';
import '../../widgets/loading_indicator_box.dart';

@visibleForTesting
bool shouldCreateLocalJellyfinProfile({
  required Profile? targetProfile,
  required Profile? activeProfile,
  required bool hasProfiles,
}) {
  return targetProfile == null && activeProfile == null && !hasProfiles;
}

@visibleForTesting
bool shouldPromptForJellyfinProfileSelection({
  required Profile? targetProfile,
  required Profile? activeProfile,
  required bool hasProfiles,
}) {
  return targetProfile == null && activeProfile == null && hasProfiles;
}

/// The three sequential steps of the add-server flow — each renders as the
/// screen's entire body rather than stacking on top of each other, so only
/// one of "where's the server", "who are you" (avatar picker), and "type
/// credentials" is ever visible at once instead of all three piling up on
/// one screen.
enum _AddJellyfinStep { server, profile, credentials }

/// Three-step form to add a Jellyfin server:
///   1. Probe URL candidates (`/System/Info/Public`).
///   2. Username + password (`/Users/AuthenticateByName`) **or** Quick Connect
///      (`/QuickConnect/Initiate` → poll → `/Users/AuthenticateWithQuickConnect`).
///   3. Persist via [ConnectionRegistry] and create a [ProfileConnection]
///      row binding the server to [targetProfile] (or the active profile,
///      if not provided). When the target *is* the active profile we also
///      register the client with the manager so libraries refresh
///      immediately; otherwise the binder picks it up on the next switch.
class AddJellyfinScreen extends StatefulWidget {
  /// When set, the new Jellyfin connection is bound to this profile via a
  /// [ProfileConnection] row. When null, falls back to the currently active
  /// profile (typical for the global Connections screen entry point).
  final Profile? targetProfile;
  final FutureOr<JellyfinConnectionAuthService> Function()? _authServiceFactory;
  final FutureOr<List<DiscoveredJellyfinServer>> Function()? _localDiscoveryFactory;

  const AddJellyfinScreen({
    super.key,
    this.targetProfile,
    @visibleForTesting FutureOr<JellyfinConnectionAuthService> Function()? authServiceFactory,
    @visibleForTesting FutureOr<List<DiscoveredJellyfinServer>> Function()? localDiscoveryFactory,
  }) : _authServiceFactory = authServiceFactory,
       _localDiscoveryFactory = localDiscoveryFactory;

  @override
  State<AddJellyfinScreen> createState() => _AddJellyfinScreenState();
}

class _AddJellyfinScreenState extends State<AddJellyfinScreen> with AsyncFormStateMixin, ControllerDisposerMixin {
  late final _urlController = createTextEditingController();
  late final _usernameController = createTextEditingController();
  late final _passwordController = createTextEditingController();
  final _urlFocus = FocusNode(debugLabel: 'AddJellyfin:Url');
  final _findServerFocus = FocusNode(debugLabel: 'AddJellyfin:FindServer');
  final _usernameFocus = FocusNode(debugLabel: 'AddJellyfin:Username');
  // Owned so the username field can advance focus on Enter; mobile keyboards
  // act on `textInputAction: next` automatically but TV remotes / hardware
  // keyboards need the explicit `onFieldSubmitted` handler below.
  final _passwordFocus = FocusNode(debugLabel: 'AddJellyfin:Password');
  final _signInFocus = FocusNode(debugLabel: 'AddJellyfin:SignIn');
  final _quickConnectFocus = FocusNode(debugLabel: 'AddJellyfin:QuickConnect');
  final _cancelQuickConnectFocus = FocusNode(debugLabel: 'AddJellyfin:CancelQuickConnect');
  final _otherUserFocus = FocusNode(debugLabel: 'AddJellyfin:OtherUser');
  final _discoveredServerFocusNodes = <String, FocusNode>{};
  final _publicUserFocusNodes = <String, FocusNode>{};
  final _formKey = GlobalKey<FormState>();

  _AddJellyfinStep _step = _AddJellyfinStep.server;
  JellyfinServerInfo? _serverInfo;
  JellyfinEndpointRaceResult? _serverEndpoint;
  List<DiscoveredJellyfinServer> _localServers = const [];
  bool _isDiscoveringLocalServers = true;
  bool _quickConnectEnabled = false;
  JellyfinQuickConnectInitiation? _qcInitiation;
  bool _qcCancelled = false;
  int _qcAttemptId = 0;
  int _localDiscoveryAttemptId = 0;

  /// Populated after a successful probe via `GET /Users/Public` — lets the
  /// user tap an avatar instead of typing their username. Manual entry
  /// stays available regardless (empty, disabled, or old-Jellyfin servers
  /// simply show no tiles).
  List<JellyfinPublicUser> _publicUsers = const [];
  int _publicUsersAttemptId = 0;

  /// Remembers which public-user tile (if any) was tapped, so the resulting
  /// local profile can carry a real avatar instead of always falling back
  /// to initials — the picker already fetches this data and renders it in
  /// the tile, but it was being discarded when the profile got created
  /// (#29 follow-up). Only used if it still matches the username that
  /// actually authenticated, in case the user tapped one avatar then
  /// edited the field to a different name.
  JellyfinPublicUser? _selectedPublicUser;

  @override
  void initState() {
    super.initState();
    unawaited(_discoverLocalServers());
  }

  @override
  void dispose() {
    // Short-circuit any in-flight Quick Connect poll so it doesn't try to
    // setState after the widget is gone.
    _qcCancelled = true;
    _qcAttemptId++;
    _urlFocus.dispose();
    _findServerFocus.dispose();
    _usernameFocus.dispose();
    _passwordFocus.dispose();
    _signInFocus.dispose();
    _quickConnectFocus.dispose();
    _cancelQuickConnectFocus.dispose();
    _otherUserFocus.dispose();
    for (final node in _discoveredServerFocusNodes.values) {
      node.dispose();
    }
    for (final node in _publicUserFocusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  Future<void> _discoverLocalServers() async {
    final attemptId = ++_localDiscoveryAttemptId;
    try {
      final factory = widget._localDiscoveryFactory;
      final servers = factory != null
          ? await factory()
          : await JellyfinLanDiscoveryService().discover(responseWindow: const Duration(milliseconds: 1300));
      if (!mounted || attemptId != _localDiscoveryAttemptId) return;
      setState(() {
        _localServers = servers;
        _isDiscoveringLocalServers = false;
        _syncDiscoveredServerFocusNodes(servers);
      });
    } catch (e, st) {
      appLogger.w('Add Jellyfin local discovery failed', error: e, stackTrace: st);
      if (!mounted || attemptId != _localDiscoveryAttemptId) return;
      setState(() => _isDiscoveringLocalServers = false);
    }
  }

  void _syncDiscoveredServerFocusNodes(List<DiscoveredJellyfinServer> servers) {
    final ids = servers.map((server) => server.id).toSet();
    final removed = _discoveredServerFocusNodes.keys.where((id) => !ids.contains(id)).toList(growable: false);
    for (final id in removed) {
      _discoveredServerFocusNodes.remove(id)?.dispose();
    }
    for (final server in servers) {
      _discoveredServerFocusNodes.putIfAbsent(
        server.id,
        () => FocusNode(debugLabel: 'AddJellyfin:Discovered:${server.id}'),
      );
    }
  }

  /// Fetch `GET /Users/Public` for the just-probed server and populate the
  /// avatar picker. Best-effort: failures leave `_publicUsers` empty and the
  /// manual username field is still right there, so this never errors out the
  /// rest of the form — it does briefly block the caller now (`_probe`
  /// awaits it), needed so the auto-Quick-Connect decision can actually see
  /// whether any public users came back (`BACKLOG-Q4`).
  Future<void> _fetchPublicUsers(JellyfinConnectionAuthService auth, String baseUrl) async {
    final attemptId = ++_publicUsersAttemptId;
    final users = await auth.fetchPublicUsers(baseUrl);
    if (!mounted || attemptId != _publicUsersAttemptId) return;
    setState(() {
      _publicUsers = users;
      _syncPublicUserFocusNodes(users);
    });
  }

  void _syncPublicUserFocusNodes(List<JellyfinPublicUser> users) {
    final ids = users.map((u) => u.id).toSet();
    final removed = _publicUserFocusNodes.keys.where((id) => !ids.contains(id)).toList(growable: false);
    for (final id in removed) {
      _publicUserFocusNodes.remove(id)?.dispose();
    }
    for (final user in users) {
      _publicUserFocusNodes.putIfAbsent(user.id, () => FocusNode(debugLabel: 'AddJellyfin:PublicUser:${user.id}'));
    }
  }

  /// A passwordless account (`hasPassword == false`) signs straight in —
  /// mirrors how `Q1`'s live profile switcher treats passwordless Jellyfin
  /// users, so tapping an avatar here is as fast as switching profiles
  /// already is. A password-protected account instead moves to the
  /// credentials step with the username pre-filled and focus on the
  /// password field; the user still confirms with Sign In (or Quick
  /// Connect) rather than auto-submitting an empty password.
  Future<void> _selectPublicUser(JellyfinPublicUser user) async {
    setState(() {
      _usernameController.text = user.name;
      _passwordController.clear();
      _selectedPublicUser = user;
    });
    if (!user.hasPassword) {
      final signedIn = await _performSignIn(username: user.name, password: '');
      // Success pops the screen via _persistAndExit, so `!mounted` here
      // just means "already gone" — nothing left to do either way. On
      // failure (e.g. the server actually wants a password despite
      // /Users/Public saying otherwise), fall through to the credentials
      // step below instead of leaving the user stuck with no visible error.
      if (!mounted || signedIn) return;
    }
    setState(() => _step = _AddJellyfinStep.credentials);
    _requestFocusAfterFrame(_passwordFocus);
  }

  /// Reached via the "+" tile in the profile picker — a user not listed in
  /// `/Users/Public` (a hidden/disabled account, or an older Jellyfin
  /// server with no public-user support) still needs a way in.
  void _useManualEntry() {
    setState(() {
      _selectedPublicUser = null;
      _usernameController.clear();
      _passwordController.clear();
      _step = _AddJellyfinStep.credentials;
    });
    _requestFocusAfterFrame(_usernameFocus);
  }

  void _backToProfiles() {
    setState(() => _step = _AddJellyfinStep.profile);
    final selected = _selectedPublicUser;
    _requestFocusAfterFrame(
      selected != null ? (_publicUserFocusNodes[selected.id] ?? _otherUserFocus) : _otherUserFocus,
    );
  }

  void _backToServerSelection() {
    setState(() => _clearResolvedServer());
    // Explicit rather than relying on the URL field's own `autofocus` —
    // removing the previously-focused item from the tree in the same frame
    // the URL field re-appears is a real race, autofocus doesn't reliably
    // win it.
    _requestFocusAfterFrame(_urlFocus);
  }

  /// The app bar's back arrow (`PopScope` in `build()`) routes here instead
  /// of popping the whole screen whenever there's a previous step to return
  /// to — one back affordance doing double duty, rather than a second
  /// in-body "back" link repeating what the arrow already does.
  void _handleBackNavigation() {
    if (_qcInitiation != null) {
      _cancelQuickConnect();
      return;
    }
    switch (_step) {
      case _AddJellyfinStep.credentials:
        if (_publicUsers.isNotEmpty) {
          _backToProfiles();
        } else {
          _backToServerSelection();
        }
      case _AddJellyfinStep.profile:
        _backToServerSelection();
      case _AddJellyfinStep.server:
        break;
    }
  }

  bool get _canPopScreen => _qcInitiation == null && _step == _AddJellyfinStep.server;

  void _clearResolvedServer() {
    _serverEndpoint = null;
    _serverInfo = null;
    _quickConnectEnabled = false;
    _publicUsers = const [];
    _publicUsersAttemptId++;
    _selectedPublicUser = null;
    _step = _AddJellyfinStep.server;
    for (final node in _publicUserFocusNodes.values) {
      node.dispose();
    }
    _publicUserFocusNodes.clear();
  }

  Future<void> _useDiscoveredServer(DiscoveredJellyfinServer server) async {
    if (busy) return;
    setState(() {
      _urlController.text = server.address;
      _clearResolvedServer();
    });
    await _probe();
  }

  Future<void> _probe() async {
    final input = JellyfinEndpointDiscovery.buildUserInputCandidates(_enteredUrls());
    if (input.probeBaseUrls.isEmpty) {
      setErrorText(t.addServer.enterJellyfinUrlError);
      return;
    }
    final autoStartQuickConnect = await runAsync<bool>(
      () async {
        final auth = await _buildAuthService();
        final endpoint = await auth.raceEndpoints(
          input.probeBaseUrls,
          baseUrlsToPersist: input.explicitBaseUrls,
          baseUrlValidationGroups: input.validationBaseUrlGroups,
        );
        final qcEnabled = await auth.isQuickConnectEnabled(endpoint.activeBaseUrl);
        if (!mounted) return false;
        setState(() {
          _serverEndpoint = endpoint;
          _serverInfo = endpoint.serverInfo;
          _quickConnectEnabled = qcEnabled;
          _urlController.text = endpoint.baseUrls.join('\n');
        });
        // Awaited (not fire-and-forget) so the auto-Quick-Connect decision
        // below can actually see whether any public users came back —
        // previously this ran unawaited and the decision below never
        // consulted it at all, so TV always jumped straight to Quick Connect
        // even when known accounts existed to pick from instead
        // (BACKLOG-Q4).
        await _fetchPublicUsers(auth, endpoint.activeBaseUrl);
        if (!mounted) return false;
        // On TV, typing a username/password with a remote is misery — auto-jump
        // to Quick Connect when the server supports it, but only if there's no
        // public-user picker to show instead. A known account should always
        // win over the anonymous Quick Connect flow when both are available.
        final autoStart = qcEnabled && PlatformDetector.isTV() && _publicUsers.isEmpty;
        if (_publicUsers.isNotEmpty) {
          setState(() => _step = _AddJellyfinStep.profile);
          if (!autoStart) _requestFocusAfterFrame(_publicUserFocusNodes[_publicUsers.first.id]!);
        } else {
          // No public users either way — credentials is the only next step,
          // whether or not Quick Connect auto-starts on top of it. If it
          // does, this is where cancelling it lands (see
          // _cancelQuickConnect): manual username/password, not a blank
          // URL box the server was already successfully probed against.
          setState(() => _step = _AddJellyfinStep.credentials);
          if (!autoStart) _requestFocusAfterFrame(_usernameFocus);
        }
        return autoStart;
      },
      errorMapper: (e) =>
          e is MediaServerUrlException ? e.message : t.addServer.couldNotReachServer(error: e.toString()),
    );
    // Sequenced after the probe's runAsync so busy stays set straight through
    // /QuickConnect/Initiate. Started from inside the probe body, the probe's
    // `finally` cleared busy mid-initiate, re-enabling the form — the focus
    // fallback from the removed tile/button then landed on the URL field and
    // auto-opened the TV keyboard over the Quick Connect panel.
    if (autoStartQuickConnect == true && mounted) await _startQuickConnect();
  }

  Future<void> _signIn() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    await _performSignIn(username: _usernameController.text, password: _passwordController.text);
  }

  /// Shared by the manual Sign In button (after form validation) and a
  /// direct tap on a passwordless avatar (no form involved, since that path
  /// can fire from the profile-picker step where no `Form`/username field
  /// exists in the tree at all). Returns whether it actually signed in —
  /// callers that offer a fallback (the passwordless-avatar path) use this
  /// to decide whether to fall through to the credentials step.
  Future<bool> _performSignIn({required String username, required String password}) async {
    final info = _serverInfo;
    final endpoint = _serverEndpoint;
    if (info == null || endpoint == null) {
      await _probe();
      return false;
    }
    final result = await runAsync<bool>(
      () async {
        final auth = await _buildAuthService();
        final storage = await StorageService.getInstance();
        final deviceId = await storage.getOrCreateClientIdentifier();

        final connection = await auth.authenticateByName(
          baseUrl: endpoint.activeBaseUrl,
          baseUrls: endpoint.baseUrls,
          username: username,
          password: password,
          deviceId: deviceId,
          serverInfo: info,
        );

        if (!mounted) return false;
        await _persistAndExit(connection);
        return true;
      },
      errorMapper: (e) {
        if (e is MediaServerAuthException) return e.message;
        appLogger.e('Add Jellyfin failed', error: e);
        return t.addServer.signInFailed(error: e.toString());
      },
    );
    return result ?? false;
  }

  Future<void> _startQuickConnect() async {
    final info = _serverInfo;
    final endpoint = _serverEndpoint;
    if (info == null || endpoint == null) return;
    final attemptId = ++_qcAttemptId;
    setState(() => _qcCancelled = false);
    await runAsync<void>(
      () async {
        final auth = await _buildAuthService();
        final storage = await StorageService.getInstance();
        final deviceId = await storage.getOrCreateClientIdentifier();

        final initiation = await auth.initiateQuickConnect(baseUrl: endpoint.activeBaseUrl, deviceId: deviceId);
        if (!_isCurrentQuickConnectAttempt(attemptId)) return;
        // Show the waiting panel without a spinner — opt-out of busy mid-flow
        // so the user-visible state matches "we're polling, nothing for you to do".
        setState(() => _qcInitiation = initiation);
        _requestFocusAfterFrame(_cancelQuickConnectFocus);
        setBusy(false);

        final connection = await auth.authenticateByQuickConnect(
          baseUrl: endpoint.activeBaseUrl,
          baseUrls: endpoint.baseUrls,
          secret: initiation.secret,
          deviceId: deviceId,
          serverInfo: info,
          shouldCancel: () => _qcCancelled || attemptId != _qcAttemptId,
        );

        if (!_isCurrentQuickConnectAttempt(attemptId)) return;
        if (connection == null) {
          // Either user cancelled or the secret expired before approval.
          // Cancellation is silent; expiry surfaces an error.
          setState(() => _qcInitiation = null);
          if (!_qcCancelled) setErrorText(t.auth.quickConnectExpired);
          return;
        }
        await _persistAndExit(connection);
      },
      errorMapper: (e) {
        if (e is MediaServerAuthException) return e.message;
        appLogger.e('Jellyfin Quick Connect failed', error: e);
        return t.addServer.quickConnectFailed(error: e.toString());
      },
      shouldApplyState: () => attemptId == _qcAttemptId,
    );
    // Clear the QC panel after any error so the form re-shows.
    if (_isCurrentQuickConnectAttempt(attemptId) && errorText != null && _qcInitiation != null) {
      setState(() => _qcInitiation = null);
    }
  }

  bool _isCurrentQuickConnectAttempt(int attemptId) => mounted && attemptId == _qcAttemptId;

  void _cancelQuickConnect() {
    _qcAttemptId++;
    setState(() {
      _qcCancelled = true;
      _qcInitiation = null;
    });
    setBusy(false);
    // _step is already .credentials by the time Quick Connect can start
    // (see _probe/_startQuickConnect) — land back on the username field
    // rather than nowhere in particular.
    _requestFocusAfterFrame(_usernameFocus);
  }

  void _requestFocusAfterFrame(FocusNode node) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !node.canRequestFocus) return;
      node.requestFocus();
    });
  }

  void _focusFirstDiscoveredServerOrFind() {
    if (_localServers.isEmpty) {
      _findServerFocus.requestFocus();
      return;
    }
    _discoveredServerFocusNodes[_localServers.first.id]?.requestFocus();
  }

  void _focusLastDiscoveredServerOrUrl() {
    if (_localServers.isEmpty) {
      _urlFocus.requestFocus();
      return;
    }
    _discoveredServerFocusNodes[_localServers.last.id]?.requestFocus();
  }

  List<String> _enteredUrls() {
    return _urlController.text
        .split(RegExp(r'[\n,]+'))
        .map((url) => url.trim())
        .where((url) => url.isNotEmpty)
        .toList(growable: false);
  }

  /// Shared persistence path for both username/password and Quick Connect:
  /// upsert the connection, attach a ProfileConnection to the bound profile,
  /// register with the live manager when binding to the active profile, and
  /// pop with success.
  Future<void> _persistAndExit(JellyfinConnection connection) async {
    if (!mounted) return;
    // Bind to the target profile (caller's choice) or the active one. On a
    // first-run Jellyfin-only sign-in there is no profile yet, so create and
    // activate a local profile before registering the server.
    final activeProvider = context.read<ActiveProfileProvider>();
    await activeProvider.initialize();
    if (!mounted) return;
    final targetProfile = widget.targetProfile;
    var boundProfile = targetProfile ?? activeProvider.active;
    if (shouldPromptForJellyfinProfileSelection(
      targetProfile: targetProfile,
      activeProfile: activeProvider.active,
      hasProfiles: activeProvider.profiles.isNotEmpty,
    )) {
      await Navigator.of(
        context,
        rootNavigator: true,
      ).push<bool>(MaterialPageRoute(builder: (_) => const ProfileSwitchScreen(requireSelection: true)));
      if (!mounted) return;
      boundProfile = activeProvider.active;
      if (boundProfile == null) {
        setErrorText(t.messages.noProfilesAvailable);
        return;
      }
    }
    if (shouldCreateLocalJellyfinProfile(
      targetProfile: targetProfile,
      activeProfile: boundProfile,
      hasProfiles: activeProvider.profiles.isNotEmpty,
    )) {
      final now = DateTime.now();
      // The "Select User" picker already fetched and displayed this user's
      // real avatar; only reuse it if the username still matches what
      // actually authenticated, in case the user tapped one avatar tile
      // then edited the field to a different name (#29 follow-up).
      final selectedUser = _selectedPublicUser;
      final avatarThumbUrl = (selectedUser != null && selectedUser.name == connection.userName)
          ? selectedUser.avatarUrl(connection.baseUrl, accessToken: connection.accessToken)
          : null;
      final profile = Profile.local(
        id: 'local-${const Uuid().v4()}',
        displayName: connection.userName.isNotEmpty ? connection.userName : connection.serverName,
        avatarThumbUrl: avatarThumbUrl,
        sortOrder: now.millisecondsSinceEpoch,
        createdAt: now,
      );
      await context.read<ProfileRegistry>().upsert(profile);
      await activeProvider.activate(profile);
      if (!mounted) return;
      boundProfile = activeProvider.active ?? profile;
    }
    final bindProfile = boundProfile;
    if (bindProfile == null) {
      setErrorText(t.messages.noProfilesAvailable);
      return;
    }
    final boundToActive = bindProfile.id == activeProvider.activeId;

    await persistAndBindConnection(
      context: context,
      connection: connection,
      bindToProfile: ProfileConnection(
        profileId: bindProfile.id,
        connectionId: connection.id,
        userToken: connection.accessToken,
        userIdentifier: connection.userId,
        tokenAcquiredAt: DateTime.now(),
      ),
      addToManager: null,
    );

    if (!mounted) return;
    if (boundToActive) {
      await context.read<ActiveProfileBinder>().rebindIfActive(bindProfile.id);
    }

    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  Future<JellyfinConnectionAuthService> _buildAuthService() async {
    final authServiceFactory = widget._authServiceFactory;
    if (authServiceFactory != null) return await authServiceFactory();
    final pkg = await PackageInfo.fromPlatform();
    final deviceName = await _resolveDeviceName();
    return JellyfinConnectionAuthService(clientName: 'Scrunchee', clientVersion: pkg.version, deviceName: deviceName);
  }

  Future<String> _resolveDeviceName() async {
    final identity = await DeviceIdentityService.resolve();
    return sanitizeHeaderValue(identity.deviceName) ?? 'Scrunchee';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // One back affordance, not two: the app bar's own back arrow steps back
    // through the wizard (server → profile → credentials) instead of always
    // exiting the screen, and the title tells you which step you're on
    // instead of a redundant in-body heading/"back" link doing that job.
    return PopScope(
      canPop: _canPopScreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBackNavigation();
      },
      child: FocusedScrollScaffold(
        maxContentWidth: settingsMaxContentWidth,
        title: Text(_stepTitle),
        slivers: [
          if (_qcInitiation != null)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Center(child: _buildQuickConnectPanel(theme)),
              ),
            )
          else if (_step == _AddJellyfinStep.profile)
            _buildProfileStepSliver(theme)
          else
            SliverPadding(
              padding: const EdgeInsets.all(16),
              sliver: SliverToBoxAdapter(
                child: Form(
                  key: _formKey,
                  child: Column(crossAxisAlignment: .stretch, children: _buildBodyChildren(theme)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  String get _stepTitle {
    return switch (_step) {
      _AddJellyfinStep.server => t.addServer.addJellyfinTitle,
      _AddJellyfinStep.profile => t.addServer.selectUser,
      _AddJellyfinStep.credentials => t.addServer.signIn,
    };
  }

  /// Step 1 — server URL entry / discovery / probe. Only rendered pre-probe:
  /// once a server resolves, `_step` moves on and this whole section (the
  /// URL field included) disappears rather than lingering above the picker
  /// or credentials step.
  List<Widget> _buildServerStepChildren(ThemeData theme) {
    return [
      FocusableTextFormField(
        controller: _urlController,
        focusNode: _urlFocus,
        autofocus: true,
        tvKeyboardAutoOpenBehavior: TvKeyboardAutoOpenBehavior.afterFirstFocus,
        keyboardType: TextInputType.url,
        minLines: 1,
        maxLines: 4,
        autocorrect: false,
        enableSuggestions: false,
        enabled: !busy,
        onNavigateDown: _focusFirstDiscoveredServerOrFind,
        textInputAction: TextInputAction.go,
        onFieldSubmitted: busy ? null : (_) => _probe(),
        decoration: InputDecoration(
          labelText: t.addServer.serverUrls,
          // URL example — intentionally not localized.
          hintText: 'https://jellyfin.example.com',
          helperText: t.addServer.serverUrlsHelper,
          prefixIcon: const AppIcon(Symbols.link_rounded, fill: 1),
        ),
        validator: (_) => _enteredUrls().isEmpty ? t.addServer.required : null,
      ),
      ..._buildLocalDiscoverySection(theme),
      const SizedBox(height: 16),
      FocusableButton(
        focusNode: _findServerFocus,
        useBackgroundFocus: true,
        onNavigateUp: _focusLastDiscoveredServerOrUrl,
        onPressed: busy ? null : _probe,
        child: FilledButton.icon(
          onPressed: busy ? null : _probe,
          icon: busy ? const LoadingIndicatorBox() : const AppIcon(Symbols.travel_explore_rounded, fill: 1),
          label: Text(t.addServer.findServer),
        ),
      ),
      if (errorText != null) ...[
        const SizedBox(height: 12),
        Text(errorText!, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
      ],
    ];
  }

  /// Step 3 — credentials. Reached either directly from the server step
  /// (server has no public users to pick from) or from the profile step (a
  /// password-protected avatar, or the "+" tile for a hidden/unlisted
  /// account) — never shown alongside the URL field or the avatar picker.
  ///
  /// No server info card and no in-body "back" link here — the app bar's
  /// own back arrow steps back to wherever this step was reached from (see
  /// the `PopScope` in `build()`), and the app bar title already says
  /// "Sign in", so a second back affordance in the body would just repeat
  /// what the title/arrow already say.
  List<Widget> _buildCredentialsStepChildren(ThemeData theme) {
    return [
      FocusableTextFormField(
        controller: _usernameController,
        focusNode: _usernameFocus,
        // Mirrors the URL field's own precedent: this step's fields get
        // disposed and rebuilt fresh across the Quick Connect panel swap
        // (a genuinely new State instance each time), so "first focus"
        // fires again on every return from cancelling Quick Connect —
        // exactly the case this is meant to keep from auto-opening the TV
        // keyboard uninvited.
        tvKeyboardAutoOpenBehavior: TvKeyboardAutoOpenBehavior.afterFirstFocus,
        autocorrect: false,
        enableSuggestions: false,
        enabled: !busy,
        textInputAction: TextInputAction.next,
        onFieldSubmitted: busy ? null : (_) => _passwordFocus.requestFocus(),
        decoration: InputDecoration(
          labelText: t.addServer.username,
          prefixIcon: const AppIcon(Symbols.person_rounded, fill: 1),
        ),
        validator: (v) => v == null || v.trim().isEmpty ? t.addServer.required : null,
      ),
      const SizedBox(height: 12),
      FocusableTextFormField(
        controller: _passwordController,
        focusNode: _passwordFocus,
        obscureText: true,
        enabled: !busy,
        textInputAction: TextInputAction.done,
        onFieldSubmitted: busy ? null : (_) => _signIn(),
        decoration: InputDecoration(
          labelText: t.addServer.password,
          prefixIcon: const AppIcon(Symbols.lock_rounded, fill: 1),
        ),
        // Empty password is valid for some Jellyfin setups, so don't
        // require a value.
      ),
      const SizedBox(height: 16),
      FocusableButton(
        focusNode: _signInFocus,
        useBackgroundFocus: true,
        onPressed: busy ? null : _signIn,
        child: FilledButton.icon(
          onPressed: busy ? null : _signIn,
          icon: busy ? const LoadingIndicatorBox() : const AppIcon(Symbols.login_rounded, fill: 1),
          label: Text(t.addServer.signIn),
        ),
      ),
      if (_quickConnectEnabled) ...[
        const SizedBox(height: 12),
        FocusableButton(
          focusNode: _quickConnectFocus,
          useBackgroundFocus: true,
          onPressed: busy ? null : _startQuickConnect,
          child: OutlinedButton.icon(
            onPressed: busy ? null : _startQuickConnect,
            icon: const AppIcon(Symbols.tap_and_play_rounded, fill: 1),
            label: Text(t.auth.useQuickConnect),
          ),
        ),
      ],
      if (errorText != null) ...[
        const SizedBox(height: 12),
        Text(errorText!, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
      ],
    ];
  }

  List<Widget> _buildBodyChildren(ThemeData theme) {
    return _step == _AddJellyfinStep.server ? _buildServerStepChildren(theme) : _buildCredentialsStepChildren(theme);
  }

  List<Widget> _buildLocalDiscoverySection(ThemeData theme) {
    if (_isDiscoveringLocalServers) {
      return [
        const SizedBox(height: 16),
        Row(
          children: [
            const LoadingIndicatorBox(size: 16),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                t.addServer.searchingLocalServers,
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurface.withValues(alpha: 0.7)),
              ),
            ),
          ],
        ),
      ];
    }

    if (_localServers.isEmpty) return const [];
    final tokensRef = tokens(context);
    // M3E connected-group geometry: large outer corners, small inner corners,
    // hairline gaps between tiles.
    BorderRadius radiiFor(int i) => BorderRadius.vertical(
      top: Radius.circular(i == 0 ? tokensRef.radiusLg : tokensRef.radiusXs),
      bottom: Radius.circular(i == _localServers.length - 1 ? tokensRef.radiusLg : tokensRef.radiusXs),
    );
    return [
      const SizedBox(height: 16),
      Text(t.addServer.localServers, style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
      for (final (i, server) in _localServers.indexed) ...[
        if (i > 0) SizedBox(height: tokensRef.groupGap),
        _DiscoveredJellyfinServerTile(
          server: server,
          borderRadius: radiiFor(i),
          focusNode: _discoveredServerFocusNodes[server.id],
          onNavigateUp: () {
            final index = _localServers.indexOf(server);
            if (index <= 0) {
              _urlFocus.requestFocus();
              return;
            }
            _discoveredServerFocusNodes[_localServers[index - 1].id]?.requestFocus();
          },
          onNavigateDown: () {
            final index = _localServers.indexOf(server);
            if (index < 0 || index == _localServers.length - 1) {
              _findServerFocus.requestFocus();
              return;
            }
            _discoveredServerFocusNodes[_localServers[index + 1].id]?.requestFocus();
          },
          onTap: busy ? null : () => unawaited(_useDiscoveredServer(server)),
        ),
      ],
      const SizedBox(height: 8),
    ];
  }

  /// Step 2 — the avatar picker. Centered as a block, matching
  /// `ProfileSwitchScreen`'s TV switcher layout (`_profileRowTv`) rather
  /// than the server/credentials steps' top-anchored form layout, per
  /// explicit request to make this screen's picker look like that one.
  ///
  /// No in-body heading or "back" link — the app bar title already says
  /// "Select a user", and its back arrow steps back to the server step (see
  /// the `PopScope` in `build()`).
  Widget _buildProfileStepSliver(ThemeData theme) {
    final content = [
      _buildPublicUsersRow(theme),
      if (_quickConnectEnabled) ...[
        const SizedBox(height: 24),
        FocusableButton(
          focusNode: _quickConnectFocus,
          useBackgroundFocus: true,
          onNavigateUp: () => _otherUserFocus.requestFocus(),
          onPressed: busy ? null : _startQuickConnect,
          child: OutlinedButton.icon(
            onPressed: busy ? null : _startQuickConnect,
            icon: const AppIcon(Symbols.tap_and_play_rounded, fill: 1),
            label: Text(t.auth.useQuickConnect),
          ),
        ),
      ],
      if (errorText != null) ...[
        const SizedBox(height: 12),
        Text(errorText!, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
      ],
    ];

    if (PlatformDetector.isMobile(context)) {
      // Natural-height list on phones (2026-09-04 follow-up, real-device
      // feedback) — the centered-block treatment below suits the TV/
      // desktop big-circle row; a real vertical list needs the screen's
      // own scroll to handle overflow instead of a fixed viewport.
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(mainAxisSize: .min, children: content),
        ),
      );
    }

    return SliverFillRemaining(
      hasScrollBody: false,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Align(
          alignment: const Alignment(0, -0.15),
          child: Column(mainAxisSize: .min, children: content),
        ),
      ),
    );
  }

  /// TV/desktop: centered, horizontally-scrollable row of big avatar tiles —
  /// `Center` + `SingleChildScrollView` (not `ListView`) so a handful of
  /// avatars reads as a centered row instead of clinging to the left edge,
  /// matching `_profileRowTv`'s same trick. Phones get [_buildPublicUsersList]
  /// instead (2026-09-04 follow-up, real-device feedback) — a genuine
  /// vertical list, not a smaller version of the same horizontal row. A
  /// trailing "+" tile covers accounts not listed in `/Users/Public`
  /// (hidden/disabled, or an older Jellyfin server without public-user
  /// support) by routing to manual entry.
  Widget _buildPublicUsersRow(ThemeData theme) {
    if (PlatformDetector.isMobile(context)) return _buildPublicUsersList(theme);

    final users = _publicUsers;
    const avatarSize = 162.0;
    return SizedBox(
      // Sized for the avatar circle above plus its name label below —
      // matches _JellyfinPublicUserTile/_AddOtherUserTile's own layout math.
      height: avatarSize + 68,
      width: double.infinity,
      child: Center(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            mainAxisSize: .min,
            children: [
              for (final (index, user) in users.indexed) ...[
                if (index > 0) const SizedBox(width: 12),
                _JellyfinPublicUserTile(
                  user: user,
                  baseUrl: _serverEndpoint!.activeBaseUrl,
                  avatarSize: avatarSize,
                  asRow: false,
                  focusNode: _publicUserFocusNodes[user.id],
                  onNavigateUp: null,
                  onNavigateDown: _quickConnectEnabled ? () => _quickConnectFocus.requestFocus() : null,
                  onNavigateLeft: index == 0 ? null : () => _publicUserFocusNodes[users[index - 1].id]?.requestFocus(),
                  onNavigateRight: index == users.length - 1
                      ? () => _otherUserFocus.requestFocus()
                      : () => _publicUserFocusNodes[users[index + 1].id]?.requestFocus(),
                  onTap: busy ? null : () => unawaited(_selectPublicUser(user)),
                ),
              ],
              const SizedBox(width: 12),
              _AddOtherUserTile(
                avatarSize: avatarSize,
                asRow: false,
                focusNode: _otherUserFocus,
                onNavigateUp: null,
                onNavigateDown: _quickConnectEnabled ? () => _quickConnectFocus.requestFocus() : null,
                onNavigateLeft: () => _publicUserFocusNodes[users.last.id]?.requestFocus(),
                onTap: busy ? null : _useManualEntry,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Vertical list of compact, list-row-style tiles for phones (2026-09-04,
  /// real-device feedback) — small avatar + name in a full-width tappable
  /// row, matching the app's own account-switcher popup's visual language
  /// instead of the TV/desktop big-circle row above. Natural height — the
  /// caller's own scroll (see [_buildProfileStepSliver]) handles overflow.
  Widget _buildPublicUsersList(ThemeData theme) {
    final users = _publicUsers;
    const avatarSize = 48.0;
    return Column(
      mainAxisSize: .min,
      children: [
        for (final (index, user) in users.indexed)
          _JellyfinPublicUserTile(
            user: user,
            baseUrl: _serverEndpoint!.activeBaseUrl,
            avatarSize: avatarSize,
            asRow: true,
            focusNode: _publicUserFocusNodes[user.id],
            onNavigateUp: index == 0 ? null : () => _publicUserFocusNodes[users[index - 1].id]?.requestFocus(),
            onNavigateDown: index == users.length - 1
                ? () => _otherUserFocus.requestFocus()
                : () => _publicUserFocusNodes[users[index + 1].id]?.requestFocus(),
            onNavigateLeft: null,
            onNavigateRight: null,
            onTap: busy ? null : () => unawaited(_selectPublicUser(user)),
          ),
        _AddOtherUserTile(
          avatarSize: avatarSize,
          asRow: true,
          focusNode: _otherUserFocus,
          onNavigateUp: users.isEmpty ? null : () => _publicUserFocusNodes[users.last.id]?.requestFocus(),
          onNavigateDown: _quickConnectEnabled ? () => _quickConnectFocus.requestFocus() : null,
          onNavigateLeft: null,
          onTap: busy ? null : _useManualEntry,
        ),
      ],
    );
  }

  Widget _buildQuickConnectPanel(ThemeData theme) {
    final code = _qcInitiation!.code;
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.7);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Column(
        mainAxisSize: .min,
        children: [
          Text(
            t.auth.quickConnectInstructions,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(color: muted),
          ),
          const SizedBox(height: 32),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              // letterSpacing adds a trailing gap after the last glyph;
              // matching left padding keeps the code optically centered.
              padding: const EdgeInsets.only(left: 12),
              child: Text(
                code,
                style: theme.textTheme.displayLarge?.copyWith(
                  fontFamily: 'monospace',
                  fontWeight: .bold,
                  letterSpacing: 12,
                ),
              ),
            ),
          ),
          const SizedBox(height: 32),
          Row(
            mainAxisSize: .min,
            children: [
              const LoadingIndicatorBox(size: 16),
              const SizedBox(width: 10),
              Text(t.auth.quickConnectWaiting, style: theme.textTheme.bodyMedium?.copyWith(color: muted)),
            ],
          ),
          const SizedBox(height: 32),
          FocusableButton(
            focusNode: _cancelQuickConnectFocus,
            useBackgroundFocus: true,
            onPressed: _cancelQuickConnect,
            child: OutlinedButton.icon(
              onPressed: _cancelQuickConnect,
              icon: const AppIcon(Symbols.close_rounded, fill: 1),
              label: Text(t.auth.quickConnectCancel),
            ),
          ),
          if (errorText != null) ...[
            const SizedBox(height: 16),
            Text(
              errorText!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
            ),
          ],
        ],
      ),
    );
  }
}

/// One tappable avatar in the "Select a user" row — circular image (or
/// initials fallback) over the user's name, same visual language as
/// [ProfileAvatar] but built straight from a [JellyfinPublicUser] rather
/// than a [Profile], since none exists yet at this point in the add-server
/// flow.
class _JellyfinPublicUserTile extends StatelessWidget {
  final JellyfinPublicUser user;
  final String baseUrl;
  final FocusNode? focusNode;
  final VoidCallback? onNavigateUp;
  final VoidCallback? onNavigateDown;
  final VoidCallback? onNavigateLeft;
  final VoidCallback? onNavigateRight;
  final VoidCallback? onTap;
  final double avatarSize;
  // True on phones (2026-09-04 follow-up, real-device feedback) — a
  // full-width list row (avatar left, name right) instead of the TV/
  // desktop big centered circle, matching a genuine mobile list rather
  // than a smaller version of the same layout.
  final bool asRow;

  const _JellyfinPublicUserTile({
    required this.user,
    required this.baseUrl,
    required this.avatarSize,
    required this.asRow,
    required this.focusNode,
    required this.onNavigateUp,
    required this.onNavigateDown,
    required this.onNavigateLeft,
    required this.onNavigateRight,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final avatar = ClipOval(
      child: SizedBox(width: avatarSize, height: avatarSize, child: _buildAvatar(theme)),
    );
    final name = Text(
      user.name,
      maxLines: 1,
      overflow: .ellipsis,
      textAlign: asRow ? .start : .center,
      style: asRow
          ? theme.textTheme.titleMedium
          : theme.textTheme.titleSmall?.copyWith(fontSize: (theme.textTheme.titleSmall?.fontSize ?? 14) * 1.5),
    );

    if (!asRow) {
      return _CircleUserTile(
        avatar: avatar,
        label: name,
        avatarSize: avatarSize,
        focusNode: focusNode,
        onTap: onTap,
        onNavigateUp: onNavigateUp,
        onNavigateDown: onNavigateDown,
        onNavigateLeft: onNavigateLeft,
        onNavigateRight: onNavigateRight,
      );
    }
    return FocusableWrapper(
      focusNode: focusNode,
      disableScale: true,
      borderRadius: 14,
      onSelect: onTap,
      onNavigateUp: onNavigateUp,
      onNavigateDown: onNavigateDown,
      onNavigateLeft: onNavigateLeft,
      onNavigateRight: onNavigateRight,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              avatar,
              const SizedBox(width: 14),
              Expanded(child: name),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAvatar(ThemeData theme) {
    final url = user.avatarUrl(baseUrl);
    if (url != null) {
      return CachedNetworkImage(
        imageUrl: url,
        cacheManager: ArtworkCacheManager.instance,
        fit: BoxFit.cover,
        placeholder: (_, _) => _initialFallback(theme),
        errorBuilder: (_, _, _) => _initialFallback(theme),
      );
    }
    return _initialFallback(theme);
  }

  Widget _initialFallback(ThemeData theme) {
    return Container(
      color: colorForName(user.name, theme),
      alignment: .center,
      // Proportional to avatarSize (64pt at the original 162px avatar) so
      // the fallback initial doesn't overflow the smaller mobile circle.
      child: Text(
        initialOf(user.name),
        style: TextStyle(color: Colors.white, fontSize: avatarSize * 64 / 162, fontWeight: .w600, height: 1.0),
      ),
    );
  }
}

/// A TV/desktop user tile: the focus ring and glow go round the picture only (a circle, like the
/// Switch Profile screen), with the name underneath; focusing a tile scrolls the row to it.
class _CircleUserTile extends StatelessWidget {
  final Widget avatar;
  final Widget label;
  final double avatarSize;
  final FocusNode? focusNode;
  final VoidCallback? onTap;
  final VoidCallback? onNavigateUp;
  final VoidCallback? onNavigateDown;
  final VoidCallback? onNavigateLeft;
  final VoidCallback? onNavigateRight;

  const _CircleUserTile({
    required this.avatar,
    required this.label,
    required this.avatarSize,
    required this.focusNode,
    required this.onTap,
    this.onNavigateUp,
    this.onNavigateDown,
    this.onNavigateLeft,
    this.onNavigateRight,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(6),
      child: SizedBox(
        width: avatarSize + 12,
        child: Column(
          mainAxisSize: .min,
          children: [
            FocusableWrapper(
              focusNode: focusNode,
              borderRadius: 999,
              useFocusGlow: true,
              isCard: true,
              onSelect: onTap,
              onNavigateUp: onNavigateUp,
              onNavigateDown: onNavigateDown,
              onNavigateLeft: onNavigateLeft,
              onNavigateRight: onNavigateRight,
              onFocusChange: (focused) {
                if (focused) {
                  unawaited(
                    Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 200)),
                  );
                }
              },
              child: InkWell(onTap: onTap, customBorder: const CircleBorder(), child: avatar),
            ),
            const SizedBox(height: 10),
            GestureDetector(onTap: onTap, child: label),
          ],
        ),
      ),
    );
  }
}

/// Trailing "+" tile in the avatar row, same geometry as
/// [_JellyfinPublicUserTile] — covers accounts `/Users/Public` doesn't list
/// (hidden/disabled, or an older Jellyfin server with no public-user
/// support) by routing straight to manual username/password entry.
class _AddOtherUserTile extends StatelessWidget {
  final FocusNode? focusNode;
  final VoidCallback? onNavigateUp;
  final VoidCallback? onNavigateDown;
  final VoidCallback? onNavigateLeft;
  final VoidCallback? onTap;
  final double avatarSize;
  // See _JellyfinPublicUserTile.asRow.
  final bool asRow;

  const _AddOtherUserTile({
    required this.avatarSize,
    required this.asRow,
    required this.focusNode,
    required this.onNavigateUp,
    required this.onNavigateDown,
    required this.onNavigateLeft,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final avatar = Container(
      width: avatarSize,
      height: avatarSize,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: theme.colorScheme.surfaceContainerHighest,
        border: Border.all(color: theme.colorScheme.outlineVariant, width: 2),
      ),
      alignment: .center,
      // Proportional to avatarSize (56pt at the original 162px avatar),
      // matching _JellyfinPublicUserTile's fallback text.
      child: AppIcon(
        Symbols.person_add_rounded,
        size: avatarSize * 56 / 162,
        fill: 1,
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    final label = Text(
      t.addServer.otherUser,
      maxLines: 1,
      overflow: .ellipsis,
      textAlign: asRow ? .start : .center,
      style: asRow
          ? theme.textTheme.titleMedium
          : theme.textTheme.titleSmall?.copyWith(fontSize: (theme.textTheme.titleSmall?.fontSize ?? 14) * 1.5),
    );

    if (!asRow) {
      return _CircleUserTile(
        avatar: avatar,
        label: label,
        avatarSize: avatarSize,
        focusNode: focusNode,
        onTap: onTap,
        onNavigateUp: onNavigateUp,
        onNavigateDown: onNavigateDown,
        onNavigateLeft: onNavigateLeft,
      );
    }
    return FocusableWrapper(
      focusNode: focusNode,
      disableScale: true,
      borderRadius: 14,
      onSelect: onTap,
      onNavigateUp: onNavigateUp,
      onNavigateDown: onNavigateDown,
      onNavigateLeft: onNavigateLeft,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              avatar,
              const SizedBox(width: 14),
              Expanded(child: label),
            ],
          ),
        ),
      ),
    );
  }
}

class _DiscoveredJellyfinServerTile extends StatelessWidget {
  final DiscoveredJellyfinServer server;
  final BorderRadius borderRadius;
  final FocusNode? focusNode;
  final VoidCallback? onNavigateUp;
  final VoidCallback? onNavigateDown;
  final VoidCallback? onTap;

  const _DiscoveredJellyfinServerTile({
    required this.server,
    required this.borderRadius,
    required this.focusNode,
    required this.onNavigateUp,
    required this.onNavigateDown,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FocusableWrapper(
      focusNode: focusNode,
      disableScale: true,
      // Border drawn by CardFocusBorder so it paints over the opaque Material.
      delegateFocusBorder: true,
      descendantsAreFocusable: false,
      onSelect: onTap,
      onNavigateUp: onNavigateUp,
      onNavigateDown: onNavigateDown,
      child: CardFocusBorder(
        borderRadii: borderRadius,
        strokeAlign: BorderSide.strokeAlignInside,
        child: Material(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: borderRadius,
          child: InkWell(
            onTap: onTap,
            borderRadius: borderRadius,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  const AppIcon(Symbols.dns_rounded, fill: 1),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: .start,
                      mainAxisSize: .min,
                      children: [
                        Text(server.name, style: theme.textTheme.titleSmall),
                        const SizedBox(height: 2),
                        Text(
                          server.address,
                          maxLines: 1,
                          overflow: .ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  const AppIcon(Symbols.chevron_right_rounded, fill: 1),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
