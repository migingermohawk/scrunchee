import 'dart:io';

import 'package:flutter/material.dart';

import '../../i18n/strings.g.dart';
import '../../services/scrunch_sync_service.dart';
import '../../utils/platform_detector.dart';
import 'about_screen.dart';
import 'backup_settings_screen.dart';
import 'external_player_screen.dart';
import 'scrob_tracker_settings_screen.dart';
import 'subtitle_styling_screen.dart';

/// One setting on a settings page, for search: its name, the plugin setting that can hide it, the
/// devices it shows on, and the sub-page it lives on when it isn't on the page itself.
///
/// [description] is the fixed text the row shows under its name (never its current value).
class SettingsRowDef {
  final String Function() title;
  final String Function()? description;
  final String? managedField;
  final bool Function(BuildContext context)? isAvailable;
  final WidgetBuilder? page;
  final String Function()? pageTitle;

  const SettingsRowDef({
    required this.title,
    this.description,
    this.managedField,
    this.isAvailable,
    this.page,
    this.pageTitle,
  });
}

/// The settings on each page, keyed by the page's id in `settingsAreas`, so search can find a single
/// setting. Rows that only show in a particular state (downloads off, a given update channel or
/// player) are left out, so search never finds a setting the page is not showing.
final Map<String, List<SettingsRowDef>> settingsRowsByDestination = {
  'display': [
    SettingsRowDef(
      title: () => t.settings.focusGlow,
      description: () => t.settings.focusGlowDescription,
      managedField: ScrunchManagedField.focusGlow,
      isAvailable: (context) => (PlatformDetector.isTV() || PlatformDetector.isDesktopOS()),
    ),
    SettingsRowDef(
      title: () => t.settings.showEpisodeNumberOnCards,
      description: () => t.settings.showEpisodeNumberOnCardsDescription,
    ),
    SettingsRowDef(
      title: () => t.settings.showSeasonPostersOnTabs,
      description: () => t.settings.showSeasonPostersOnTabsDescription,
      isAvailable: (context) => (!PlatformDetector.isTV()),
    ),
    SettingsRowDef(
      title: () => t.settings.splashScreen,
      description: () => t.settings.splashScreenDescription,
      managedField: ScrunchManagedField.splashScreen,
    ),
    SettingsRowDef(title: () => t.settings.splashScreenDuration, managedField: ScrunchManagedField.splashScreen),
    SettingsRowDef(title: () => t.settings.language),
    SettingsRowDef(title: () => t.settings.libraryDensity),
    SettingsRowDef(title: () => t.settings.rowItemLimit, managedField: ScrunchManagedField.rowItemLimit),
    SettingsRowDef(title: () => t.settings.rowDensity),
    SettingsRowDef(title: () => t.settings.viewMode),
    SettingsRowDef(title: () => t.settings.episodePosterMode),
    SettingsRowDef(
      title: () => t.settings.focusPopOut,
      description: () => t.settings.focusPopOutDescription,
      managedField: ScrunchManagedField.focusPopOut,
      isAvailable: (context) => (PlatformDetector.isTV() || PlatformDetector.isDesktopOS()),
    ),
    SettingsRowDef(
      title: () => t.settings.focusPopOutSize,
      managedField: ScrunchManagedField.focusPopOut,
      isAvailable: (context) => (PlatformDetector.isTV() || PlatformDetector.isDesktopOS()),
    ),
  ],
  'window': [
    SettingsRowDef(
      title: () => t.settings.startInFullscreen,
      description: () => t.settings.startInFullscreenDescription,
    ),
    SettingsRowDef(
      title: () => t.settings.exitFullscreenOnPlayerClose,
      description: () => t.settings.exitFullscreenOnPlayerCloseDescription,
    ),
  ],
  'content': [
    SettingsRowDef(
      title: () => t.settings.liveTvDefaultFavorites,
      description: () => t.settings.liveTvDefaultFavoritesDescription,
      managedField: ScrunchManagedField.contentDefaults,
    ),
    SettingsRowDef(
      title: () => t.settings.hideSpoilers,
      description: () => t.settings.hideSpoilersDescription,
      managedField: ScrunchManagedField.contentDefaults,
    ),
    SettingsRowDef(
      title: () => t.settings.hideWatchedContent,
      description: () => t.settings.hideWatchedScope.description,
      managedField: ScrunchManagedField.contentDefaults,
    ),
    SettingsRowDef(
      title: () => t.settings.hideNotInterestedEverywhere,
      description: () => t.settings.hideNotInterestedEverywhereDescription,
      managedField: ScrunchManagedField.contentDefaults,
    ),
    SettingsRowDef(
      title: () => t.settings.discoveryRestrictions,
      description: () => t.settings.discoveryRestrictionsDescription,
      managedField: ScrunchManagedField.contentDefaults,
    ),
    SettingsRowDef(
      title: () => t.settings.seasonalRows,
      description: () => t.settings.seasonalRowsDescription,
      managedField: ScrunchManagedField.seasonal,
    ),
    SettingsRowDef(
      title: () => t.settings.seasonalRequestRows,
      description: () => t.settings.seasonalRequestRowsDescription,
      managedField: ScrunchManagedField.seasonal,
    ),
    SettingsRowDef(
      title: () => t.settings.seasonalEffects,
      description: () => t.settings.seasonalEffectsDescription,
      managedField: ScrunchManagedField.seasonal,
    ),
    SettingsRowDef(
      title: () => t.settings.autoHidePerformanceOverlay,
      description: () => t.settings.autoHidePerformanceOverlayDescription,
    ),
    SettingsRowDef(title: () => t.settings.episodeAction, managedField: ScrunchManagedField.contentDefaults),
  ],
  'tag_rules': [
    SettingsRowDef(title: () => t.settings.showBadges, managedField: ScrunchManagedField.mediaSourceBadges),
    SettingsRowDef(title: () => t.settings.badgePosition, managedField: ScrunchManagedField.mediaSourceBadges),
    SettingsRowDef(title: () => t.settings.addTagRule, managedField: ScrunchManagedField.tagRules),
  ],
  'home_screen': [
    SettingsRowDef(
      title: () => t.settings.showHeroSection,
      description: () => t.settings.showHeroSectionDescription,
      isAvailable: (context) => (!PlatformDetector.isTV()),
    ),
    SettingsRowDef(title: () => t.settings.useGlobalHubs, description: () => t.settings.useGlobalHubsDescription),
    SettingsRowDef(
      title: () => t.settings.showServerNameOnHubs,
      description: () => t.settings.showServerNameOnHubsDescription,
    ),
    SettingsRowDef(title: () => t.settings.continueWatchingAction),
  ],
  'navigation': [
    SettingsRowDef(
      title: () => t.settings.reorderNavTabs,
      description: () => t.settings.reorderNavTabsDescription,
      managedField: ScrunchManagedField.mainNavTabOrder,
    ),
    SettingsRowDef(
      title: () => t.settings.forceTvMode,
      description: () => t.settings.forceTvModeDescription,
      isAvailable: (context) => (Platform.isAndroid || PlatformDetector.isDesktopOS()),
    ),
    SettingsRowDef(
      title: () => t.settings.keepNavOnContentPages,
      description: () => t.settings.keepNavOnContentPagesDescription,
      managedField: ScrunchManagedField.keepNavOnContentPages,
    ),
    SettingsRowDef(
      title: () => t.settings.alwaysKeepSidebarOpen,
      description: () => t.settings.alwaysKeepSidebarOpenDescription,
      isAvailable: (context) => (PlatformDetector.shouldUseSideNavigation(context)),
    ),
    SettingsRowDef(
      title: () => t.settings.groupLibrariesByServer,
      description: () => t.settings.groupLibrariesByServerDescription,
      isAvailable: (context) => (PlatformDetector.shouldUseSideNavigation(context)),
    ),
    SettingsRowDef(
      title: () => t.settings.flatLibraryNavigation,
      description: () => t.settings.flatLibraryNavigationDescription,
    ),
    SettingsRowDef(
      title: () => t.libraries.libraryTabSettings,
      description: () => t.settings.libraryTabSettingsDescription,
      managedField: ScrunchManagedField.libraryTabOrder,
    ),
    SettingsRowDef(
      title: () => t.settings.showHiddenLibrariesSection,
      description: () => t.settings.showHiddenLibrariesSectionDescription,
      isAvailable: (context) => (PlatformDetector.shouldUseSideNavigation(context)),
    ),
    SettingsRowDef(
      title: () => t.settings.showNavBarLabels,
      description: () => t.settings.showNavBarLabelsDescription,
      isAvailable: (context) => (!PlatformDetector.shouldUseSideNavigation(context)),
    ),
    SettingsRowDef(
      title: () => t.settings.showUnwatchedCount,
      description: () => t.settings.showUnwatchedCountDescription,
    ),
    SettingsRowDef(
      title: () => t.settings.clock,
      description: () => t.settings.clockDescription,
      managedField: ScrunchManagedField.clock,
      isAvailable: (context) => (PlatformDetector.isTV()),
    ),
    SettingsRowDef(
      title: () => t.settings.clock24Hour,
      description: () => t.settings.clock24HourDescription,
      managedField: ScrunchManagedField.clock,
      isAvailable: (context) => (PlatformDetector.isTV()),
    ),
    SettingsRowDef(title: () => t.settings.startupSection),
    SettingsRowDef(title: () => t.settings.emptySearchRows, managedField: ScrunchManagedField.searchRows),
    SettingsRowDef(
      title: () => t.settings.keepRecentSearches,
      description: () => t.settings.keepRecentSearchesDescription,
      managedField: ScrunchManagedField.recentSearches,
    ),
    SettingsRowDef(
      title: () => t.settings.navigationStyle,
      managedField: ScrunchManagedField.navigationStyle,
      isAvailable: (context) => (PlatformDetector.shouldUseSideNavigation(context)),
    ),
  ],
  'player': [
    SettingsRowDef(title: () => t.settings.playerBackend, isAvailable: (context) => (Platform.isAndroid)),
    SettingsRowDef(title: () => t.externalPlayer.title),
    SettingsRowDef(
      title: () => t.externalPlayer.useExternalPlayer,
      description: () => t.externalPlayer.useExternalPlayerDescription,
      pageTitle: () => t.externalPlayer.title,
      page: (_) => const ExternalPlayerScreen(),
    ),
    SettingsRowDef(
      title: () => t.externalPlayer.addCustomPlayer,
      pageTitle: () => t.externalPlayer.title,
      page: (_) => const ExternalPlayerScreen(),
    ),
    SettingsRowDef(title: () => t.settings.hardwareDecoding, description: () => t.settings.hardwareDecodingDescription),
    SettingsRowDef(
      title: () => t.settings.autoPip,
      description: () => t.settings.autoPipDescription,
      isAvailable: (context) => (PlatformDetector.supportsPictureInPicture()),
    ),
    SettingsRowDef(
      title: () => t.settings.matchContentFrameRate,
      description: () => t.settings.matchContentFrameRateDescription,
      isAvailable: (context) => (Platform.isAndroid),
    ),
    SettingsRowDef(
      title: () => t.settings.matchRefreshRate,
      description: () => t.settings.matchRefreshRateDescription,
      isAvailable: (context) => (Platform.isWindows),
    ),
    SettingsRowDef(
      title: () => t.settings.matchDynamicRange,
      description: () => t.settings.matchDynamicRangeDescription,
      isAvailable: (context) => (Platform.isWindows),
    ),
    SettingsRowDef(
      title: () => t.settings.audioPassthrough,
      description: () => t.settings.audioPassthroughDescription,
      isAvailable: (context) => (PlatformDetector.supportsAudioPassthrough()),
    ),
    SettingsRowDef(title: () => t.settings.bufferSize),
    SettingsRowDef(title: () => t.settings.defaultQualityTitle),
  ],
  'behavior': [
    SettingsRowDef(
      title: () => t.settings.showCompanionRemote,
      description: () => t.settings.showCompanionRemoteDescription,
      managedField: ScrunchManagedField.showCompanionRemote,
    ),
    SettingsRowDef(
      title: () => t.settings.companionRemoteServer,
      description: () => t.settings.companionRemoteServerDescription,
      managedField: ScrunchManagedField.companionRemoteHost,
      isAvailable: (context) => (PlatformDetector.shouldActAsRemoteHost(context)),
    ),
    SettingsRowDef(
      title: () => t.settings.rememberTrackSelections,
      description: () => t.settings.rememberTrackSelectionsDescription,
    ),
    SettingsRowDef(
      title: () => t.settings.showChapterMarkersOnTimeline,
      description: () => t.settings.showChapterMarkersOnTimelineDescription,
    ),
    SettingsRowDef(title: () => t.settings.showTrailers, description: () => t.settings.showTrailersDescription),
  ],
  'subtitles': [
    SettingsRowDef(title: () => t.settings.subtitleStyling, description: () => t.settings.subtitleStylingDescription),
    SettingsRowDef(
      title: () => t.subtitlingStyling.assOverride,
      pageTitle: () => t.settings.subtitleStyling,
      page: (_) => const SubtitleStylingScreen(),
    ),
    SettingsRowDef(
      title: () => t.subtitlingStyling.renderResolution,
      isAvailable: (context) => (Platform.isAndroid),
      pageTitle: () => t.settings.subtitleStyling,
      page: (_) => const SubtitleStylingScreen(),
    ),
    SettingsRowDef(
      title: () => t.subtitlingStyling.fontSize,
      pageTitle: () => t.settings.subtitleStyling,
      page: (_) => const SubtitleStylingScreen(),
    ),
    SettingsRowDef(
      title: () => t.subtitlingStyling.textColor,
      pageTitle: () => t.settings.subtitleStyling,
      page: (_) => const SubtitleStylingScreen(),
    ),
    SettingsRowDef(
      title: () => t.subtitlingStyling.position,
      pageTitle: () => t.settings.subtitleStyling,
      page: (_) => const SubtitleStylingScreen(),
    ),
    SettingsRowDef(
      title: () => t.subtitlingStyling.bold,
      pageTitle: () => t.settings.subtitleStyling,
      page: (_) => const SubtitleStylingScreen(),
    ),
    SettingsRowDef(
      title: () => t.subtitlingStyling.italic,
      pageTitle: () => t.settings.subtitleStyling,
      page: (_) => const SubtitleStylingScreen(),
    ),
    SettingsRowDef(
      title: () => t.subtitlingStyling.borderSize,
      pageTitle: () => t.settings.subtitleStyling,
      page: (_) => const SubtitleStylingScreen(),
    ),
    SettingsRowDef(
      title: () => t.subtitlingStyling.borderColor,
      pageTitle: () => t.settings.subtitleStyling,
      page: (_) => const SubtitleStylingScreen(),
    ),
    SettingsRowDef(
      title: () => t.subtitlingStyling.backgroundOpacity,
      pageTitle: () => t.settings.subtitleStyling,
      page: (_) => const SubtitleStylingScreen(),
    ),
    SettingsRowDef(
      title: () => t.subtitlingStyling.backgroundColor,
      pageTitle: () => t.settings.subtitleStyling,
      page: (_) => const SubtitleStylingScreen(),
    ),
    SettingsRowDef(
      title: () => t.subtitlingStyling.reset,
      pageTitle: () => t.settings.subtitleStyling,
      page: (_) => const SubtitleStylingScreen(),
    ),
  ],
  'seek': [
    SettingsRowDef(title: () => t.settings.smallSkipDuration),
    SettingsRowDef(title: () => t.settings.largeSkipDuration),
    SettingsRowDef(title: () => t.settings.rewindOnResume),
    SettingsRowDef(title: () => t.settings.defaultSleepTimer),
    SettingsRowDef(title: () => t.settings.maxVolume),
  ],
  'auto_skip': [
    SettingsRowDef(
      title: () => t.settings.autoSkipIntro,
      description: () => t.settings.autoSkipIntroDescription,
      managedField: ScrunchManagedField.autoSkip,
    ),
    SettingsRowDef(
      title: () => t.settings.autoSkipCredits,
      description: () => t.settings.autoSkipCreditsDescription,
      managedField: ScrunchManagedField.autoSkip,
    ),
    SettingsRowDef(
      title: () => t.settings.forceSkipMarkerFallback,
      description: () => t.settings.forceSkipMarkerFallbackDescription,
      managedField: ScrunchManagedField.autoSkip,
    ),
    SettingsRowDef(title: () => t.settings.autoSkipDelay, managedField: ScrunchManagedField.autoSkip),
    SettingsRowDef(
      title: () => t.settings.introPattern,
      description: () => t.settings.introPatternDescription,
      managedField: ScrunchManagedField.autoSkip,
    ),
    SettingsRowDef(
      title: () => t.settings.creditsPattern,
      description: () => t.settings.creditsPatternDescription,
      managedField: ScrunchManagedField.autoSkip,
    ),
  ],
  'keyboard': [
    SettingsRowDef(
      title: () => t.settings.videoPlayerControls,
      description: () => t.settings.keyboardShortcutsDescription,
    ),
    SettingsRowDef(
      title: () => t.settings.videoPlayerNavigation,
      description: () => t.settings.videoPlayerNavigationDescription,
    ),
  ],
  'downloads': [
    SettingsRowDef(
      title: () => t.settings.downloadsOnThisDevice,
      description: () => t.settings.downloadsOnThisDeviceDescription,
      managedField: ScrunchManagedField.downloadsByDevice,
    ),
  ],
  'connections': [
    SettingsRowDef(title: () => t.connections.addConnection),
    SettingsRowDef(title: () => t.profiles.sectionTitle),
  ],
  'seerr': [
    SettingsRowDef(
      title: () => t.settings.showSeerrRowsOnHome,
      description: () => t.settings.showSeerrRowsOnHomeDescription,
      managedField: ScrunchManagedField.showSeerrRowsOnHome,
    ),
    SettingsRowDef(
      title: () => t.settings.includeSeerrInHero,
      description: () => t.settings.includeSeerrInHeroDescription,
      managedField: ScrunchManagedField.includeSeerrInHero,
    ),
    SettingsRowDef(title: () => t.settings.seerrHeroMovieCount),
    SettingsRowDef(title: () => t.settings.seerrHeroTvCount),
    SettingsRowDef(
      title: () => t.settings.requestNotifications,
      description: () => t.settings.requestNotificationsDescription,
      managedField: ScrunchManagedField.requestNotifications,
    ),
  ],
  'trackers': [
    SettingsRowDef(
      title: () => t.settings.showTraktIntegration,
      description: () => t.settings.showTraktIntegrationDescription,
      managedField: ScrunchManagedField.showTraktIntegration,
    ),
    SettingsRowDef(
      title: () => t.settings.showSimklIntegration,
      description: () => t.settings.showSimklIntegrationDescription,
      managedField: ScrunchManagedField.showSimklIntegration,
    ),
    SettingsRowDef(title: () => t.trackers.services.scrob),
    SettingsRowDef(title: () => t.trackers.defaultTracker, description: () => t.trackers.defaultTrackerDescription),
  ],
  'comments': [
    SettingsRowDef(
      title: () => t.settings.showTraktComments,
      description: () => t.settings.showTraktCommentsDescription,
      managedField: ScrunchManagedField.commentsAndRecommendations,
    ),
    SettingsRowDef(
      title: () => t.settings.showTmdbComments,
      description: () => t.settings.showTmdbCommentsDescription,
      managedField: ScrunchManagedField.commentsAndRecommendations,
    ),
    SettingsRowDef(
      title: () => t.settings.showScrobComments,
      description: () => t.settings.showScrobCommentsDescription,
      managedField: ScrunchManagedField.commentsAndRecommendations,
    ),
    SettingsRowDef(
      title: () => t.settings.showScrobRecommendations,
      description: () => t.settings.showScrobRecommendationsDescription,
      managedField: ScrunchManagedField.commentsAndRecommendations,
    ),
    SettingsRowDef(
      title: () => t.settings.showScrobFriendsRatings,
      description: () => t.settings.showScrobFriendsRatingsDescription,
      managedField: ScrunchManagedField.commentsAndRecommendations,
    ),
    SettingsRowDef(
      title: () => t.settings.commentsScrobConnection,
      description: () => t.settings.commentsScrobConnectionDescription,
    ),
    SettingsRowDef(
      title: () => t.settings.jellyfinPicturesForScrob,
      description: () => t.settings.jellyfinPicturesForScrobScope,
      managedField: ScrunchManagedField.jellyfinPicturesForScrob,
      pageTitle: () => t.settings.commentsScrobConnection,
      page: (_) => const ScrobTrackerSettingsScreen(),
    ),
  ],
  'api_keys': [
    SettingsRowDef(
      title: () => t.settings.tmdbApiKey,
      description: () => t.settings.tmdbApiKeyDescription,
      managedField: ScrunchManagedField.tmdbApiKey,
    ),
  ],
  'managed': [
    SettingsRowDef(title: () => t.settings.scrunchSyncNow, description: () => t.settings.scrunchSyncNowDescription),
  ],
  'updates': [
    SettingsRowDef(
      title: () => t.settings.autoCheckUpdatesOnStartup,
      description: () => t.settings.autoCheckUpdatesOnStartupDescription,
      managedField: ScrunchManagedField.autoCheckUpdates,
    ),
    SettingsRowDef(title: () => t.settings.checkForUpdates),
    SettingsRowDef(title: () => t.settings.updateChannel, managedField: ScrunchManagedField.updateChannel),
  ],
  'advanced': [
    SettingsRowDef(title: () => t.settings.debugLogging, description: () => t.settings.debugLoggingDescription),
    SettingsRowDef(title: () => t.settings.viewLogs, description: () => t.settings.viewLogsDescription),
    SettingsRowDef(title: () => t.settings.clearCache, description: () => t.settings.clearCacheDescription),
    SettingsRowDef(title: () => t.settings.resetSettings, description: () => t.settings.resetSettingsDescription),
    SettingsRowDef(
      title: () => t.settings.backup,
      description: () => t.settings.backupHubDescription,
      isAvailable: (context) => (!PlatformDetector.isTV() || PlatformDetector.isDesktopOS()),
    ),
    SettingsRowDef(
      title: () => t.settings.exportSettings,
      description: () => t.settings.exportSettingsDescription,
      isAvailable: (context) => (!PlatformDetector.isTV() || PlatformDetector.isDesktopOS()),
      pageTitle: () => t.settings.backup,
      page: (_) => const BackupSettingsScreen(),
    ),
    SettingsRowDef(
      title: () => t.settings.importSettings,
      description: () => t.settings.importSettingsDescription,
      isAvailable: (context) => (!PlatformDetector.isTV() || PlatformDetector.isDesktopOS()),
      pageTitle: () => t.settings.backup,
      page: (_) => const BackupSettingsScreen(),
    ),
    SettingsRowDef(title: () => t.settings.about, description: () => t.settings.aboutDescription),
    SettingsRowDef(
      title: () => t.about.openSourceLicenses,
      description: () => t.about.viewLicensesDescription,
      pageTitle: () => t.settings.about,
      page: (_) => AboutScreen(),
    ),
  ],
};
