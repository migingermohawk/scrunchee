import 'package:flutter/widgets.dart';

import '../../i18n/strings.g.dart';
import '../../utils/snackbar_helper.dart';
import 'watch_state_service.dart';

/// One snackbar for any [WatchStateResult]: the usual "Marked as watched",
/// the offline message when it was queued, and the names of any services
/// that failed ("Marked as watched · Trakt failed").
void showWatchStateResult(BuildContext context, WatchStateResult result, {required bool watched}) {
  if (result.isEmpty) {
    showAppSnackBar(context, t.watchState.nothingToMark);
    return;
  }
  if (result.queuedOffline) {
    showAppSnackBar(context, watched ? t.messages.markedAsWatchedOffline : t.messages.markedAsUnwatchedOffline);
    return;
  }
  final failed = result.failures.map((o) => o.displayName).join(', ');
  if (result.allFailed) {
    showErrorSnackBar(context, t.watchState.failed(services: failed));
    return;
  }
  final message = watched ? t.messages.markedAsWatched : t.messages.markedAsUnwatched;
  if (failed.isEmpty) {
    showSuccessSnackBar(context, message);
  } else {
    showAppSnackBar(context, t.watchState.partlyFailed(message: message, services: failed));
  }
}
