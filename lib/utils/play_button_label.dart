import '../i18n/strings.g.dart';
import '../media/media_kind.dart';

/// What the title page's Play button says (UI-23).
///
/// [offsetMs] and [durationMs] belong to the movie or episode Play will start.
/// A show or season also names that episode ([season], [episode]). [short]
/// drops everything but the action, for a row too narrow for the rest.
String playButtonText({
  required MediaKind kind,
  int? season,
  int? episode,
  int? offsetMs,
  int? durationMs,
  bool short = false,
}) {
  final isResume = (offsetMs ?? 0) > 0;
  if (short) return isResume ? t.common.resume : t.common.play;

  final code = (kind == MediaKind.show || kind == MediaKind.season) && season != null && episode != null
      ? t.discover.playEpisode(season: season.toString(), episode: episode.toString())
      : null;
  if (!isResume) return code == null ? t.common.play : t.discover.playEpisodeLabel(episode: code);

  final timeLeft = _timeLeft(offsetMs!, durationMs);
  if (timeLeft == null) return code == null ? t.common.resume : t.discover.resumeEpisodeLabel(episode: code);
  return code == null
      ? t.discover.resumeTimeLeft(timeLeft: timeLeft)
      : t.discover.resumeEpisodeTimeLeft(episode: code, timeLeft: timeLeft);
}

/// Whole minutes left, or null when the duration is unknown or under a minute remains.
String? _timeLeft(int offsetMs, int? durationMs) {
  if (durationMs == null) return null;
  final total = (durationMs - offsetMs) ~/ Duration.millisecondsPerMinute;
  if (total < 1) return null;
  final hours = total ~/ Duration.minutesPerHour;
  final minutes = total % Duration.minutesPerHour;
  if (hours == 0) return t.discover.minutesLeft(minutes: minutes);
  if (minutes == 0) return t.discover.hoursLeft(hours: hours);
  return t.discover.hoursMinutesLeft(hours: hours, minutes: minutes);
}
