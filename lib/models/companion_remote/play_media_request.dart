/// "Play this title here" (Feature 57 / BACKLOG-J1): what a phone sends a TV or
/// desktop over the Companion Remote channel. Only ids and a position — never
/// a URL; the receiving device plays the title with its own sign-in.
class PlayMediaRequest {
  /// The media server the title lives on.
  final String serverId;

  /// The title's id on that server (a movie or an episode).
  final String itemId;

  /// Where to start, in milliseconds (the sender's exact position).
  final int positionMs;

  /// For messages on the receiving device ("Playing X").
  final String title;

  const PlayMediaRequest({required this.serverId, required this.itemId, required this.positionMs, required this.title});

  Map<String, dynamic> toData() => {'serverId': serverId, 'itemId': itemId, 'positionMs': positionMs, 'title': title};

  /// Null when [data] isn't a usable request (a missing or empty id).
  static PlayMediaRequest? fromData(Map<String, dynamic>? data) {
    if (data == null) return null;
    final serverId = data['serverId'];
    final itemId = data['itemId'];
    if (serverId is! String || serverId.isEmpty || itemId is! String || itemId.isEmpty) return null;
    final position = data['positionMs'];
    return PlayMediaRequest(
      serverId: serverId,
      itemId: itemId,
      positionMs: position is int && position > 0 ? position : 0,
      title: data['title'] is String ? data['title'] as String : '',
    );
  }
}
