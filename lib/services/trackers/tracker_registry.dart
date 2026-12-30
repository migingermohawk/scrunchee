import 'package:flutter/foundation.dart';

import '../scrob/scrob_tracker.dart';
import '../trakt/trakt_tracker.dart';
import 'simkl/simkl_tracker.dart';
import 'tracker.dart';
import 'tracker_constants.dart';

/// The one place a tracker is registered (Feature 41). Adding a tracker =
/// implement [Tracker] (plus [RateableTracker]/[LiveScrobbler]/
/// [ThresholdScrobbler] as it supports), add a [TrackerService] value, and
/// list it here — settings, fan-out and playback pick it up from this list.
class TrackerRegistry {
  TrackerRegistry._();

  static List<Tracker>? _debugOverride;

  static List<Tracker> get all =>
      _debugOverride ?? [SimklTracker.instance, TraktTracker.instance, ScrobTracker.instance];

  static Tracker? byService(TrackerService service) => all.where((t) => t.service == service).firstOrNull;

  @visibleForTesting
  static void debugOverride(List<Tracker>? trackers) => _debugOverride = trackers;
}
