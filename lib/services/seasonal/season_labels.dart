import '../../i18n/strings.g.dart';
import 'seasons.dart';

/// The season's name as the plugin's dropdown shows it ("Bonfire Night").
extension SeasonLabel on Season {
  String get label => switch (this) {
    Season.newYear => t.seasons.newYear,
    Season.valentines => t.seasons.valentines,
    Season.easter => t.seasons.easter,
    Season.summer => t.seasons.summer,
    Season.halloween => t.seasons.halloween,
    Season.bonfire => t.seasons.bonfire,
    Season.christmas => t.seasons.christmas,
  };
}
