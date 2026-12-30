import '../connection/connection.dart';
import '../models/jellyfin/jellyfin_public_user.dart';
import '../models/plex/plex_home_user.dart';
import '../services/storage_service.dart';
import 'profile.dart';
import 'profile_connection.dart';

/// Merge local profiles with virtual Plex Home profiles. Each Plex Home
/// user becomes a virtual profile attached to its `connectionId`. Home
/// users whose connection isn't registered are dropped — their profile
/// can't be activated until the parent account is re-added.
List<Profile> mergeLocalWithPlexHome({
  required List<Profile> locals,
  required Map<String, List<PlexHomeUser>> plexHomeByConnectionId,
  required Map<String, Connection> connectionsById,
  StorageService? storage,
}) {
  final out = <Profile>[for (final local in locals) _withLatestStoredLastUsed(local, storage)];
  for (final entry in plexHomeByConnectionId.entries) {
    final connectionId = entry.key;
    if (!connectionsById.containsKey(connectionId)) continue;
    for (final user in entry.value) {
      out.add(
        Profile.virtualPlexHome(
          connectionId: connectionId,
          homeUser: user,
          lastUsedAt: storage?.getProfileLastUsed(
            plexHomeProfileId(accountConnectionId: connectionId, homeUserUuid: user.uuid),
          ),
        ),
      );
    }
  }
  return sortProfilesByLastUsed(out);
}

/// Merge [profiles] (already local + Plex Home merged, per
/// [mergeLocalWithPlexHome]) with virtual Jellyfin-user profiles built from
/// [jellyfinPublicUsersByServer] — [JellyfinPublicUsersService]'s live cache,
/// keyed by `serverMachineId`.
///
/// Unlike Plex Home, a Jellyfin user may already have a manually-created
/// [LocalProfile] from the existing add-server flow (bound via a
/// [ProfileConnection] to a real [JellyfinConnection]) — [pcs] and
/// [connectionsById] let this skip building a duplicate virtual profile for
/// any `(serverMachineId, jellyfinUserId)` identity already represented
/// that way.
///
/// Critical: only [ProfileConnection] rows owned by a profile already in
/// [profiles] (i.e. a real local/Plex-Home row) count for de-dup. A virtual
/// Jellyfin-user profile mints its *own* [ProfileConnection] on first
/// activation (same identity, owned by its own deterministic id) — if that
/// row were allowed to de-dup against itself, the profile would vanish from
/// the very next merge right after activating, taking the active profile
/// (and its just-added server) down with it.
List<Profile> mergeLocalWithJellyfinUsers({
  required List<Profile> profiles,
  required Map<String, List<JellyfinPublicUser>> jellyfinPublicUsersByServer,
  required List<ProfileConnection> pcs,
  required Map<String, Connection> connectionsById,
  StorageService? storage,
}) {
  final realProfileIds = profiles.map((p) => p.id).toSet();
  final existingIdentityOwners = <(String, String), String>{};
  for (final pc in pcs) {
    if (!realProfileIds.contains(pc.profileId)) continue;
    if (connectionsById[pc.connectionId] case JellyfinConnection(:final serverMachineId, :final userId)) {
      existingIdentityOwners[(serverMachineId, userId)] = pc.profileId;
    }
  }

  final out = <Profile>[...profiles];
  for (final entry in jellyfinPublicUsersByServer.entries) {
    final serverMachineId = entry.key;
    String? baseUrl;
    String? accessToken;
    for (final conn in connectionsById.values) {
      if (conn is JellyfinConnection && conn.serverMachineId == serverMachineId) {
        baseUrl = conn.baseUrl;
        // Any already-authenticated connection to this server has a valid
        // token — the avatar image request just needs *a* working one, not
        // specifically the token belonging to the user in the picture.
        accessToken = conn.accessToken;
        break;
      }
    }
    // No connection left for this server (removed since the cache last
    // refreshed) — JellyfinPublicUsersService will drop it on its next
    // change event; skip for now rather than showing a dead entry.
    if (baseUrl == null) continue;

    for (final user in entry.value) {
      final identity = (serverMachineId, user.id);
      final existingOwnerId = existingIdentityOwners[identity];
      if (existingOwnerId != null) {
        // Already a real local profile — backfill its avatar from this live
        // /Users/Public data if it doesn't have one persisted, rather than
        // creating a duplicate virtual entry. Covers profiles created before
        // add_jellyfin_screen.dart started persisting avatarThumbUrl at
        // creation time (#29 follow-up: existing users still showed initials).
        final index = out.indexWhere((p) => p.id == existingOwnerId);
        if (index != -1) {
          final existing = out[index];
          if (existing.avatarThumbUrl == null || existing.avatarThumbUrl!.isEmpty) {
            final avatarUrl = user.avatarUrl(baseUrl, accessToken: accessToken);
            if (avatarUrl != null) {
              out[index] = existing.copyWith(avatarThumbUrl: avatarUrl);
            }
          }
        }
        continue;
      }
      out.add(
        Profile.virtualJellyfinUser(
          serverMachineId: serverMachineId,
          user: user,
          avatarUrl: user.avatarUrl(baseUrl, accessToken: accessToken),
          lastUsedAt: storage?.getProfileLastUsed(
            jellyfinUserProfileId(serverMachineId: serverMachineId, jellyfinUserId: user.id),
          ),
        ),
      );
    }
  }
  return out;
}

List<Profile> sortProfilesByLastUsed(List<Profile> profiles) {
  final indexed = profiles.indexed.toList();
  indexed.sort((a, b) {
    final aLastUsed = a.$2.lastUsedAt;
    final bLastUsed = b.$2.lastUsedAt;
    if (aLastUsed == null && bLastUsed == null) return a.$1.compareTo(b.$1);
    if (aLastUsed == null) return 1;
    if (bLastUsed == null) return -1;
    final byLastUsed = bLastUsed.compareTo(aLastUsed);
    if (byLastUsed != 0) return byLastUsed;
    return a.$1.compareTo(b.$1);
  });
  return [for (final entry in indexed) entry.$2];
}

Profile _withLatestStoredLastUsed(Profile profile, StorageService? storage) {
  final storedLastUsed = storage?.getProfileLastUsed(profile.id);
  final currentLastUsed = profile.lastUsedAt;
  final lastUsedAt = switch ((currentLastUsed, storedLastUsed)) {
    (null, final stored?) => stored,
    (final current?, null) => current,
    (final current?, final stored?) => stored.isAfter(current) ? stored : current,
    _ => null,
  };
  if (lastUsedAt == currentLastUsed) return profile;
  return profile.copyWith(lastUsedAt: lastUsedAt);
}
