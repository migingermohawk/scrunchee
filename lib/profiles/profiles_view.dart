import 'dart:async';

import '../connection/connection.dart';
import '../connection/connection_registry.dart';
import '../models/jellyfin/jellyfin_public_user.dart';
import '../models/plex/plex_home_user.dart';
import '../services/storage_service.dart';
import 'jellyfin_public_users_service.dart';
import 'plex_home_service.dart';
import 'profile.dart';
import 'profile_connection.dart';
import 'profile_connection_registry.dart';
import 'profile_merge.dart';
import 'profile_registry.dart';

/// Snapshot for picker / manage-profiles UIs: every visible profile
/// (local rows from [ProfileRegistry] + virtual Plex Home profiles built
/// from [PlexHomeService]'s live cache) plus the data needed to render
/// per-profile connection chips.
class ProfilesView {
  final List<Profile> profiles;

  /// Per-profile borrowed connections. Does **not** include the Plex Home
  /// parent — that's implicit via [Profile.parentConnectionId]. Plex Home
  /// profiles can have entries here too (e.g. borrowed Jellyfin servers).
  final Map<String, List<ProfileConnection>> connectionsByProfile;

  final Map<String, Connection> connectionsById;

  const ProfilesView({required this.profiles, required this.connectionsByProfile, required this.connectionsById});

  static const empty = ProfilesView(profiles: [], connectionsByProfile: {}, connectionsById: {});
}

/// Join-table rows that should be shown as explicit, user-manageable
/// connections for [profile].
///
/// Plex Home profiles own their parent account implicitly through
/// [Profile.parentConnectionId]. A parent [ProfileConnection] row may still
/// exist as a token cache, but UI should not render it as a removable
/// borrowed connection.
List<ProfileConnection> visibleProfileConnections(Profile profile, List<ProfileConnection> pcs) {
  final parentId = profile.parentConnectionId;
  if (!profile.isPlexHome || parentId == null) return pcs;
  return pcs.where((pc) => pc.connectionId != parentId).toList();
}

/// Combine [ProfileRegistry], [ProfileConnectionRegistry],
/// [ConnectionRegistry], [PlexHomeService], and [JellyfinPublicUsersService]
/// into a single stream. Plex Home and Jellyfin-user profiles are both
/// constructed on the fly from their respective live caches; neither is
/// ever persisted as a Profile row.
Stream<ProfilesView> watchProfilesView({
  required ProfileRegistry profiles,
  required ProfileConnectionRegistry profileConnections,
  required ConnectionRegistry connections,
  required PlexHomeService plexHome,
  required JellyfinPublicUsersService jellyfinPublicUsers,
  StorageService? storage,
}) {
  return _combineLatest5<
    List<Profile>,
    List<ProfileConnection>,
    List<Connection>,
    Map<String, List<PlexHomeUser>>,
    Map<String, List<JellyfinPublicUser>>,
    ProfilesView
  >(
    profiles.watchProfiles(),
    profileConnections.watchAll(),
    connections.watchConnections(),
    plexHome.stream,
    jellyfinPublicUsers.stream,
    (locals, pcs, conns, homes, jellyfinUsers) => _build(
      locals: locals,
      pcs: pcs,
      conns: conns,
      homes: homes,
      jellyfinUsersByServer: jellyfinUsers,
      storage: storage,
    ),
  );
}

ProfilesView _build({
  required List<Profile> locals,
  required List<ProfileConnection> pcs,
  required List<Connection> conns,
  required Map<String, List<PlexHomeUser>> homes,
  required Map<String, List<JellyfinPublicUser>> jellyfinUsersByServer,
  required StorageService? storage,
}) {
  final connectionsById = {for (final c in conns) c.id: c};
  final withPlexHome = mergeLocalWithPlexHome(
    locals: locals,
    plexHomeByConnectionId: homes,
    connectionsById: connectionsById,
    storage: storage,
  );
  final all = sortProfilesByLastUsed(
    mergeLocalWithJellyfinUsers(
      profiles: withPlexHome,
      jellyfinPublicUsersByServer: jellyfinUsersByServer,
      pcs: pcs,
      connectionsById: connectionsById,
      storage: storage,
    ),
  );
  return ProfilesView(profiles: all, connectionsByProfile: _groupByProfile(pcs), connectionsById: connectionsById);
}

Map<String, List<ProfileConnection>> _groupByProfile(List<ProfileConnection> pcs) {
  final out = <String, List<ProfileConnection>>{};
  for (final pc in pcs) {
    out.putIfAbsent(pc.profileId, () => []).add(pc);
  }
  return out;
}

/// Lightweight `combineLatest5` — emits the combined value once each input
/// has produced a value, then on every subsequent tick from any input.
Stream<R> _combineLatest5<A, B, C, D, E, R>(
  Stream<A> a,
  Stream<B> b,
  Stream<C> c,
  Stream<D> d,
  Stream<E> e,
  R Function(A, B, C, D, E) combine,
) {
  late StreamController<R> controller;
  StreamSubscription<A>? subA;
  StreamSubscription<B>? subB;
  StreamSubscription<C>? subC;
  StreamSubscription<D>? subD;
  StreamSubscription<E>? subE;
  A? lastA;
  B? lastB;
  C? lastC;
  D? lastD;
  E? lastE;
  var hasA = false, hasB = false, hasC = false, hasD = false, hasE = false;

  void emit() {
    if (hasA && hasB && hasC && hasD && hasE) {
      controller.add(combine(lastA as A, lastB as B, lastC as C, lastD as D, lastE as E));
    }
  }

  controller = StreamController<R>(
    onListen: () {
      subA = a.listen((v) {
        lastA = v;
        hasA = true;
        emit();
      }, onError: controller.addError);
      subB = b.listen((v) {
        lastB = v;
        hasB = true;
        emit();
      }, onError: controller.addError);
      subC = c.listen((v) {
        lastC = v;
        hasC = true;
        emit();
      }, onError: controller.addError);
      subD = d.listen((v) {
        lastD = v;
        hasD = true;
        emit();
      }, onError: controller.addError);
      subE = e.listen((v) {
        lastE = v;
        hasE = true;
        emit();
      }, onError: controller.addError);
    },
    onCancel: () async {
      await subA?.cancel();
      await subB?.cancel();
      await subC?.cancel();
      await subD?.cancel();
      await subE?.cancel();
      await controller.close();
    },
  );
  return controller.stream;
}
