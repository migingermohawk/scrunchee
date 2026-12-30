/// One Radarr (movies) or Sonarr (TV) server as Seerr lists it for requests
/// (`GET /api/v1/service/radarr|sonarr`) - BACKLOG-AA90. [isDefault] and
/// [is4k] decide which server a plain request and a 4K request use.
class SeerrRequestServer {
  final int id;
  final String name;
  final bool isDefault;
  final bool is4k;
  final int? activeProfileId;
  final String? activeDirectory;
  final List<int> activeTags;

  const SeerrRequestServer({
    required this.id,
    required this.name,
    required this.isDefault,
    required this.is4k,
    this.activeProfileId,
    this.activeDirectory,
    this.activeTags = const [],
  });

  factory SeerrRequestServer.fromJson(Map<String, dynamic> json) => SeerrRequestServer(
    id: (json['id'] as num).toInt(),
    name: json['name'] as String? ?? '',
    isDefault: json['isDefault'] as bool? ?? false,
    is4k: json['is4k'] as bool? ?? false,
    activeProfileId: (json['activeProfileId'] as num?)?.toInt(),
    activeDirectory: json['activeDirectory'] as String?,
    activeTags: (json['activeTags'] as List?)?.whereType<num>().map((n) => n.toInt()).toList() ?? const [],
  );
}

class SeerrQualityProfile {
  final int id;
  final String name;
  const SeerrQualityProfile({required this.id, required this.name});
}

class SeerrTag {
  final int id;
  final String label;
  const SeerrTag({required this.id, required this.label});
}

/// What one server offers a request: quality profiles, root folders and tags
/// (`GET /api/v1/service/radarr|sonarr/{id}`).
class SeerrRequestServerOptions {
  final List<SeerrQualityProfile> profiles;
  final List<String> rootFolders;
  final List<SeerrTag> tags;

  const SeerrRequestServerOptions({this.profiles = const [], this.rootFolders = const [], this.tags = const []});

  factory SeerrRequestServerOptions.fromJson(Map<String, dynamic> json) => SeerrRequestServerOptions(
    profiles: (json['profiles'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .where((p) => p['id'] is num)
        .map((p) => SeerrQualityProfile(id: (p['id'] as num).toInt(), name: p['name'] as String? ?? '${p['id']}'))
        .toList(),
    rootFolders: (json['rootFolders'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map((f) => f['path'] as String?)
        .whereType<String>()
        .toList(),
    tags: (json['tags'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .where((t) => t['id'] is num)
        .map((t) => SeerrTag(id: (t['id'] as num).toInt(), label: t['label'] as String? ?? '${t['id']}'))
        .toList(),
  );
}

/// The choices an advanced request adds (BACKLOG-AA90). Null fields mean "do
/// not send": Seerr then uses the server default and, for a routed person,
/// their override rule.
class SeerrRequestChoices {
  final int? serverId;
  final int? profileId;
  final String? rootFolder;
  final List<int>? tags;

  const SeerrRequestChoices({this.serverId, this.profileId, this.rootFolder, this.tags});

  bool get isEmpty => serverId == null && profileId == null && rootFolder == null && (tags == null || tags!.isEmpty);
}
