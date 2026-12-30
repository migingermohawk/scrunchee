import 'package:flutter/material.dart';
import 'focusable_tab_chip.dart';
import 'package:provider/provider.dart';

import '../i18n/strings.g.dart';
import '../media/discover_media_item.dart';
import '../media/seerr_media_detail.dart';
import '../media/seerr_request_options.dart';
import '../providers/seerr_provider.dart';
import '../services/request_labels.dart';
import 'bottom_sheet_header.dart';
import 'overlay_sheet.dart';
import 'seerr_status_badge.dart';
import '../focus/focus_ring.dart';
import '../focus/input_mode_tracker.dart';

/// A season is offerable in [SeerrRequestSheet] only when Seerr doesn't
/// already consider it accounted for at the quality in question —
/// `notRequested`/`unknown` are the only [RequestStatus] values with
/// nothing already delivered or in flight. Shared with
/// `RequestDetailScreen._request`'s own decision of whether there's
/// anything worth opening the sheet for at all (BACKLOG-Y3 phase 3).
bool isSeasonRequestable(RequestStatus status) =>
    status == RequestStatus.notRequested || status == RequestStatus.unknown;

/// What the user chose, handed back to `RequestDetailScreen._request` to
/// pass straight through to `SeerrProvider.request`. Null fields mean
/// "don't override the server default" (whole series / standard quality),
/// matching `SeerrClient.requestMedia`'s own optional-params contract.
class SeerrRequestSheetResult {
  final List<int>? seasons;
  final bool? is4k;

  /// BACKLOG-AA90: only what the person changed on the options step.
  final SeerrRequestChoices choices;

  const SeerrRequestSheetResult({this.seasons, this.is4k, this.choices = const SeerrRequestChoices()});
}

/// Opens [SeerrRequestSheet] for [item]. Returns null if the sheet was
/// dismissed without confirming.
Future<SeerrRequestSheetResult?> showSeerrRequestSheet(
  BuildContext context, {
  required DiscoverMediaItem item,
  required List<SeerrSeason> seasons,
}) {
  return OverlaySheetController.showAdaptive<SeerrRequestSheetResult>(
    context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => SeerrRequestSheet(item: item, seasons: seasons),
  );
}

/// The request sheet (BACKLOG-Y3 phase 3, reworked for BACKLOG-AA90): TV
/// season selection and **two buttons**, a normal request and, for an
/// account that has the 4K request permission, a second one, each with a
/// name that can be changed in Settings or by the plugin (see
/// [RequestLabels]). Everything else is Seerr's own routing: the 4K flag
/// picks the server and the override rules, so the app only sends the flag.
///
/// The app honours Seerr's three permission switches: a button shows only if
/// the account may make that kind of request, a button the account's
/// auto-approve does not cover says "Waits for approval", and an account
/// with Seerr's Advanced Requests permission gets a second step with the
/// server, quality profile, folder and tags (see `SeerrProvider`).
///
/// Only opened by `RequestDetailScreen._request` when there's something to
/// actually choose.
class SeerrRequestSheet extends StatefulWidget {
  final DiscoverMediaItem item;

  /// Every season Seerr reported for this title, including ones already
  /// available — shown disabled with their real status label rather than
  /// simply omitted, so the list still reads as the whole series.
  final List<SeerrSeason> seasons;

  const SeerrRequestSheet({super.key, required this.item, required this.seasons});

  @override
  State<SeerrRequestSheet> createState() => _SeerrRequestSheetState();
}

class _SeerrRequestSheetState extends State<SeerrRequestSheet> {
  late Set<int> _selectedSeasons;

  /// Set once the person has pressed a button and the account has the
  /// advanced options: the second step is for this mode.
  bool? _optionsFor4k;

  // Options step state (BACKLOG-AA90).
  List<SeerrRequestServer> _servers = const [];
  SeerrRequestServerOptions _serverOptions = const SeerrRequestServerOptions();
  bool _loadingOptions = false;
  bool _optionsFailed = false;
  int? _serverId;
  int? _profileId;
  String? _rootFolder;
  Set<int> _tags = {};

  bool get _isTv => widget.item.mediaType == DiscoverMediaKind.tv;

  @override
  void initState() {
    super.initState();
    _selectedSeasons = _initialSelection();
  }

  /// Availability differs by quality — a season already available in
  /// standard quality but not 4K is still requestable as 4K (see
  /// [SeerrSeason]'s own doc comment on why `status`/`status4k` are tracked
  /// separately).
  RequestStatus _statusFor(SeerrSeason season, {required bool is4k}) => is4k ? season.status4k : season.status;

  bool _requestableIn(SeerrSeason season, {required bool is4k}) => isSeasonRequestable(_statusFor(season, is4k: is4k));

  Set<int> _requestableNumbers({required bool is4k}) =>
      widget.seasons.where((s) => _requestableIn(s, is4k: is4k)).map((s) => s.seasonNumber).toSet();

  /// Every season requestable in at least one of the modes this account can use.
  Set<int> _initialSelection() {
    final provider = context.read<SeerrProvider>();
    final kind = widget.item.mediaType;
    final result = <int>{};
    if (provider.canRequest(kind)) result.addAll(_requestableNumbers(is4k: false));
    if (provider.canRequest4k(kind)) result.addAll(_requestableNumbers(is4k: true));
    return result;
  }

  void _toggleSeason(int seasonNumber, bool selected) {
    setState(() {
      if (selected) {
        _selectedSeasons.add(seasonNumber);
      } else {
        _selectedSeasons.remove(seasonNumber);
      }
    });
  }

  void _toggleAll(bool selectAll, Set<int> all) {
    setState(() => _selectedSeasons = selectAll ? {...all} : {});
  }

  /// The seasons this mode would actually request: what is ticked and still
  /// requestable at that quality.
  List<int> _seasonsFor({required bool is4k}) =>
      (_selectedSeasons.intersection(_requestableNumbers(is4k: is4k)).toList()..sort());

  bool _canConfirm({required bool is4k}) => !_isTv || _seasonsFor(is4k: is4k).isNotEmpty;

  void _confirm({required bool is4k, SeerrRequestChoices choices = const SeerrRequestChoices()}) {
    // closeAdaptive, not Navigator.pop: inside a tab (Feature 76) the sheet is
    // an overlay, not a route, so a pop closed the page under it instead
    // (a black screen) and the request was never sent.
    OverlaySheetController.closeAdaptive(
      context,
      SeerrRequestSheetResult(
        seasons: _isTv ? _seasonsFor(is4k: is4k) : null,
        is4k: is4k ? true : null,
        choices: choices,
      ),
    );
  }

  /// A button was pressed: send straight away, or, for an account with the
  /// advanced options, go to the options step first.
  void _onPressed({required bool is4k}) {
    final provider = context.read<SeerrProvider>();
    if (!provider.canUseAdvancedRequestOptions) {
      _confirm(is4k: is4k);
      return;
    }
    setState(() {
      _optionsFor4k = is4k;
      _serverId = null;
      _profileId = null;
      _rootFolder = null;
      _tags = {};
    });
    _loadServers(is4k: is4k);
  }

  Future<void> _loadServers({required bool is4k}) async {
    setState(() {
      _loadingOptions = true;
      _optionsFailed = false;
    });
    try {
      final provider = context.read<SeerrProvider>();
      final all = await provider.fetchRequestServers(widget.item.mediaType);
      final forMode = all.where((s) => s.is4k == is4k).toList();
      if (!mounted) return;
      _servers = forMode;
      await _loadServerOptions(is4k: is4k);
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadingOptions = false;
          _optionsFailed = true;
        });
      }
    }
  }

  /// The server the request will go to: the one picked, else the default one
  /// for this mode.
  SeerrRequestServer? _effectiveServer() {
    if (_servers.isEmpty) return null;
    if (_serverId != null) return _servers.where((s) => s.id == _serverId).firstOrNull ?? _servers.first;
    return _servers.where((s) => s.isDefault).firstOrNull ?? _servers.first;
  }

  Future<void> _loadServerOptions({required bool is4k}) async {
    final server = _effectiveServer();
    if (server == null) {
      if (mounted) {
        setState(() {
          _serverOptions = const SeerrRequestServerOptions();
          _loadingOptions = false;
        });
      }
      return;
    }
    try {
      final options = await context.read<SeerrProvider>().fetchRequestServerOptions(widget.item.mediaType, server.id);
      if (!mounted) return;
      setState(() {
        _serverOptions = options;
        _loadingOptions = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadingOptions = false;
          _optionsFailed = true;
        });
      }
    }
  }

  /// Soft (a faint wash of the accent, like the unselected pills) until the remote, keyboard or
  /// mouse is on it; then the solid accent fill.
  ButtonStyle _pairedButtonStyle(ThemeData theme) {
    final scheme = theme.colorScheme;
    final keyboard = InputModeTracker.isKeyboardMode(context);
    bool active(Set<WidgetState> states) =>
        !states.contains(WidgetState.disabled) &&
        (states.contains(WidgetState.hovered) || (states.contains(WidgetState.focused) && keyboard));
    return ButtonStyle(
      backgroundColor: WidgetStateProperty.resolveWith(
        (s) => active(s) ? scheme.primary : scheme.primary.withValues(alpha: 0.22),
      ),
      foregroundColor: WidgetStateProperty.resolveWith(
        (s) => active(s)
            ? scheme.onPrimary
            : scheme.onSurface.withValues(alpha: s.contains(WidgetState.disabled) ? 0.38 : 1),
      ),
    );
  }

  Widget _requestButton({
    required String label,
    required bool is4k,
    required bool enabled,
    required bool autoApproved,
    required bool paired,
  }) {
    final theme = Theme.of(context);
    final onPressed = enabled ? () => _onPressed(is4k: is4k) : null;
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            // Two buttons side by side (Download and Stream) are both soft until the remote,
            // keyboard or mouse is on one, which then fills with the accent colour, so it's clear
            // which one OK or Enter will press (Windows and TV feedback, 2026-11-08). A single
            // button stays filled.
            child: paired
                ? FilledButton(onPressed: onPressed, style: _pairedButtonStyle(theme), child: Text(label))
                : FilledButton(onPressed: onPressed, child: Text(label)),
          ),
          if (!autoApproved)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                t.seerr.requestWaitsForApproval,
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
        ],
      ),
    );
  }

  Widget _seasonsList({required bool canNormal, required bool can4k}) {
    final all = {if (canNormal) ..._requestableNumbers(is4k: false), if (can4k) ..._requestableNumbers(is4k: true)};
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (all.length > 1)
          FocusRingRow(
            child: CheckboxListTile(
              title: Text(t.seerr.requestAllSeasonsLabel),
              value: _selectedSeasons.length == all.length && all.isNotEmpty,
              tristate: false,
              onChanged: (v) => _toggleAll(v ?? false, all),
            ),
          ),
        Flexible(
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: widget.seasons.length,
            itemBuilder: (context, index) {
              final season = widget.seasons[index];
              final requestable = all.contains(season.seasonNumber);
              // When a season cannot be requested in a mode this account can
              // use, say why for that mode (its name and Seerr's status).
              final notes = <String>[
                if (canNormal && !_requestableIn(season, is4k: false))
                  '${RequestLabels.normal()}: ${seerrStatusPresentation(mediaStatus: season.status).label}',
                if (can4k && !_requestableIn(season, is4k: true))
                  '${RequestLabels.alternative()}: ${seerrStatusPresentation(mediaStatus: season.status4k).label}',
              ];
              return FocusRingRow(
                child: CheckboxListTile(
                  title: Text(season.name),
                  subtitle: notes.isEmpty ? null : Text(notes.join('\n'), style: theme.textTheme.bodySmall),
                  value: requestable ? _selectedSeasons.contains(season.seasonNumber) : false,
                  onChanged: requestable ? (v) => _toggleSeason(season.seasonNumber, v ?? false) : null,
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _optionsStep(bool is4k) {
    final theme = Theme.of(context);
    final provider = context.read<SeerrProvider>();
    final label = is4k ? RequestLabels.alternative() : RequestLabels.normal();
    final selectableServers = _servers.length > 1 ? _servers : const <SeerrRequestServer>[];
    final autoApproved = provider.isAutoApproved(widget.item.mediaType, is4k: is4k);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        BottomSheetHeader(title: '$label — ${t.seerr.requestOptions}'),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              if (_loadingOptions)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                ),
              if (_optionsFailed)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(t.seerr.requestOptionsLoadFailed, style: theme.textTheme.bodySmall),
                ),
              if (!_loadingOptions && !_optionsFailed) ...[
                if (selectableServers.isNotEmpty)
                  _dropdown<int>(
                    label: t.seerr.requestOptionServer,
                    value: _serverId,
                    items: [for (final s in selectableServers) (s.id, s.name)],
                    onChanged: (v) async {
                      setState(() {
                        _serverId = v;
                        _profileId = null;
                        _rootFolder = null;
                        _tags = {};
                        _loadingOptions = true;
                      });
                      await _loadServerOptions(is4k: is4k);
                    },
                  ),
                if (_serverOptions.profiles.isNotEmpty)
                  _dropdown<int>(
                    label: t.seerr.requestOptionQuality,
                    value: _profileId,
                    items: [for (final p in _serverOptions.profiles) (p.id, p.name)],
                    onChanged: (v) async => setState(() => _profileId = v),
                  ),
                if (_serverOptions.rootFolders.isNotEmpty)
                  _dropdown<String>(
                    label: t.seerr.requestOptionFolder,
                    value: _rootFolder,
                    items: [for (final f in _serverOptions.rootFolders) (f, f)],
                    onChanged: (v) async => setState(() => _rootFolder = v),
                  ),
                if (_serverOptions.tags.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(t.seerr.requestOptionTags, style: theme.textTheme.labelLarge),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final tag in _serverOptions.tags)
                        // Feature 75: the app's own chip (filled when picked, accent ring when focused).
                        FocusableTabChip(
                          label: tag.label,
                          isSelected: _tags.contains(tag.id),
                          onSelect: () =>
                              setState(() => _tags.contains(tag.id) ? _tags.remove(tag.id) : _tags.add(tag.id)),
                        ),
                    ],
                  ),
                ],
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              TextButton(onPressed: () => setState(() => _optionsFor4k = null), child: Text(t.seerr.requestBack)),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  FilledButton(
                    onPressed: _loadingOptions
                        ? null
                        : () => _confirm(
                            is4k: is4k,
                            choices: SeerrRequestChoices(
                              serverId: _serverId,
                              profileId: _profileId,
                              rootFolder: _rootFolder,
                              tags: _tags.isEmpty ? null : (_tags.toList()..sort()),
                            ),
                          ),
                    child: Text(label),
                  ),
                  if (!autoApproved)
                    Text(
                      t.seerr.requestWaitsForApproval,
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// A "Default" or a choice; "Default" sends nothing (Seerr and the person's
  /// own override rule decide).
  Widget _dropdown<T>({
    required String label,
    required T? value,
    required List<(T, String)> items,
    required Future<void> Function(T?) onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: DropdownButtonFormField<T?>(
        key: ValueKey('$label-$value'),
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          DropdownMenuItem<T?>(value: null, child: Text(t.seerr.requestOptionDefault)),
          for (final (id, text) in items)
            DropdownMenuItem<T?>(
              value: id,
              child: Text(text, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (v) => onChanged(v),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.watch<SeerrProvider>();
    final kind = widget.item.mediaType;
    final optionsFor = _optionsFor4k;
    if (optionsFor != null) {
      return SafeArea(
        child: Padding(padding: const EdgeInsets.only(bottom: 16), child: _optionsStep(optionsFor)),
      );
    }

    final canNormal = provider.canRequest(kind);
    final can4k = provider.canRequest4k(kind);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            BottomSheetHeader(title: widget.item.title),
            if (_isTv)
              Flexible(
                child: _seasonsList(canNormal: canNormal, can4k: can4k),
              ),
            if (!canNormal && !can4k)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(t.seerr.noRequestPermission, style: theme.textTheme.bodyMedium),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_isTv && _selectedSeasons.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          t.seerr.requestSelectAtLeastOneSeason,
                          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
                        ),
                      ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (canNormal)
                          _requestButton(
                            label: RequestLabels.normal(),
                            is4k: false,
                            enabled: _canConfirm(is4k: false),
                            autoApproved: provider.isAutoApproved(kind),
                            paired: can4k,
                          ),
                        if (canNormal && can4k) const SizedBox(width: 12),
                        if (can4k)
                          _requestButton(
                            label: RequestLabels.alternative(),
                            is4k: true,
                            enabled: _canConfirm(is4k: true),
                            autoApproved: provider.isAutoApproved(kind, is4k: true),
                            paired: canNormal,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
