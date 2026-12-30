import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import '../models/jellyfin/jellyfin_public_user.dart';
import '../models/plex/plex_home_user.dart';

part 'profile.freezed.dart';

/// Top-level profile — the user-facing identity in the app.
///
/// Three kinds:
/// - [LocalProfile]: a Scrunchee-only profile created by the user. May have
///   an optional 4-digit PIN.
/// - [PlexHomeProfile]: auto-surfaced from a connected Plex account's
///   Home users. PIN protection is handled server-side by Plex via the
///   `/home/users/{uuid}/switch` flow — `pinHash` is unused.
/// - [JellyfinUserProfile]: auto-surfaced from an already-known Jellyfin
///   server's `/Users/Public` list. Unlike Plex Home, Jellyfin has no
///   account-level connection to hang a lightweight "switch" off — the
///   first activation of one of these mints a brand-new [JellyfinConnection]
///   via a real login (empty-password `AuthenticateByName` when
///   [jellyfinHasPassword] is false, otherwise a password/Quick Connect
///   prompt) and from then on behaves exactly like a [LocalProfile] with one
///   Jellyfin connection — see `ActiveProfileBinder._bindJellyfinUser`.
///
/// A profile owns 1+ connections via the `profile_connections` join table.
/// The join row carries the per-profile user-level token used to talk to
/// each connection.
@freezed
sealed class Profile with _$Profile {
  const Profile._();

  const factory Profile.local({
    required String id,
    required String displayName,
    String? avatarThumbUrl,

    /// Hashed PIN if set. The raw PIN is never persisted; see [computePinHash].
    String? pinHash,
    @Default(0) int sortOrder,
    required DateTime createdAt,
    DateTime? lastUsedAt,
  }) = LocalProfile;

  const factory Profile.plexHome({
    required String id,
    required String displayName,
    String? avatarThumbUrl,

    /// The parent Plex account's connection id.
    String? parentConnectionId,

    /// The Plex Home user UUID. Used by the active-profile binder to call
    /// `/home/users/{uuid}/switch`.
    String? plexHomeUserUuid,
    @Default(false) bool plexRestricted,
    @Default(false) bool plexAdmin,

    /// Plex's `protected` flag — true when the home user has a PIN that must
    /// be entered before `/home/users/{uuid}/switch` will succeed.
    @Default(false) bool plexProtected,
    @Default(0) int sortOrder,
    required DateTime createdAt,
    DateTime? lastUsedAt,
  }) = PlexHomeProfile;

  const factory Profile.jellyfinUser({
    required String id,
    required String displayName,
    String? avatarThumbUrl,

    /// Machine id of the Jellyfin server this user belongs to (stable across
    /// baseUrl/IP changes). Used to find a current `baseUrl` to authenticate
    /// against via any of that server's already-known connections.
    required String serverMachineId,

    /// The Jellyfin user id (UUID) this profile represents.
    required String jellyfinUserId,

    /// Whether this user's Jellyfin account has a password set
    /// (`/Users/Public`'s `HasPassword`). `false` means first activation can
    /// authenticate directly with an empty password — no prompt needed.
    @Default(false) bool jellyfinHasPassword,
    @Default(0) int sortOrder,
    required DateTime createdAt,
    DateTime? lastUsedAt,
  }) = JellyfinUserProfile;

  /// Construct an in-memory virtual `Profile` for a Plex Home user. These
  /// are never persisted — Plex owns the Home user list, so the picker
  /// reads them live from [PlexHomeService] and merges them with the local
  /// rows from `ProfileRegistry`.
  factory Profile.virtualPlexHome({
    required String connectionId,
    required PlexHomeUser homeUser,
    DateTime? lastUsedAt,
  }) => Profile.plexHome(
    id: plexHomeProfileId(accountConnectionId: connectionId, homeUserUuid: homeUser.uuid),
    displayName: homeUser.displayName,
    avatarThumbUrl: homeUser.thumb.isNotEmpty ? homeUser.thumb : null,
    parentConnectionId: connectionId,
    plexHomeUserUuid: homeUser.uuid,
    plexRestricted: homeUser.restricted,
    plexAdmin: homeUser.admin,
    plexProtected: homeUser.protected,
    sortOrder: homeUser.admin ? 0 : 1,
    createdAt: DateTime.fromMillisecondsSinceEpoch(0),
    lastUsedAt: lastUsedAt,
  );

  /// Construct an in-memory virtual `Profile` for a Jellyfin public user.
  /// These are never persisted — `JellyfinPublicUsersService` owns the live
  /// list, the picker reads it and merges with local rows from
  /// `ProfileRegistry`, same as [virtualPlexHome].
  factory Profile.virtualJellyfinUser({
    required String serverMachineId,
    required JellyfinPublicUser user,
    String? avatarUrl,
    DateTime? lastUsedAt,
  }) => Profile.jellyfinUser(
    id: jellyfinUserProfileId(serverMachineId: serverMachineId, jellyfinUserId: user.id),
    displayName: user.name,
    avatarThumbUrl: avatarUrl,
    serverMachineId: serverMachineId,
    jellyfinUserId: user.id,
    jellyfinHasPassword: user.hasPassword,
    createdAt: DateTime.fromMillisecondsSinceEpoch(0),
    lastUsedAt: lastUsedAt,
  );

  factory Profile.fromRow({
    required String id,
    required String kind,
    required String displayName,
    required String? avatarThumbUrl,
    required Map<String, Object?> json,
    required int sortOrder,
    required DateTime createdAt,
    required DateTime? lastUsedAt,
  }) {
    final parsedKind = ProfileKind.fromId(kind);
    return switch (parsedKind) {
      ProfileKind.local => Profile.local(
        id: id,
        displayName: displayName,
        avatarThumbUrl: avatarThumbUrl,
        pinHash: json['pinHash'] as String?,
        sortOrder: sortOrder,
        createdAt: createdAt,
        lastUsedAt: lastUsedAt,
      ),
      ProfileKind.plexHome => Profile.plexHome(
        id: id,
        displayName: displayName,
        avatarThumbUrl: avatarThumbUrl,
        parentConnectionId: json['parentConnectionId'] as String?,
        plexRestricted: json['restricted'] as bool? ?? false,
        plexAdmin: json['admin'] as bool? ?? false,
        plexProtected: (json['protected'] as bool?) ?? (json['hasPassword'] as bool? ?? false),
        sortOrder: sortOrder,
        createdAt: createdAt,
        lastUsedAt: lastUsedAt,
      ),
      // Never actually persisted (see class doc) — handled defensively for
      // the same reason plexHome is: a stray row shouldn't crash parsing.
      ProfileKind.jellyfinUser => Profile.jellyfinUser(
        id: id,
        displayName: displayName,
        avatarThumbUrl: avatarThumbUrl,
        serverMachineId: json['serverMachineId'] as String? ?? '',
        jellyfinUserId: json['jellyfinUserId'] as String? ?? '',
        jellyfinHasPassword: json['hasPassword'] as bool? ?? false,
        sortOrder: sortOrder,
        createdAt: createdAt,
        lastUsedAt: lastUsedAt,
      ),
    };
  }

  bool get isLocal => this is LocalProfile;
  bool get isPlexHome => this is PlexHomeProfile;
  bool get isJellyfinUser => this is JellyfinUserProfile;

  ProfileKind get kind => switch (this) {
    LocalProfile() => ProfileKind.local,
    PlexHomeProfile() => ProfileKind.plexHome,
    JellyfinUserProfile() => ProfileKind.jellyfinUser,
  };

  /// True when entering this profile requires user-supplied credentials.
  ///
  /// Locals: gated by their own [pinHash].
  /// Plex Home: gated by Plex's own protected flag (`plexProtected`).
  /// Jellyfin user: gated by the account's own password (`jellyfinHasPassword`)
  /// — there's no separate app-level PIN for these, the server password
  /// itself is the gate.
  bool get isPinProtected => switch (this) {
    LocalProfile(:final pinHash) => pinHash != null && pinHash.isNotEmpty,
    PlexHomeProfile(:final plexProtected) => plexProtected,
    JellyfinUserProfile(:final jellyfinHasPassword) => jellyfinHasPassword,
  };

  /// Hashed PIN, only set for [LocalProfile]. Returns null otherwise.
  String? get pinHash => switch (this) {
    LocalProfile(:final pinHash) => pinHash,
    PlexHomeProfile() => null,
    JellyfinUserProfile() => null,
  };

  /// Parent Plex account connection id, only set for [PlexHomeProfile].
  /// [JellyfinUserProfile] has no equivalent — it activates via
  /// `ActiveProfileBinder`'s normal join-row path, not an implicit parent.
  String? get parentConnectionId => switch (this) {
    LocalProfile() => null,
    PlexHomeProfile(:final parentConnectionId) => parentConnectionId,
    JellyfinUserProfile() => null,
  };

  /// Plex Home user UUID, only set for [PlexHomeProfile].
  String? get plexHomeUserUuid => switch (this) {
    LocalProfile() => null,
    PlexHomeProfile(:final plexHomeUserUuid) => plexHomeUserUuid,
    JellyfinUserProfile() => null,
  };

  bool get plexRestricted => switch (this) {
    LocalProfile() => false,
    PlexHomeProfile(:final plexRestricted) => plexRestricted,
    JellyfinUserProfile() => false,
  };

  bool get plexAdmin => switch (this) {
    LocalProfile() => false,
    PlexHomeProfile(:final plexAdmin) => plexAdmin,
    JellyfinUserProfile() => false,
  };

  bool get plexProtected => switch (this) {
    LocalProfile() => false,
    PlexHomeProfile(:final plexProtected) => plexProtected,
    JellyfinUserProfile() => false,
  };

  /// Jellyfin server machine id, only set for [JellyfinUserProfile].
  String? get jellyfinServerMachineId => switch (this) {
    LocalProfile() => null,
    PlexHomeProfile() => null,
    JellyfinUserProfile(:final serverMachineId) => serverMachineId,
  };

  /// Jellyfin user id, only set for [JellyfinUserProfile].
  String? get jellyfinUserIdOrNull => switch (this) {
    LocalProfile() => null,
    PlexHomeProfile() => null,
    JellyfinUserProfile(:final jellyfinUserId) => jellyfinUserId,
  };

  bool get jellyfinHasPasswordOrFalse => switch (this) {
    LocalProfile() => false,
    PlexHomeProfile() => false,
    JellyfinUserProfile(:final jellyfinHasPassword) => jellyfinHasPassword,
  };

  Map<String, Object?> toConfigJson() => switch (this) {
    LocalProfile(:final pinHash) => {'pinHash': pinHash},
    PlexHomeProfile(:final parentConnectionId, :final plexRestricted, :final plexAdmin, :final plexProtected) => {
      'parentConnectionId': parentConnectionId,
      'restricted': plexRestricted,
      'admin': plexAdmin,
      'protected': plexProtected,
    },
    JellyfinUserProfile(:final serverMachineId, :final jellyfinUserId, :final jellyfinHasPassword) => {
      'serverMachineId': serverMachineId,
      'jellyfinUserId': jellyfinUserId,
      'hasPassword': jellyfinHasPassword,
    },
  };
}

enum ProfileKind {
  local,
  plexHome,
  jellyfinUser;

  String get id => switch (this) {
    ProfileKind.local => 'local',
    ProfileKind.plexHome => 'plex_home',
    ProfileKind.jellyfinUser => 'jellyfin_user',
  };

  static ProfileKind fromId(String id) => switch (id) {
    'local' => ProfileKind.local,
    'plex_home' => ProfileKind.plexHome,
    'jellyfin_user' => ProfileKind.jellyfinUser,
    _ => throw ArgumentError('Unknown ProfileKind id: $id'),
  };
}

/// Salted SHA-256 of the PIN. The salt is fixed (per-app) — this is a
/// social-barrier hash, not real authentication. The threat model is
/// "kid bypassing parent's profile", not "adversary with device access".
const _pinSalt = 'scrunchee-app-profile-pin-v1';

String computePinHash(String rawPin) {
  final digest = sha256.convert(utf8.encode('$_pinSalt:$rawPin'));
  return digest.toString();
}

bool verifyPin(String rawPin, String hash) {
  return computePinHash(rawPin) == hash;
}

/// Deterministic id for a Plex Home profile so re-discovery is idempotent.
String plexHomeProfileId({required String accountConnectionId, required String homeUserUuid}) {
  return 'plex-home-$accountConnectionId-$homeUserUuid';
}

/// Anchor on the trailing home-user uuid — `accountConnectionId` may contain
/// hyphens, so a `lastIndexOf('-')` would slice inside a dashed uuid. The
/// `$` anchor resolves ambiguous hyphens: an earlier candidate split only
/// wins if the remainder is exactly one uuid.
///
/// Real plex.tv `/api/v2/home/users` uuids are 16-char plain hex
/// (e.g. `7b4af7a9f26254bd`); the 36-char dashed RFC-4122 shape is kept as a
/// defensive alternate.
final RegExp _trailingHomeUserUuidPattern = RegExp(
  r'-([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}|[0-9a-fA-F]{16})$',
);

/// Inverse of [plexHomeProfileId]. Returns `null` if [id] doesn't match the
/// `plex-home-{accountConnectionId}-{homeUserUuid}` shape.
({String accountConnectionId, String homeUserUuid})? parsePlexHomeProfileId(String id) {
  const prefix = 'plex-home-';
  if (!id.startsWith(prefix)) return null;
  final rest = id.substring(prefix.length);
  final match = _trailingHomeUserUuidPattern.firstMatch(rest);
  if (match == null) return null;
  final accountId = rest.substring(0, match.start);
  if (accountId.isEmpty) return null;
  return (accountConnectionId: accountId, homeUserUuid: match.group(1)!);
}

/// Deterministic id for a Jellyfin virtual-user profile so re-discovery is
/// idempotent — same shape and reasoning as [plexHomeProfileId].
String jellyfinUserProfileId({required String serverMachineId, required String jellyfinUserId}) {
  return 'jellyfin-user-$serverMachineId-$jellyfinUserId';
}

/// Jellyfin user ids are plain 32-char hex UUIDs (no dashes), so — unlike
/// Plex's dashed-or-16-hex home-user uuids — there's no ambiguity requiring
/// a trailing-anchor regex: split on the last hyphen before a 32-hex-char
/// tail.
final RegExp _trailingJellyfinUserIdPattern = RegExp(r'-([0-9a-fA-F]{32})$');

/// Inverse of [jellyfinUserProfileId]. Returns `null` if [id] doesn't match
/// the `jellyfin-user-{serverMachineId}-{jellyfinUserId}` shape.
({String serverMachineId, String jellyfinUserId})? parseJellyfinUserProfileId(String id) {
  const prefix = 'jellyfin-user-';
  if (!id.startsWith(prefix)) return null;
  final rest = id.substring(prefix.length);
  final match = _trailingJellyfinUserIdPattern.firstMatch(rest);
  if (match == null) return null;
  final serverMachineId = rest.substring(0, match.start);
  if (serverMachineId.isEmpty) return null;
  return (serverMachineId: serverMachineId, jellyfinUserId: match.group(1)!);
}
