///
/// Generated file. Do not edit.
///
// coverage:ignore-file
// ignore_for_file: type=lint, unused_import
// dart format off

part of 'strings.g.dart';

// Path: <root>
typedef TranslationsEn = Translations; // ignore: unused_element
class Translations with BaseTranslations<AppLocale, Translations> {
	/// Returns the current translations of the given [context].
	///
	/// Usage:
	/// final t = Translations.of(context);
	static Translations of(BuildContext context) => InheritedLocaleData.of<AppLocale, Translations>(context).translations;

	/// You can call this constructor and build your own translation instance of this locale.
	/// Constructing via the enum [AppLocale.build] is preferred.
	Translations({Map<String, Node>? overrides, PluralResolver? cardinalResolver, PluralResolver? ordinalResolver, TranslationMetadata<AppLocale, Translations>? meta})
		: assert(overrides == null, 'Set "translation_overrides: true" in order to enable this feature.'),
		  $meta = meta ?? TranslationMetadata(
		    locale: AppLocale.en,
		    overrides: overrides ?? {},
		    cardinalResolver: cardinalResolver,
		    ordinalResolver: ordinalResolver,
		  ) {
		$meta.setFlatMapFunction(_flatMapFunction);
	}

	/// Metadata for the translations of <en>.
	@override final TranslationMetadata<AppLocale, Translations> $meta;

	/// Access flat map
	dynamic operator[](String key) => $meta.getTranslation(key);

	late final Translations _root = this; // ignore: unused_field

	Translations $copyWith({TranslationMetadata<AppLocale, Translations>? meta}) => Translations(meta: meta ?? this.$meta);

	// Translations
	late final TranslationsAppEn app = TranslationsAppEn.internal(_root);
	late final TranslationsDiscoveryHeroEn discoveryHero = TranslationsDiscoveryHeroEn.internal(_root);
	late final TranslationsMediaSourceBadgesEn mediaSourceBadges = TranslationsMediaSourceBadgesEn.internal(_root);
	late final TranslationsAuthEn auth = TranslationsAuthEn.internal(_root);
	late final TranslationsCommonEn common = TranslationsCommonEn.internal(_root);
	late final TranslationsScreensEn screens = TranslationsScreensEn.internal(_root);
	late final TranslationsUpdateEn update = TranslationsUpdateEn.internal(_root);
	late final TranslationsSettingsEn settings = TranslationsSettingsEn.internal(_root);
	late final TranslationsSearchEn search = TranslationsSearchEn.internal(_root);
	late final TranslationsHotkeysEn hotkeys = TranslationsHotkeysEn.internal(_root);
	late final TranslationsFileInfoEn fileInfo = TranslationsFileInfoEn.internal(_root);
	late final TranslationsLandingEn landing = TranslationsLandingEn.internal(_root);
	late final TranslationsDiscoverGridEn discoverGrid = TranslationsDiscoverGridEn.internal(_root);
	late final TranslationsFixVersionEn fixVersion = TranslationsFixVersionEn.internal(_root);
	late final TranslationsMediaMenuEn mediaMenu = TranslationsMediaMenuEn.internal(_root);
	late final TranslationsRateSheetEn rateSheet = TranslationsRateSheetEn.internal(_root);
	late final TranslationsAccessibilityEn accessibility = TranslationsAccessibilityEn.internal(_root);
	late final TranslationsTooltipsEn tooltips = TranslationsTooltipsEn.internal(_root);
	late final TranslationsVideoControlsEn videoControls = TranslationsVideoControlsEn.internal(_root);
	late final TranslationsUserStatusEn userStatus = TranslationsUserStatusEn.internal(_root);
	late final TranslationsMessagesEn messages = TranslationsMessagesEn.internal(_root);
	late final TranslationsSubtitlingStylingEn subtitlingStyling = TranslationsSubtitlingStylingEn.internal(_root);
	late final TranslationsMpvConfigEn mpvConfig = TranslationsMpvConfigEn.internal(_root);
	late final TranslationsDialogEn dialog = TranslationsDialogEn.internal(_root);
	late final TranslationsProfilesEn profiles = TranslationsProfilesEn.internal(_root);
	late final TranslationsConnectionsEn connections = TranslationsConnectionsEn.internal(_root);
	late final TranslationsDiscoverEn discover = TranslationsDiscoverEn.internal(_root);
	late final TranslationsErrorsEn errors = TranslationsErrorsEn.internal(_root);
	late final TranslationsLibrariesEn libraries = TranslationsLibrariesEn.internal(_root);
	late final TranslationsAboutEn about = TranslationsAboutEn.internal(_root);
	late final TranslationsServerSelectionEn serverSelection = TranslationsServerSelectionEn.internal(_root);
	late final TranslationsHubDetailEn hubDetail = TranslationsHubDetailEn.internal(_root);
	late final TranslationsLogsEn logs = TranslationsLogsEn.internal(_root);
	late final TranslationsLicensesEn licenses = TranslationsLicensesEn.internal(_root);
	late final TranslationsNavigationEn navigation = TranslationsNavigationEn.internal(_root);
	late final TranslationsLiveTvEn liveTv = TranslationsLiveTvEn.internal(_root);
	late final TranslationsCollectionsEn collections = TranslationsCollectionsEn.internal(_root);
	late final TranslationsPlaylistsEn playlists = TranslationsPlaylistsEn.internal(_root);
	late final TranslationsDownloadsEn downloads = TranslationsDownloadsEn.internal(_root);
	late final TranslationsShadersEn shaders = TranslationsShadersEn.internal(_root);
	late final TranslationsCompanionRemoteEn companionRemote = TranslationsCompanionRemoteEn.internal(_root);
	late final TranslationsVideoSettingsEn videoSettings = TranslationsVideoSettingsEn.internal(_root);
	late final TranslationsPerformanceOverlayEn performanceOverlay = TranslationsPerformanceOverlayEn.internal(_root);
	late final TranslationsExternalPlayerEn externalPlayer = TranslationsExternalPlayerEn.internal(_root);
	late final TranslationsMetadataEditEn metadataEdit = TranslationsMetadataEditEn.internal(_root);
	late final TranslationsMatchScreenEn matchScreen = TranslationsMatchScreenEn.internal(_root);
	late final TranslationsServerTasksEn serverTasks = TranslationsServerTasksEn.internal(_root);
	late final TranslationsTraktEn trakt = TranslationsTraktEn.internal(_root);
	late final TranslationsTrackersEn trackers = TranslationsTrackersEn.internal(_root);
	late final TranslationsSeerrEn seerr = TranslationsSeerrEn.internal(_root);
	late final TranslationsAddServerEn addServer = TranslationsAddServerEn.internal(_root);
	late final TranslationsSocialEn social = TranslationsSocialEn.internal(_root);
	late final TranslationsScrobProfileEn scrobProfile = TranslationsScrobProfileEn.internal(_root);
	late final TranslationsWatchStateEn watchState = TranslationsWatchStateEn.internal(_root);
	late final TranslationsCommentsEn comments = TranslationsCommentsEn.internal(_root);
	late final TranslationsSeasonsEn seasons = TranslationsSeasonsEn.internal(_root);
}

// Path: app
class TranslationsAppEn {
	TranslationsAppEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Scrunchee'
	String get title => 'Scrunchee';
}

// Path: discoveryHero
class TranslationsDiscoveryHeroEn {
	TranslationsDiscoveryHeroEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Released ${date}'
	String releasedOn({required Object date}) => 'Released ${date}';

	/// en: 'Releasing ${date}'
	String releasingOn({required Object date}) => 'Releasing ${date}';

	/// en: 'Released'
	String get released => 'Released';

	/// en: 'Coming soon'
	String get comingSoon => 'Coming soon';

	/// en: 'Recommended'
	String get recommended => 'Recommended';
}

// Path: mediaSourceBadges
class TranslationsMediaSourceBadgesEn {
	TranslationsMediaSourceBadgesEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Replace this version'
	String get replaceAction => 'Replace this version';

	/// en: 'Replace this version?'
	String get replaceConfirmTitle => 'Replace this version?';

	/// en: 'This removes this version of the title first, then requests it again. If the new version can't be found you'll be left with neither.'
	String get replaceConfirmMessage => 'This removes this version of the title first, then requests it again. If the new version can\'t be found you\'ll be left with neither.';

	/// en: 'Remove and request'
	String get replaceConfirmButton => 'Remove and request';

	/// en: 'Version removed and a new one requested.'
	String get replaceDone => 'Version removed and a new one requested.';

	/// en: 'Couldn't replace the version: $reason'
	String replaceFailed({required Object reason}) => 'Couldn\'t replace the version: ${reason}';
}

// Path: auth
class TranslationsAuthEn {
	TranslationsAuthEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Sign in'
	String get signIn => 'Sign in';

	/// en: 'Sign in with Plex'
	String get signInWithPlex => 'Sign in with Plex';

	/// en: 'Show QR code'
	String get showQRCode => 'Show QR code';

	/// en: 'Authenticate'
	String get authenticate => 'Authenticate';

	/// en: 'Authentication timed out. Please try again.'
	String get authenticationTimeout => 'Authentication timed out. Please try again.';

	/// en: 'Scan this QR code to sign in'
	String get scanQRToSignIn => 'Scan this QR code to sign in';

	/// en: 'Waiting for authentication... Sign in from your browser.'
	String get waitingForAuth => 'Waiting for authentication...\nSign in from your browser.';

	/// en: 'Use browser'
	String get useBrowser => 'Use browser';

	/// en: 'or'
	String get or => 'or';

	/// en: 'Connect to Jellyfin'
	String get connectToJellyfin => 'Connect to Jellyfin';

	/// en: 'Use Quick Connect'
	String get useQuickConnect => 'Use Quick Connect';

	/// en: 'Open Quick Connect in Jellyfin and enter this code.'
	String get quickConnectInstructions => 'Open Quick Connect in Jellyfin and enter this code.';

	/// en: 'Waiting for approval…'
	String get quickConnectWaiting => 'Waiting for approval…';

	/// en: 'Cancel'
	String get quickConnectCancel => 'Cancel';

	/// en: 'Quick Connect expired. Try again.'
	String get quickConnectExpired => 'Quick Connect expired. Try again.';

	/// en: 'Advanced'
	String get advanced => 'Advanced';

	/// en: 'Other sign-in options'
	String get advancedOptions => 'Other sign-in options';

	/// en: 'Advanced sign-in'
	String get advancedScreenTitle => 'Advanced sign-in';
}

// Path: common
class TranslationsCommonEn {
	TranslationsCommonEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Cancel'
	String get cancel => 'Cancel';

	/// en: 'Save'
	String get save => 'Save';

	/// en: 'Close'
	String get close => 'Close';

	/// en: 'Read more'
	String get readMore => 'Read more';

	/// en: 'Clear'
	String get clear => 'Clear';

	/// en: 'Reset'
	String get reset => 'Reset';

	/// en: 'Later'
	String get later => 'Later';

	/// en: 'Submit'
	String get submit => 'Submit';

	/// en: 'Confirm'
	String get confirm => 'Confirm';

	/// en: 'Retry'
	String get retry => 'Retry';

	/// en: 'Logout'
	String get logout => 'Logout';

	/// en: 'Unknown'
	String get unknown => 'Unknown';

	/// en: 'Refresh'
	String get refresh => 'Refresh';

	/// en: 'Yes'
	String get yes => 'Yes';

	/// en: 'No'
	String get no => 'No';

	/// en: 'Delete'
	String get delete => 'Delete';

	/// en: 'Edit'
	String get edit => 'Edit';

	/// en: 'Shuffle'
	String get shuffle => 'Shuffle';

	/// en: 'Add to...'
	String get addTo => 'Add to...';

	/// en: 'Create new'
	String get createNew => 'Create new';

	/// en: 'Connect'
	String get connect => 'Connect';

	/// en: 'Disconnect'
	String get disconnect => 'Disconnect';

	/// en: 'Play'
	String get play => 'Play';

	/// en: 'Pause'
	String get pause => 'Pause';

	/// en: 'Resume'
	String get resume => 'Resume';

	/// en: 'Error'
	String get error => 'Error';

	/// en: 'Search'
	String get search => 'Search';

	/// en: 'Home'
	String get home => 'Home';

	/// en: 'Back'
	String get back => 'Back';

	/// en: 'Up one level'
	String get upOneLevel => 'Up one level';

	/// en: 'Settings'
	String get settings => 'Settings';

	/// en: 'Mute'
	String get mute => 'Mute';

	/// en: 'OK'
	String get ok => 'OK';

	/// en: 'Off'
	String get off => 'Off';

	/// en: 'Season ${number}'
	String seasonNumber({required Object number}) => 'Season ${number}';

	/// en: 'Episode ${number} - ${title}'
	String episodeNumberTitle({required Object number, required Object title}) => 'Episode ${number} - ${title}';

	/// en: 'Chapter ${number}'
	String chapterNumber({required Object number}) => 'Chapter ${number}';

	/// en: 'Reconnect'
	String get reconnect => 'Reconnect';

	/// en: 'Exit'
	String get exit => 'Exit';

	/// en: 'View all'
	String get viewAll => 'View all';

	/// en: 'Checking network...'
	String get checkingNetwork => 'Checking network...';

	/// en: 'Refreshing servers...'
	String get refreshingServers => 'Refreshing servers...';

	/// en: 'Loading servers...'
	String get loadingServers => 'Loading servers...';

	/// en: 'Connecting to servers...'
	String get connectingToServers => 'Connecting to servers...';

	/// en: 'Starting offline mode...'
	String get startingOfflineMode => 'Starting offline mode...';

	/// en: 'Taking a while? Continue offline'
	String get skipToOffline => 'Taking a while? Continue offline';

	/// en: 'Loading...'
	String get loading => 'Loading...';

	/// en: 'Fullscreen'
	String get fullscreen => 'Fullscreen';

	/// en: 'Exit fullscreen'
	String get exitFullscreen => 'Exit fullscreen';

	/// en: 'Press back again to exit'
	String get pressBackAgainToExit => 'Press back again to exit';

	/// en: 'Undo'
	String get undo => 'Undo';
}

// Path: screens
class TranslationsScreensEn {
	TranslationsScreensEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Licences'
	String get licenses => 'Licences';

	/// en: 'Switch profile'
	String get switchProfile => 'Switch profile';

	/// en: 'Subtitle styling'
	String get subtitleStyling => 'Subtitle styling';

	/// en: 'mpv.conf'
	String get mpvConfig => 'mpv.conf';

	/// en: 'Logs'
	String get logs => 'Logs';
}

// Path: update
class TranslationsUpdateEn {
	TranslationsUpdateEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Update available'
	String get available => 'Update available';

	/// en: 'Version ${version} is available'
	String versionAvailable({required Object version}) => 'Version ${version} is available';

	/// en: 'Current: ${version}'
	String currentVersion({required Object version}) => 'Current: ${version}';

	/// en: 'Released ${date}'
	String releasedOn({required Object date}) => 'Released ${date}';

	/// en: 'Skip this version'
	String get skipVersion => 'Skip this version';

	/// en: 'View release notes'
	String get viewReleaseNotes => 'View release notes';

	/// en: 'View release page'
	String get viewReleasePage => 'View release page';

	/// en: 'Release details'
	String get releaseDetailsTitle => 'Release details';

	/// en: 'Install'
	String get install => 'Install';

	/// en: 'Download installer'
	String get downloadInstaller => 'Download installer';

	/// en: 'Download (${format})'
	String downloadPackage({required Object format}) => 'Download (${format})';

	/// en: 'Downloading update…'
	String get downloading => 'Downloading update…';

	/// en: 'Failed to install update'
	String get installFailed => 'Failed to install update';

	/// en: 'The download isn't a genuine Scrunchee update, so it wasn't installed'
	String get installRejected => 'The download isn\'t a genuine Scrunchee update, so it wasn\'t installed';

	/// en: 'This release has no checksum, so it can't be installed from here. Use View release page instead.'
	String get installerNoChecksum => 'This release has no checksum, so it can\'t be installed from here. Use View release page instead.';

	/// en: 'The installer is open. It closes Scrunchee to update it.'
	String get installerOpened => 'The installer is open. It closes Scrunchee to update it.';

	/// en: 'Update installed. Restarting Scrunchee…'
	String get linuxRestarting => 'Update installed. Restarting Scrunchee…';

	/// en: 'Scrunchee can't update this folder itself. Move Scrunchee into your home folder, or use View release page.'
	String get linuxNotWritable => 'Scrunchee can\'t update this folder itself. Move Scrunchee into your home folder, or use View release page.';

	/// en: 'Allow Scrunchee to install updates, then try again'
	String get installPermissionNeeded => 'Allow Scrunchee to install updates, then try again';

	/// en: 'You are on the latest version'
	String get latestVersion => 'You are on the latest version';

	/// en: 'Failed to check for updates'
	String get checkFailed => 'Failed to check for updates';
}

// Path: settings
class TranslationsSettingsEn {
	TranslationsSettingsEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Downloads on this device'
	String get downloadsOnThisDevice => 'Downloads on this device';

	/// en: 'Off hides Downloads and every download button here. Nothing already downloaded is deleted.'
	String get downloadsOnThisDeviceDescription => 'Off hides Downloads and every download button here. Nothing already downloaded is deleted.';

	/// en: 'Tag rules'
	String get tagRules => 'Tag rules';

	/// en: 'Give your tags a meaning: a badge, an explanation, and what happens when someone downloads the title.'
	String get tagRulesDescription => 'Give your tags a meaning: a badge, an explanation, and what happens when someone downloads the title.';

	/// en: '${count} rules'
	String tagRulesCount({required Object count}) => '${count} rules';

	/// en: 'These rules are set by the plugin. Turn the override on under Managed by plugin to edit them here.'
	String get tagRulesManaged => 'These rules are set by the plugin. Turn the override on under Managed by plugin to edit them here.';

	/// en: 'No rules yet. Add one to put a badge, or a download behaviour, on a tag.'
	String get tagRulesEmpty => 'No rules yet. Add one to put a badge, or a download behaviour, on a tag.';

	/// en: 'Add a rule'
	String get addTagRule => 'Add a rule';

	/// en: 'Edit rule'
	String get editTagRule => 'Edit rule';

	/// en: 'Name'
	String get tagRuleName => 'Name';

	/// en: 'e.g. Kids'
	String get tagRuleNameHint => 'e.g. Kids';

	/// en: 'Tags or labels'
	String get tagRuleTags => 'Tags or labels';

	/// en: 'Comma separated, e.g. kids, family'
	String get tagRuleTagsHint => 'Comma separated, e.g. kids, family';

	/// en: 'Explanation (shown when the badge is tapped)'
	String get tagRuleExplanation => 'Explanation (shown when the badge is tapped)';

	/// en: 'Icon'
	String get tagRuleIcon => 'Icon';

	/// en: 'Colour'
	String get tagRuleColor => 'Colour';

	/// en: 'Show a badge'
	String get tagRuleShowBadge => 'Show a badge';

	/// en: 'Downloading to the device'
	String get tagRuleDownload => 'Downloading to the device';

	/// en: 'Allowed'
	String get tagRuleDownloadAllow => 'Allowed';

	/// en: 'Ask first'
	String get tagRuleDownloadWarn => 'Ask first';

	/// en: 'Blocked'
	String get tagRuleDownloadBlock => 'Blocked';

	/// en: 'Message when asking or blocking (optional)'
	String get tagRuleMessage => 'Message when asking or blocking (optional)';

	/// en: 'Offer to replace this version'
	String get tagRuleOffersReplacement => 'Offer to replace this version';

	/// en: 'Adds a Replace this version button to the badge's sheet (needs the plugin's permission).'
	String get tagRuleOffersReplacementDescription => 'Adds a Replace this version button to the badge\'s sheet (needs the plugin\'s permission).';

	/// en: 'Delete rule'
	String get tagRuleDelete => 'Delete rule';

	/// en: 'A rule needs a name and at least one tag.'
	String get tagRuleNeedsNameAndTag => 'A rule needs a name and at least one tag.';

	/// en: 'Show badges on posters'
	String get showBadges => 'Show badges on posters';

	/// en: 'Badge position'
	String get badgePosition => 'Badge position';

	/// en: 'Top left'
	String get badgePositionTopLeft => 'Top left';

	/// en: 'Top right'
	String get badgePositionTopRight => 'Top right';

	/// en: 'Middle left'
	String get badgePositionMiddleLeft => 'Middle left';

	/// en: 'Middle right'
	String get badgePositionMiddleRight => 'Middle right';

	/// en: 'Bottom left'
	String get badgePositionBottomLeft => 'Bottom left';

	/// en: 'Bottom right'
	String get badgePositionBottomRight => 'Bottom right';

	/// en: 'Request button names'
	String get requestLabels => 'Request button names';

	/// en: 'Names for the two request buttons. Leave blank for the usual wording.'
	String get requestLabelsDescription => 'Names for the two request buttons. Leave blank for the usual wording.';

	/// en: 'First button'
	String get requestLabelNormal => 'First button';

	/// en: 'Second button (for accounts that can request 4K)'
	String get requestLabelAlternative => 'Second button (for accounts that can request 4K)';

	/// en: 'Request'
	String get requestLabelHintNormal => 'Request';

	/// en: 'Request in 4K'
	String get requestLabelHintAlternative => 'Request in 4K';

	/// en: 'Settings'
	String get title => 'Settings';

	/// en: 'Language'
	String get language => 'Language';

	/// en: 'Theme'
	String get theme => 'Theme';

	/// en: 'Colour theme'
	String get themePreset => 'Colour theme';

	/// en: 'Depth style'
	String get depthStyle => 'Depth style';

	/// en: 'Auto'
	String get depthStyleAuto => 'Auto';

	/// en: 'Matches whatever the current Colour theme already ships'
	String get depthStyleAutoDescription => 'Matches whatever the current Colour theme already ships';

	/// en: 'Flat'
	String get depthStyleFlat => 'Flat';

	/// en: 'Elevated'
	String get depthStyleElevated => 'Elevated';

	/// en: 'Glass'
	String get depthStyleGlass => 'Glass';

	/// en: 'How Scrunchee looks. Choose one option in each section; changes apply straight away.'
	String get themePageDescription => 'How Scrunchee looks. Choose one option in each section; changes apply straight away.';

	/// en: 'Base style'
	String get baseStyle => 'Base style';

	/// en: 'Light or dark. System follows your device.'
	String get baseStyleDescription => 'Light or dark. System follows your device.';

	/// en: 'Follows your device's light or dark setting'
	String get baseStyleSystemDescription => 'Follows your device\'s light or dark setting';

	/// en: 'A light background'
	String get baseStyleLightDescription => 'A light background';

	/// en: 'A dark background'
	String get baseStyleDarkDescription => 'A dark background';

	/// en: 'Pure black, which saves power on OLED screens'
	String get baseStyleOledDescription => 'Pure black, which saves power on OLED screens';

	/// en: 'Colour style'
	String get colourStyle => 'Colour style';

	/// en: 'The accent colour and tint used across the app.'
	String get colourStyleDescription => 'The accent colour and tint used across the app.';

	/// en: 'Neutral greys with no accent colour'
	String get colourStyleMonoDescription => 'Neutral greys with no accent colour';

	/// en: 'Aubergine tones with a mauve accent'
	String get colourStylePlumDescription => 'Aubergine tones with a mauve accent';

	/// en: 'Cool blue-grey with a blue accent'
	String get colourStyleFrostDescription => 'Cool blue-grey with a blue accent';

	/// en: 'Near-black with a bold red accent'
	String get colourStyleCrimsonDescription => 'Near-black with a bold red accent';

	/// en: 'Warm brown with a gold accent'
	String get colourStyleAmberDescription => 'Warm brown with a gold accent';

	/// en: 'How raised cards and panels look.'
	String get depthStyleDescription => 'How raised cards and panels look.';

	/// en: 'Follows your Colour style: Frost is glass, the others are flat'
	String get depthStyleAutoHint => 'Follows your Colour style: Frost is glass, the others are flat';

	/// en: 'Flat cards with no shadows'
	String get depthStyleFlatDescription => 'Flat cards with no shadows';

	/// en: 'Soft shadows lift cards and panels'
	String get depthStyleElevatedDescription => 'Soft shadows lift cards and panels';

	/// en: 'Frosted, see-through panels'
	String get depthStyleGlassDescription => 'Frosted, see-through panels';

	/// en: 'Appearance'
	String get appearance => 'Appearance';

	/// en: 'Video playback'
	String get videoPlayback => 'Video playback';

	/// en: 'Configure playback behaviour'
	String get videoPlaybackDescription => 'Configure playback behaviour';

	/// en: 'Advanced'
	String get advanced => 'Advanced';

	/// en: 'Episode poster style'
	String get episodePosterMode => 'Episode poster style';

	/// en: 'Series poster'
	String get seriesPoster => 'Series poster';

	/// en: 'Season poster'
	String get seasonPoster => 'Season poster';

	/// en: 'Thumbnail'
	String get episodeThumbnail => 'Thumbnail';

	/// en: 'Display featured content carousel on home screen'
	String get showHeroSectionDescription => 'Display featured content carousel on home screen';

	/// en: 'Show Discovery rows'
	String get showSeerrRowsOnHome => 'Show Discovery rows';

	/// en: 'Display Discover Movies/TV and My requests rows on the home screen'
	String get showSeerrRowsOnHomeDescription => 'Display Discover Movies/TV and My requests rows on the home screen';

	/// en: 'Show Trakt'
	String get showTraktIntegration => 'Show Trakt';

	/// en: 'Show the Trakt row in the Trackers list'
	String get showTraktIntegrationDescription => 'Show the Trakt row in the Trackers list';

	/// en: 'Show Simkl'
	String get showSimklIntegration => 'Show Simkl';

	/// en: 'Show the Simkl row in the Trackers list'
	String get showSimklIntegrationDescription => 'Show the Simkl row in the Trackers list';

	/// en: 'Include trending in hero'
	String get includeSeerrInHero => 'Include trending in hero';

	/// en: 'Show trending Seerr movies/TV shows alongside Continue watching in the home hero carousel'
	String get includeSeerrInHeroDescription => 'Show trending Seerr movies/TV shows alongside Continue watching in the home hero carousel';

	/// en: 'Trending movies in hero'
	String get seerrHeroMovieCount => 'Trending movies in hero';

	/// en: '${count} movies'
	String seerrHeroMovieCountDescription({required Object count}) => '${count} movies';

	/// en: 'Trending TV shows in hero'
	String get seerrHeroTvCount => 'Trending TV shows in hero';

	/// en: '${count} shows'
	String seerrHeroTvCountDescription({required Object count}) => '${count} shows';

	/// en: 'Set to Details while trending titles are shown in the hero — not every title there can be played directly'
	String get continueWatchingActionLockedBySeerrHero => 'Set to Details while trending titles are shown in the hero — not every title there can be played directly';

	/// en: 'Seconds'
	String get secondsLabel => 'Seconds';

	/// en: 'Minutes'
	String get minutesLabel => 'Minutes';

	/// en: 's'
	String get secondsShort => 's';

	/// en: 'm'
	String get minutesShort => 'm';

	/// en: 'Enter duration (${min}-${max})'
	String durationHint({required Object min, required Object max}) => 'Enter duration (${min}-${max})';

	/// en: 'System'
	String get systemTheme => 'System';

	/// en: 'Light'
	String get lightTheme => 'Light';

	/// en: 'Dark'
	String get darkTheme => 'Dark';

	/// en: 'OLED'
	String get oledTheme => 'OLED';

	/// en: 'Library grid'
	String get libraryDensity => 'Library grid';

	/// en: 'How many columns grid pages show.'
	String get libraryDensityDescription => 'How many columns grid pages show.';

	/// en: 'Row density'
	String get rowDensity => 'Row density';

	/// en: 'How many cards fit in each TV row.'
	String get rowDensityDescription => 'How many cards fit in each TV row.';

	/// en: 'Titles per row'
	String get rowItemLimit => 'Titles per row';

	/// en: 'How many titles every row shows before its View all card.'
	String get rowItemLimitDescription => 'How many titles every row shows before its View all card.';

	/// en: '$count titles'
	String rowItemLimitValue({required Object count}) => '${count} titles';

	/// en: 'Compact'
	String get compact => 'Compact';

	/// en: '${value} of ${max}'
	String stepValue({required Object value, required Object max}) => '${value} of ${max}';

	/// en: 'Fewer, larger posters at 1; more, smaller ones at 5'
	String get libraryDensityTitleHint => 'Fewer, larger posters at 1; more, smaller ones at 5';

	/// en: 'Comfortable'
	String get comfortable => 'Comfortable';

	/// en: 'View mode'
	String get viewMode => 'View mode';

	/// en: 'Grid'
	String get gridView => 'Grid';

	/// en: 'List'
	String get listView => 'List';

	/// en: 'Show hero section'
	String get showHeroSection => 'Show hero section';

	/// en: 'Continue watching action'
	String get continueWatchingAction => 'Continue watching action';

	/// en: 'Play'
	String get continueWatchingPlay => 'Play';

	/// en: 'Open details'
	String get continueWatchingDetails => 'Open details';

	/// en: 'Episode action'
	String get episodeAction => 'Episode action';

	/// en: 'Play'
	String get episodePlay => 'Play';

	/// en: 'Open details'
	String get episodeDetails => 'Open details';

	/// en: 'Use Home layout'
	String get useGlobalHubs => 'Use Home layout';

	/// en: 'Show unified home hubs. Otherwise use library recommendations.'
	String get useGlobalHubsDescription => 'Show unified home hubs. Otherwise use library recommendations.';

	/// en: 'Show server name on hubs'
	String get showServerNameOnHubs => 'Show server name on hubs';

	/// en: 'Always show server names in hub titles.'
	String get showServerNameOnHubsDescription => 'Always show server names in hub titles.';

	/// en: 'Show Jellyfin collections'
	String get showJellyfinCollectionRows => 'Show Jellyfin collections';

	/// en: 'Home row order'
	String get homeRowOrder => 'Home row order';

	/// en: 'Drag to reorder the rows on your Home screen, or hide the ones you don't want.'
	String get homeRowOrderDescription => 'Drag to reorder the rows on your Home screen, or hide the ones you don\'t want.';

	/// en: 'Show row'
	String get homeRowShow => 'Show row';

	/// en: 'Hide row'
	String get homeRowHide => 'Hide row';

	/// en: 'Move up'
	String get homeRowMoveUp => 'Move up';

	/// en: 'Move down'
	String get homeRowMoveDown => 'Move down';

	/// en: 'Home'
	String get homeRowGroupHome => 'Home';

	/// en: 'Seasons'
	String get homeRowSeasonsSlot => 'Seasons';

	/// en: 'Tag rows'
	String get homeRowTagRowsSlot => 'Tag rows';

	/// en: 'Discovery'
	String get homeRowGroupDiscovery => 'Discovery';

	/// en: 'Row source'
	String get taggedRowSource => 'Row source';

	/// en: 'Choose what powers the row: a tagged collection, a tagged playlist, or an item-level tag.'
	String get taggedRowSourceDescription => 'Choose what powers the row: a tagged collection, a tagged playlist, or an item-level tag.';

	/// en: 'Collections'
	String get taggedRowSourceCollections => 'Collections';

	/// en: 'Playlists'
	String get taggedRowSourcePlaylists => 'Playlists';

	/// en: 'Tags'
	String get taggedRowSourceTags => 'Tags';

	/// en: 'In Jellyfin, tag a collection (Edit Metadata → Tags) with “home”, “lib-movies”, or “lib-tv” to show it there. Add your Jellyfin username as an extra tag to restrict it to only you.'
	String get taggedRowInstructionsCollections => 'In Jellyfin, tag a collection (Edit Metadata → Tags) with “home”, “lib-movies”, or “lib-tv” to show it there. Add your Jellyfin username as an extra tag to restrict it to only you.';

	/// en: 'In Jellyfin, tag a playlist (Edit Metadata → Tags) the same way as collections: “home”, “lib-movies”, or “lib-tv”, plus your username to restrict it to only you. Note: TV playlists show individual episodes, not show posters — Jellyfin playlists can’t contain whole series.'
	String get taggedRowInstructionsPlaylists => 'In Jellyfin, tag a playlist (Edit Metadata → Tags) the same way as collections: “home”, “lib-movies”, or “lib-tv”, plus your username to restrict it to only you. Note: TV playlists show individual episodes, not show posters — Jellyfin playlists can’t contain whole series.';

	/// en: 'Pick a tag below that’s already used on your movies or shows. The row shows the latest items with that tag, automatically split into a movies-only row and a TV-only row where relevant.'
	String get taggedRowInstructionsTags => 'Pick a tag below that’s already used on your movies or shows. The row shows the latest items with that tag, automatically split into a movies-only row and a TV-only row where relevant.';

	/// en: 'Row tag'
	String get taggedRowTagName => 'Row tag';

	/// en: 'Pick an existing tag, or type one.'
	String get taggedRowTagNameDescription => 'Pick an existing tag, or type one.';

	/// en: 'e.g. Christmas'
	String get taggedRowTagNameHint => 'e.g. Christmas';

	/// en: 'No matching tags found on your server.'
	String get taggedRowTagPickerEmpty => 'No matching tags found on your server.';

	/// en: 'Items to show'
	String get taggedRowTagLimit => 'Items to show';

	/// en: 'Show up to ${count} items in the tag row.'
	String taggedRowTagLimitDescription({required Object count}) => 'Show up to ${count} items in the tag row.';

	/// en: 'Currently managed by the plugin.'
	String get pluginManagedFieldNotice => 'Currently managed by the plugin.';

	/// en: 'Group libraries by server'
	String get groupLibrariesByServer => 'Group libraries by server';

	/// en: 'Group sidebar libraries under each media server.'
	String get groupLibrariesByServerDescription => 'Group sidebar libraries under each media server.';

	/// en: 'Flat library navigation'
	String get flatLibraryNavigation => 'Flat library navigation';

	/// en: 'List each library on its own instead of in a Libraries group.'
	String get flatLibraryNavigationDescription => 'List each library on its own instead of in a Libraries group.';

	/// en: 'Show or hide the Genres/Collections/Playlists tabs, and set their order'
	String get libraryTabSettingsDescription => 'Show or hide the Genres/Collections/Playlists tabs, and set their order';

	/// en: 'Show "Hidden libraries" section'
	String get showHiddenLibrariesSection => 'Show "Hidden libraries" section';

	/// en: 'Show the Hidden Libraries section in the sidebar.'
	String get showHiddenLibrariesSectionDescription => 'Show the Hidden Libraries section in the sidebar.';

	/// en: 'Always keep sidebar open'
	String get alwaysKeepSidebarOpen => 'Always keep sidebar open';

	/// en: 'Sidebar stays expanded and content area adjusts to fit'
	String get alwaysKeepSidebarOpenDescription => 'Sidebar stays expanded and content area adjusts to fit';

	/// en: 'Keep navigation on content pages'
	String get keepNavOnContentPages => 'Keep navigation on content pages';

	/// en: 'Pages open inside their tab, so the sidebar or bottom bar stays. Off: they open full screen.'
	String get keepNavOnContentPagesDescription => 'Pages open inside their tab, so the sidebar or bottom bar stays. Off: they open full screen.';

	/// en: 'Navigation style'
	String get navigationStyle => 'Navigation style';

	/// en: 'Faded'
	String get navigationStyleFaded => 'Faded';

	/// en: 'Solid'
	String get navigationStyleSolid => 'Solid';

	/// en: 'Rows on the empty Search page'
	String get emptySearchRows => 'Rows on the empty Search page';

	/// en: 'New in library and Trending'
	String get emptySearchRowsBoth => 'New in library and Trending';

	/// en: 'New in library'
	String get emptySearchRowsLibrary => 'New in library';

	/// en: 'Trending'
	String get emptySearchRowsTrending => 'Trending';

	/// en: 'None'
	String get emptySearchRowsNone => 'None';

	/// en: 'Recent searches'
	String get keepRecentSearches => 'Recent searches';

	/// en: 'Kept on this device only. Turning this off also clears the saved ones.'
	String get keepRecentSearchesDescription => 'Kept on this device only. Turning this off also clears the saved ones.';

	/// en: 'Clock'
	String get clock => 'Clock';

	/// en: 'Show the time at the end of the top bar'
	String get clockDescription => 'Show the time at the end of the top bar';

	/// en: '24-hour clock'
	String get clock24Hour => '24-hour clock';

	/// en: 'Off shows 12-hour time with AM/PM'
	String get clock24HourDescription => 'Off shows 12-hour time with AM/PM';

	/// en: '12-hour'
	String get clock12Hour => '12-hour';

	/// en: 'Off'
	String get clockOff => 'Off';

	/// en: 'On'
	String get clockOn => 'On';

	/// en: 'Send to & Remote'
	String get showCompanionRemote => 'Send to & Remote';

	/// en: 'Send titles to your TV or desktop, or use your phone as a remote. Works with devices you pair by code, or your account with Scrunchee Sync.'
	String get showCompanionRemoteDescription => 'Send titles to your TV or desktop, or use your phone as a remote. Works with devices you pair by code, or your account with Scrunchee Sync.';

	/// en: 'Show unwatched count'
	String get showUnwatchedCount => 'Show unwatched count';

	/// en: 'Display unwatched episode count on shows and seasons'
	String get showUnwatchedCountDescription => 'Display unwatched episode count on shows and seasons';

	/// en: 'Show episode number on cards'
	String get showEpisodeNumberOnCards => 'Show episode number on cards';

	/// en: 'Show season and episode number on episode cards'
	String get showEpisodeNumberOnCardsDescription => 'Show season and episode number on episode cards';

	/// en: 'Show season posters on tabs'
	String get showSeasonPostersOnTabs => 'Show season posters on tabs';

	/// en: 'Show each season's poster above its tab'
	String get showSeasonPostersOnTabsDescription => 'Show each season\'s poster above its tab';

	/// en: 'Show media source badges'
	String get showMediaSourceBadges => 'Show media source badges';

	/// en: 'Overlay a badge on posters for items tagged streaming-only or local copy'
	String get showMediaSourceBadgesDescription => 'Overlay a badge on posters for items tagged streaming-only or local copy';

	/// en: 'Badge position'
	String get mediaSourceBadgePosition => 'Badge position';

	/// en: 'Where the media source badge appears on posters'
	String get mediaSourceBadgePositionDescription => 'Where the media source badge appears on posters';

	/// en: 'Top left'
	String get mediaSourceBadgePositionTopLeft => 'Top left';

	/// en: 'Top right'
	String get mediaSourceBadgePositionTopRight => 'Top right';

	/// en: 'Middle left'
	String get mediaSourceBadgePositionMiddleLeft => 'Middle left';

	/// en: 'Middle right'
	String get mediaSourceBadgePositionMiddleRight => 'Middle right';

	/// en: 'Bottom left'
	String get mediaSourceBadgePositionBottomLeft => 'Bottom left';

	/// en: 'Bottom right'
	String get mediaSourceBadgePositionBottomRight => 'Bottom right';

	/// en: 'Full TV cards'
	String get tvFullCardLayout => 'Full TV cards';

	/// en: 'Use image-only TV cards with actor names overlaid'
	String get tvFullCardLayoutDescription => 'Use image-only TV cards with actor names overlaid';

	/// en: 'Splash screen'
	String get splashScreen => 'Splash screen';

	/// en: 'Play the animated logo on launch instead of just showing the static logo'
	String get splashScreenDescription => 'Play the animated logo on launch instead of just showing the static logo';

	/// en: 'Minimum duration'
	String get splashScreenDuration => 'Minimum duration';

	/// en: '${seconds}s'
	String splashScreenDurationSeconds({required Object seconds}) => '${seconds}s';

	/// en: 'Focus glow'
	String get focusGlow => 'Focus glow';

	/// en: 'Draw a soft glow around the focused card'
	String get focusGlowDescription => 'Draw a soft glow around the focused card';

	/// en: 'Focus pop-out'
	String get focusPopOut => 'Focus pop-out';

	/// en: 'Posters and cards grow when selected. Off: they only get the ring.'
	String get focusPopOutDescription => 'Posters and cards grow when selected. Off: they only get the ring.';

	/// en: 'Focus pop-out'
	String get focusPopOutSection => 'Focus pop-out';

	/// en: 'How a poster or row card shows that the remote or mouse is on it.'
	String get focusPopOutSectionDescription => 'How a poster or row card shows that the remote or mouse is on it.';

	/// en: 'Pop-out size'
	String get focusPopOutOptions => 'Pop-out size';

	/// en: 'How much the picture grows. Its title stays where it is.'
	String get focusPopOutOptionsDescription => 'How much the picture grows. Its title stays where it is.';

	/// en: 'Size'
	String get focusPopOutSize => 'Size';

	/// en: 'Small'
	String get focusPopOutSmall => 'Small';

	/// en: 'Medium'
	String get focusPopOutMedium => 'Medium';

	/// en: 'Large'
	String get focusPopOutLarge => 'Large';

	/// en: 'Visual effects'
	String get visualEffects => 'Visual effects';

	/// en: 'Auto'
	String get visualEffectsAuto => 'Auto';

	/// en: 'Reduce effects automatically on low-power devices'
	String get visualEffectsAutoDescription => 'Reduce effects automatically on low-power devices';

	/// en: 'Full'
	String get visualEffectsFull => 'Full';

	/// en: 'Reduced'
	String get visualEffectsReduced => 'Reduced';

	/// en: 'Fewer animations and lower-resolution artwork'
	String get visualEffectsReducedDescription => 'Fewer animations and lower-resolution artwork';

	/// en: 'Hide spoilers for unwatched episodes'
	String get hideSpoilers => 'Hide spoilers for unwatched episodes';

	/// en: 'Blur thumbnails and descriptions for unwatched episodes'
	String get hideSpoilersDescription => 'Blur thumbnails and descriptions for unwatched episodes';

	/// en: 'Discovery restrictions'
	String get discoveryRestrictions => 'Discovery restrictions';

	/// en: 'Apply the rating cap and excluded genres set in Scrunchee Sync to Discovery, Server requests and Search.'
	String get discoveryRestrictionsDescription => 'Apply the rating cap and excluded genres set in Scrunchee Sync to Discovery, Server requests and Search.';

	/// en: 'Hide watched content'
	String get hideWatchedContent => 'Hide watched content';

	/// en: 'Hide fully-watched movies and shows from Home rails, Library Browse, and Discovery'
	String get hideWatchedContentDescription => 'Hide fully-watched movies and shows from Home rails, Library Browse, and Discovery';

	late final TranslationsSettingsHideWatchedScopeEn hideWatchedScope = TranslationsSettingsHideWatchedScopeEn.internal(_root);

	/// en: 'Hide Not interested everywhere'
	String get hideNotInterestedEverywhere => 'Hide Not interested everywhere';

	/// en: 'Not interested titles also leave Search and cast pages, and can't be brought back from the app.'
	String get hideNotInterestedEverywhereDescription => 'Not interested titles also leave Search and cast pages, and can\'t be brought back from the app.';

	/// en: 'Player backend'
	String get playerBackend => 'Player backend';

	/// en: 'ExoPlayer'
	String get exoPlayer => 'ExoPlayer';

	/// en: 'mpv'
	String get mpv => 'mpv';

	/// en: 'Hardware decoding'
	String get hardwareDecoding => 'Hardware decoding';

	/// en: 'Use hardware acceleration when available'
	String get hardwareDecodingDescription => 'Use hardware acceleration when available';

	/// en: 'Buffer size'
	String get bufferSize => 'Buffer size';

	/// en: '${size}MB'
	String bufferSizeMB({required Object size}) => '${size}MB';

	/// en: 'Auto (Recommended)'
	String get bufferSizeAuto => 'Auto (Recommended)';

	/// en: '${heap}MB memory available. A ${size}MB buffer may affect playback.'
	String bufferSizeWarning({required Object heap, required Object size}) => '${heap}MB memory available. A ${size}MB buffer may affect playback.';

	/// en: 'Default quality'
	String get defaultQualityTitle => 'Default quality';

	/// en: 'Used when starting playback. Lower values reduce bandwidth.'
	String get defaultQualityDescription => 'Used when starting playback. Lower values reduce bandwidth.';

	/// en: 'Subtitle styling'
	String get subtitleStyling => 'Subtitle styling';

	/// en: 'Customise subtitle appearance'
	String get subtitleStylingDescription => 'Customise subtitle appearance';

	/// en: 'Small skip duration'
	String get smallSkipDuration => 'Small skip duration';

	/// en: 'Large skip duration'
	String get largeSkipDuration => 'Large skip duration';

	/// en: 'Rewind on resume'
	String get rewindOnResume => 'Rewind on resume';

	/// en: '${seconds} seconds'
	String secondsUnit({required Object seconds}) => '${seconds} seconds';

	/// en: 'Default sleep timer'
	String get defaultSleepTimer => 'Default sleep timer';

	/// en: '${minutes} minutes'
	String minutesUnit({required Object minutes}) => '${minutes} minutes';

	/// en: 'Remember track selections per show/movie'
	String get rememberTrackSelections => 'Remember track selections per show/movie';

	/// en: 'Remember audio and subtitle choices per title'
	String get rememberTrackSelectionsDescription => 'Remember audio and subtitle choices per title';

	/// en: 'Show chapter markers on seek bar'
	String get showChapterMarkersOnTimeline => 'Show chapter markers on seek bar';

	/// en: 'Segment the seek bar at chapter boundaries'
	String get showChapterMarkersOnTimelineDescription => 'Segment the seek bar at chapter boundaries';

	/// en: 'Show trailers'
	String get showTrailers => 'Show trailers';

	/// en: 'Show a trailer button on movie and show detail pages, sourced from TMDB'
	String get showTrailersDescription => 'Show a trailer button on movie and show detail pages, sourced from TMDB';

	/// en: 'TMDB API key'
	String get tmdbApiKey => 'TMDB API key';

	/// en: 'Required for trailers. Get a free key at themoviedb.org/settings/api'
	String get tmdbApiKeyDescription => 'Required for trailers. Get a free key at themoviedb.org/settings/api';

	/// en: 'Paste your TMDB API key'
	String get tmdbApiKeyHint => 'Paste your TMDB API key';

	/// en: 'Click on video to toggle play/pause'
	String get clickVideoTogglesPlayback => 'Click on video to toggle play/pause';

	/// en: 'Click video to play/pause instead of showing controls.'
	String get clickVideoTogglesPlaybackDescription => 'Click video to play/pause instead of showing controls.';

	/// en: 'Video player controls'
	String get videoPlayerControls => 'Video player controls';

	/// en: 'Keyboard shortcuts'
	String get keyboardShortcuts => 'Keyboard shortcuts';

	/// en: 'Customise keyboard shortcuts'
	String get keyboardShortcutsDescription => 'Customise keyboard shortcuts';

	/// en: 'Video player navigation'
	String get videoPlayerNavigation => 'Video player navigation';

	/// en: 'Use arrow keys to navigate video player controls'
	String get videoPlayerNavigationDescription => 'Use arrow keys to navigate video player controls';

	/// en: 'Debug logging'
	String get debugLogging => 'Debug logging';

	/// en: 'Enable detailed logging for troubleshooting'
	String get debugLoggingDescription => 'Enable detailed logging for troubleshooting';

	/// en: 'View logs'
	String get viewLogs => 'View logs';

	/// en: 'View application logs'
	String get viewLogsDescription => 'View application logs';

	/// en: 'Clear cache'
	String get clearCache => 'Clear cache';

	/// en: 'Clear cached images and data. Content may load slower.'
	String get clearCacheDescription => 'Clear cached images and data. Content may load slower.';

	/// en: 'Cache cleared successfully'
	String get clearCacheSuccess => 'Cache cleared successfully';

	/// en: 'Reset settings'
	String get resetSettings => 'Reset settings';

	/// en: 'Restore default settings. This can't be undone.'
	String get resetSettingsDescription => 'Restore default settings. This can\'t be undone.';

	/// en: 'Settings reset successfully'
	String get resetSettingsSuccess => 'Settings reset successfully';

	/// en: 'Backup'
	String get backup => 'Backup';

	/// en: 'Export settings'
	String get exportSettings => 'Export settings';

	/// en: 'Save your preferences to a file'
	String get exportSettingsDescription => 'Save your preferences to a file';

	/// en: 'Settings exported'
	String get exportSettingsSuccess => 'Settings exported';

	/// en: 'Could not export settings'
	String get exportSettingsFailed => 'Could not export settings';

	/// en: 'Import settings'
	String get importSettings => 'Import settings';

	/// en: 'Restore preferences from a file'
	String get importSettingsDescription => 'Restore preferences from a file';

	/// en: 'This will replace your current settings. Continue?'
	String get importSettingsConfirm => 'This will replace your current settings. Continue?';

	/// en: 'Settings imported'
	String get importSettingsSuccess => 'Settings imported';

	/// en: 'Could not import settings'
	String get importSettingsFailed => 'Could not import settings';

	/// en: 'This file isn't a valid Scrunchee settings export'
	String get importSettingsInvalidFile => 'This file isn\'t a valid Scrunchee settings export';

	/// en: 'Sign in before importing settings'
	String get importSettingsNoUser => 'Sign in before importing settings';

	/// en: 'Shortcuts reset to defaults'
	String get shortcutsReset => 'Shortcuts reset to defaults';

	/// en: 'About'
	String get about => 'About';

	/// en: 'App information and licences'
	String get aboutDescription => 'App information and licences';

	/// en: 'Updates'
	String get updates => 'Updates';

	/// en: 'Update available'
	String get updateAvailable => 'Update available';

	/// en: 'Check for updates'
	String get checkForUpdates => 'Check for updates';

	/// en: 'Automatically check for updates on startup'
	String get autoCheckUpdatesOnStartup => 'Automatically check for updates on startup';

	/// en: 'Notify when an update is available at launch'
	String get autoCheckUpdatesOnStartupDescription => 'Notify when an update is available at launch';

	/// en: 'Update channel'
	String get updateChannel => 'Update channel';

	/// en: 'Stable: finished releases. Beta: new features a little early. Pre-release: test builds too.'
	String get updateChannelDescription => 'Stable: finished releases. Beta: new features a little early. Pre-release: test builds too.';

	/// en: 'Stable'
	String get updateChannelStable => 'Stable';

	/// en: 'Beta'
	String get updateChannelBeta => 'Beta';

	/// en: 'Prerelease'
	String get updateChannelPrerelease => 'Prerelease';

	/// en: 'Forgejo server URL'
	String get forgejoBaseUrl => 'Forgejo server URL';

	/// en: 'The web address of your Forgejo instance'
	String get forgejoBaseUrlDescription => 'The web address of your Forgejo instance';

	/// en: 'Your Forgejo instance URL'
	String get forgejoBaseUrlHint => 'Your Forgejo instance URL';

	/// en: 'Forgejo access token'
	String get forgejoToken => 'Forgejo access token';

	/// en: 'A read-only Personal Access Token scoped to the scrunchee-dev repo'
	String get forgejoTokenDescription => 'A read-only Personal Access Token scoped to the scrunchee-dev repo';

	/// en: 'Configured'
	String get forgejoTokenConfigured => 'Configured';

	/// en: 'Paste your Forgejo PAT'
	String get forgejoTokenHint => 'Paste your Forgejo PAT';

	/// en: 'GitHub repository'
	String get githubRepo => 'GitHub repository';

	/// en: 'owner/repo to check for Stable releases, e.g. migingermohawk/scrunchee'
	String get githubRepoDescription => 'owner/repo to check for Stable releases, e.g. migingermohawk/scrunchee';

	/// en: 'owner/repo'
	String get githubRepoHint => 'owner/repo';

	/// en: 'GitHub access token'
	String get githubToken => 'GitHub access token';

	/// en: 'Optional — only needed if the repo above is private'
	String get githubTokenDescription => 'Optional — only needed if the repo above is private';

	/// en: 'Configured'
	String get githubTokenConfigured => 'Configured';

	/// en: 'Paste your GitHub PAT (optional)'
	String get githubTokenHint => 'Paste your GitHub PAT (optional)';

	/// en: 'Please enter a valid number'
	String get validationErrorEnterNumber => 'Please enter a valid number';

	/// en: 'Duration must be between ${min} and ${max} ${unit}'
	String validationErrorDuration({required Object min, required Object max, required Object unit}) => 'Duration must be between ${min} and ${max} ${unit}';

	/// en: 'Shortcut already assigned to ${action}'
	String shortcutAlreadyAssigned({required Object action}) => 'Shortcut already assigned to ${action}';

	/// en: 'Shortcut updated for ${action}'
	String shortcutUpdated({required Object action}) => 'Shortcut updated for ${action}';

	/// en: 'Auto skip'
	String get autoSkip => 'Auto skip';

	/// en: 'Auto skip intro'
	String get autoSkipIntro => 'Auto skip intro';

	/// en: 'Automatically skip intro markers after a few seconds'
	String get autoSkipIntroDescription => 'Automatically skip intro markers after a few seconds';

	/// en: 'Auto skip credits'
	String get autoSkipCredits => 'Auto skip credits';

	/// en: 'Automatically skip credits and play next episode'
	String get autoSkipCreditsDescription => 'Automatically skip credits and play next episode';

	/// en: 'Force fallback markers'
	String get forceSkipMarkerFallback => 'Force fallback markers';

	/// en: 'Use chapter title patterns even when Plex has markers'
	String get forceSkipMarkerFallbackDescription => 'Use chapter title patterns even when Plex has markers';

	/// en: 'Auto skip delay'
	String get autoSkipDelay => 'Auto skip delay';

	/// en: 'Wait ${seconds} seconds before auto-skipping'
	String autoSkipDelayDescription({required Object seconds}) => 'Wait ${seconds} seconds before auto-skipping';

	/// en: 'Intro marker pattern'
	String get introPattern => 'Intro marker pattern';

	/// en: 'Regex pattern to match intro markers in chapter titles'
	String get introPatternDescription => 'Regex pattern to match intro markers in chapter titles';

	/// en: 'Credits marker pattern'
	String get creditsPattern => 'Credits marker pattern';

	/// en: 'Regex pattern to match credits markers in chapter titles'
	String get creditsPatternDescription => 'Regex pattern to match credits markers in chapter titles';

	/// en: 'Invalid regular expression'
	String get invalidRegex => 'Invalid regular expression';

	/// en: 'Downloads'
	String get downloads => 'Downloads';

	/// en: 'Choose where to store downloaded content'
	String get downloadLocationDescription => 'Choose where to store downloaded content';

	/// en: 'Default (App storage)'
	String get downloadLocationDefault => 'Default (App storage)';

	/// en: 'Custom location'
	String get downloadLocationCustom => 'Custom location';

	/// en: 'Select folder'
	String get selectFolder => 'Select folder';

	/// en: 'Reset to default'
	String get resetToDefault => 'Reset to default';

	/// en: 'Current: ${path}'
	String currentPath({required Object path}) => 'Current: ${path}';

	/// en: 'Download location changed'
	String get downloadLocationChanged => 'Download location changed';

	/// en: 'Download location reset to default'
	String get downloadLocationReset => 'Download location reset to default';

	/// en: 'Selected folder is not writable'
	String get downloadLocationInvalid => 'Selected folder is not writable';

	/// en: 'Failed to select folder'
	String get downloadLocationSelectError => 'Failed to select folder';

	/// en: 'Download on WiFi only'
	String get downloadOnWifiOnly => 'Download on WiFi only';

	/// en: 'Prevent downloads when on cellular data'
	String get downloadOnWifiOnlyDescription => 'Prevent downloads when on cellular data';

	/// en: 'Auto-remove watched downloads'
	String get autoRemoveWatchedDownloads => 'Auto-remove watched downloads';

	/// en: 'Delete watched downloads automatically'
	String get autoRemoveWatchedDownloadsDescription => 'Delete watched downloads automatically';

	/// en: 'Chunked downloads (Jellyfin)'
	String get jellyfinChunkedDownloads => 'Chunked downloads (Jellyfin)';

	/// en: 'Download in several parts at once for faster transfers.'
	String get jellyfinChunkedDownloadsDescription => 'Download in several parts at once for faster transfers.';

	/// en: 'Chunks'
	String get jellyfinDownloadChunksLabel => 'Chunks';

	/// en: '${chunks}'
	String jellyfinDownloadChunksValue({required Object chunks}) => '${chunks}';

	/// en: 'Media source badges'
	String get mediaSourceBadges => 'Media source badges';

	/// en: 'Show tag-based badges on posters for streaming-only and local-copy items'
	String get mediaSourceBadgesDescription => 'Show tag-based badges on posters for streaming-only and local-copy items';

	/// en: 'Streaming tag/label'
	String get badgeStreamingLabel => 'Streaming tag/label';

	/// en: 'e.g. stream'
	String get badgeStreamingLabelHint => 'e.g. stream';

	/// en: 'Local copy tag/label'
	String get localCopyLabel => 'Local copy tag/label';

	/// en: 'e.g. download'
	String get localCopyLabelHint => 'e.g. download';

	/// en: 'Downloads are blocked on cellular. Use WiFi or change the setting.'
	String get cellularDownloadBlocked => 'Downloads are blocked on cellular. Use WiFi or change the setting.';

	/// en: 'Maximum volume'
	String get maxVolume => 'Maximum volume';

	/// en: 'Allow volume boost above 100% for quiet media'
	String get maxVolumeDescription => 'Allow volume boost above 100% for quiet media';

	/// en: '${percent}%'
	String maxVolumePercent({required Object percent}) => '${percent}%';

	/// en: 'Trakt'
	String get trakt => 'Trakt';

	/// en: 'Sync watch history with Trakt'
	String get traktDescription => 'Sync watch history with Trakt';

	/// en: 'Trackers'
	String get trackers => 'Trackers';

	/// en: 'Sync progress to Trakt and Simkl'
	String get trackersDescription => 'Sync progress to Trakt and Simkl';

	/// en: 'Integrations'
	String get integrations => 'Integrations';

	/// en: 'Seerr and tracker connections'
	String get integrationsDescription => 'Seerr and tracker connections';

	/// en: 'Comments & ratings'
	String get comments => 'Comments & ratings';

	/// en: 'Trakt, TMDB, and Scrob comments and ratings'
	String get commentsDescription => 'Trakt, TMDB, and Scrob comments and ratings';

	/// en: 'Show Trakt comments'
	String get showTraktComments => 'Show Trakt comments';

	/// en: 'Public comments from Trakt. No Trakt account needed.'
	String get showTraktCommentsDescription => 'Public comments from Trakt. No Trakt account needed.';

	/// en: 'Show TMDB comments'
	String get showTmdbComments => 'Show TMDB comments';

	/// en: 'Public reviews from TMDB. Works through Scrunchee Sync, or with your own TMDB key under Keys.'
	String get showTmdbCommentsDescription => 'Public reviews from TMDB. Works through Scrunchee Sync, or with your own TMDB key under Keys.';

	/// en: 'Show Scrob comments'
	String get showScrobComments => 'Show Scrob comments';

	/// en: 'Comments from your self-hosted Scrob instance, from users with a public profile'
	String get showScrobCommentsDescription => 'Comments from your self-hosted Scrob instance, from users with a public profile';

	/// en: 'Show Scrob recommendations'
	String get showScrobRecommendations => 'Show Scrob recommendations';

	/// en: 'Personal picks from Scrob. Needs a Seerr connection to show.'
	String get showScrobRecommendationsDescription => 'Personal picks from Scrob. Needs a Seerr connection to show.';

	/// en: 'Show Scrob ratings'
	String get showScrobFriendsRatings => 'Show Scrob ratings';

	/// en: 'Rate titles on Scrob and see the ratings of people you follow on title pages.'
	String get showScrobFriendsRatingsDescription => 'Rate titles on Scrob and see the ratings of people you follow on title pages.';

	/// en: 'Profile pictures'
	String get jellyfinPicturesForScrobHeader => 'Profile pictures';

	/// en: 'Jellyfin profile pictures'
	String get jellyfinPicturesForScrob => 'Jellyfin profile pictures';

	/// en: 'Use Jellyfin pictures instead of Scrob ones on Social, profiles and comments. Nothing changes in Scrob.'
	String get jellyfinPicturesForScrobDescription => 'Use Jellyfin pictures instead of Scrob ones on Social, profiles and comments. Nothing changes in Scrob.';

	/// en: 'Off (Scrob pictures only)'
	String get jellyfinPicturesForScrobOff => 'Off (Scrob pictures only)';

	/// en: 'Only when Scrob has none'
	String get jellyfinPicturesForScrobMissing => 'Only when Scrob has none';

	/// en: 'Always'
	String get jellyfinPicturesForScrobAlways => 'Always';

	/// en: 'Scrob only (Social is built on Scrob); display only'
	String get jellyfinPicturesForScrobScope => 'Scrob only (Social is built on Scrob); display only';

	/// en: 'Comments from people you follow are automatically highlighted below. For a dedicated feed of what friends watched/rated, see Integrations → Trackers → Trakt → Friends Activity.'
	String get commentsFriendsCrossReference => 'Comments from people you follow are automatically highlighted below. For a dedicated feed of what friends watched/rated, see Integrations → Trackers → Trakt → Friends Activity.';

	/// en: 'Scrob server URL'
	String get scrobBaseUrl => 'Scrob server URL';

	/// en: 'Your self-hosted Scrob instance's address'
	String get scrobBaseUrlDescription => 'Your self-hosted Scrob instance\'s address';

	/// en: 'Scrob API key'
	String get scrobApiKey => 'Scrob API key';

	/// en: 'Your own account's API key, from Scrob's account settings'
	String get scrobApiKeyDescription => 'Your own account\'s API key, from Scrob\'s account settings';

	/// en: 'Scrob username'
	String get scrobUsername => 'Scrob username';

	/// en: 'Your Scrob username - only needed to highlight comments from people you follow'
	String get scrobUsernameDescription => 'Your Scrob username - only needed to highlight comments from people you follow';

	/// en: 'Sync from Jellyfin plugin'
	String get scrunchSyncNow => 'Sync from Jellyfin plugin';

	/// en: 'Pull everything the Scrunchee Sync plugin has configured for you on your Jellyfin server'
	String get scrunchSyncNowDescription => 'Pull everything the Scrunchee Sync plugin has configured for you on your Jellyfin server';

	/// en: 'Not connected to a Jellyfin server'
	String get scrunchSyncNoJellyfin => 'Not connected to a Jellyfin server';

	/// en: 'No Scrunchee Sync plugin found, or nothing is set there yet'
	String get scrunchSyncNothingFound => 'No Scrunchee Sync plugin found, or nothing is set there yet';

	/// en: 'Couldn't reach Scrunchee Sync (${reason})'
	String scrunchSyncUnreachable({required Object reason}) => 'Couldn\'t reach Scrunchee Sync (${reason})';

	/// en: 'the server refused the sign-in'
	String get scrunchSyncReasonSignIn => 'the server refused the sign-in';

	/// en: 'server error ${status}'
	String scrunchSyncReasonServer({required Object status}) => 'server error ${status}';

	/// en: 'no answer in time'
	String get scrunchSyncReasonTimeout => 'no answer in time';

	/// en: 'no connection to the server'
	String get scrunchSyncReasonNetwork => 'no connection to the server';

	/// en: 'unexpected answer from the server'
	String get scrunchSyncReasonBadAnswer => 'unexpected answer from the server';

	/// en: 'Keys synced from Jellyfin'
	String get scrunchSyncSuccess => 'Keys synced from Jellyfin';

	/// en: 'Managed by Scrunchee plugin'
	String get managedByPlugin => 'Managed by Scrunchee plugin';

	/// en: 'Everything a Jellyfin plugin is currently managing for this profile'
	String get managedByPluginDescription => 'Everything a Jellyfin plugin is currently managing for this profile';

	/// en: 'No Scrunchee Sync plugin found for this profile yet.'
	String get managedByPluginNotFound => 'No Scrunchee Sync plugin found for this profile yet.';

	/// en: 'Plugin found, but nothing is currently configured for this Jellyfin user.'
	String get managedByPluginFoundNothingManaged => 'Plugin found, but nothing is currently configured for this Jellyfin user.';

	/// en: 'Manual override'
	String get managedByPluginOverride => 'Manual override';

	/// en: 'Set this yourself. Scrunchee Sync stops changing it until you turn this off.'
	String get managedByPluginOverrideDescription => 'Set this yourself. Scrunchee Sync stops changing it until you turn this off.';

	/// en: 'Request notifications'
	String get requestNotifications => 'Request notifications';

	/// en: 'Tell me in the app when a request of mine is approved, declined or available.'
	String get requestNotificationsDescription => 'Tell me in the app when a request of mine is approved, declined or available.';

	/// en: 'Notifications'
	String get requestNotificationsSection => 'Notifications';

	/// en: 'The bell on Home shows what happened to your own requests.'
	String get requestNotificationsSectionDescription => 'The bell on Home shows what happened to your own requests.';

	/// en: 'Let the plugin manage my settings'
	String get managedByPluginAll => 'Let the plugin manage my settings';

	/// en: 'On: Scrunchee Sync sets everything below. Off: you set it all yourself.'
	String get managedByPluginAllDescription => 'On: Scrunchee Sync sets everything below. Off: you set it all yourself.';

	/// en: 'Mixed: you have taken over some of the settings below. Turn this on to give them all back to the plugin.'
	String get managedByPluginAllMixed => 'Mixed: you have taken over some of the settings below. Turn this on to give them all back to the plugin.';

	/// en: 'Settings with a padlock are locked by your admin and can't be changed here.'
	String get managedByPluginLockedNote => 'Settings with a padlock are locked by your admin and can\'t be changed here.';

	/// en: 'Media source badges'
	String get managedFieldMediaSourceBadges => 'Media source badges';

	/// en: 'Home screen collection rows'
	String get managedFieldCollectionRows => 'Home screen collection rows';

	/// en: 'Seerr connection'
	String get managedFieldSeerrConnection => 'Seerr connection';

	/// en: 'Reorder and hide libraries'
	String get manageLibrariesDescription => 'Reorder and hide libraries';

	/// en: 'Manage servers, profiles, and connections'
	String get connectionsHubDescription => 'Manage servers, profiles, and connections';

	/// en: 'Download location, Wi-Fi only, auto-remove watched'
	String get downloadsHubDescription => 'Download location, Wi-Fi only, auto-remove watched';

	/// en: 'Customise keyboard shortcuts and controller navigation'
	String get keyboardShortcutsHubDescription => 'Customise keyboard shortcuts and controller navigation';

	/// en: 'Debug logging, crash logs, updates, cache, reset'
	String get advancedHubDescription => 'Debug logging, crash logs, updates, cache, reset';

	/// en: 'Check for and manage app updates'
	String get updatesHubDescription => 'Check for and manage app updates';

	/// en: 'Export or import your settings'
	String get backupHubDescription => 'Export or import your settings';

	/// en: 'Receive from your phone'
	String get companionRemoteServer => 'Receive from your phone';

	/// en: 'Let your phone send titles to this device and control it (paired devices, or your account with Scrunchee Sync)'
	String get companionRemoteServerDescription => 'Let your phone send titles to this device and control it (paired devices, or your account with Scrunchee Sync)';

	/// en: 'Auto Picture-in-Picture'
	String get autoPip => 'Auto Picture-in-Picture';

	/// en: 'Enter picture-in-picture when leaving during playback'
	String get autoPipDescription => 'Enter picture-in-picture when leaving during playback';

	/// en: 'Match content frame rate'
	String get matchContentFrameRate => 'Match content frame rate';

	/// en: 'Match display refresh rate to video content'
	String get matchContentFrameRateDescription => 'Match display refresh rate to video content';

	/// en: 'Match refresh rate'
	String get matchRefreshRate => 'Match refresh rate';

	/// en: 'Match display refresh rate in fullscreen'
	String get matchRefreshRateDescription => 'Match display refresh rate in fullscreen';

	/// en: 'Match dynamic range'
	String get matchDynamicRange => 'Match dynamic range';

	/// en: 'Switch HDR on for HDR content, then back to SDR'
	String get matchDynamicRangeDescription => 'Switch HDR on for HDR content, then back to SDR';

	/// en: 'Display switch delay'
	String get displaySwitchDelay => 'Display switch delay';

	/// en: 'Tunneled playback'
	String get tunneledPlayback => 'Tunneled playback';

	/// en: 'Use video tunneling. Disable if HDR playback shows black video.'
	String get tunneledPlaybackDescription => 'Use video tunneling. Disable if HDR playback shows black video.';

	/// en: 'Audio passthrough'
	String get audioPassthrough => 'Audio passthrough';

	/// en: 'Send Dolby and DTS audio to your receiver or TV untouched, for surround sound. Turn off if there's no sound.'
	String get audioPassthroughDescription => 'Send Dolby and DTS audio to your receiver or TV untouched, for surround sound. Turn off if there\'s no sound.';

	/// en: 'Dolby Vision conversion'
	String get dvConversionMode => 'Dolby Vision conversion';

	/// en: 'Choose how ExoPlayer handles Dolby Vision Profile 7 files.'
	String get dvConversionModeDescription => 'Choose how ExoPlayer handles Dolby Vision Profile 7 files.';

	/// en: 'Auto'
	String get dvConversionAuto => 'Auto';

	/// en: 'Native / disabled'
	String get dvConversionNative => 'Native / disabled';

	/// en: 'P7 → P8.1'
	String get dvConversionDv81 => 'P7 → P8.1';

	/// en: 'P7 → HEVC'
	String get dvConversionHevcStrip => 'P7 → HEVC';

	/// en: 'Use device capability detection and normal fallback behaviour'
	String get dvConversionAutoDescription => 'Use device capability detection and normal fallback behaviour';

	/// en: 'Force native DV7 and suppress DV conversion retry'
	String get dvConversionNativeDescription => 'Force native DV7 and suppress DV conversion retry';

	/// en: 'Force inline RPU conversion to Dolby Vision profile 8.1'
	String get dvConversionDv81Description => 'Force inline RPU conversion to Dolby Vision profile 8.1';

	/// en: 'Strip Dolby Vision RPU/EL layers and present plain HEVC'
	String get dvConversionHevcStripDescription => 'Strip Dolby Vision RPU/EL layers and present plain HEVC';

	/// en: 'Ask for profile on app open'
	String get requireProfileSelectionOnOpen => 'Ask for profile on app open';

	/// en: 'Show profile selection every time the app is opened'
	String get requireProfileSelectionOnOpenDescription => 'Show profile selection every time the app is opened';

	/// en: 'Force TV mode'
	String get forceTvMode => 'Force TV mode';

	/// en: 'Force TV layout. For devices that don't auto-detect. Requires restart.'
	String get forceTvModeDescription => 'Force TV layout. For devices that don\'t auto-detect. Requires restart.';

	/// en: 'Start in fullscreen'
	String get startInFullscreen => 'Start in fullscreen';

	/// en: 'Open Scrunchee in fullscreen mode at launch'
	String get startInFullscreenDescription => 'Open Scrunchee in fullscreen mode at launch';

	/// en: 'Exit fullscreen on player close'
	String get exitFullscreenOnPlayerClose => 'Exit fullscreen on player close';

	/// en: 'Automatically exit fullscreen when closing the video player'
	String get exitFullscreenOnPlayerCloseDescription => 'Automatically exit fullscreen when closing the video player';

	/// en: 'Auto-hide performance overlay'
	String get autoHidePerformanceOverlay => 'Auto-hide performance overlay';

	/// en: 'Fade the performance overlay with the playback controls'
	String get autoHidePerformanceOverlayDescription => 'Fade the performance overlay with the playback controls';

	/// en: 'Show navigation bar labels'
	String get showNavBarLabels => 'Show navigation bar labels';

	/// en: 'Display text labels under navigation bar icons'
	String get showNavBarLabelsDescription => 'Display text labels under navigation bar icons';

	/// en: 'Startup section'
	String get startupSection => 'Startup section';

	/// en: 'Choose which section Scrunchee opens to when it starts'
	String get startupSectionDescription => 'Choose which section Scrunchee opens to when it starts';

	/// en: 'Reorder navigation tabs'
	String get reorderNavTabs => 'Reorder navigation tabs';

	/// en: 'Change the order of Libraries, Live TV, Discovery, Search, and Downloads'
	String get reorderNavTabsDescription => 'Change the order of Libraries, Live TV, Discovery, Search, and Downloads';

	/// en: 'Default to favourite channels'
	String get liveTvDefaultFavorites => 'Default to favourite channels';

	/// en: 'Show only favourite channels when opening Live TV'
	String get liveTvDefaultFavoritesDescription => 'Show only favourite channels when opening Live TV';

	/// en: 'Display'
	String get display => 'Display';

	/// en: 'Theme & language'
	String get displayGroupThemeLanguage => 'Theme & language';

	/// en: 'Cards & layout'
	String get displayGroupCardsLayout => 'Cards & layout';

	/// en: 'Startup'
	String get displayGroupStartup => 'Startup';

	/// en: 'Language, card sizes, layout and poster options'
	String get displayDescription => 'Language, card sizes, layout and poster options';

	/// en: 'Home screen'
	String get homeScreen => 'Home screen';

	/// en: 'Hero carousel, continue watching, and home hub options'
	String get homeScreenDescription => 'Hero carousel, continue watching, and home hub options';

	/// en: 'Navigation'
	String get navigation => 'Navigation';

	/// en: 'Startup section, sidebar, and library navigation options'
	String get navigationDescription => 'Startup section, sidebar, and library navigation options';

	/// en: 'Window'
	String get window => 'Window';

	/// en: 'Fullscreen and window behaviour'
	String get windowDescription => 'Fullscreen and window behaviour';

	/// en: 'Content'
	String get content => 'Content';

	/// en: 'Live TV, spoilers, and episode/profile behaviour'
	String get contentDescription => 'Live TV, spoilers, and episode/profile behaviour';

	/// en: 'Player'
	String get player => 'Player';

	/// en: 'Playback engine, hardware decoding, and quality options'
	String get playerDescription => 'Playback engine, hardware decoding, and quality options';

	/// en: 'Subtitles & configuration'
	String get subtitlesAndConfig => 'Subtitles & configuration';

	/// en: 'Subtitle styling and advanced mpv configuration'
	String get subtitlesAndConfigDescription => 'Subtitle styling and advanced mpv configuration';

	/// en: 'Seek & timing'
	String get seekAndTiming => 'Seek & timing';

	/// en: 'Skip durations, resume rewind, sleep timer, and volume'
	String get seekAndTimingDescription => 'Skip durations, resume rewind, sleep timer, and volume';

	/// en: 'Behaviour'
	String get behavior => 'Behaviour';

	/// en: 'Companion remote and other playback behaviour'
	String get behaviorDescription => 'Companion remote and other playback behaviour';

	/// en: 'Automatically skip intros and credits'
	String get autoSkipDescription => 'Automatically skip intros and credits';

	/// en: 'Seasonal content'
	String get seasonalContent => 'Seasonal content';

	/// en: 'Seasonal rows'
	String get seasonalRows => 'Seasonal rows';

	/// en: 'During a season such as Halloween or Christmas, Home and Discovery show its titles.'
	String get seasonalRowsDescription => 'During a season such as Halloween or Christmas, Home and Discovery show its titles.';

	/// en: 'Seasonal rows to request'
	String get seasonalRequestRows => 'Seasonal rows to request';

	/// en: 'Show the season's titles to request on Home, even with Seerr rows turned off.'
	String get seasonalRequestRowsDescription => 'Show the season\'s titles to request on Home, even with Seerr rows turned off.';

	/// en: 'Seasonal effects'
	String get seasonalEffects => 'Seasonal effects';

	/// en: 'Snow, cobwebs, confetti and more over Home and Discovery while a season is on'
	String get seasonalEffectsDescription => 'Snow, cobwebs, confetti and more over Home and Discovery while a season is on';

	/// en: 'Trakt client ID'
	String get traktClientId => 'Trakt client ID';

	/// en: 'From your own Trakt app at trakt.tv/oauth/applications. Needed to sign in to Trakt.'
	String get traktClientIdDescription => 'From your own Trakt app at trakt.tv/oauth/applications. Needed to sign in to Trakt.';

	/// en: 'Paste your Trakt client ID'
	String get traktClientIdHint => 'Paste your Trakt client ID';

	/// en: 'Trakt client secret'
	String get traktClientSecret => 'Trakt client secret';

	/// en: 'The secret of the same Trakt app. Needed to sign in to Trakt.'
	String get traktClientSecretDescription => 'The secret of the same Trakt app. Needed to sign in to Trakt.';

	/// en: 'Paste your Trakt client secret'
	String get traktClientSecretHint => 'Paste your Trakt client secret';

	/// en: 'Simkl client ID'
	String get simklClientId => 'Simkl client ID';

	/// en: 'From your own Simkl app at simkl.com/settings/developer. Needed to sign in to Simkl.'
	String get simklClientIdDescription => 'From your own Simkl app at simkl.com/settings/developer. Needed to sign in to Simkl.';

	/// en: 'Paste your Simkl client ID'
	String get simklClientIdHint => 'Paste your Simkl client ID';

	/// en: 'Update sources'
	String get updateSources => 'Update sources';

	/// en: 'Where Stable, Beta and Pre-release updates come from'
	String get updateSourcesDescription => 'Where Stable, Beta and Pre-release updates come from';

	/// en: 'Stable'
	String get updateSourcesStable => 'Stable';

	/// en: 'Stable releases come from the Scrunchee GitHub repository.'
	String get updateSourcesStableNote => 'Stable releases come from the Scrunchee GitHub repository.';

	/// en: 'Beta (minor releases)'
	String get updateSourcesBeta => 'Beta (minor releases)';

	/// en: 'Use Forgejo for Beta'
	String get betaFromForgejo => 'Use Forgejo for Beta';

	/// en: 'Off: Beta comes from GitHub. On: from your Forgejo server.'
	String get betaFromForgejoDescription => 'Off: Beta comes from GitHub. On: from your Forgejo server.';

	/// en: 'Pre-release'
	String get updateSourcesPrerelease => 'Pre-release';

	/// en: 'Pre-release builds always come from Forgejo, never from GitHub.'
	String get updateSourcesPrereleaseNote => 'Pre-release builds always come from Forgejo, never from GitHub.';

	/// en: 'Forgejo server'
	String get updateSourcesForgejo => 'Forgejo server';

	/// en: 'Tracker apps'
	String get trackerApps => 'Tracker apps';

	/// en: 'Look & feel'
	String get areaLookAndFeel => 'Look & feel';

	/// en: 'How Scrunchee looks: theme, posters, cards and the window.'
	String get areaLookAndFeelDescription => 'How Scrunchee looks: theme, posters, cards and the window.';

	/// en: 'Home and navigation'
	String get areaHomeNavigation => 'Home and navigation';

	/// en: 'What the home screen shows and how you move around the app.'
	String get areaHomeNavigationDescription => 'What the home screen shows and how you move around the app.';

	/// en: 'Playback'
	String get areaPlayback => 'Playback';

	/// en: 'The player, subtitles, skipping and the controls you play with.'
	String get areaPlaybackDescription => 'The player, subtitles, skipping and the controls you play with.';

	/// en: 'Downloads'
	String get areaDownloads => 'Downloads';

	/// en: 'Saving videos to watch offline.'
	String get areaDownloadsDescription => 'Saving videos to watch offline.';

	/// en: 'Accounts and services'
	String get areaAccounts => 'Accounts and services';

	/// en: 'Your servers, profiles, requests, trackers and comments.'
	String get areaAccountsDescription => 'Your servers, profiles, requests, trackers and comments.';

	/// en: 'Server settings'
	String get areaServer => 'Server settings';

	/// en: 'Settings your Scrunchee plugin controls for you.'
	String get areaServerDescription => 'Settings your Scrunchee plugin controls for you.';

	/// en: 'Updates and about'
	String get areaUpdatesAbout => 'Updates and about';

	/// en: 'Keep the app up to date and see what version you have.'
	String get areaUpdatesAboutDescription => 'Keep the app up to date and see what version you have.';

	/// en: 'Advanced'
	String get areaAdvanced => 'Advanced';

	/// en: 'Logs, backups, cache and resetting. For fixing things.'
	String get areaAdvancedDescription => 'Logs, backups, cache and resetting. For fixing things.';

	/// en: 'Appearance'
	String get sectionAppearance => 'Appearance';

	/// en: 'Colours, layout and how items are drawn.'
	String get sectionAppearanceDescription => 'Colours, layout and how items are drawn.';

	/// en: 'Library'
	String get sectionLibrary => 'Library';

	/// en: 'How titles are shown and labelled.'
	String get sectionLibraryDescription => 'How titles are shown and labelled.';

	/// en: 'Home screen'
	String get sectionHomeScreen => 'Home screen';

	/// en: 'The rows and start-up choices on the home screen.'
	String get sectionHomeScreenDescription => 'The rows and start-up choices on the home screen.';

	/// en: 'Moving around'
	String get sectionMoving => 'Moving around';

	/// en: 'Menus, tabs and the sidebar.'
	String get sectionMovingDescription => 'Menus, tabs and the sidebar.';

	/// en: 'Player'
	String get sectionPlayer => 'Player';

	/// en: 'How video plays.'
	String get sectionPlayerDescription => 'How video plays.';

	/// en: 'Subtitles'
	String get sectionSubtitles => 'Subtitles';

	/// en: 'Subtitle look and language.'
	String get sectionSubtitlesDescription => 'Subtitle look and language.';

	/// en: 'Controls and skipping'
	String get sectionControls => 'Controls and skipping';

	/// en: 'Seeking, auto-skip and keys.'
	String get sectionControlsDescription => 'Seeking, auto-skip and keys.';

	/// en: 'Servers and people'
	String get sectionServers => 'Servers and people';

	/// en: 'Where your media comes from and who is using the app.'
	String get sectionServersDescription => 'Where your media comes from and who is using the app.';

	/// en: 'Requests and tracking'
	String get sectionRequests => 'Requests and tracking';

	/// en: 'Ask for new titles and keep your watch history in sync.'
	String get sectionRequestsDescription => 'Ask for new titles and keep your watch history in sync.';

	/// en: 'Keys'
	String get sectionKeys => 'Keys';

	/// en: 'Keys other services need to work with Scrunchee.'
	String get sectionKeysDescription => 'Keys other services need to work with Scrunchee.';

	/// en: 'Updates'
	String get sectionUpdates => 'Updates';

	/// en: 'Where new versions come from.'
	String get sectionUpdatesDescription => 'Where new versions come from.';

	/// en: 'About'
	String get sectionAbout => 'About';

	/// en: 'Version and licences.'
	String get sectionAboutDescription => 'Version and licences.';

	/// en: 'Search settings'
	String get settingsSearchHint => 'Search settings';

	/// en: 'No settings match "${query}".'
	String settingsSearchNone({required Object query}) => 'No settings match "${query}".';

	/// en: 'In ${area}'
	String settingsSearchResultIn({required Object area}) => 'In ${area}';

	/// en: 'API keys'
	String get apiKeys => 'API keys';

	/// en: 'Keys for TMDB and the Trakt and Simkl apps.'
	String get apiKeysDescription => 'Keys for TMDB and the Trakt and Simkl apps.';

	/// en: 'Light or dark, colours and depth'
	String get themeSummaryHint => 'Light or dark, colours and depth';

	/// en: 'Keys for other services. Leave blank unless you were given one.'
	String get apiKeysScreenDescription => 'Keys for other services. Leave blank unless you were given one.';

	/// en: 'TMDB'
	String get apiKeysTmdb => 'TMDB';

	/// en: 'Used for comments, ratings and artwork details.'
	String get apiKeysTmdbDescription => 'Used for comments, ratings and artwork details.';

	/// en: 'The app keys for the trackers you have switched on.'
	String get trackerAppsDescription => 'The app keys for the trackers you have switched on.';

	/// en: 'Language'
	String get displayGroupLanguage => 'Language';

	/// en: 'The language the app's own menus and buttons use.'
	String get displayGroupLanguageDescription => 'The language the app\'s own menus and buttons use.';

	/// en: 'Settings Scrunchee Sync on your server sets for you. They're hidden elsewhere; turn one on to set it yourself.'
	String get managedByPluginPageDescription => 'Settings Scrunchee Sync on your server sets for you. They\'re hidden elsewhere; turn one on to set it yourself.';

	/// en: 'Not on this Scrob server'
	String get scrobMissingTitle => 'Not on this Scrob server';

	/// en: 'Some features need the Scrunchee version of Scrob. This server doesn't have it, so they're hidden.'
	String get scrobMissingDescription => 'Some features need the Scrunchee version of Scrob. This server doesn\'t have it, so they\'re hidden.';

	/// en: 'Picked for you'
	String get scrobMissingRecommendations => 'Picked for you';

	/// en: 'Recommendations from what you watch and rate.'
	String get scrobMissingRecommendationsDescription => 'Recommendations from what you watch and rate.';

	/// en: 'Hide titles you've watched'
	String get scrobMissingWatchedIds => 'Hide titles you\'ve watched';

	/// en: 'Keeps what you've already seen out of Discovery.'
	String get scrobMissingWatchedIdsDescription => 'Keeps what you\'ve already seen out of Discovery.';

	/// en: 'Watched by'
	String get scrobMissingWatchers => 'Watched by';

	/// en: 'Which of your friends watched a title.'
	String get scrobMissingWatchersDescription => 'Which of your friends watched a title.';

	/// en: 'Friends' ratings'
	String get scrobMissingFriendRatings => 'Friends\' ratings';

	/// en: 'A friend's rating next to a title.'
	String get scrobMissingFriendRatingsDescription => 'A friend\'s rating next to a title.';

	/// en: 'Your full friends list'
	String get scrobMissingFollowLists => 'Your full friends list';

	/// en: 'Without it only your first eight friends appear.'
	String get scrobMissingFollowListsDescription => 'Without it only your first eight friends appear.';

	/// en: 'Posting comments to Scrob'
	String get scrobMissingCommentWrite => 'Posting comments to Scrob';

	/// en: 'Writing, editing and deleting comments.'
	String get scrobMissingCommentWriteDescription => 'Writing, editing and deleting comments.';

	/// en: 'Check again'
	String get scrobMissingCheckAgain => 'Check again';

	/// en: 'Ask this server again which of these it has, for example after updating it.'
	String get scrobMissingCheckAgainDescription => 'Ask this server again which of these it has, for example after updating it.';

	/// en: 'Get the Scrunchee fork of Scrob'
	String get scrobMissingGetFork => 'Get the Scrunchee fork of Scrob';

	/// en: 'Adds these features to Scrob; everything else stays the same.'
	String get scrobMissingGetForkDescription => 'Adds these features to Scrob; everything else stays the same.';

	/// en: 'What happens when the app opens.'
	String get displayGroupStartupDescription => 'What happens when the app opens.';

	/// en: 'Logo length'
	String get splashScreenOptions => 'Logo length';

	/// en: 'How long the animated logo plays at start-up.'
	String get splashScreenOptionsDescription => 'How long the animated logo plays at start-up.';

	/// en: 'Faster downloads'
	String get downloadsChunkedTitle => 'Faster downloads';

	/// en: 'Download in several parts at once. Helps with slow servers.'
	String get downloadsChunkedDescription => 'Download in several parts at once. Helps with slow servers.';

	/// en: 'Chunks'
	String get downloadsChunkedOptions => 'Chunks';

	/// en: 'How many parts a download is split into.'
	String get downloadsChunkedOptionsDescription => 'How many parts a download is split into.';

	/// en: 'Clock'
	String get clockSection => 'Clock';

	/// en: 'Show the time on the home screen.'
	String get clockSectionDescription => 'Show the time on the home screen.';

	/// en: 'Clock format'
	String get clockOptions => 'Clock format';

	/// en: 'How the time is written.'
	String get clockOptionsDescription => 'How the time is written.';

	/// en: 'Send to and Remote'
	String get companionRemoteSection => 'Send to and Remote';

	/// en: 'Control this device from another one, or play something here from another device.'
	String get companionRemoteSectionDescription => 'Control this device from another one, or play something here from another device.';

	/// en: 'Receiving'
	String get companionRemoteOptions => 'Receiving';

	/// en: 'Let other devices play on this one.'
	String get companionRemoteOptionsDescription => 'Let other devices play on this one.';

	/// en: 'Badges'
	String get badgesSection => 'Badges';

	/// en: 'A small icon on posters that shows where a title comes from.'
	String get badgesSectionDescription => 'A small icon on posters that shows where a title comes from.';

	/// en: 'Badge position'
	String get badgePositionSection => 'Badge position';

	/// en: 'Which corner of the poster the badge sits in.'
	String get badgePositionSectionDescription => 'Which corner of the poster the badge sits in.';

	/// en: 'Skipping'
	String get autoSkipSection => 'Skipping';

	/// en: 'Skip intros and credits on their own.'
	String get autoSkipSectionDescription => 'Skip intros and credits on their own.';

	/// en: 'Fine tuning'
	String get autoSkipFineTuning => 'Fine tuning';

	/// en: 'When skipping happens and how the intro and credits are found.'
	String get autoSkipFineTuningDescription => 'When skipping happens and how the intro and credits are found.';

	/// en: 'Home screen'
	String get seerrHomeSection => 'Home screen';

	/// en: 'Where Seerr's trending and request rows show on the home screen.'
	String get seerrHomeSectionDescription => 'Where Seerr\'s trending and request rows show on the home screen.';

	/// en: 'Home hero'
	String get seerrHeroSection => 'Home hero';

	/// en: 'Show Seerr's trending titles in the big carousel at the top of the home screen.'
	String get seerrHeroSectionDescription => 'Show Seerr\'s trending titles in the big carousel at the top of the home screen.';

	/// en: 'Titles in the hero'
	String get seerrHeroOptions => 'Titles in the hero';

	/// en: 'How many movies and shows join the carousel.'
	String get seerrHeroOptionsDescription => 'How many movies and shows join the carousel.';

	/// en: 'Request buttons'
	String get seerrRequestButtonsSection => 'Request buttons';

	/// en: 'What the request buttons are called.'
	String get seerrRequestButtonsSectionDescription => 'What the request buttons are called.';

	/// en: 'Scrob'
	String get commentsScrobSection => 'Scrob';

	/// en: 'The Scrob server these switches use is set up under Trackers.'
	String get commentsScrobSectionDescription => 'The Scrob server these switches use is set up under Trackers.';

	/// en: 'Scrob connection'
	String get commentsScrobConnection => 'Scrob connection';

	/// en: 'Server address and API key, under Trackers'
	String get commentsScrobConnectionDescription => 'Server address and API key, under Trackers';
}

// Path: search
class TranslationsSearchEn {
	TranslationsSearchEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Search movies, shows, people'
	String get hint => 'Search movies, shows, people';

	/// en: 'Recent searches'
	String get recentSearches => 'Recent searches';

	/// en: 'New in library'
	String get newInLibrary => 'New in library';

	/// en: 'Trending movies'
	String get trendingMovies => 'Trending movies';

	/// en: 'Trending TV'
	String get trendingTv => 'Trending TV';

	/// en: 'Try a different search term'
	String get tryDifferentTerm => 'Try a different search term';

	/// en: 'No people match this search'
	String get noPeopleFound => 'No people match this search';

	/// en: 'Nothing to request matches this search'
	String get noDiscoverFound => 'Nothing to request matches this search';

	/// en: 'Search your media'
	String get searchYourMedia => 'Search your media';

	/// en: 'Enter a title, actor, or keyword'
	String get enterTitleActorOrKeyword => 'Enter a title, actor, or keyword';

	/// en: 'Load more results'
	String get loadMoreResults => 'Load more results';

	/// en: 'People'
	String get people => 'People';

	/// en: 'All'
	String get categoryAll => 'All';

	/// en: 'Movies'
	String get categoryMovies => 'Movies';

	/// en: 'TV shows'
	String get categoryTv => 'TV shows';

	/// en: 'Discover'
	String get categoryDiscover => 'Discover';

	/// en: '${theme} in your library'
	String themeInLibrary({required Object theme}) => '${theme} in your library';

	/// en: '${theme} to request'
	String themeToRequest({required Object theme}) => '${theme} to request';

	/// en: '${theme} movies'
	String themeMovies({required Object theme}) => '${theme} movies';

	/// en: '${theme} shows'
	String themeShows({required Object theme}) => '${theme} shows';

	/// en: 'Search by voice'
	String get voiceSearch => 'Search by voice';

	/// en: 'Listening…'
	String get listening => 'Listening…';

	/// en: 'Voice search isn’t available on this device'
	String get voiceUnavailable => 'Voice search isn’t available on this device';
}

// Path: hotkeys
class TranslationsHotkeysEn {
	TranslationsHotkeysEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Set shortcut for ${actionName}'
	String setShortcutFor({required Object actionName}) => 'Set shortcut for ${actionName}';

	/// en: 'Clear shortcut'
	String get clearShortcut => 'Clear shortcut';

	/// en: 'No shortcut set'
	String get noShortcutSet => 'No shortcut set';

	/// en: 'Current shortcut:'
	String get currentShortcut => 'Current shortcut:';

	late final TranslationsHotkeysActionsEn actions = TranslationsHotkeysActionsEn.internal(_root);
}

// Path: fileInfo
class TranslationsFileInfoEn {
	TranslationsFileInfoEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'File info'
	String get title => 'File info';

	/// en: 'Video'
	String get video => 'Video';

	/// en: 'Audio'
	String get audio => 'Audio';

	/// en: 'File'
	String get file => 'File';

	/// en: 'Advanced'
	String get advanced => 'Advanced';

	/// en: 'Codec'
	String get codec => 'Codec';

	/// en: 'Resolution'
	String get resolution => 'Resolution';

	/// en: 'Bitrate'
	String get bitrate => 'Bitrate';

	/// en: 'Frame rate'
	String get frameRate => 'Frame rate';

	/// en: 'Aspect ratio'
	String get aspectRatio => 'Aspect ratio';

	/// en: 'Profile'
	String get profile => 'Profile';

	/// en: 'Bit depth'
	String get bitDepth => 'Bit depth';

	/// en: 'Colour space'
	String get colorSpace => 'Colour space';

	/// en: 'Colour range'
	String get colorRange => 'Colour range';

	/// en: 'Colour primaries'
	String get colorPrimaries => 'Colour primaries';

	/// en: 'Chroma subsampling'
	String get chromaSubsampling => 'Chroma subsampling';

	/// en: 'Channels'
	String get channels => 'Channels';

	/// en: 'Subtitles'
	String get subtitles => 'Subtitles';

	/// en: 'Overall bitrate'
	String get overallBitrate => 'Overall bitrate';

	/// en: 'Path'
	String get path => 'Path';

	/// en: 'Size'
	String get size => 'Size';

	/// en: 'Container'
	String get container => 'Container';

	/// en: 'Duration'
	String get duration => 'Duration';

	/// en: 'Optimised for streaming'
	String get optimizedForStreaming => 'Optimised for streaming';

	/// en: '64-bit offsets'
	String get has64bitOffsets => '64-bit offsets';
}

// Path: landing
class TranslationsLandingEn {
	TranslationsLandingEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'In your library'
	String get inLibrary => 'In your library';

	/// en: 'Popular'
	String get popular => 'Popular';

	/// en: 'Top rated'
	String get topRated => 'Top rated';

	/// en: 'New releases'
	String get newReleases => 'New releases';

	/// en: 'Coming soon'
	String get comingSoon => 'Coming soon';

	/// en: 'Known for'
	String get knownFor => 'Known for';

	/// en: 'Movies'
	String get movies => 'Movies';

	/// en: 'TV shows'
	String get tv => 'TV shows';

	/// en: 'Directed & crew'
	String get crew => 'Directed & crew';

	/// en: 'Nothing to show here yet.'
	String get empty => 'Nothing to show here yet.';

	/// en: '${row} · ${name}'
	String rowOf({required Object row, required Object name}) => '${row} · ${name}';
}

// Path: discoverGrid
class TranslationsDiscoverGridEn {
	TranslationsDiscoverGridEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations
	late final TranslationsDiscoverGridSortEn sort = TranslationsDiscoverGridSortEn.internal(_root);
	late final TranslationsDiscoverGridFilterEn filter = TranslationsDiscoverGridFilterEn.internal(_root);

	/// en: 'Nothing matches these filters.'
	String get noMatches => 'Nothing matches these filters.';
}

// Path: fixVersion
class TranslationsFixVersionEn {
	TranslationsFixVersionEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'What's wrong with this version?'
	String get reasonPrompt => 'What\'s wrong with this version?';

	late final TranslationsFixVersionReasonEn reason = TranslationsFixVersionReasonEn.internal(_root);

	/// en: 'Replace this file?'
	String get confirmTitle => 'Replace this file?';

	/// en: 'The file is deleted now and its release is blocked, then a different release is searched for. Nothing plays until one is found, which can take a while.'
	String get confirmMessage => 'The file is deleted now and its release is blocked, then a different release is searched for. Nothing plays until one is found, which can take a while.';

	/// en: 'Replace'
	String get confirmButton => 'Replace';

	/// en: 'Replacing this version… Blocking the old release, deleting the file, and starting a new search. This can take a minute or two.'
	String get working => 'Replacing this version…\nBlocking the old release, deleting the file, and starting a new search. This can take a minute or two.';

	/// en: 'Finding a better version of ${title}…'
	String started({required Object title}) => 'Finding a better version of ${title}…';

	/// en: 'Finding a better version of ${title}… The old release couldn't be blocked, so it may come back.'
	String startedNoBlocklist({required Object title}) => 'Finding a better version of ${title}… The old release couldn\'t be blocked, so it may come back.';

	/// en: 'Couldn't fix this version: ${reason}'
	String failed({required Object reason}) => 'Couldn\'t fix this version: ${reason}';

	/// en: 'A better version of ${title} is ready'
	String ready({required Object title}) => 'A better version of ${title} is ready';
}

// Path: mediaMenu
class TranslationsMediaMenuEn {
	TranslationsMediaMenuEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Mark as watched'
	String get markAsWatched => 'Mark as watched';

	/// en: 'Mark as unwatched'
	String get markAsUnwatched => 'Mark as unwatched';

	/// en: 'Remove from Continue watching'
	String get removeFromContinueWatching => 'Remove from Continue watching';

	/// en: 'View details'
	String get viewDetails => 'View details';

	/// en: 'Go to series'
	String get goToSeries => 'Go to series';

	/// en: 'Go to TV show'
	String get goToShow => 'Go to TV show';

	/// en: 'Go to movie details'
	String get goToMovie => 'Go to movie details';

	/// en: 'Shuffle play'
	String get shufflePlay => 'Shuffle play';

	/// en: 'Shuffle not available offline'
	String get shuffleNotAvailableOffline => 'Shuffle not available offline';

	/// en: 'File info'
	String get fileInfo => 'File info';

	/// en: 'Fix this version'
	String get fixVersion => 'Fix this version';

	/// en: 'Delete from server'
	String get deleteFromServer => 'Delete from server';

	/// en: 'Delete this media and its files from your server?'
	String get confirmDelete => 'Delete this media and its files from your server?';

	/// en: 'This includes all episodes and their files.'
	String get deleteMultipleWarning => 'This includes all episodes and their files.';

	/// en: 'Media item deleted successfully'
	String get mediaDeletedSuccessfully => 'Media item deleted successfully';

	/// en: 'Failed to delete media item'
	String get mediaFailedToDelete => 'Failed to delete media item';

	/// en: 'Rate'
	String get rate => 'Rate';

	/// en: 'Play from beginning'
	String get playFromBeginning => 'Play from beginning';

	/// en: 'Play Version...'
	String get playVersion => 'Play Version...';

	/// en: 'Not interested'
	String get notInterested => 'Not interested';

	/// en: 'Interested again'
	String get interestedAgain => 'Interested again';
}

// Path: rateSheet
class TranslationsRateSheetEn {
	TranslationsRateSheetEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Rate'
	String get title => 'Rate';

	/// en: 'Server'
	String get server => 'Server';

	/// en: '${rating} / 5'
	String starValue({required Object rating}) => '${rating} / 5';

	/// en: '${score} / 10'
	String scoreValue({required Object score}) => '${score} / 10';

	/// en: 'Set a score'
	String get setScore => 'Set a score';

	/// en: 'Favourite'
	String get favorite => 'Favourite';

	/// en: 'Favourited'
	String get favorited => 'Favourited';

	/// en: 'Saved'
	String get saved => 'Saved';

	/// en: 'No match found'
	String get notAvailable => 'No match found';

	/// en: 'Connect a tracker in Settings to rate there.'
	String get noConnectedTrackers => 'Connect a tracker in Settings to rate there.';
}

// Path: accessibility
class TranslationsAccessibilityEn {
	TranslationsAccessibilityEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: '${title}, movie'
	String mediaCardMovie({required Object title}) => '${title}, movie';

	/// en: '${title}, TV show'
	String mediaCardShow({required Object title}) => '${title}, TV show';

	/// en: '${title}, ${episodeInfo}'
	String mediaCardEpisode({required Object title, required Object episodeInfo}) => '${title}, ${episodeInfo}';

	/// en: '${title}, ${seasonInfo}'
	String mediaCardSeason({required Object title, required Object seasonInfo}) => '${title}, ${seasonInfo}';

	/// en: 'watched'
	String get mediaCardWatched => 'watched';

	/// en: '${percent} percent watched'
	String mediaCardPartiallyWatched({required Object percent}) => '${percent} percent watched';

	/// en: 'unwatched'
	String get mediaCardUnwatched => 'unwatched';

	/// en: 'Tap to play'
	String get tapToPlay => 'Tap to play';

	/// en: 'Tap for details'
	String get tapForDetails => 'Tap for details';
}

// Path: tooltips
class TranslationsTooltipsEn {
	TranslationsTooltipsEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Shuffle play'
	String get shufflePlay => 'Shuffle play';

	/// en: 'Play trailer'
	String get playTrailer => 'Play trailer';

	/// en: 'Mark as watched'
	String get markAsWatched => 'Mark as watched';

	/// en: 'Mark as unwatched'
	String get markAsUnwatched => 'Mark as unwatched';

	/// en: 'More options'
	String get moreOptions => 'More options';
}

// Path: videoControls
class TranslationsVideoControlsEn {
	TranslationsVideoControlsEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Go to TV show'
	String get goToShow => 'Go to TV show';

	/// en: 'Go to movie details'
	String get goToMovie => 'Go to movie details';

	/// en: 'Audio'
	String get audioLabel => 'Audio';

	/// en: 'Subtitles'
	String get subtitlesLabel => 'Subtitles';

	/// en: 'Reset to 0ms'
	String get resetToZero => 'Reset to 0ms';

	/// en: '+${amount}${unit}'
	String addTime({required Object amount, required Object unit}) => '+${amount}${unit}';

	/// en: '-${amount}${unit}'
	String minusTime({required Object amount, required Object unit}) => '-${amount}${unit}';

	/// en: '${label} plays later'
	String playsLater({required Object label}) => '${label} plays later';

	/// en: '${label} plays earlier'
	String playsEarlier({required Object label}) => '${label} plays earlier';

	/// en: 'No offset'
	String get noOffset => 'No offset';

	/// en: 'Letterbox'
	String get letterbox => 'Letterbox';

	/// en: 'Fill screen'
	String get fillScreen => 'Fill screen';

	/// en: 'Stretch'
	String get stretch => 'Stretch';

	/// en: 'Lock rotation'
	String get lockRotation => 'Lock rotation';

	/// en: 'Unlock rotation'
	String get unlockRotation => 'Unlock rotation';

	/// en: 'Timer active'
	String get timerActive => 'Timer active';

	/// en: 'Playback will pause in ${duration}'
	String playbackWillPauseIn({required Object duration}) => 'Playback will pause in ${duration}';

	/// en: 'End of current video'
	String get sleepTimerEndOfVideo => 'End of current video';

	/// en: 'Stop at'
	String get sleepTimerStopAtHeader => 'Stop at';

	/// en: 'Timer'
	String get sleepTimerDurationHeader => 'Timer';

	/// en: 'Playback will pause at the end of this video'
	String get playbackWillPauseAtEnd => 'Playback will pause at the end of this video';

	/// en: 'Still watching?'
	String get stillWatching => 'Still watching?';

	/// en: 'Pausing in ${seconds}s'
	String pausingIn({required Object seconds}) => 'Pausing in ${seconds}s';

	/// en: 'Continue'
	String get continueWatching => 'Continue';

	/// en: 'Auto-play next'
	String get autoPlayNext => 'Auto-play next';

	/// en: 'Play next'
	String get playNext => 'Play next';

	/// en: 'Play'
	String get playButton => 'Play';

	/// en: 'Pause'
	String get pauseButton => 'Pause';

	/// en: 'Seek backward ${seconds} seconds'
	String seekBackwardButton({required Object seconds}) => 'Seek backward ${seconds} seconds';

	/// en: 'Seek forward ${seconds} seconds'
	String seekForwardButton({required Object seconds}) => 'Seek forward ${seconds} seconds';

	/// en: 'Previous episode'
	String get previousButton => 'Previous episode';

	/// en: 'Next episode'
	String get nextButton => 'Next episode';

	/// en: 'Next episode'
	String get nextEpisodeHeading => 'Next episode';

	/// en: 'S${season}E${episode}'
	String seasonEpisode({required Object season, required Object episode}) => 'S${season}E${episode}';

	/// en: 'Skip intro'
	String get skipIntro => 'Skip intro';

	/// en: 'Skip credits'
	String get skipCredits => 'Skip credits';

	/// en: 'Next episode'
	String get skipToNextEpisode => 'Next episode';

	/// en: 'Previous chapter'
	String get previousChapterButton => 'Previous chapter';

	/// en: 'Next chapter'
	String get nextChapterButton => 'Next chapter';

	/// en: 'Mute'
	String get muteButton => 'Mute';

	/// en: 'Unmute'
	String get unmuteButton => 'Unmute';

	/// en: 'Playback settings'
	String get settingsButton => 'Playback settings';

	/// en: 'Audio & subtitles'
	String get tracksButton => 'Audio & subtitles';

	/// en: 'Chapters'
	String get chaptersButton => 'Chapters';

	/// en: 'Video versions'
	String get versionsButton => 'Video versions';

	/// en: 'Version & quality'
	String get versionQualityButton => 'Version & quality';

	/// en: 'Version'
	String get versionColumnHeader => 'Version';

	/// en: 'Quality'
	String get qualityColumnHeader => 'Quality';

	/// en: 'Original'
	String get qualityOriginal => 'Original';

	/// en: '${resolution}p ${bitrate} Mbps'
	String qualityPresetLabel({required Object resolution, required Object bitrate}) => '${resolution}p ${bitrate} Mbps';

	/// en: '~${bitrate} Mbps'
	String qualityBandwidthEstimate({required Object bitrate}) => '~${bitrate} Mbps';

	/// en: 'Transcoding unavailable — playing original quality'
	String get transcodeUnavailableFallback => 'Transcoding unavailable — playing original quality';

	/// en: 'Picture-in-Picture mode'
	String get pipButton => 'Picture-in-Picture mode';

	/// en: 'Aspect ratio'
	String get aspectRatioButton => 'Aspect ratio';

	/// en: 'Ambient lighting'
	String get ambientLighting => 'Ambient lighting';

	/// en: 'Enter fullscreen'
	String get fullscreenButton => 'Enter fullscreen';

	/// en: 'Exit fullscreen'
	String get exitFullscreenButton => 'Exit fullscreen';

	/// en: 'Always on top'
	String get alwaysOnTopButton => 'Always on top';

	/// en: 'Rotation lock'
	String get rotationLockButton => 'Rotation lock';

	/// en: 'Lock screen'
	String get lockScreen => 'Lock screen';

	/// en: 'Screen lock'
	String get screenLockButton => 'Screen lock';

	/// en: 'Long press to unlock'
	String get longPressToUnlock => 'Long press to unlock';

	/// en: 'Video timeline'
	String get timelineSlider => 'Video timeline';

	/// en: 'Volume level'
	String get volumeSlider => 'Volume level';

	/// en: 'Ends at ${time}'
	String endsAt({required Object time}) => 'Ends at ${time}';

	/// en: 'Playing in Picture-in-Picture'
	String get pipActive => 'Playing in Picture-in-Picture';

	/// en: 'Picture-in-picture failed to start'
	String get pipFailed => 'Picture-in-picture failed to start';

	/// en: 'Screenshot saved'
	String get screenshotSaved => 'Screenshot saved';

	/// en: 'Zoom ${percent}%'
	String zoomPercent({required Object percent}) => 'Zoom ${percent}%';

	late final TranslationsVideoControlsPipErrorsEn pipErrors = TranslationsVideoControlsPipErrorsEn.internal(_root);

	/// en: 'Chapters'
	String get chapters => 'Chapters';

	/// en: 'No chapters available'
	String get noChaptersAvailable => 'No chapters available';

	/// en: 'Queue'
	String get queue => 'Queue';

	/// en: 'No items in queue'
	String get noQueueItems => 'No items in queue';

	/// en: 'Search subtitles'
	String get searchSubtitles => 'Search subtitles';

	/// en: 'Language'
	String get language => 'Language';

	/// en: 'No subtitles found'
	String get noSubtitlesFound => 'No subtitles found';

	/// en: 'Downloaded'
	String get downloadedSubtitle => 'Downloaded';

	/// en: 'No subtitles available'
	String get noSubtitlesAvailable => 'No subtitles available';

	/// en: 'No audio tracks available'
	String get noAudioTracksAvailable => 'No audio tracks available';

	/// en: 'No tracks available'
	String get noTracksAvailable => 'No tracks available';

	/// en: 'Subtitle downloaded'
	String get subtitleDownloaded => 'Subtitle downloaded';

	/// en: 'Failed to download subtitle'
	String get subtitleDownloadFailed => 'Failed to download subtitle';

	/// en: 'Search languages...'
	String get searchLanguages => 'Search languages...';
}

// Path: userStatus
class TranslationsUserStatusEn {
	TranslationsUserStatusEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Admin'
	String get admin => 'Admin';

	/// en: 'Restricted'
	String get restricted => 'Restricted';

	/// en: 'Protected'
	String get protected => 'Protected';

	/// en: 'CURRENT'
	String get current => 'CURRENT';
}

// Path: messages
class TranslationsMessagesEn {
	TranslationsMessagesEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Marked as watched'
	String get markedAsWatched => 'Marked as watched';

	/// en: 'Marked as unwatched'
	String get markedAsUnwatched => 'Marked as unwatched';

	/// en: 'Marked as watched (will sync when online)'
	String get markedAsWatchedOffline => 'Marked as watched (will sync when online)';

	/// en: 'Marked as unwatched (will sync when online)'
	String get markedAsUnwatchedOffline => 'Marked as unwatched (will sync when online)';

	/// en: 'Auto-removed: ${title}'
	String autoRemovedWatchedDownload({required Object title}) => 'Auto-removed: ${title}';

	/// en: 'Removed from Continue watching'
	String get removedFromContinueWatching => 'Removed from Continue watching';

	/// en: 'Error: ${error}'
	String errorLoading({required Object error}) => 'Error: ${error}';

	/// en: 'File information not available'
	String get fileInfoNotAvailable => 'File information not available';

	/// en: 'Error loading file info: ${error}'
	String errorLoadingFileInfo({required Object error}) => 'Error loading file info: ${error}';

	/// en: 'Error loading series'
	String get errorLoadingSeries => 'Error loading series';

	/// en: 'Music playback is not yet supported'
	String get musicNotSupported => 'Music playback is not yet supported';

	/// en: 'No description available'
	String get noDescriptionAvailable => 'No description available';

	/// en: 'No profiles available'
	String get noProfilesAvailable => 'No profiles available';

	/// en: 'Contact your server administrator to add profiles'
	String get contactAdminForProfiles => 'Contact your server administrator to add profiles';

	/// en: 'Unable to determine library section for this item'
	String get unableToDetermineLibrarySection => 'Unable to determine library section for this item';

	/// en: 'Logs cleared'
	String get logsCleared => 'Logs cleared';

	/// en: 'Logs copied to clipboard'
	String get logsCopied => 'Logs copied to clipboard';

	/// en: 'No logs available'
	String get noLogsAvailable => 'No logs available';

	/// en: 'Crash report deleted'
	String get crashReportDeleted => 'Crash report deleted';

	/// en: 'Crash reports cleared'
	String get crashReportsCleared => 'Crash reports cleared';

	/// en: 'Log uploaded as a Forgejo issue'
	String get logUploaded => 'Log uploaded as a Forgejo issue';

	/// en: 'Set up a Forgejo server in Settings → Updates first'
	String get forgejoNotConfigured => 'Set up a Forgejo server in Settings → Updates first';

	/// en: 'Scanning "${title}"...'
	String libraryScanning({required Object title}) => 'Scanning "${title}"...';

	/// en: 'Library scan started for "${title}"'
	String libraryScanStarted({required Object title}) => 'Library scan started for "${title}"';

	/// en: 'Failed to scan library: ${error}'
	String libraryScanFailed({required Object error}) => 'Failed to scan library: ${error}';

	/// en: 'Refreshing metadata for "${title}"...'
	String metadataRefreshing({required Object title}) => 'Refreshing metadata for "${title}"...';

	/// en: 'Metadata refresh started for "${title}"'
	String metadataRefreshStarted({required Object title}) => 'Metadata refresh started for "${title}"';

	/// en: 'Failed to refresh metadata: ${error}'
	String metadataRefreshFailed({required Object error}) => 'Failed to refresh metadata: ${error}';

	/// en: 'Are you sure you want to logout?'
	String get logoutConfirm => 'Are you sure you want to logout?';

	/// en: 'No seasons found'
	String get noSeasonsFound => 'No seasons found';

	/// en: 'Couldn't load seasons'
	String get seasonsLoadFailed => 'Couldn\'t load seasons';

	/// en: 'No episodes found in first season'
	String get noEpisodesFound => 'No episodes found in first season';

	/// en: 'No episodes found'
	String get noEpisodesFoundGeneral => 'No episodes found';

	/// en: 'Couldn't load episodes'
	String get episodesLoadFailed => 'Couldn\'t load episodes';

	/// en: 'No results found'
	String get noResultsFound => 'No results found';

	/// en: 'Sleep timer set for ${label}'
	String sleepTimerSet({required Object label}) => 'Sleep timer set for ${label}';

	/// en: 'No items available'
	String get noItemsAvailable => 'No items available';

	/// en: 'Failed to create play queue - no items'
	String get failedToCreatePlayQueueNoItems => 'Failed to create play queue - no items';

	/// en: 'Failed to ${action}: ${error}'
	String failedPlayback({required Object action, required Object error}) => 'Failed to ${action}: ${error}';

	/// en: 'Switching to compatible player...'
	String get switchingToCompatiblePlayer => 'Switching to compatible player...';

	/// en: 'Playback failed'
	String get serverLimitTitle => 'Playback failed';

	/// en: 'Server error (HTTP 500). A bandwidth/transcoding limit likely rejected this session. Ask the owner to adjust it.'
	String get serverLimitBody => 'Server error (HTTP 500). A bandwidth/transcoding limit likely rejected this session. Ask the owner to adjust it.';
}

// Path: subtitlingStyling
class TranslationsSubtitlingStylingEn {
	TranslationsSubtitlingStylingEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Text'
	String get text => 'Text';

	/// en: 'Border'
	String get border => 'Border';

	/// en: 'Background'
	String get background => 'Background';

	/// en: 'Font size'
	String get fontSize => 'Font size';

	/// en: 'Text colour'
	String get textColor => 'Text colour';

	/// en: 'Border size'
	String get borderSize => 'Border size';

	/// en: 'Border colour'
	String get borderColor => 'Border colour';

	/// en: 'Background opacity'
	String get backgroundOpacity => 'Background opacity';

	/// en: 'Background colour'
	String get backgroundColor => 'Background colour';

	/// en: 'Position'
	String get position => 'Position';

	/// en: 'ASS override'
	String get assOverride => 'ASS override';

	/// en: 'Bold'
	String get bold => 'Bold';

	/// en: 'Italic'
	String get italic => 'Italic';

	/// en: 'Render resolution'
	String get renderResolution => 'Render resolution';

	/// en: 'Screen resolution'
	String get renderResolutionScreen => 'Screen resolution';

	/// en: 'Video resolution'
	String get renderResolutionVideo => 'Video resolution';

	/// en: 'No'
	String get assOverrideNo => 'No';

	/// en: 'Yes'
	String get assOverrideYes => 'Yes';

	/// en: 'Scale'
	String get assOverrideScale => 'Scale';

	/// en: 'Force'
	String get assOverrideForce => 'Force';

	/// en: 'Strip'
	String get assOverrideStrip => 'Strip';

	/// en: 'Top'
	String get positionTop => 'Top';

	/// en: 'Bottom'
	String get positionBottom => 'Bottom';

	/// en: 'This is how your subtitles will look'
	String get previewText => 'This is how your subtitles will look';

	/// en: 'Subtitles'
	String get previewTextShort => 'Subtitles';

	/// en: 'Subtitle preview'
	String get previewLabel => 'Subtitle preview';

	/// en: 'Styled (ASS) subtitles may look different unless overridden.'
	String get previewNote => 'Styled (ASS) subtitles may look different unless overridden.';

	/// en: 'Reset to defaults'
	String get reset => 'Reset to defaults';

	/// en: 'Every setting on this page goes back to the app's default.'
	String get resetConfirm => 'Every setting on this page goes back to the app\'s default.';

	/// en: 'Subtitle styling reset.'
	String get resetDone => 'Subtitle styling reset.';
}

// Path: mpvConfig
class TranslationsMpvConfigEn {
	TranslationsMpvConfigEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'mpv.conf'
	String get title => 'mpv.conf';

	/// en: 'Advanced video player settings'
	String get description => 'Advanced video player settings';

	/// en: 'Presets'
	String get presets => 'Presets';

	/// en: 'No saved presets'
	String get noPresets => 'No saved presets';

	/// en: 'Save as Preset...'
	String get saveAsPreset => 'Save as Preset...';

	/// en: 'Preset name'
	String get presetName => 'Preset name';

	/// en: 'Enter a name for this preset'
	String get presetNameHint => 'Enter a name for this preset';

	/// en: 'Load'
	String get loadPreset => 'Load';

	/// en: 'Delete'
	String get deletePreset => 'Delete';

	/// en: 'Preset saved'
	String get presetSaved => 'Preset saved';

	/// en: 'Preset loaded'
	String get presetLoaded => 'Preset loaded';

	/// en: 'Preset deleted'
	String get presetDeleted => 'Preset deleted';

	/// en: 'Are you sure you want to delete this preset?'
	String get confirmDeletePreset => 'Are you sure you want to delete this preset?';

	/// en: 'gpu-api=vulkan hwdec=auto # comment'
	String get configPlaceholder => 'gpu-api=vulkan\nhwdec=auto\n# comment';
}

// Path: dialog
class TranslationsDialogEn {
	TranslationsDialogEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Confirm action'
	String get confirmAction => 'Confirm action';
}

// Path: profiles
class TranslationsProfilesEn {
	TranslationsProfilesEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Add Scrunchee profile'
	String get addScruncheeProfile => 'Add Scrunchee profile';

	/// en: 'Switching profile…'
	String get switchingProfile => 'Switching profile…';

	/// en: 'Sign out of this profile?'
	String get deleteThisProfileTitle => 'Sign out of this profile?';

	/// en: 'Signs ${displayName} out on this device and removes its downloads and settings here. Your Jellyfin account and server are not changed.'
	String deleteThisProfileMessage({required Object displayName}) => 'Signs ${displayName} out on this device and removes its downloads and settings here. Your Jellyfin account and server are not changed.';

	/// en: 'Active'
	String get active => 'Active';

	/// en: 'Manage'
	String get manage => 'Manage';

	/// en: 'Sign out'
	String get delete => 'Sign out';

	/// en: 'Sign out'
	String get signOut => 'Sign out';

	/// en: 'Sign out of Plex?'
	String get signOutPlexTitle => 'Sign out of Plex?';

	/// en: 'Remove ${displayName} and all Plex Home users? Sign back in anytime.'
	String signOutPlexMessage({required Object displayName}) => 'Remove ${displayName} and all Plex Home users? Sign back in anytime.';

	/// en: 'Signed out of Plex.'
	String get signedOutPlex => 'Signed out of Plex.';

	/// en: 'Sign out failed.'
	String get signOutFailed => 'Sign out failed.';

	/// en: 'Profiles'
	String get sectionTitle => 'Profiles';

	/// en: 'Add profiles to mix managed users and local identities'
	String get summarySingle => 'Add profiles to mix managed users and local identities';

	/// en: '${count} profiles · active: ${activeName}'
	String summaryMultipleWithActive({required Object count, required Object activeName}) => '${count} profiles · active: ${activeName}';

	/// en: '${count} profiles'
	String summaryMultiple({required Object count}) => '${count} profiles';

	/// en: 'Remove connection?'
	String get removeConnectionTitle => 'Remove connection?';

	/// en: 'Remove ${displayName}'s access to ${connectionLabel}. Other profiles keep it.'
	String removeConnectionMessage({required Object displayName, required Object connectionLabel}) => 'Remove ${displayName}\'s access to ${connectionLabel}. Other profiles keep it.';

	/// en: 'Sign out of this profile?'
	String get deleteProfileTitle => 'Sign out of this profile?';

	/// en: 'Signs ${displayName} out on this device and removes its downloads and settings here. Your Jellyfin account and server are not changed.'
	String deleteProfileMessage({required Object displayName}) => 'Signs ${displayName} out on this device and removes its downloads and settings here. Your Jellyfin account and server are not changed.';

	/// en: 'Profile name'
	String get profileNameLabel => 'Profile name';

	/// en: 'PIN protection'
	String get pinProtectionLabel => 'PIN protection';

	/// en: 'PIN managed by Plex. Edit on plex.tv.'
	String get pinManagedByPlex => 'PIN managed by Plex. Edit on plex.tv.';

	/// en: 'No PIN set. To require one, edit the home user on plex.tv.'
	String get noPinSetEditOnPlex => 'No PIN set. To require one, edit the home user on plex.tv.';

	/// en: 'Asks for this user's Jellyfin password when one is set on your Jellyfin server.'
	String get pinManagedByJellyfin => 'Asks for this user\'s Jellyfin password when one is set on your Jellyfin server.';

	/// en: 'This device asks for the PIN before switching to this profile. Your Jellyfin password is not changed.'
	String get pinLocalHint => 'This device asks for the PIN before switching to this profile. Your Jellyfin password is not changed.';

	/// en: 'Set PIN'
	String get setPin => 'Set PIN';

	/// en: 'Set PIN'
	String get setPinTitle => 'Set PIN';

	/// en: 'Confirm PIN'
	String get confirmPinTitle => 'Confirm PIN';

	/// en: 'PIN set'
	String get pinSet => 'PIN set';

	/// en: 'Change'
	String get changePin => 'Change';

	/// en: 'Remove'
	String get removePin => 'Remove';

	/// en: 'Connections'
	String get connectionsLabel => 'Connections';

	/// en: 'Add'
	String get add => 'Add';

	/// en: 'Sign out of this profile'
	String get deleteProfileButton => 'Sign out of this profile';

	/// en: 'Change picture'
	String get changePicture => 'Change picture';

	/// en: 'Switch profile'
	String get switchProfile => 'Switch profile';

	/// en: 'My profile'
	String get myProfile => 'My profile';

	/// en: 'Remove all accounts and profiles from this device'
	String get removeAllAccounts => 'Remove all accounts and profiles from this device';

	/// en: 'Signs every profile out on this device and returns to the sign-in screen.'
	String get removeAllAccountsDescription => 'Signs every profile out on this device and returns to the sign-in screen.';

	/// en: 'This removes every profile, server connection and saved setting from this device, then returns to the sign-in screen. Nothing is changed on your servers. To stop using one profile, sign out of just that profile instead.'
	String get removeAllAccountsConfirm => 'This removes every profile, server connection and saved setting from this device, then returns to the sign-in screen. Nothing is changed on your servers. To stop using one profile, sign out of just that profile instead.';

	/// en: 'Profile picture changed.'
	String get pictureChanged => 'Profile picture changed.';

	/// en: 'Couldn't change the picture: ${error}'
	String pictureChangeFailed({required Object error}) => 'Couldn\'t change the picture: ${error}';

	/// en: 'Pick a JPEG, PNG or WebP picture.'
	String get pictureUnsupportedType => 'Pick a JPEG, PNG or WebP picture.';

	/// en: 'The name comes from your account and can't be changed here.'
	String get nameFromAccount => 'The name comes from your account and can\'t be changed here.';

	/// en: 'No connections — add one to use this profile.'
	String get noConnectionsHint => 'No connections — add one to use this profile.';

	/// en: 'No connections'
	String get noConnections => 'No connections';

	/// en: 'Plex Home account'
	String get plexHomeAccount => 'Plex Home account';

	/// en: 'Default'
	String get connectionDefault => 'Default';

	/// en: 'as ${displayName}'
	String connectionAs({required Object displayName}) => 'as ${displayName}';

	/// en: 'Make default'
	String get makeDefault => 'Make default';

	/// en: 'Remove'
	String get removeConnection => 'Remove';

	/// en: 'Profile renamed.'
	String get profileRenamed => 'Profile renamed.';

	/// en: 'Add to ${displayName}'
	String borrowAddTo({required Object displayName}) => 'Add to ${displayName}';

	/// en: 'Borrow another profile's connection. PIN-protected profiles require a PIN.'
	String get borrowExplain => 'Borrow another profile\'s connection. PIN-protected profiles require a PIN.';

	/// en: 'Nothing to borrow yet.'
	String get borrowEmpty => 'Nothing to borrow yet.';

	/// en: 'Connect Plex or Jellyfin to another profile first.'
	String get borrowEmptySubtitle => 'Connect Plex or Jellyfin to another profile first.';

	/// en: 'From ${displayName}'
	String borrowFromProfile({required Object displayName}) => 'From ${displayName}';

	/// en: 'Connection borrowed.'
	String get borrowConnectionBorrowed => 'Connection borrowed.';

	/// en: 'Failed to borrow connection.'
	String get borrowFailed => 'Failed to borrow connection.';

	/// en: 'Incorrect PIN.'
	String get incorrectPin => 'Incorrect PIN.';

	/// en: 'Incorrect PIN. Please try again.'
	String get incorrectPinTryAgain => 'Incorrect PIN. Please try again.';

	/// en: 'Source profile is missing its parent account.'
	String get sourceProfileMissingParentAccount => 'Source profile is missing its parent account.';

	/// en: 'Could not load your Plex Home users. Check your connection and try again.'
	String get failedToLoadHomeUsers => 'Could not load your Plex Home users. Check your connection and try again.';

	/// en: 'Failed to verify PIN.'
	String get failedToVerifyPin => 'Failed to verify PIN.';

	/// en: 'New profile'
	String get newProfile => 'New profile';

	/// en: 'e.g. Guests, Kids, Family Room'
	String get profileNameHint => 'e.g. Guests, Kids, Family Room';

	/// en: 'PIN protection (optional)'
	String get pinProtectionOptional => 'PIN protection (optional)';

	/// en: '4-digit PIN required to switch profiles.'
	String get pinExplain => '4-digit PIN required to switch profiles.';

	/// en: 'Continue'
	String get continueButton => 'Continue';

	/// en: 'PINs don't match'
	String get pinsDontMatch => 'PINs don\'t match';

	/// en: 'Failed to initialise profile services'
	String get initializeServicesFailed => 'Failed to initialise profile services';
}

// Path: connections
class TranslationsConnectionsEn {
	TranslationsConnectionsEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Server connection & profiles'
	String get sectionTitle => 'Server connection & profiles';

	/// en: 'Add connection'
	String get addConnection => 'Add connection';

	/// en: 'Sign in with Plex or connect a Jellyfin server'
	String get addConnectionSubtitleNoProfile => 'Sign in with Plex or connect a Jellyfin server';

	/// en: 'Add to ${displayName}: Plex, Jellyfin, or another profile connection'
	String addConnectionSubtitleScoped({required Object displayName}) => 'Add to ${displayName}: Plex, Jellyfin, or another profile connection';

	/// en: 'Session expired for ${name}'
	String sessionExpiredOne({required Object name}) => 'Session expired for ${name}';

	/// en: 'Session expired for ${count} servers'
	String sessionExpiredMany({required Object count}) => 'Session expired for ${count} servers';

	/// en: 'Sign in again'
	String get signInAgain => 'Sign in again';

	/// en: 'Edit Jellyfin connection'
	String get editJellyfinTitle => 'Edit Jellyfin connection';

	/// en: 'Add or remove URLs for ${serverName}. Scrunchee will use the reachable URL with the lowest latency.'
	String editJellyfinIntro({required Object serverName}) => 'Add or remove URLs for ${serverName}. Scrunchee will use the reachable URL with the lowest latency.';
}

// Path: discover
class TranslationsDiscoverEn {
	TranslationsDiscoverEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Discover'
	String get title => 'Discover';

	/// en: 'Switch profile'
	String get switchProfile => 'Switch profile';

	/// en: 'No content available'
	String get noContentAvailable => 'No content available';

	/// en: 'Add some media to your libraries'
	String get addMediaToLibraries => 'Add some media to your libraries';

	/// en: 'Continue watching'
	String get continueWatching => 'Continue watching';

	/// en: 'Continue watching in ${library}'
	String continueWatchingIn({required Object library}) => 'Continue watching in ${library}';

	/// en: 'Next up'
	String get nextUp => 'Next up';

	/// en: 'Next up in ${library}'
	String nextUpIn({required Object library}) => 'Next up in ${library}';

	/// en: 'Recently added'
	String get recentlyAdded => 'Recently added';

	/// en: 'Recently added in ${library}'
	String recentlyAddedIn({required Object library}) => 'Recently added in ${library}';

	/// en: 'Unwatched in ${library}'
	String unwatchedIn({required Object library}) => 'Unwatched in ${library}';

	/// en: 'Top rated in ${library}'
	String topRatedIn({required Object library}) => 'Top rated in ${library}';

	/// en: 'Favourites in ${library}'
	String favouritesIn({required Object library}) => 'Favourites in ${library}';

	/// en: 'Because you watched ${title}'
	String becauseYouWatched({required Object title}) => 'Because you watched ${title}';

	/// en: 'Because you liked ${title}'
	String becauseYouLiked({required Object title}) => 'Because you liked ${title}';

	/// en: 'Starring ${name}'
	String starring({required Object name}) => 'Starring ${name}';

	/// en: 'Directed by ${name}'
	String directedBy({required Object name}) => 'Directed by ${name}';

	/// en: 'S${season}E${episode}'
	String playEpisode({required Object season, required Object episode}) => 'S${season}E${episode}';

	/// en: 'Play ${episode}'
	String playEpisodeLabel({required Object episode}) => 'Play ${episode}';

	/// en: 'Resume ${episode}'
	String resumeEpisodeLabel({required Object episode}) => 'Resume ${episode}';

	/// en: 'Resume · ${timeLeft}'
	String resumeTimeLeft({required Object timeLeft}) => 'Resume · ${timeLeft}';

	/// en: 'Resume ${episode} · ${timeLeft}'
	String resumeEpisodeTimeLeft({required Object episode, required Object timeLeft}) => 'Resume ${episode} · ${timeLeft}';

	/// en: 'Overview'
	String get overview => 'Overview';

	/// en: 'Cast'
	String get cast => 'Cast';

	/// en: 'Trailers & extras'
	String get extras => 'Trailers & extras';

	/// en: 'Studio'
	String get studio => 'Studio';

	/// en: 'Rating'
	String get rating => 'Rating';

	/// en: 'Movie'
	String get movie => 'Movie';

	/// en: 'TV show'
	String get tvShow => 'TV show';

	/// en: '${minutes} min left'
	String minutesLeft({required Object minutes}) => '${minutes} min left';

	/// en: '${hours} h left'
	String hoursLeft({required Object hours}) => '${hours} h left';

	/// en: '${hours} h ${minutes} min left'
	String hoursMinutesLeft({required Object hours, required Object minutes}) => '${hours} h ${minutes} min left';

	/// en: 'More like this'
	String get moreLikeThis => 'More like this';

	/// en: 'Hidden from Discovery'
	String get hiddenNotInterested => 'Hidden from Discovery';

	/// en: 'Hidden from Discovery, but Scrob wasn't updated'
	String get notInterestedScrobFailed => 'Hidden from Discovery, but Scrob wasn\'t updated';

	/// en: 'Watched by'
	String get watchedBy => 'Watched by';

	/// en: '+${count}'
	String watchedByMore({required Object count}) => '+${count}';
}

// Path: errors
class TranslationsErrorsEn {
	TranslationsErrorsEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Search failed: ${error}'
	String searchFailed({required Object error}) => 'Search failed: ${error}';

	/// en: 'Connection timeout while loading ${context}'
	String connectionTimeout({required Object context}) => 'Connection timeout while loading ${context}';

	/// en: 'Unable to connect to media server'
	String get connectionFailed => 'Unable to connect to media server';

	/// en: 'Failed to load ${context}: ${error}'
	String failedToLoad({required Object context, required Object error}) => 'Failed to load ${context}: ${error}';

	/// en: 'No client available'
	String get noClientAvailable => 'No client available';

	/// en: 'Authentication failed: ${error}'
	String authenticationFailed({required Object error}) => 'Authentication failed: ${error}';

	/// en: 'Could not launch auth URL'
	String get couldNotLaunchUrl => 'Could not launch auth URL';

	/// en: 'Please enter a token'
	String get pleaseEnterToken => 'Please enter a token';

	/// en: 'Invalid token'
	String get invalidToken => 'Invalid token';

	/// en: 'Failed to verify token: ${error}'
	String failedToVerifyToken({required Object error}) => 'Failed to verify token: ${error}';

	/// en: 'Failed to switch to ${displayName}'
	String failedToSwitchProfile({required Object displayName}) => 'Failed to switch to ${displayName}';

	/// en: 'Failed to delete ${displayName}'
	String failedToDeleteProfile({required Object displayName}) => 'Failed to delete ${displayName}';

	/// en: 'Couldn't update rating'
	String get failedToRate => 'Couldn\'t update rating';
}

// Path: libraries
class TranslationsLibrariesEn {
	TranslationsLibrariesEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Libraries'
	String get title => 'Libraries';

	/// en: 'Library'
	String get fallbackTitle => 'Library';

	/// en: 'Scan library files'
	String get scanLibraryFiles => 'Scan library files';

	/// en: 'Scan library'
	String get scanLibrary => 'Scan library';

	/// en: 'Scan for new files'
	String get scanForNewFiles => 'Scan for new files';

	/// en: 'Scan "${title}"'
	String scanChoiceTitle({required Object title}) => 'Scan "${title}"';

	/// en: 'Scan for new and changed files'
	String get scanModeScan => 'Scan for new and changed files';

	/// en: 'Looks through this library's folders for files that were added, changed or removed.'
	String get scanModeScanDescription => 'Looks through this library\'s folders for files that were added, changed or removed.';

	/// en: 'Refresh metadata'
	String get scanModeMetadata => 'Refresh metadata';

	/// en: 'Scans, and also searches for missing metadata and images. Metadata you already have is kept.'
	String get scanModeMetadataDescription => 'Scans, and also searches for missing metadata and images. Metadata you already have is kept.';

	/// en: 'Starting the scan…'
	String get scanStarting => 'Starting the scan…';

	/// en: 'Scanning your libraries for new files. You can close this — the scan carries on.'
	String get scanRunning => 'Scanning your libraries for new files. You can close this — the scan carries on.';

	/// en: 'A scan is already running. You can close this — it carries on.'
	String get scanAlreadyRunning => 'A scan is already running. You can close this — it carries on.';

	/// en: 'Scan finished. New titles are in your libraries.'
	String get scanFinished => 'Scan finished. New titles are in your libraries.';

	/// en: 'A scan ran recently. You can start another in ${minutes} min.'
	String scanCoolingDown({required Object minutes}) => 'A scan ran recently. You can start another in ${minutes} min.';

	/// en: 'Couldn't start the scan: ${reason}'
	String scanFailed({required Object reason}) => 'Couldn\'t start the scan: ${reason}';

	/// en: 'Analyse'
	String get analyze => 'Analyse';

	/// en: 'Analyse library'
	String get analyzeLibrary => 'Analyse library';

	/// en: 'Refresh metadata'
	String get refreshMetadata => 'Refresh metadata';

	/// en: 'Empty trash'
	String get emptyTrash => 'Empty trash';

	/// en: 'Emptying trash for "${title}"...'
	String emptyingTrash({required Object title}) => 'Emptying trash for "${title}"...';

	/// en: 'Trash emptied for "${title}"'
	String trashEmptied({required Object title}) => 'Trash emptied for "${title}"';

	/// en: 'Failed to empty trash: ${error}'
	String failedToEmptyTrash({required Object error}) => 'Failed to empty trash: ${error}';

	/// en: 'Analysing "${title}"...'
	String analyzing({required Object title}) => 'Analysing "${title}"...';

	/// en: 'Analysis started for "${title}"'
	String analysisStarted({required Object title}) => 'Analysis started for "${title}"';

	/// en: 'Failed to analyse library: ${error}'
	String failedToAnalyze({required Object error}) => 'Failed to analyse library: ${error}';

	/// en: 'No libraries found'
	String get noLibrariesFound => 'No libraries found';

	/// en: 'All libraries are hidden'
	String get allLibrariesHidden => 'All libraries are hidden';

	/// en: 'Hidden libraries (${count})'
	String hiddenLibrariesCount({required Object count}) => 'Hidden libraries (${count})';

	/// en: 'This library is empty'
	String get thisLibraryIsEmpty => 'This library is empty';

	/// en: 'No items match the active filters'
	String get noItemsMatchFilters => 'No items match the active filters';

	/// en: 'Reset filters'
	String get resetFilters => 'Reset filters';

	/// en: 'All'
	String get all => 'All';

	/// en: 'Clear all'
	String get clearAll => 'Clear all';

	/// en: 'Are you sure you want to scan "${title}"?'
	String scanLibraryConfirm({required Object title}) => 'Are you sure you want to scan "${title}"?';

	/// en: 'Are you sure you want to analyse "${title}"?'
	String analyzeLibraryConfirm({required Object title}) => 'Are you sure you want to analyse "${title}"?';

	/// en: 'Are you sure you want to refresh metadata for "${title}"?'
	String refreshMetadataConfirm({required Object title}) => 'Are you sure you want to refresh metadata for "${title}"?';

	/// en: 'Are you sure you want to empty trash for "${title}"?'
	String emptyTrashConfirm({required Object title}) => 'Are you sure you want to empty trash for "${title}"?';

	/// en: 'Manage libraries'
	String get manageLibraries => 'Manage libraries';

	/// en: 'Sort'
	String get sort => 'Sort';

	/// en: 'Sort by'
	String get sortBy => 'Sort by';

	/// en: 'Filters'
	String get filters => 'Filters';

	/// en: 'Are you sure you want to perform this action?'
	String get confirmActionMessage => 'Are you sure you want to perform this action?';

	/// en: 'Show library'
	String get showLibrary => 'Show library';

	/// en: 'Hide library'
	String get hideLibrary => 'Hide library';

	/// en: 'Library options'
	String get libraryOptions => 'Library options';

	/// en: 'Library tabs'
	String get libraryTabSettings => 'Library tabs';

	/// en: '${title} tabs'
	String tabOrderForLibrary({required Object title}) => '${title} tabs';

	/// en: 'Customise tabs'
	String get customizeTabs => 'Customise tabs';

	/// en: 'Turned off globally'
	String get tabOffGlobally => 'Turned off globally';

	/// en: 'Reset to global order'
	String get resetToGlobalOrder => 'Reset to global order';

	/// en: 'library content'
	String get content => 'library content';

	/// en: 'Select library'
	String get selectLibrary => 'Select library';

	/// en: 'Filters (${count})'
	String filtersWithCount({required Object count}) => 'Filters (${count})';

	/// en: 'Letter: ${letter}'
	String letterFilterActive({required Object letter}) => 'Letter: ${letter}';

	/// en: 'No recommendations available'
	String get noRecommendations => 'No recommendations available';

	/// en: 'No collections in this library'
	String get noCollections => 'No collections in this library';

	/// en: 'No genres found in this library'
	String get noGenres => 'No genres found in this library';

	/// en: 'No watched items in this library'
	String get noWatched => 'No watched items in this library';

	/// en: 'No folders found'
	String get noFoldersFound => 'No folders found';

	/// en: 'folders'
	String get folders => 'folders';

	late final TranslationsLibrariesTabsEn tabs = TranslationsLibrariesTabsEn.internal(_root);
	late final TranslationsLibrariesGroupingsEn groupings = TranslationsLibrariesGroupingsEn.internal(_root);
	late final TranslationsLibrariesFilterCategoriesEn filterCategories = TranslationsLibrariesFilterCategoriesEn.internal(_root);
	late final TranslationsLibrariesSortLabelsEn sortLabels = TranslationsLibrariesSortLabelsEn.internal(_root);
}

// Path: about
class TranslationsAboutEn {
	TranslationsAboutEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'About'
	String get title => 'About';

	/// en: 'Open source licences'
	String get openSourceLicenses => 'Open source licences';

	/// en: 'Version ${version}'
	String versionLabel({required Object version}) => 'Version ${version}';

	/// en: 'Your Jellyfin library and Seerr requests, on TV, phone and desktop'
	String get appDescription => 'Your Jellyfin library and Seerr requests, on TV, phone and desktop';

	/// en: 'View licences of third-party libraries'
	String get viewLicensesDescription => 'View licences of third-party libraries';

	/// en: 'This product uses the TMDB API but is not endorsed or certified by TMDB.'
	String get tmdbAttribution => 'This product uses the TMDB API but is not endorsed or certified by TMDB.';
}

// Path: serverSelection
class TranslationsServerSelectionEn {
	TranslationsServerSelectionEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Couldn't connect to any servers. Check your network.'
	String get allServerConnectionsFailed => 'Couldn\'t connect to any servers. Check your network.';

	/// en: 'No servers found for ${username} (${email})'
	String noServersFoundForAccount({required Object username, required Object email}) => 'No servers found for ${username} (${email})';

	/// en: 'Failed to load servers: ${error}'
	String failedToLoadServers({required Object error}) => 'Failed to load servers: ${error}';
}

// Path: hubDetail
class TranslationsHubDetailEn {
	TranslationsHubDetailEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Title'
	String get title => 'Title';

	/// en: 'Release year'
	String get releaseYear => 'Release year';

	/// en: 'Date added'
	String get dateAdded => 'Date added';

	/// en: 'Rating'
	String get rating => 'Rating';

	/// en: 'No items found'
	String get noItemsFound => 'No items found';
}

// Path: logs
class TranslationsLogsEn {
	TranslationsLogsEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Clear logs'
	String get clearLogs => 'Clear logs';

	/// en: 'Copy logs'
	String get copyLogs => 'Copy logs';

	/// en: 'Share logs'
	String get shareLogs => 'Share logs';

	/// en: 'Crash reports'
	String get crashReports => 'Crash reports';

	/// en: 'Crash report'
	String get viewCrashReport => 'Crash report';

	/// en: 'Share crash report'
	String get shareCrashReport => 'Share crash report';

	/// en: 'Delete crash report'
	String get deleteCrashReport => 'Delete crash report';

	/// en: 'Clear crash reports'
	String get clearCrashReports => 'Clear crash reports';

	/// en: 'Upload to Forgejo'
	String get uploadLog => 'Upload to Forgejo';
}

// Path: licenses
class TranslationsLicensesEn {
	TranslationsLicensesEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Related packages'
	String get relatedPackages => 'Related packages';

	/// en: 'Licence'
	String get license => 'Licence';

	/// en: 'Licence ${number}'
	String licenseNumber({required Object number}) => 'Licence ${number}';

	/// en: '${count} licences'
	String licensesCount({required Object count}) => '${count} licences';
}

// Path: navigation
class TranslationsNavigationEn {
	TranslationsNavigationEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Libraries'
	String get libraries => 'Libraries';

	/// en: 'Downloads'
	String get downloads => 'Downloads';

	/// en: 'Live TV'
	String get liveTv => 'Live TV';

	/// en: 'Discovery'
	String get discovery => 'Discovery';

	/// en: 'Social'
	String get social => 'Social';

	/// en: 'Navigation tab order'
	String get tabOrderSheetTitle => 'Navigation tab order';

	/// en: 'Reset to default order'
	String get resetToDefaultOrder => 'Reset to default order';
}

// Path: liveTv
class TranslationsLiveTvEn {
	TranslationsLiveTvEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Live TV'
	String get title => 'Live TV';

	/// en: 'Guide'
	String get guide => 'Guide';

	/// en: 'No channels available'
	String get noChannels => 'No channels available';

	/// en: 'No DVR configured on any server'
	String get noDvr => 'No DVR configured on any server';

	/// en: 'No programme data available'
	String get noPrograms => 'No programme data available';

	/// en: 'Live stream failed'
	String get liveStreamFailed => 'Live stream failed';

	/// en: 'Unknown programme'
	String get unknownProgram => 'Unknown programme';

	/// en: 'Unknown'
	String get unknownHub => 'Unknown';

	/// en: 'Unknown error'
	String get unknownError => 'Unknown error';

	/// en: 'Channel ${number}'
	String channelNumber({required Object number}) => 'Channel ${number}';

	/// en: 'Unknown channel'
	String get unknownChannel => 'Unknown channel';

	/// en: 'LIVE'
	String get live => 'LIVE';

	/// en: 'Reload guide'
	String get reloadGuide => 'Reload guide';

	/// en: 'Now'
	String get now => 'Now';

	/// en: 'Today'
	String get today => 'Today';

	/// en: 'Tomorrow'
	String get tomorrow => 'Tomorrow';

	/// en: 'Midnight'
	String get midnight => 'Midnight';

	/// en: 'Overnight'
	String get overnight => 'Overnight';

	/// en: 'Morning'
	String get morning => 'Morning';

	/// en: 'Daytime'
	String get daytime => 'Daytime';

	/// en: 'Evening'
	String get evening => 'Evening';

	/// en: 'Late night'
	String get lateNight => 'Late night';

	/// en: 'What's on'
	String get whatsOn => 'What\'s on';

	/// en: 'Watch channel'
	String get watchChannel => 'Watch channel';

	/// en: 'Favourites'
	String get favorites => 'Favourites';

	/// en: 'Reorder favourites'
	String get reorderFavorites => 'Reorder favourites';

	/// en: 'Join session in progress'
	String get joinSession => 'Join session in progress';

	/// en: 'Watch from start (${minutes} min ago)'
	String watchFromStart({required Object minutes}) => 'Watch from start (${minutes} min ago)';

	/// en: 'Watch live'
	String get watchLive => 'Watch live';

	/// en: 'Go to live'
	String get goToLive => 'Go to live';

	/// en: 'Record'
	String get record => 'Record';

	/// en: 'Record episode'
	String get recordEpisode => 'Record episode';

	/// en: 'Record series'
	String get recordSeries => 'Record series';

	/// en: 'Record options'
	String get recordOptions => 'Record options';

	/// en: 'Recordings'
	String get recordings => 'Recordings';

	/// en: 'Scheduled'
	String get scheduledRecordings => 'Scheduled';

	/// en: 'Recording rules'
	String get recordingRules => 'Recording rules';

	/// en: 'Nothing scheduled to record'
	String get noScheduledRecordings => 'Nothing scheduled to record';

	/// en: 'No recording rules yet'
	String get noRecordingRules => 'No recording rules yet';

	/// en: 'Manage recording'
	String get manageRecording => 'Manage recording';

	/// en: 'Cancel recording'
	String get cancelRecording => 'Cancel recording';

	/// en: 'Cancel this recording?'
	String get cancelRecordingTitle => 'Cancel this recording?';

	/// en: '${title} will no longer be recorded.'
	String cancelRecordingMessage({required Object title}) => '${title} will no longer be recorded.';

	/// en: 'Delete rule'
	String get deleteRule => 'Delete rule';

	/// en: 'Delete recording rule?'
	String get deleteRuleTitle => 'Delete recording rule?';

	/// en: 'Future episodes of ${title} will not be recorded.'
	String deleteRuleMessage({required Object title}) => 'Future episodes of ${title} will not be recorded.';

	/// en: 'Recording scheduled'
	String get recordingScheduled => 'Recording scheduled';

	/// en: 'This programme is already scheduled'
	String get alreadyScheduled => 'This programme is already scheduled';

	/// en: 'DVR settings require an admin account'
	String get dvrAdminRequired => 'DVR settings require an admin account';

	/// en: 'Couldn't schedule recording'
	String get recordingFailed => 'Couldn\'t schedule recording';

	/// en: 'Couldn't determine recording library'
	String get recordingTargetMissing => 'Couldn\'t determine recording library';

	/// en: 'Recording not available for this programme'
	String get recordNotAvailable => 'Recording not available for this programme';

	/// en: 'Recording cancelled'
	String get recordingCancelled => 'Recording cancelled';

	/// en: 'Recording rule deleted'
	String get recordingRuleDeleted => 'Recording rule deleted';

	/// en: 'Re-evaluate rules'
	String get processRecordingRules => 'Re-evaluate rules';

	/// en: 'Loading recordings...'
	String get loadingRecordings => 'Loading recordings...';

	/// en: 'Recording now'
	String get recordingInProgress => 'Recording now';

	/// en: '${count} scheduled'
	String recordingsCount({required Object count}) => '${count} scheduled';

	/// en: 'Edit rule'
	String get editRule => 'Edit rule';

	/// en: 'Edit'
	String get editRuleAction => 'Edit';

	/// en: 'Recording rule updated'
	String get recordingRuleUpdated => 'Recording rule updated';

	/// en: 'Guide refresh requested'
	String get guideReloadRequested => 'Guide refresh requested';

	/// en: 'Rule re-evaluation requested'
	String get rulesProcessRequested => 'Rule re-evaluation requested';

	/// en: 'Record show'
	String get recordShow => 'Record show';

	/// en: '${minutes} min left'
	String minutesLeft({required Object minutes}) => '${minutes} min left';

	/// en: 'Starting in ${minutes} min'
	String startingIn({required Object minutes}) => 'Starting in ${minutes} min';

	/// en: '${day} at ${time}'
	String dayAtTime({required Object day, required Object time}) => '${day} at ${time}';
}

// Path: collections
class TranslationsCollectionsEn {
	TranslationsCollectionsEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Collections'
	String get title => 'Collections';

	/// en: 'Collection'
	String get collection => 'Collection';

	/// en: 'Collection is empty'
	String get empty => 'Collection is empty';

	/// en: 'Cannot delete: Unknown library section'
	String get unknownLibrarySection => 'Cannot delete: Unknown library section';

	/// en: 'Delete collection'
	String get deleteCollection => 'Delete collection';

	/// en: 'Delete "${title}"? This can't be undone.'
	String deleteConfirm({required Object title}) => 'Delete "${title}"? This can\'t be undone.';

	/// en: 'Collection deleted'
	String get deleted => 'Collection deleted';

	/// en: 'Failed to delete collection'
	String get deleteFailed => 'Failed to delete collection';

	/// en: 'Failed to delete collection: ${error}'
	String deleteFailedWithError({required Object error}) => 'Failed to delete collection: ${error}';

	/// en: 'Failed to load collection items: ${error}'
	String failedToLoadItems({required Object error}) => 'Failed to load collection items: ${error}';

	/// en: 'Select collection'
	String get selectCollection => 'Select collection';

	/// en: 'Collection name'
	String get collectionName => 'Collection name';

	/// en: 'Enter collection name'
	String get enterCollectionName => 'Enter collection name';

	/// en: 'Added to collection'
	String get addedToCollection => 'Added to collection';

	/// en: 'Failed to add to collection'
	String get errorAddingToCollection => 'Failed to add to collection';

	/// en: 'Collection created'
	String get created => 'Collection created';

	/// en: 'Remove from collection'
	String get removeFromCollection => 'Remove from collection';

	/// en: 'Remove "${title}" from this collection?'
	String removeFromCollectionConfirm({required Object title}) => 'Remove "${title}" from this collection?';

	/// en: 'Removed from collection'
	String get removedFromCollection => 'Removed from collection';

	/// en: 'Failed to remove from collection'
	String get removeFromCollectionFailed => 'Failed to remove from collection';

	/// en: 'Error removing from collection: ${error}'
	String removeFromCollectionError({required Object error}) => 'Error removing from collection: ${error}';

	/// en: 'Search collections...'
	String get searchCollections => 'Search collections...';
}

// Path: playlists
class TranslationsPlaylistsEn {
	TranslationsPlaylistsEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Playlists'
	String get title => 'Playlists';

	/// en: 'Playlist'
	String get playlist => 'Playlist';

	/// en: 'No playlists found'
	String get noPlaylists => 'No playlists found';

	/// en: 'Create playlist'
	String get create => 'Create playlist';

	/// en: 'Playlist name'
	String get playlistName => 'Playlist name';

	/// en: 'Enter playlist name'
	String get enterPlaylistName => 'Enter playlist name';

	/// en: 'Delete playlist'
	String get delete => 'Delete playlist';

	/// en: 'Remove from playlist'
	String get removeItem => 'Remove from playlist';

	/// en: 'Smart playlist'
	String get smartPlaylist => 'Smart playlist';

	/// en: '${count} items'
	String itemCount({required Object count}) => '${count} items';

	/// en: '1 item'
	String get oneItem => '1 item';

	/// en: 'This playlist is empty'
	String get emptyPlaylist => 'This playlist is empty';

	/// en: 'Delete playlist?'
	String get deleteConfirm => 'Delete playlist?';

	/// en: 'Are you sure you want to delete "${name}"?'
	String deleteMessage({required Object name}) => 'Are you sure you want to delete "${name}"?';

	/// en: 'Playlist created'
	String get created => 'Playlist created';

	/// en: 'Playlist deleted'
	String get deleted => 'Playlist deleted';

	/// en: 'Added to playlist'
	String get itemAdded => 'Added to playlist';

	/// en: 'Removed from playlist'
	String get itemRemoved => 'Removed from playlist';

	/// en: 'Select playlist'
	String get selectPlaylist => 'Select playlist';

	/// en: 'Failed to create playlist'
	String get errorCreating => 'Failed to create playlist';

	/// en: 'Failed to delete playlist'
	String get errorDeleting => 'Failed to delete playlist';

	/// en: 'Failed to load playlists'
	String get errorLoading => 'Failed to load playlists';

	/// en: 'Failed to add to playlist'
	String get errorAdding => 'Failed to add to playlist';

	/// en: 'Failed to reorder playlist item'
	String get errorReordering => 'Failed to reorder playlist item';

	/// en: 'Failed to remove from playlist'
	String get errorRemoving => 'Failed to remove from playlist';
}

// Path: downloads
class TranslationsDownloadsEn {
	TranslationsDownloadsEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Downloads'
	String get title => 'Downloads';

	/// en: 'Manage'
	String get manage => 'Manage';

	/// en: 'TV shows'
	String get tvShows => 'TV shows';

	/// en: 'Movies'
	String get movies => 'Movies';

	/// en: 'No downloads yet'
	String get noDownloads => 'No downloads yet';

	/// en: 'Downloaded content will appear here for offline viewing'
	String get noDownloadsDescription => 'Downloaded content will appear here for offline viewing';

	/// en: 'Download'
	String get downloadNow => 'Download';

	/// en: 'Delete download'
	String get deleteDownload => 'Delete download';

	/// en: 'Retry download'
	String get retryDownload => 'Retry download';

	/// en: 'Download queued'
	String get downloadQueued => 'Download queued';

	/// en: 'Download resumed'
	String get downloadResumed => 'Download resumed';

	/// en: '${name} titles can't be downloaded to this device'
	String tagRuleBlocked({required Object name}) => '${name} titles can\'t be downloaded to this device';

	/// en: 'Download anyway?'
	String get tagRuleWarnTitle => 'Download anyway?';

	/// en: 'This title is marked ${name}.'
	String tagRuleWarnMessage({required Object name}) => 'This title is marked ${name}.';

	/// en: 'Download anyway'
	String get tagRuleWarnConfirm => 'Download anyway';

	/// en: 'Some titles can't be downloaded'
	String get tagRuleBulkTitle => 'Some titles can\'t be downloaded';

	/// en: '${blocked} of ${total} can't be downloaded: ${names}.'
	String tagRuleBulkBlocked({required Object blocked, required Object total, required Object names}) => '${blocked} of ${total} can\'t be downloaded: ${names}.';

	/// en: '${count} are marked and ask before downloading: ${names}.'
	String tagRuleBulkWarned({required Object count, required Object names}) => '${count} are marked and ask before downloading: ${names}.';

	/// en: 'Ask an admin if you need the blocked ones.'
	String get tagRuleAskAdmin => 'Ask an admin if you need the blocked ones.';

	/// en: 'Continue with the rest'
	String get tagRuleContinueWithRest => 'Continue with the rest';

	/// en: 'and ${count} more'
	String tagRuleAndMore({required Object count}) => 'and ${count} more';

	/// en: 'Server error: file may exceed the remote bitrate limit'
	String get serverErrorBitrate => 'Server error: file may exceed the remote bitrate limit';

	/// en: '${count} episodes queued for download'
	String episodesQueued({required Object count}) => '${count} episodes queued for download';

	/// en: 'Download deleted'
	String get downloadDeleted => 'Download deleted';

	/// en: 'Delete "${title}" from this device?'
	String deleteConfirm({required Object title}) => 'Delete "${title}" from this device?';

	/// en: 'Cancelled download'
	String get cancelledDownloadTitle => 'Cancelled download';

	/// en: 'This download was cancelled. What would you like to do?'
	String get cancelledDownloadMessage => 'This download was cancelled. What would you like to do?';

	/// en: 'All episodes already downloaded'
	String get allEpisodesAlreadyDownloaded => 'All episodes already downloaded';

	/// en: 'Resume download'
	String get resumeDownload => 'Resume download';

	/// en: 'Cancelled download'
	String get cancelledDownload => 'Cancelled download';

	/// en: '${file} (syncing ${status})'
	String syncingFile({required Object file, required Object status}) => '${file} (syncing ${status})';

	/// en: 'Downloaded ${file} - click to complete'
	String downloadedFileClickToComplete({required Object file}) => 'Downloaded ${file} - click to complete';

	/// en: 'Partially downloaded - click to complete'
	String get partialDownloadClickToComplete => 'Partially downloaded - click to complete';

	/// en: 'Deleting...'
	String get deleting => 'Deleting...';

	/// en: 'Deleting ${title}... (${current} of ${total})'
	String deletingWithProgress({required Object title, required Object current, required Object total}) => 'Deleting ${title}... (${current} of ${total})';

	/// en: 'Queued'
	String get queuedTooltip => 'Queued';

	/// en: 'Queued ${files}'
	String queuedFilesTooltip({required Object files}) => 'Queued ${files}';

	/// en: 'Downloading...'
	String get downloadingTooltip => 'Downloading...';

	/// en: 'Downloading ${files}'
	String downloadingFilesTooltip({required Object files}) => 'Downloading ${files}';

	/// en: 'No downloads'
	String get noDownloadsTree => 'No downloads';

	/// en: 'Pause all'
	String get pauseAll => 'Pause all';

	/// en: 'Resume all'
	String get resumeAll => 'Resume all';

	/// en: 'Delete all'
	String get deleteAll => 'Delete all';

	/// en: 'Select version'
	String get selectVersion => 'Select version';

	/// en: 'All episodes'
	String get allEpisodes => 'All episodes';

	/// en: 'Unwatched only'
	String get unwatchedOnly => 'Unwatched only';

	/// en: 'Next ${count} unwatched'
	String nextNUnwatched({required Object count}) => 'Next ${count} unwatched';

	/// en: 'Custom amount...'
	String get customAmount => 'Custom amount...';

	/// en: 'Include specials'
	String get includeSpecials => 'Include specials';

	/// en: 'How many episodes?'
	String get howManyEpisodes => 'How many episodes?';

	/// en: '${count} items queued for download'
	String itemsQueued({required Object count}) => '${count} items queued for download';

	/// en: 'Keep synced'
	String get keepSynced => 'Keep synced';

	/// en: 'Download once'
	String get downloadOnce => 'Download once';

	/// en: 'Keep ${count} unwatched'
	String keepNUnwatched({required Object count}) => 'Keep ${count} unwatched';

	/// en: 'Edit sync rule'
	String get editSyncRule => 'Edit sync rule';

	/// en: 'Remove sync rule'
	String get removeSyncRule => 'Remove sync rule';

	/// en: 'Stop syncing "${title}"? Downloaded episodes will be kept.'
	String removeSyncRuleConfirm({required Object title}) => 'Stop syncing "${title}"? Downloaded episodes will be kept.';

	/// en: 'Sync rule created — keeping ${count} unwatched episodes'
	String syncRuleCreated({required Object count}) => 'Sync rule created — keeping ${count} unwatched episodes';

	/// en: 'Sync rule updated'
	String get syncRuleUpdated => 'Sync rule updated';

	/// en: 'Sync rule removed'
	String get syncRuleRemoved => 'Sync rule removed';

	/// en: 'Synced ${count} new episodes for ${title}'
	String syncedNewEpisodes({required Object count, required Object title}) => 'Synced ${count} new episodes for ${title}';

	/// en: 'Sync rules'
	String get activeSyncRules => 'Sync rules';

	/// en: 'No sync rules'
	String get noSyncRules => 'No sync rules';

	/// en: 'Manage sync'
	String get manageSyncRule => 'Manage sync';

	/// en: 'Episode count'
	String get editEpisodeCount => 'Episode count';

	/// en: 'Sync filter'
	String get editSyncFilter => 'Sync filter';

	/// en: 'Syncing all items'
	String get syncAllItems => 'Syncing all items';

	/// en: 'Syncing unwatched items'
	String get syncUnwatchedItems => 'Syncing unwatched items';

	/// en: 'Server: ${server} • ${status}'
	String syncRuleServerContext({required Object server, required Object status}) => 'Server: ${server} • ${status}';

	/// en: 'Available'
	String get syncRuleAvailable => 'Available';

	/// en: 'Offline'
	String get syncRuleOffline => 'Offline';

	/// en: 'Sign in required'
	String get syncRuleSignInRequired => 'Sign in required';

	/// en: 'Not available for current profile'
	String get syncRuleNotAvailableForProfile => 'Not available for current profile';

	/// en: 'Unknown server'
	String get syncRuleUnknownServer => 'Unknown server';

	/// en: 'Sync rule created'
	String get syncRuleListCreated => 'Sync rule created';
}

// Path: shaders
class TranslationsShadersEn {
	TranslationsShadersEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Shaders'
	String get title => 'Shaders';

	/// en: 'No video enhancement'
	String get noShaderDescription => 'No video enhancement';

	/// en: 'NVIDIA image scaling for sharper video'
	String get nvscalerDescription => 'NVIDIA image scaling for sharper video';

	/// en: 'Neutral'
	String get artcnnVariantNeutral => 'Neutral';

	/// en: 'Denoise'
	String get artcnnVariantDenoise => 'Denoise';

	/// en: 'Denoise + sharpen'
	String get artcnnVariantDenoiseSharpen => 'Denoise + sharpen';

	/// en: 'Fast'
	String get qualityFast => 'Fast';

	/// en: 'High quality'
	String get qualityHQ => 'High quality';

	/// en: 'Mode'
	String get mode => 'Mode';

	/// en: 'Import shader'
	String get importShader => 'Import shader';

	/// en: 'Custom GLSL shader'
	String get customShaderDescription => 'Custom GLSL shader';

	/// en: 'Shader imported'
	String get shaderImported => 'Shader imported';

	/// en: 'Failed to import shader'
	String get shaderImportFailed => 'Failed to import shader';

	/// en: 'Delete shader'
	String get deleteShader => 'Delete shader';

	/// en: 'Delete "${name}"?'
	String deleteShaderConfirm({required Object name}) => 'Delete "${name}"?';
}

// Path: companionRemote
class TranslationsCompanionRemoteEn {
	TranslationsCompanionRemoteEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations
	late final TranslationsCompanionRemoteSendEn send = TranslationsCompanionRemoteSendEn.internal(_root);

	/// en: 'Send to & Remote'
	String get title => 'Send to & Remote';

	/// en: 'Connected to ${name}'
	String connectedTo({required Object name}) => 'Connected to ${name}';

	/// en: 'Unknown device'
	String get unknownDevice => 'Unknown device';

	late final TranslationsCompanionRemoteSessionEn session = TranslationsCompanionRemoteSessionEn.internal(_root);
	late final TranslationsCompanionRemotePairingEn pairing = TranslationsCompanionRemotePairingEn.internal(_root);
	late final TranslationsCompanionRemoteRemoteEn remote = TranslationsCompanionRemoteRemoteEn.internal(_root);
	late final TranslationsCompanionRemoteErrorsEn errors = TranslationsCompanionRemoteErrorsEn.internal(_root);
	late final TranslationsCompanionRemotePairCodeEn pairCode = TranslationsCompanionRemotePairCodeEn.internal(_root);
}

// Path: videoSettings
class TranslationsVideoSettingsEn {
	TranslationsVideoSettingsEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Playback speed'
	String get playbackSpeed => 'Playback speed';

	/// en: 'Zoom'
	String get zoom => 'Zoom';

	/// en: 'Sleep timer'
	String get sleepTimer => 'Sleep timer';

	/// en: 'Audio sync'
	String get audioSync => 'Audio sync';

	/// en: 'Subtitle sync'
	String get subtitleSync => 'Subtitle sync';

	/// en: 'HDR'
	String get hdr => 'HDR';

	/// en: 'Audio output'
	String get audioOutput => 'Audio output';

	/// en: 'Performance overlay'
	String get performanceOverlay => 'Performance overlay';

	/// en: 'Audio passthrough'
	String get audioPassthrough => 'Audio passthrough';

	/// en: 'Normalise loudness'
	String get audioNormalization => 'Normalise loudness';

	/// en: 'Subtitle style'
	String get subtitleStyle => 'Subtitle style';

	/// en: 'Default'
	String get subtitleStyleDefault => 'Default';

	/// en: 'Changed'
	String get subtitleStyleChanged => 'Changed';

	/// en: 'Changes apply to this video only.'
	String get subtitleStyleNote => 'Changes apply to this video only.';

	/// en: 'bottom'
	String get positionBottom => 'bottom';

	/// en: 'top'
	String get positionTop => 'top';

	/// en: 'White'
	String get colorWhite => 'White';

	/// en: 'Yellow'
	String get colorYellow => 'Yellow';

	/// en: 'Light grey'
	String get colorGrey => 'Light grey';

	/// en: 'Cyan'
	String get colorCyan => 'Cyan';

	/// en: 'Green'
	String get colorGreen => 'Green';

	/// en: 'Orange'
	String get colorOrange => 'Orange';

	/// en: 'Pink'
	String get colorPink => 'Pink';

	/// en: 'Black'
	String get colorBlack => 'Black';

	/// en: 'Dark grey'
	String get colorDarkGrey => 'Dark grey';
}

// Path: performanceOverlay
class TranslationsPerformanceOverlayEn {
	TranslationsPerformanceOverlayEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Colour'
	String get color => 'Colour';

	/// en: 'Performance'
	String get performance => 'Performance';

	/// en: 'Buffer'
	String get buffer => 'Buffer';

	/// en: 'App'
	String get app => 'App';

	/// en: 'Decoder'
	String get decoder => 'Decoder';

	/// en: 'Raw decoder'
	String get rawDecoder => 'Raw decoder';

	/// en: 'Tunneling'
	String get tunneling => 'Tunneling';

	/// en: 'Aspect'
	String get aspect => 'Aspect';

	/// en: 'Rotation'
	String get rotation => 'Rotation';

	/// en: 'DV source'
	String get dvSource => 'DV source';

	/// en: 'DV path'
	String get dvPath => 'DV path';

	/// en: 'P7 conv'
	String get p7Conversion => 'P7 conv';

	/// en: 'Sample rate'
	String get sampleRate => 'Sample rate';

	/// en: 'Pixel fmt'
	String get pixelFormat => 'Pixel fmt';

	/// en: 'HW fmt'
	String get hwFormat => 'HW fmt';

	/// en: 'Matrix'
	String get matrix => 'Matrix';

	/// en: 'Primaries'
	String get primaries => 'Primaries';

	/// en: 'Transfer'
	String get transfer => 'Transfer';

	/// en: 'Render FPS'
	String get renderFps => 'Render FPS';

	/// en: 'Display FPS'
	String get displayFps => 'Display FPS';

	/// en: 'A/V sync'
	String get avSync => 'A/V sync';

	/// en: 'Dropped'
	String get dropped => 'Dropped';

	/// en: 'DV RPUs'
	String get dvRpus => 'DV RPUs';

	/// en: 'DV RPU avg'
	String get dvRpuAverage => 'DV RPU avg';

	/// en: 'DV sample avg'
	String get dvSampleAverage => 'DV sample avg';

	/// en: 'Max luma'
	String get maxLuma => 'Max luma';

	/// en: 'Min luma'
	String get minLuma => 'Min luma';

	/// en: 'MaxCLL'
	String get maxCll => 'MaxCLL';

	/// en: 'MaxFALL'
	String get maxFall => 'MaxFALL';

	/// en: 'Cache used'
	String get cacheUsed => 'Cache used';

	/// en: 'Cache limit'
	String get cacheLimit => 'Cache limit';

	/// en: 'Speed'
	String get speed => 'Speed';

	/// en: 'Player'
	String get player => 'Player';

	/// en: 'Memory'
	String get memory => 'Memory';

	/// en: 'App redraws'
	String get uiFps => 'App redraws';
}

// Path: externalPlayer
class TranslationsExternalPlayerEn {
	TranslationsExternalPlayerEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'External player'
	String get title => 'External player';

	/// en: 'Use external player'
	String get useExternalPlayer => 'Use external player';

	/// en: 'Open videos in another app'
	String get useExternalPlayerDescription => 'Open videos in another app';

	/// en: 'Select player'
	String get selectPlayer => 'Select player';

	/// en: 'Custom players'
	String get customPlayers => 'Custom players';

	/// en: 'System default'
	String get systemDefault => 'System default';

	/// en: 'Add custom player'
	String get addCustomPlayer => 'Add custom player';

	/// en: 'Player name'
	String get playerName => 'Player name';

	/// en: 'My player'
	String get playerNameHint => 'My player';

	/// en: 'Command'
	String get playerCommand => 'Command';

	/// en: 'Package name'
	String get playerPackage => 'Package name';

	/// en: 'URL scheme'
	String get playerUrlScheme => 'URL scheme';

	/// en: 'Off'
	String get off => 'Off';

	/// en: 'Failed to open external player'
	String get launchFailed => 'Failed to open external player';

	/// en: '${name} is not installed'
	String appNotInstalled({required Object name}) => '${name} is not installed';

	/// en: 'Play in external player'
	String get playInExternalPlayer => 'Play in external player';
}

// Path: metadataEdit
class TranslationsMetadataEditEn {
	TranslationsMetadataEditEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Edit...'
	String get editMetadata => 'Edit...';

	/// en: 'Edit metadata'
	String get screenTitle => 'Edit metadata';

	/// en: 'Basic info'
	String get basicInfo => 'Basic info';

	/// en: 'Artwork'
	String get artwork => 'Artwork';

	/// en: 'Advanced settings'
	String get advancedSettings => 'Advanced settings';

	/// en: 'Title'
	String get title => 'Title';

	/// en: 'Sort title'
	String get sortTitle => 'Sort title';

	/// en: 'Original title'
	String get originalTitle => 'Original title';

	/// en: 'Release date'
	String get releaseDate => 'Release date';

	/// en: 'Content rating'
	String get contentRating => 'Content rating';

	/// en: 'Studio'
	String get studio => 'Studio';

	/// en: 'Tagline'
	String get tagline => 'Tagline';

	/// en: 'Summary'
	String get summary => 'Summary';

	/// en: 'Poster'
	String get poster => 'Poster';

	/// en: 'Background'
	String get background => 'Background';

	/// en: 'Logo'
	String get logo => 'Logo';

	/// en: 'Square art'
	String get squareArt => 'Square art';

	/// en: 'Select poster'
	String get selectPoster => 'Select poster';

	/// en: 'Select background'
	String get selectBackground => 'Select background';

	/// en: 'Select logo'
	String get selectLogo => 'Select logo';

	/// en: 'Select square art'
	String get selectSquareArt => 'Select square art';

	/// en: 'From URL'
	String get fromUrl => 'From URL';

	/// en: 'Upload file'
	String get uploadFile => 'Upload file';

	/// en: 'Enter image URL'
	String get enterImageUrl => 'Enter image URL';

	/// en: 'Image URL'
	String get imageUrl => 'Image URL';

	/// en: 'Metadata updated'
	String get metadataUpdated => 'Metadata updated';

	/// en: 'Failed to update metadata'
	String get metadataUpdateFailed => 'Failed to update metadata';

	/// en: 'Artwork updated'
	String get artworkUpdated => 'Artwork updated';

	/// en: 'Failed to update artwork'
	String get artworkUpdateFailed => 'Failed to update artwork';

	/// en: 'No artwork available'
	String get noArtworkAvailable => 'No artwork available';

	/// en: 'Not set'
	String get notSet => 'Not set';

	/// en: 'Library default'
	String get libraryDefault => 'Library default';

	/// en: 'Account default'
	String get accountDefault => 'Account default';

	/// en: 'Series default'
	String get seriesDefault => 'Series default';

	/// en: 'Episode sorting'
	String get episodeSorting => 'Episode sorting';

	/// en: 'Oldest first'
	String get oldestFirst => 'Oldest first';

	/// en: 'Newest first'
	String get newestFirst => 'Newest first';

	/// en: 'Keep'
	String get keep => 'Keep';

	/// en: 'All episodes'
	String get allEpisodes => 'All episodes';

	/// en: '${count} latest episodes'
	String latestEpisodes({required Object count}) => '${count} latest episodes';

	/// en: 'Latest episode'
	String get latestEpisode => 'Latest episode';

	/// en: 'Episodes added in the past ${count} days'
	String episodesAddedPastDays({required Object count}) => 'Episodes added in the past ${count} days';

	/// en: 'Delete episodes after playing'
	String get deleteAfterPlaying => 'Delete episodes after playing';

	/// en: 'Never'
	String get never => 'Never';

	/// en: 'After a day'
	String get afterADay => 'After a day';

	/// en: 'After a week'
	String get afterAWeek => 'After a week';

	/// en: 'After a month'
	String get afterAMonth => 'After a month';

	/// en: 'On next refresh'
	String get onNextRefresh => 'On next refresh';

	/// en: 'Seasons'
	String get seasons => 'Seasons';

	/// en: 'Show'
	String get show => 'Show';

	/// en: 'Hide'
	String get hide => 'Hide';

	/// en: 'Episode ordering'
	String get episodeOrdering => 'Episode ordering';

	/// en: 'The Movie Database (aired)'
	String get tmdbAiring => 'The Movie Database (aired)';

	/// en: 'TheTVDB (Aired)'
	String get tvdbAiring => 'TheTVDB (Aired)';

	/// en: 'TheTVDB (Absolute)'
	String get tvdbAbsolute => 'TheTVDB (Absolute)';

	/// en: 'Metadata language'
	String get metadataLanguage => 'Metadata language';

	/// en: 'Use original title'
	String get useOriginalTitle => 'Use original title';

	/// en: 'Preferred audio language'
	String get preferredAudioLanguage => 'Preferred audio language';

	/// en: 'Preferred subtitle language'
	String get preferredSubtitleLanguage => 'Preferred subtitle language';

	/// en: 'Auto-select subtitle mode'
	String get subtitleMode => 'Auto-select subtitle mode';

	/// en: 'Manually selected'
	String get manuallySelected => 'Manually selected';

	/// en: 'Shown with foreign audio'
	String get shownWithForeignAudio => 'Shown with foreign audio';

	/// en: 'Always enabled'
	String get alwaysEnabled => 'Always enabled';

	/// en: 'Tags'
	String get tags => 'Tags';

	/// en: 'Add tag'
	String get addTag => 'Add tag';

	/// en: 'Genre'
	String get genre => 'Genre';

	/// en: 'Director'
	String get director => 'Director';

	/// en: 'Writer'
	String get writer => 'Writer';

	/// en: 'Producer'
	String get producer => 'Producer';

	/// en: 'Country'
	String get country => 'Country';

	/// en: 'Collection'
	String get collection => 'Collection';

	/// en: 'Label'
	String get label => 'Label';

	/// en: 'Style'
	String get style => 'Style';

	/// en: 'Mood'
	String get mood => 'Mood';
}

// Path: matchScreen
class TranslationsMatchScreenEn {
	TranslationsMatchScreenEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Match...'
	String get match => 'Match...';

	/// en: 'Fix Match...'
	String get fixMatch => 'Fix Match...';

	/// en: 'Unmatch'
	String get unmatch => 'Unmatch';

	/// en: 'Clear this match? Plex treats it as unmatched until rematched.'
	String get unmatchConfirm => 'Clear this match? Plex treats it as unmatched until rematched.';

	/// en: 'Item unmatched'
	String get unmatchSuccess => 'Item unmatched';

	/// en: 'Failed to unmatch item'
	String get unmatchFailed => 'Failed to unmatch item';

	/// en: 'Match applied'
	String get matchApplied => 'Match applied';

	/// en: 'Failed to apply match'
	String get matchFailed => 'Failed to apply match';

	/// en: 'Title'
	String get titleHint => 'Title';

	/// en: 'Year'
	String get yearHint => 'Year';

	/// en: 'Search'
	String get search => 'Search';

	/// en: 'No matches found'
	String get noMatchesFound => 'No matches found';
}

// Path: serverTasks
class TranslationsServerTasksEn {
	TranslationsServerTasksEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Server tasks'
	String get title => 'Server tasks';

	/// en: 'Failed to load tasks'
	String get failedToLoad => 'Failed to load tasks';

	/// en: 'No tasks running'
	String get noTasks => 'No tasks running';
}

// Path: trakt
class TranslationsTraktEn {
	TranslationsTraktEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Trakt'
	String get title => 'Trakt';

	/// en: 'Connected'
	String get connected => 'Connected';

	/// en: 'Connected as @${username}'
	String connectedAs({required Object username}) => 'Connected as @${username}';

	/// en: 'Disconnect Trakt account?'
	String get disconnectConfirm => 'Disconnect Trakt account?';

	/// en: 'Scrunchee will stop sending events to Trakt. You can reconnect any time.'
	String get disconnectConfirmBody => 'Scrunchee will stop sending events to Trakt. You can reconnect any time.';

	/// en: 'Real-time scrobbling'
	String get scrobble => 'Real-time scrobbling';

	/// en: 'Send play, pause, and stop events to Trakt during playback.'
	String get scrobbleDescription => 'Send play, pause, and stop events to Trakt during playback.';

	/// en: 'Sync watched status'
	String get watchedSync => 'Sync watched status';

	/// en: 'When you mark items watched in Scrunchee, mark them on Trakt.'
	String get watchedSyncDescription => 'When you mark items watched in Scrunchee, mark them on Trakt.';

	/// en: 'Enable watch-state sync?'
	String get enableWatchStateWarningTitle => 'Enable watch-state sync?';

	/// en: 'This sends watch history to Trakt directly from Scrunchee. If your media server already syncs to Trakt through a plugin (e.g. Jellyfin's Trakt plugin), enabling this too can cause duplicate or conflicting history. Only enable this if Scrunchee is your one source of Trakt sync.'
	String get enableWatchStateWarningBody => 'This sends watch history to Trakt directly from Scrunchee. If your media server already syncs to Trakt through a plugin (e.g. Jellyfin\'s Trakt plugin), enabling this too can cause duplicate or conflicting history. Only enable this if Scrunchee is your one source of Trakt sync.';

	/// en: 'Show recommendations'
	String get recommendations => 'Show recommendations';

	/// en: 'Personalized picks powered by Trakt, based on what you've watched. Requires a Seerr connection to show up.'
	String get recommendationsDescription => 'Personalized picks powered by Trakt, based on what you\'ve watched. Requires a Seerr connection to show up.';

	/// en: '${name} Recommendations'
	String recommendationsRowTitle({required Object name}) => '${name} Recommendations';

	/// en: 'Picked for you'
	String get scrobRecommendationsRowTitle => 'Picked for you';

	/// en: 'Marked as watched on Trakt'
	String get markWatchedDone => 'Marked as watched on Trakt';

	/// en: 'Marked as unwatched on Trakt'
	String get unmarkWatchedDone => 'Marked as unwatched on Trakt';

	/// en: 'Couldn't update watched status: ${error}'
	String watchStateChangeFailed({required Object error}) => 'Couldn\'t update watched status: ${error}';

	/// en: 'Show comments'
	String get comments => 'Show comments';

	/// en: 'Community comments and ratings from Trakt, shown on media detail pages.'
	String get commentsDescription => 'Community comments and ratings from Trakt, shown on media detail pages.';

	/// en: 'Comments'
	String get commentsSectionTitle => 'Comments';

	/// en: 'Following'
	String get followingSectionTitle => 'Following';

	/// en: 'No comments yet'
	String get commentsEmpty => 'No comments yet';

	/// en: 'Couldn't load comments'
	String get commentsLoadFailed => 'Couldn\'t load comments';

	/// en: 'Couldn't load replies'
	String get repliesLoadFailed => 'Couldn\'t load replies';

	/// en: 'Spoiler — tap to reveal'
	String get spoilerWarning => 'Spoiler — tap to reveal';

	/// en: 'Spoiler — select to reveal'
	String get spoilerWarningSelect => 'Spoiler — select to reveal';

	/// en: 'View replies (${count})'
	String viewReplies({required Object count}) => 'View replies (${count})';

	/// en: 'Friend'
	String get friendBadge => 'Friend';

	/// en: 'Couldn't update like'
	String get likeFailed => 'Couldn\'t update like';

	/// en: 'Add comment'
	String get addComment => 'Add comment';

	/// en: 'Share your thoughts...'
	String get commentHint => 'Share your thoughts...';

	/// en: 'Mark as spoiler'
	String get markAsSpoiler => 'Mark as spoiler';

	/// en: 'Post'
	String get post => 'Post';

	/// en: 'Couldn't post comment'
	String get postCommentFailed => 'Couldn\'t post comment';

	/// en: 'Your rating: ${rating}/10'
	String yourRating({required Object rating}) => 'Your rating: ${rating}/10';

	/// en: 'Rate this title (optional)'
	String get rateBeforePosting => 'Rate this title (optional)';

	/// en: 'Delete comment'
	String get deleteComment => 'Delete comment';

	/// en: 'This can't be undone.'
	String get deleteCommentConfirm => 'This can\'t be undone.';

	/// en: 'Couldn't delete comment'
	String get deleteCommentFailed => 'Couldn\'t delete comment';

	/// en: 'Needs at least ${min} words (${count}/${min})'
	String minWordsHint({required Object min, required Object count}) => 'Needs at least ${min} words (${count}/${min})';

	/// en: 'Sort comments'
	String get sortComments => 'Sort comments';

	/// en: 'Newest'
	String get sortNewest => 'Newest';

	/// en: 'Oldest'
	String get sortOldest => 'Oldest';

	/// en: 'Highest rating'
	String get sortHighestRating => 'Highest rating';

	/// en: 'Lowest rating'
	String get sortLowestRating => 'Lowest rating';

	/// en: 'Group by source'
	String get sortBySource => 'Group by source';

	/// en: 'All'
	String get sourceFilterAll => 'All';

	/// en: 'Following'
	String get sourceFilterFollowing => 'Following';

	/// en: 'Load more comments'
	String get loadMoreComments => 'Load more comments';

	/// en: 'Show friends' activity'
	String get friendsActivity => 'Show friends\' activity';

	/// en: 'Show which friends watched or rated a title, on media detail pages. Comments from people you follow are separately highlighted under Integrations → Comments.'
	String get friendsActivityDescription => 'Show which friends watched or rated a title, on media detail pages. Comments from people you follow are separately highlighted under Integrations → Comments.';

	/// en: 'Friends'
	String get friendsActivitySectionTitle => 'Friends';

	/// en: 'Watched'
	String get friendWatched => 'Watched';

	/// en: '${count} watched'
	String friendsWatchedCount({required Object count}) => '${count} watched';

	/// en: 'Clear friends cache'
	String get clearFriendsActivityCache => 'Clear friends cache';

	/// en: 'Clear cached friend watch/rating data. It's fetched again automatically when needed.'
	String get clearFriendsActivityCacheDescription => 'Clear cached friend watch/rating data. It\'s fetched again automatically when needed.';

	/// en: 'Scrob ratings'
	String get scrobRatingsSectionTitle => 'Scrob ratings';

	/// en: 'Rate on Scrob'
	String get scrobRateAction => 'Rate on Scrob';

	/// en: 'Your rating: ${rating}/10'
	String scrobYourRating({required Object rating}) => 'Your rating: ${rating}/10';

	/// en: 'Rate on Scrob'
	String get scrobRateTitle => 'Rate on Scrob';

	/// en: 'Rate this title'
	String get scrobRatePrompt => 'Rate this title';

	/// en: 'Add a review (optional)...'
	String get scrobReviewHint => 'Add a review (optional)...';

	/// en: 'Couldn't save your rating'
	String get scrobSubmitRatingFailed => 'Couldn\'t save your rating';

	/// en: 'Add comment (Scrob)'
	String get scrobAddComment => 'Add comment (Scrob)';

	/// en: 'Couldn't post comment to Scrob'
	String get scrobPostCommentFailed => 'Couldn\'t post comment to Scrob';

	/// en: 'Edit comment'
	String get scrobEditComment => 'Edit comment';

	/// en: 'Couldn't update comment'
	String get scrobUpdateCommentFailed => 'Couldn\'t update comment';

	/// en: 'Couldn't delete comment'
	String get scrobDeleteCommentFailed => 'Couldn\'t delete comment';

	/// en: 'Post to'
	String get postCommentChooseDestination => 'Post to';

	/// en: 'Trakt'
	String get postCommentToTrakt => 'Trakt';

	/// en: 'Scrob'
	String get postCommentToScrob => 'Scrob';
}

// Path: trackers
class TranslationsTrackersEn {
	TranslationsTrackersEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Trackers'
	String get title => 'Trackers';

	/// en: 'Sync watch progress with Trakt and other services.'
	String get hubSubtitle => 'Sync watch progress with Trakt and other services.';

	/// en: 'Not connected'
	String get notConnected => 'Not connected';

	/// en: 'Connected as @${username}'
	String connectedAs({required Object username}) => 'Connected as @${username}';

	/// en: 'Track progress automatically'
	String get scrobble => 'Track progress automatically';

	/// en: 'Update your list when you finish an episode or movie.'
	String get scrobbleDescription => 'Update your list when you finish an episode or movie.';

	/// en: 'Disconnect ${service}?'
	String disconnectConfirm({required Object service}) => 'Disconnect ${service}?';

	/// en: 'Scrunchee will stop updating ${service}. Reconnect any time.'
	String disconnectConfirmBody({required Object service}) => 'Scrunchee will stop updating ${service}. Reconnect any time.';

	/// en: 'Couldn't connect to ${service}. Try again.'
	String connectFailed({required Object service}) => 'Couldn\'t connect to ${service}. Try again.';

	late final TranslationsTrackersServicesEn services = TranslationsTrackersServicesEn.internal(_root);
	late final TranslationsTrackersDeviceCodeEn deviceCode = TranslationsTrackersDeviceCodeEn.internal(_root);
	late final TranslationsTrackersOauthProxyEn oauthProxy = TranslationsTrackersOauthProxyEn.internal(_root);
	late final TranslationsTrackersLibraryFilterEn libraryFilter = TranslationsTrackersLibraryFilterEn.internal(_root);

	/// en: 'Default tracker'
	String get defaultTracker => 'Default tracker';

	/// en: 'None — Discovery keeps its own list'
	String get defaultTrackerNone => 'None — Discovery keeps its own list';

	/// en: 'Discovery hides titles this tracker has as watched. Marks you make in Discovery always reach it.'
	String get defaultTrackerDescription => 'Discovery hides titles this tracker has as watched. Marks you make in Discovery always reach it.';

	/// en: '${service} (not connected)'
	String defaultTrackerNotConnected({required Object service}) => '${service} (not connected)';

	/// en: 'Moved ${count} titles to ${service}'
	String defaultTrackerMoved({required Object count, required Object service}) => 'Moved ${count} titles to ${service}';

	/// en: 'What ${service} does'
	String capabilitiesHeader({required Object service}) => 'What ${service} does';

	/// en: 'Each one only runs while ${service} is connected. Trackers that already get your library watches another way (e.g. through a media-server plugin or Crosswatch) can be limited to Discovery so nothing is sent twice.'
	String capabilitiesHint({required Object service}) => 'Each one only runs while ${service} is connected. Trackers that already get your library watches another way (e.g. through a media-server plugin or Crosswatch) can be limited to Discovery so nothing is sent twice.';

	late final TranslationsTrackersCapabilityEn capability = TranslationsTrackersCapabilityEn.internal(_root);
	late final TranslationsTrackersWatchScopeEn watchScope = TranslationsTrackersWatchScopeEn.internal(_root);

	/// en: 'Not set up'
	String get scrobNotSetUp => 'Not set up';

	/// en: 'Configured'
	String get scrobConfigured => 'Configured';

	/// en: 'Connection'
	String get scrobConnectionHeader => 'Connection';
}

// Path: seerr
class TranslationsSeerrEn {
	TranslationsSeerrEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: '1 season'
	String get seasonCountOne => '1 season';

	/// en: '${count} seasons'
	String seasonCountMany({required Object count}) => '${count} seasons';

	/// en: 'Seerr settings'
	String get sectionTitle => 'Seerr settings';

	/// en: 'Seerr (Jellyseerr or its Seerr fork) lets you discover trending movies and TV shows and request new titles for your media server.'
	String get sectionDescription => 'Seerr (Jellyseerr or its Seerr fork) lets you discover trending movies and TV shows and request new titles for your media server.';

	/// en: 'Not set'
	String get connectionStatusNotSet => 'Not set';

	/// en: 'Not connected'
	String get connectionStatusNotConnected => 'Not connected';

	/// en: 'Connected to ${baseUrl}'
	String connectionStatusConnected({required Object baseUrl}) => 'Connected to ${baseUrl}';

	/// en: 'Seerr settings'
	String get screenTitle => 'Seerr settings';

	/// en: 'Connect via Jellyfin plugin'
	String get connectViaPlugin => 'Connect via Jellyfin plugin';

	/// en: 'Connects you to Seerr using this account's Seerr user mapping, set up once by the admin in the Jellyfin plugin's config page — no password needed, and your Seerr account stays fully independent.'
	String get connectViaPluginDescription => 'Connects you to Seerr using this account\'s Seerr user mapping, set up once by the admin in the Jellyfin plugin\'s config page — no password needed, and your Seerr account stays fully independent.';

	/// en: 'Not connected to a Jellyfin server'
	String get connectNoJellyfin => 'Not connected to a Jellyfin server';

	/// en: 'No Scrunchee Sync plugin found, or no Seerr base URL/API key is set there yet'
	String get connectNotConfigured => 'No Scrunchee Sync plugin found, or no Seerr base URL/API key is set there yet';

	/// en: 'This account isn't mapped to a Seerr user yet — add it in the Jellyfin plugin's admin config page'
	String get connectNoMapping => 'This account isn\'t mapped to a Seerr user yet — add it in the Jellyfin plugin\'s admin config page';

	/// en: 'Connected to Seerr'
	String get connectSuccess => 'Connected to Seerr';

	/// en: 'Couldn't connect: ${error}'
	String connectFailed({required Object error}) => 'Couldn\'t connect: ${error}';

	/// en: 'Connect manually'
	String get connectManually => 'Connect manually';

	/// en: 'No Jellyfin plugin installed? Enter Seerr's own admin API key (Seerr Settings → General → API Key) and your existing Seerr account's user id yourself — still no password needed.'
	String get connectManuallyDescription => 'No Jellyfin plugin installed? Enter Seerr\'s own admin API key (Seerr Settings → General → API Key) and your existing Seerr account\'s user id yourself — still no password needed.';

	/// en: 'Seerr base URL'
	String get manualBaseUrl => 'Seerr base URL';

	/// en: 'http://seerr.example.com:5055'
	String get manualBaseUrlHint => 'http://seerr.example.com:5055';

	/// en: 'Seerr API key'
	String get manualApiKey => 'Seerr API key';

	/// en: 'Seerr user ID'
	String get manualSeerrUserId => 'Seerr user ID';

	/// en: 'Find it on Seerr's own Users admin page'
	String get manualSeerrUserIdHint => 'Find it on Seerr\'s own Users admin page';

	/// en: 'Enter the base URL, API key, and Seerr user id first'
	String get manualFieldsRequired => 'Enter the base URL, API key, and Seerr user id first';

	/// en: 'Remove connection'
	String get remove => 'Remove connection';

	/// en: 'Seerr connection removed'
	String get removed => 'Seerr connection removed';

	/// en: 'Movies'
	String get discoverMovies => 'Movies';

	/// en: 'TV shows'
	String get discoverTv => 'TV shows';

	/// en: 'Friends'
	String get friends => 'Friends';

	/// en: 'Trending movies'
	String get homeTrendingMovies => 'Trending movies';

	/// en: 'Trending TV shows'
	String get homeTrendingTv => 'Trending TV shows';

	/// en: 'My requests'
	String get myRequests => 'My requests';

	/// en: 'No requests yet'
	String get noRequestsYet => 'No requests yet';

	/// en: 'Only active requests from everyone on the server are shown here. Anything that has been added to the library is removed from this list.'
	String get serverRequestsNote => 'Only active requests from everyone on the server are shown here. Anything that has been added to the library is removed from this list.';

	/// en: 'Refresh request'
	String get refreshRequest => 'Refresh request';

	/// en: 'This removes ${title} from the download manager and files the request again as ${name}, with the same settings. Use it when a request is stuck.'
	String refreshRequestMessage({required Object title, required Object name}) => 'This removes ${title} from the download manager and files the request again as ${name}, with the same settings. Use it when a request is stuck.';

	/// en: 'Request refreshed'
	String get refreshDone => 'Request refreshed';

	/// en: 'Couldn't refresh the request: ${reason}'
	String refreshFailed({required Object reason}) => 'Couldn\'t refresh the request: ${reason}';

	/// en: 'Only active requests are shown here. Anything that has been added to the library is removed from this list.'
	String get myRequestsNote => 'Only active requests are shown here. Anything that has been added to the library is removed from this list.';

	/// en: 'Cancel request'
	String get cancelRequest => 'Cancel request';

	/// en: 'Also removes it from the download manager if it hasn't downloaded yet.'
	String get cancelRequestHint => 'Also removes it from the download manager if it hasn\'t downloaded yet.';

	/// en: 'Notifications'
	String get notificationsTitle => 'Notifications';

	/// en: 'Nothing new'
	String get notificationsEmpty => 'Nothing new';

	/// en: 'Current'
	String get notificationsCurrent => 'Current';

	/// en: 'No read notifications yet'
	String get notificationsHistoryEmpty => 'No read notifications yet';

	/// en: 'History'
	String get notificationsHistory => 'History';

	/// en: 'Notifications you have read are kept here for 30 days.'
	String get notificationsHistoryHint => 'Notifications you have read are kept here for 30 days.';

	/// en: 'Mark all read'
	String get notificationsMarkAllRead => 'Mark all read';

	/// en: 'Approved. Waiting for the download.'
	String get notificationApproved => 'Approved. Waiting for the download.';

	/// en: 'Declined'
	String get notificationDeclined => 'Declined';

	/// en: 'Partly available. Some of it is in your library.'
	String get notificationPartiallyAvailable => 'Partly available. Some of it is in your library.';

	/// en: 'Available in your library'
	String get notificationAvailable => 'Available in your library';

	/// en: 'Downloading, ${percent}%'
	String notificationDownloading({required Object percent}) => 'Downloading, ${percent}%';

	/// en: 'Expected around ${time}'
	String notificationExpected({required Object time}) => 'Expected around ${time}';

	/// en: 'It is not in your library yet.'
	String get notificationNotInLibrary => 'It is not in your library yet.';

	/// en: 'Cancel and delete downloaded media'
	String get cancelAndDeleteMedia => 'Cancel and delete downloaded media';

	/// en: 'Deletes the downloaded files from the server too. This can't be undone.'
	String get cancelAndDeleteMediaHint => 'Deletes the downloaded files from the server too. This can\'t be undone.';

	/// en: 'Delete the downloaded media?'
	String get cancelDeleteConfirmTitle => 'Delete the downloaded media?';

	/// en: 'This cancels your request and permanently deletes the downloaded files from the server.'
	String get cancelDeleteConfirmMessage => 'This cancels your request and permanently deletes the downloaded files from the server.';

	/// en: 'Delete'
	String get cancelDeleteConfirmButton => 'Delete';

	/// en: 'Request cancelled.'
	String get cancelDone => 'Request cancelled.';

	/// en: 'Couldn't cancel the request: $reason'
	String cancelFailed({required Object reason}) => 'Couldn\'t cancel the request: ${reason}';

	/// en: 'Server requests'
	String get serverRequests => 'Server requests';

	/// en: 'No current requests from anyone on the server'
	String get noServerRequests => 'No current requests from anyone on the server';

	/// en: 'Overview'
	String get overview => 'Overview';

	/// en: 'Request'
	String get request => 'Request';

	/// en: 'Available to watch'
	String get availableToWatch => 'Available to watch';

	/// en: 'Watch now'
	String get watchNow => 'Watch now';

	/// en: 'Requested'
	String get requestSuccess => 'Requested';

	/// en: 'Couldn't request: ${error}'
	String requestFailed({required Object error}) => 'Couldn\'t request: ${error}';

	/// en: 'Seasons'
	String get requestSeasonsLabel => 'Seasons';

	/// en: 'All seasons'
	String get requestAllSeasonsLabel => 'All seasons';

	/// en: 'Request in 4K'
	String get request4kLabel => 'Request in 4K';

	/// en: 'Waits for approval'
	String get requestWaitsForApproval => 'Waits for approval';

	/// en: 'Sent for approval'
	String get requestSentForApproval => 'Sent for approval';

	/// en: 'Your account can't make requests. Ask whoever runs Seerr.'
	String get noRequestPermission => 'Your account can\'t make requests. Ask whoever runs Seerr.';

	/// en: 'Options'
	String get requestOptions => 'Options';

	/// en: 'Couldn't load Seerr's options; the request will use its defaults.'
	String get requestOptionsLoadFailed => 'Couldn\'t load Seerr\'s options; the request will use its defaults.';

	/// en: 'Default'
	String get requestOptionDefault => 'Default';

	/// en: 'Server'
	String get requestOptionServer => 'Server';

	/// en: 'Quality profile'
	String get requestOptionQuality => 'Quality profile';

	/// en: 'Folder'
	String get requestOptionFolder => 'Folder';

	/// en: 'Tags'
	String get requestOptionTags => 'Tags';

	/// en: 'Back'
	String get requestBack => 'Back';

	/// en: 'Select at least one season to request'
	String get requestSelectAtLeastOneSeason => 'Select at least one season to request';

	/// en: 'Pending'
	String get statusPending => 'Pending';

	/// en: 'Approved'
	String get statusApproved => 'Approved';

	/// en: 'Processing'
	String get statusProcessing => 'Processing';

	/// en: 'Partially available'
	String get statusPartiallyAvailable => 'Partially available';

	/// en: 'Available'
	String get statusAvailable => 'Available';

	/// en: 'Unknown'
	String get statusUnknown => 'Unknown';

	/// en: 'Declined'
	String get statusDeclined => 'Declined';

	/// en: '${status} · ${name}'
	String statusWithRequester({required Object status, required Object name}) => '${status} · ${name}';

	/// en: 'Waiting for approval'
	String get captionWaitingForApproval => 'Waiting for approval';

	/// en: 'Approved, not downloading yet'
	String get captionApproved => 'Approved, not downloading yet';

	/// en: 'Downloading'
	String get captionDownloading => 'Downloading';

	/// en: 'Downloading, ${percent}%'
	String captionDownloadingPercent({required Object percent}) => 'Downloading, ${percent}%';

	/// en: 'Partly in the library'
	String get captionPartlyInLibrary => 'Partly in the library';

	/// en: 'In the library'
	String get captionInLibrary => 'In the library';

	/// en: 'Requested by ${name}'
	String captionRequestedBy({required Object name}) => 'Requested by ${name}';

	/// en: 'Requested by ${name} on ${date}'
	String requestedByName({required Object name, required Object date}) => 'Requested by ${name} on ${date}';

	/// en: 'Requested on ${date}'
	String requestedOn({required Object date}) => 'Requested on ${date}';

	/// en: 'Added via Radarr'
	String get addedViaRadarr => 'Added via Radarr';

	/// en: 'Added via Sonarr'
	String get addedViaSonarr => 'Added via Sonarr';

	/// en: 'Discover & request'
	String get searchSectionTitle => 'Discover & request';

	/// en: 'Trending'
	String get trending => 'Trending';

	/// en: 'Popular movies'
	String get popularMovies => 'Popular movies';

	/// en: 'Popular TV'
	String get popularTv => 'Popular TV';

	/// en: 'Genres'
	String get genres => 'Genres';

	/// en: 'Studios'
	String get studios => 'Studios';

	/// en: 'Networks'
	String get networks => 'Networks';

	/// en: 'Streaming platforms'
	String get streamingPlatforms => 'Streaming platforms';
}

// Path: addServer
class TranslationsAddServerEn {
	TranslationsAddServerEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Add Jellyfin server'
	String get addJellyfinTitle => 'Add Jellyfin server';

	/// en: 'Server URLs'
	String get serverUrls => 'Server URLs';

	/// en: 'Multiple URLs allowed, separated by commas.'
	String get serverUrlsHelper => 'Multiple URLs allowed, separated by commas.';

	/// en: 'Find server'
	String get findServer => 'Find server';

	/// en: 'Looking for local Jellyfin servers...'
	String get searchingLocalServers => 'Looking for local Jellyfin servers...';

	/// en: 'Local Jellyfin servers'
	String get localServers => 'Local Jellyfin servers';

	/// en: 'Username'
	String get username => 'Username';

	/// en: 'Password'
	String get password => 'Password';

	/// en: 'Sign in'
	String get signIn => 'Sign in';

	/// en: 'Change'
	String get change => 'Change';

	/// en: 'Required'
	String get required => 'Required';

	/// en: 'Could not reach the server: ${error}'
	String couldNotReachServer({required Object error}) => 'Could not reach the server: ${error}';

	/// en: 'Sign-in failed: ${error}'
	String signInFailed({required Object error}) => 'Sign-in failed: ${error}';

	/// en: 'Quick Connect failed: ${error}'
	String quickConnectFailed({required Object error}) => 'Quick Connect failed: ${error}';

	/// en: 'Sign in with Plex'
	String get addPlexTitle => 'Sign in with Plex';

	/// en: 'PIN expired before sign-in. Please try again.'
	String get pinExpired => 'PIN expired before sign-in. Please try again.';

	/// en: 'Already signed in to Plex. Sign out to switch accounts.'
	String get duplicatePlexAccount => 'Already signed in to Plex. Sign out to switch accounts.';

	/// en: 'Failed to register account: ${error}'
	String failedToRegisterAccount({required Object error}) => 'Failed to register account: ${error}';

	/// en: 'Enter your Jellyfin server URL'
	String get enterJellyfinUrlError => 'Enter your Jellyfin server URL';

	/// en: 'Add connection'
	String get addConnectionTitle => 'Add connection';

	/// en: 'Add to ${name}'
	String addConnectionTitleScoped({required Object name}) => 'Add to ${name}';

	/// en: 'Sign in with Plex'
	String get signInWithPlexCard => 'Sign in with Plex';

	/// en: 'Authorise this device. Shared servers are added.'
	String get signInWithPlexCardSubtitle => 'Authorise this device. Shared servers are added.';

	/// en: 'Authorise a Plex account. Home users become profiles.'
	String get signInWithPlexCardSubtitleScoped => 'Authorise a Plex account. Home users become profiles.';

	/// en: 'Connect to Jellyfin'
	String get connectToJellyfinCard => 'Connect to Jellyfin';

	/// en: 'Enter your server URL, username, and password.'
	String get connectToJellyfinCardSubtitle => 'Enter your server URL, username, and password.';

	/// en: 'Sign in to a Jellyfin server. Binds to ${name}.'
	String connectToJellyfinCardSubtitleScoped({required Object name}) => 'Sign in to a Jellyfin server. Binds to ${name}.';

	/// en: 'Borrow from another profile'
	String get borrowFromAnotherProfile => 'Borrow from another profile';

	/// en: 'Reuse another profile's connection. PIN-protected profiles require a PIN.'
	String get borrowFromAnotherProfileSubtitle => 'Reuse another profile\'s connection. PIN-protected profiles require a PIN.';

	/// en: 'Select a user'
	String get selectUser => 'Select a user';

	/// en: 'Other'
	String get otherUser => 'Other';
}

// Path: social
class TranslationsSocialEn {
	TranslationsSocialEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Social'
	String get title => 'Social';

	/// en: 'People you follow'
	String get following => 'People you follow';

	/// en: 'Social profile'
	String get socialProfile => 'Social profile';

	/// en: 'Couldn't open your Social profile. Scrob didn't answer.'
	String get socialProfileFailed => 'Couldn\'t open your Social profile. Scrob didn\'t answer.';

	/// en: 'Your profile'
	String get yourProfile => 'Your profile';

	/// en: 'Friends watched: Movies'
	String get watchedMovies => 'Friends watched: Movies';

	/// en: 'Friends watched: TV'
	String get watchedShows => 'Friends watched: TV';

	/// en: 'Friends' comments'
	String get comments => 'Friends\' comments';

	/// en: 'Nothing from your friends in this time yet.'
	String get empty => 'Nothing from your friends in this time yet.';

	/// en: 'Connect Scrob in Settings to see what your friends are watching.'
	String get notConnected => 'Connect Scrob in Settings to see what your friends are watching.';

	/// en: 'just now'
	String get agoNow => 'just now';

	/// en: '${count}m ago'
	String agoMinutes({required Object count}) => '${count}m ago';

	/// en: '${count}h ago'
	String agoHours({required Object count}) => '${count}h ago';

	/// en: '${count}d ago'
	String agoDays({required Object count}) => '${count}d ago';

	/// en: '${first} +${count}'
	String andOthers({required Object first, required Object count}) => '${first} +${count}';

	/// en: 'On ${title}'
	String onTitle({required Object title}) => 'On ${title}';

	/// en: 'Open title'
	String get openTitle => 'Open title';

	/// en: 'Comment'
	String get comment => 'Comment';

	/// en: 'TMDB user'
	String get tmdbUser => 'TMDB user';
}

// Path: scrobProfile
class TranslationsScrobProfileEn {
	TranslationsScrobProfileEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Connect Scrob in Settings to see friends and activity.'
	String get notConnected => 'Connect Scrob in Settings to see friends and activity.';

	/// en: 'This profile is private.'
	String get private => 'This profile is private.';

	/// en: 'Profile not found.'
	String get notFound => 'Profile not found.';

	/// en: 'Watched'
	String get statsWatched => 'Watched';

	/// en: 'Movies'
	String get statsMovies => 'Movies';

	/// en: 'TV'
	String get statsShows => 'TV';

	/// en: 'Rated'
	String get statsRated => 'Rated';

	/// en: 'Watch time'
	String get watchTimeTitle => 'Watch time';

	/// en: '${hours}h ${minutes}m'
	String watchTimeHoursMinutes({required Object hours, required Object minutes}) => '${hours}h ${minutes}m';

	/// en: 'Movies'
	String get watchTimeMovies => 'Movies';

	/// en: 'TV'
	String get watchTimeShows => 'TV';

	/// en: 'Top movie genres'
	String get genreBreakdownMovies => 'Top movie genres';

	/// en: 'Top TV genres'
	String get genreBreakdownShows => 'Top TV genres';

	/// en: 'Recently watched movies'
	String get recentlyWatchedMovies => 'Recently watched movies';

	/// en: 'Recently watched TV'
	String get recentlyWatchedShows => 'Recently watched TV';

	/// en: 'Top rated movies'
	String get topRatedMovies => 'Top rated movies';

	/// en: 'Top rated TV'
	String get topRatedShows => 'Top rated TV';

	/// en: 'Recent comments'
	String get recentComments => 'Recent comments';

	/// en: '${count} Followers'
	String followerCount({required Object count}) => '${count} Followers';

	/// en: '${count} Following'
	String followingCount({required Object count}) => '${count} Following';

	/// en: 'Activity'
	String get tabActivity => 'Activity';

	/// en: 'Insights'
	String get tabInsights => 'Insights';

	/// en: 'Watched over time'
	String get insightActivityTitle => 'Watched over time';

	/// en: 'Average per weekday'
	String get insightWeekdayTitle => 'Average per weekday';

	/// en: 'Ratings given'
	String get insightRatingsTitle => 'Ratings given';

	/// en: 'TV'
	String get insightShows => 'TV';

	/// en: 'Average movie rating: ${rating}'
	String insightAvgMovie({required Object rating}) => 'Average movie rating: ${rating}';

	/// en: 'Average TV rating: ${rating}'
	String insightAvgShow({required Object rating}) => 'Average TV rating: ${rating}';

	/// en: 'Not enough activity yet.'
	String get insightsEmpty => 'Not enough activity yet.';

	/// en: 'Your profile'
	String get yourProfile => 'Your profile';

	/// en: 'Not following anyone on Scrob yet.'
	String get friendsEmpty => 'Not following anyone on Scrob yet.';

	/// en: 'Nothing here yet.'
	String get noData => 'Nothing here yet.';
}

// Path: watchState
class TranslationsWatchStateEn {
	TranslationsWatchStateEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Nothing to mark: no library copy, and no tracker has watch state on for this'
	String get nothingToMark => 'Nothing to mark: no library copy, and no tracker has watch state on for this';

	/// en: 'Couldn't update ${services}'
	String failed({required Object services}) => 'Couldn\'t update ${services}';

	/// en: '${message} · ${services} failed'
	String partlyFailed({required Object message, required Object services}) => '${message} · ${services} failed';
}

// Path: comments
class TranslationsCommentsEn {
	TranslationsCommentsEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations
	late final TranslationsCommentsComposerEn composer = TranslationsCommentsComposerEn.internal(_root);
}

// Path: seasons
class TranslationsSeasonsEn {
	TranslationsSeasonsEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'New Year'
	String get newYear => 'New Year';

	/// en: 'Valentine's Day'
	String get valentines => 'Valentine\'s Day';

	/// en: 'Easter'
	String get easter => 'Easter';

	/// en: 'Summer holidays'
	String get summer => 'Summer holidays';

	/// en: 'Halloween'
	String get halloween => 'Halloween';

	/// en: 'Bonfire Night'
	String get bonfire => 'Bonfire Night';

	/// en: 'Christmas'
	String get christmas => 'Christmas';

	/// en: '${season} in your library'
	String inLibrary({required Object season}) => '${season} in your library';

	/// en: '${season} to request'
	String toRequest({required Object season}) => '${season} to request';

	/// en: '${season} movies'
	String movies({required Object season}) => '${season} movies';

	/// en: '${season} shows'
	String shows({required Object season}) => '${season} shows';
}

// Path: settings.hideWatchedScope
class TranslationsSettingsHideWatchedScopeEn {
	TranslationsSettingsHideWatchedScopeEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Off'
	String get off => 'Off';

	/// en: 'Library only'
	String get library => 'Library only';

	/// en: 'Discovery only'
	String get discovery => 'Discovery only';

	/// en: 'Library and Discovery'
	String get both => 'Library and Discovery';

	/// en: 'Library: Home rows and Browse. Discovery: Discovery, Search and cast pages.'
	String get description => 'Library: Home rows and Browse. Discovery: Discovery, Search and cast pages.';
}

// Path: hotkeys.actions
class TranslationsHotkeysActionsEn {
	TranslationsHotkeysActionsEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Play/pause'
	String get playPause => 'Play/pause';

	/// en: 'Volume up'
	String get volumeUp => 'Volume up';

	/// en: 'Volume down'
	String get volumeDown => 'Volume down';

	/// en: 'Seek forward (${seconds}s)'
	String seekForward({required Object seconds}) => 'Seek forward (${seconds}s)';

	/// en: 'Seek backward (${seconds}s)'
	String seekBackward({required Object seconds}) => 'Seek backward (${seconds}s)';

	/// en: 'Toggle fullscreen'
	String get fullscreenToggle => 'Toggle fullscreen';

	/// en: 'Toggle mute'
	String get muteToggle => 'Toggle mute';

	/// en: 'Toggle subtitles'
	String get subtitleToggle => 'Toggle subtitles';

	/// en: 'Next audio track'
	String get audioTrackNext => 'Next audio track';

	/// en: 'Next subtitle track'
	String get subtitleTrackNext => 'Next subtitle track';

	/// en: 'Next chapter'
	String get chapterNext => 'Next chapter';

	/// en: 'Previous chapter'
	String get chapterPrevious => 'Previous chapter';

	/// en: 'Next episode'
	String get episodeNext => 'Next episode';

	/// en: 'Previous episode'
	String get episodePrevious => 'Previous episode';

	/// en: 'Increase speed'
	String get speedIncrease => 'Increase speed';

	/// en: 'Decrease speed'
	String get speedDecrease => 'Decrease speed';

	/// en: 'Reset speed'
	String get speedReset => 'Reset speed';

	/// en: 'Zoom in'
	String get zoomIn => 'Zoom in';

	/// en: 'Zoom out'
	String get zoomOut => 'Zoom out';

	/// en: 'Reset zoom'
	String get zoomReset => 'Reset zoom';

	/// en: 'Seek to next subtitle'
	String get subSeekNext => 'Seek to next subtitle';

	/// en: 'Seek to previous subtitle'
	String get subSeekPrev => 'Seek to previous subtitle';

	/// en: 'Toggle shaders'
	String get shaderToggle => 'Toggle shaders';

	/// en: 'Skip intro/credits'
	String get skipMarker => 'Skip intro/credits';

	/// en: 'Take screenshot'
	String get screenshot => 'Take screenshot';
}

// Path: discoverGrid.sort
class TranslationsDiscoverGridSortEn {
	TranslationsDiscoverGridSortEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Popularity'
	String get popularity => 'Popularity';

	/// en: 'Rating'
	String get rating => 'Rating';

	/// en: 'Release date'
	String get releaseDate => 'Release date';
}

// Path: discoverGrid.filter
class TranslationsDiscoverGridFilterEn {
	TranslationsDiscoverGridFilterEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Decade'
	String get decade => 'Decade';

	/// en: '${decade}s'
	String decadeValue({required Object decade}) => '${decade}s';

	/// en: 'Before 1980'
	String get older => 'Before 1980';

	/// en: 'Age rating'
	String get ageRating => 'Age rating';

	/// en: 'Up to ${rating}'
	String ratingUpTo({required Object rating}) => 'Up to ${rating}';

	/// en: 'Runtime'
	String get runtime => 'Runtime';

	/// en: 'Under 90 min'
	String get movieShort => 'Under 90 min';

	/// en: '90 min to 2 hours'
	String get movieMedium => '90 min to 2 hours';

	/// en: 'Over 2 hours'
	String get movieLong => 'Over 2 hours';

	/// en: 'Episodes under 30 min'
	String get tvShort => 'Episodes under 30 min';

	/// en: 'Episodes 30 to 60 min'
	String get tvMedium => 'Episodes 30 to 60 min';

	/// en: 'Episodes over an hour'
	String get tvLong => 'Episodes over an hour';

	/// en: 'Minimum rating'
	String get score => 'Minimum rating';

	/// en: 'Rated ${score} or higher'
	String scoreValue({required Object score}) => 'Rated ${score} or higher';

	/// en: 'Genre'
	String get genre => 'Genre';

	/// en: 'Watched'
	String get watched => 'Watched';

	/// en: 'Not watched'
	String get notWatched => 'Not watched';

	/// en: 'Watched'
	String get watchedOnly => 'Watched';
}

// Path: fixVersion.reason
class TranslationsFixVersionReasonEn {
	TranslationsFixVersionReasonEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Won't play'
	String get wontPlay => 'Won\'t play';

	/// en: 'Bad video quality'
	String get badQuality => 'Bad video quality';

	/// en: 'Wrong language'
	String get wrongLanguage => 'Wrong language';

	/// en: 'Bad audio or subtitles'
	String get badAudioOrSubs => 'Bad audio or subtitles';
}

// Path: videoControls.pipErrors
class TranslationsVideoControlsPipErrorsEn {
	TranslationsVideoControlsPipErrorsEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Requires Android 8.0 or newer'
	String get androidVersion => 'Requires Android 8.0 or newer';

	/// en: 'Requires iOS 15.0 or newer'
	String get iosVersion => 'Requires iOS 15.0 or newer';

	/// en: 'Picture-in-picture is disabled. Enable it in system settings.'
	String get permissionDisabled => 'Picture-in-picture is disabled. Enable it in system settings.';

	/// en: 'Device doesn't support picture-in-picture mode'
	String get notSupported => 'Device doesn\'t support picture-in-picture mode';

	/// en: 'Failed to switch video output for picture-in-picture'
	String get voSwitchFailed => 'Failed to switch video output for picture-in-picture';

	/// en: 'Picture-in-picture failed to start'
	String get failed => 'Picture-in-picture failed to start';

	/// en: 'An error occurred: ${error}'
	String unknown({required Object error}) => 'An error occurred: ${error}';
}

// Path: libraries.tabs
class TranslationsLibrariesTabsEn {
	TranslationsLibrariesTabsEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Recommended'
	String get recommended => 'Recommended';

	/// en: 'Browse'
	String get browse => 'Browse';

	/// en: 'Genres'
	String get genres => 'Genres';

	/// en: 'Collections'
	String get collections => 'Collections';

	/// en: 'Playlists'
	String get playlists => 'Playlists';

	/// en: 'Watched'
	String get watched => 'Watched';
}

// Path: libraries.groupings
class TranslationsLibrariesGroupingsEn {
	TranslationsLibrariesGroupingsEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Grouping'
	String get title => 'Grouping';

	/// en: 'All'
	String get all => 'All';

	/// en: 'Movies'
	String get movies => 'Movies';

	/// en: 'TV shows'
	String get shows => 'TV shows';

	/// en: 'Seasons'
	String get seasons => 'Seasons';

	/// en: 'Episodes'
	String get episodes => 'Episodes';

	/// en: 'Folders'
	String get folders => 'Folders';
}

// Path: libraries.filterCategories
class TranslationsLibrariesFilterCategoriesEn {
	TranslationsLibrariesFilterCategoriesEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Genre'
	String get genre => 'Genre';

	/// en: 'Year'
	String get year => 'Year';

	/// en: 'Content rating'
	String get contentRating => 'Content rating';

	/// en: 'Tag'
	String get tag => 'Tag';

	/// en: 'Unwatched'
	String get unwatched => 'Unwatched';

	/// en: 'Favourites'
	String get favorites => 'Favourites';
}

// Path: libraries.sortLabels
class TranslationsLibrariesSortLabelsEn {
	TranslationsLibrariesSortLabelsEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Title'
	String get title => 'Title';

	/// en: 'Date added'
	String get dateAdded => 'Date added';

	/// en: 'Release date'
	String get releaseDate => 'Release date';

	/// en: 'Rating'
	String get rating => 'Rating';

	/// en: 'Community rating'
	String get communityRating => 'Community rating';

	/// en: 'Critic rating'
	String get criticRating => 'Critic rating';

	/// en: 'User rating'
	String get userRating => 'User rating';

	/// en: 'Last played'
	String get lastPlayed => 'Last played';

	/// en: 'Date played'
	String get datePlayed => 'Date played';

	/// en: 'Play count'
	String get playCount => 'Play count';

	/// en: 'Production year'
	String get productionYear => 'Production year';

	/// en: 'Runtime'
	String get runtime => 'Runtime';

	/// en: 'Official rating'
	String get officialRating => 'Official rating';

	/// en: 'Premiere date'
	String get premiereDate => 'Premiere date';

	/// en: 'Start date'
	String get startDate => 'Start date';

	/// en: 'Air time'
	String get airTime => 'Air time';

	/// en: 'Studio'
	String get studio => 'Studio';

	/// en: 'Random'
	String get random => 'Random';

	/// en: 'Date shared'
	String get dateShared => 'Date shared';

	/// en: 'Latest episode air date'
	String get latestEpisodeAirDate => 'Latest episode air date';

	/// en: 'Last episode date added'
	String get lastEpisodeDateAdded => 'Last episode date added';
}

// Path: companionRemote.send
class TranslationsCompanionRemoteSendEn {
	TranslationsCompanionRemoteSendEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Send to a device'
	String get title => 'Send to a device';

	/// en: 'Send to…'
	String get sendTo => 'Send to…';

	/// en: 'Works with devices you've paired by code, or signed in to your account on a server with Scrunchee Sync.'
	String get notice => 'Works with devices you\'ve paired by code, or signed in to your account on a server with Scrunchee Sync.';

	/// en: 'Sending: ${title}'
	String sending({required Object title}) => 'Sending: ${title}';

	/// en: 'Playing on ${name}'
	String playingOn({required Object name}) => 'Playing on ${name}';

	/// en: 'Playing ${title}'
	String playingFromRemote({required Object title}) => 'Playing ${title}';

	/// en: 'This device isn't connected to that title's server'
	String get serverUnavailable => 'This device isn\'t connected to that title\'s server';

	/// en: 'This device can't find that title'
	String get itemNotFound => 'This device can\'t find that title';

	/// en: 'That can't be played here'
	String get notPlayable => 'That can\'t be played here';
}

// Path: companionRemote.session
class TranslationsCompanionRemoteSessionEn {
	TranslationsCompanionRemoteSessionEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Starting remote server...'
	String get startingServer => 'Starting remote server...';

	/// en: 'Failed to start remote server:'
	String get failedToCreate => 'Failed to start remote server:';

	/// en: 'Host address'
	String get hostAddress => 'Host address';

	/// en: 'Connected'
	String get connected => 'Connected';

	/// en: 'Receiving'
	String get serverRunning => 'Receiving';

	/// en: 'Not receiving'
	String get serverStopped => 'Not receiving';

	/// en: 'Your phone can send titles to this device and control it. Only paired devices, or your account on a server with Scrunchee Sync, can.'
	String get serverRunningDescription => 'Your phone can send titles to this device and control it. Only paired devices, or your account on a server with Scrunchee Sync, can.';

	/// en: 'Start it so your phone can send titles here and control this device'
	String get serverStoppedDescription => 'Start it so your phone can send titles here and control this device';

	/// en: 'Send titles here from your phone, or use it as a remote'
	String get usePhoneToControl => 'Send titles here from your phone, or use it as a remote';

	/// en: 'Let my phone control this'
	String get startServer => 'Let my phone control this';

	/// en: 'Stop receiving'
	String get stopServer => 'Stop receiving';

	/// en: 'Minimise'
	String get minimize => 'Minimise';
}

// Path: companionRemote.pairing
class TranslationsCompanionRemotePairingEn {
	TranslationsCompanionRemotePairingEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Your TV or desktop appears here when Scrunchee is open on it, on the same WiFi, and it's paired with this device, or signed in to the same account on a server with Scrunchee Sync.'
	String get discoveryDescription => 'Your TV or desktop appears here when Scrunchee is open on it, on the same WiFi, and it\'s paired with this device, or signed in to the same account on a server with Scrunchee Sync.';

	/// en: '192.0.2.100:48632'
	String get hostAddressHint => '192.0.2.100:48632';

	/// en: 'Connecting...'
	String get connecting => 'Connecting...';

	/// en: 'Looking for devices...'
	String get searchingForDevices => 'Looking for devices...';

	/// en: 'No devices found on your network'
	String get noDevicesFound => 'No devices found on your network';

	/// en: 'Open Scrunchee on your TV or desktop on the same WiFi. To use one for the first time, pair it: on the TV or desktop choose Pair a device under Send to and Remote, then pick it below.'
	String get noDevicesHint => 'Open Scrunchee on your TV or desktop on the same WiFi. To use one for the first time, pair it: on the TV or desktop choose Pair a device under Send to and Remote, then pick it below.';

	/// en: 'Available devices'
	String get availableDevices => 'Available devices';

	/// en: 'Manual connection'
	String get manualConnection => 'Manual connection';

	/// en: 'Nothing to connect with yet. Pair a device, or sign in on a server with Scrunchee Sync.'
	String get cryptoInitFailed => 'Nothing to connect with yet. Pair a device, or sign in on a server with Scrunchee Sync.';

	/// en: 'Please enter host address'
	String get validationHostRequired => 'Please enter host address';

	/// en: 'Format must be IP:port (e.g., 192.0.2.100:48632)'
	String get validationHostFormat => 'Format must be IP:port (e.g., 192.0.2.100:48632)';

	/// en: 'Connection timed out. Use the same network on both devices.'
	String get connectionTimedOut => 'Connection timed out. Use the same network on both devices.';

	/// en: 'Device not found. Make sure Scrunchee is running on the host.'
	String get sessionNotFound => 'Device not found. Make sure Scrunchee is running on the host.';

	/// en: 'Authentication failed. Pair the two devices again.'
	String get authFailed => 'Authentication failed. Pair the two devices again.';

	/// en: 'Failed to connect: ${error}'
	String failedToConnect({required Object error}) => 'Failed to connect: ${error}';
}

// Path: companionRemote.remote
class TranslationsCompanionRemoteRemoteEn {
	TranslationsCompanionRemoteRemoteEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Do you want to disconnect from the remote session?'
	String get disconnectConfirm => 'Do you want to disconnect from the remote session?';

	/// en: 'Reconnecting...'
	String get reconnecting => 'Reconnecting...';

	/// en: 'Attempt ${current} of 5'
	String attemptOf({required Object current}) => 'Attempt ${current} of 5';

	/// en: 'Retry now'
	String get retryNow => 'Retry now';

	/// en: 'Remote'
	String get tabRemote => 'Remote';

	/// en: 'Play'
	String get tabPlay => 'Play';

	/// en: 'More'
	String get tabMore => 'More';

	/// en: 'Menu'
	String get menu => 'Menu';

	/// en: 'Tab navigation'
	String get tabNavigation => 'Tab navigation';

	/// en: 'Discover'
	String get tabDiscover => 'Discover';

	/// en: 'Libraries'
	String get tabLibraries => 'Libraries';

	/// en: 'Search'
	String get tabSearch => 'Search';

	/// en: 'Downloads'
	String get tabDownloads => 'Downloads';

	/// en: 'Settings'
	String get tabSettings => 'Settings';

	/// en: 'Previous'
	String get previous => 'Previous';

	/// en: 'Play/pause'
	String get playPause => 'Play/pause';

	/// en: 'Next'
	String get next => 'Next';

	/// en: 'Seek back'
	String get seekBack => 'Seek back';

	/// en: 'Stop'
	String get stop => 'Stop';

	/// en: 'Stop playback?'
	String get stopConfirmTitle => 'Stop playback?';

	/// en: 'This closes the player on ${name}. Your place is kept.'
	String stopConfirmMessage({required Object name}) => 'This closes the player on ${name}. Your place is kept.';

	/// en: 'This closes the player on the other device. Your place is kept.'
	String get stopConfirmMessageNoName => 'This closes the player on the other device. Your place is kept.';

	/// en: 'Seek fwd'
	String get seekForward => 'Seek fwd';

	/// en: 'Volume'
	String get volume => 'Volume';

	/// en: 'Down'
	String get volumeDown => 'Down';

	/// en: 'Up'
	String get volumeUp => 'Up';

	/// en: 'Fullscreen'
	String get fullscreen => 'Fullscreen';

	/// en: 'Subtitles'
	String get subtitles => 'Subtitles';

	/// en: 'Audio'
	String get audio => 'Audio';

	/// en: 'Search on desktop...'
	String get searchHint => 'Search on desktop...';
}

// Path: companionRemote.errors
class TranslationsCompanionRemoteErrorsEn {
	TranslationsCompanionRemoteErrorsEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'No network interface found'
	String get noNetworkInterface => 'No network interface found';

	/// en: 'Authentication failed'
	String get authenticationFailed => 'Authentication failed';

	/// en: 'Timed out joining session'
	String get joinTimedOut => 'Timed out joining session';

	/// en: 'Failed to connect to any address'
	String get failedToConnectAnyAddress => 'Failed to connect to any address';

	/// en: 'Connection lost after ${attempts} attempts'
	String connectionLostAfterAttempts({required Object attempts}) => 'Connection lost after ${attempts} attempts';

	/// en: 'Connection lost'
	String get connectionLost => 'Connection lost';
}

// Path: companionRemote.pairCode
class TranslationsCompanionRemotePairCodeEn {
	TranslationsCompanionRemotePairCodeEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Pair a device'
	String get title => 'Pair a device';

	/// en: 'Show a code to type on your phone. Only needed when your server doesn't have Scrunchee Sync.'
	String get description => 'Show a code to type on your phone. Only needed when your server doesn\'t have Scrunchee Sync.';

	/// en: 'On your phone, open Send to and Remote, pick ${name} under Ready to pair, and type this code.'
	String instructions({required Object name}) => 'On your phone, open Send to and Remote, pick ${name} under Ready to pair, and type this code.';

	/// en: 'Address: ${address}'
	String address({required Object address}) => 'Address: ${address}';

	/// en: 'The code changes in ${seconds} s'
	String expiresIn({required Object seconds}) => 'The code changes in ${seconds} s';

	/// en: 'Paired with ${name}'
	String paired({required Object name}) => 'Paired with ${name}';

	/// en: 'Pairing has stopped. Start again for a new code.'
	String get closed => 'Pairing has stopped. Start again for a new code.';

	/// en: 'Couldn't start pairing. Check this device is on WiFi.'
	String get startFailed => 'Couldn\'t start pairing. Check this device is on WiFi.';

	/// en: 'Paired devices'
	String get pairedDevices => 'Paired devices';

	/// en: 'Devices paired by code. Remove one to stop it connecting.'
	String get pairedDevicesDescription => 'Devices paired by code. Remove one to stop it connecting.';

	/// en: 'No devices paired by code.'
	String get noPairedDevices => 'No devices paired by code.';

	/// en: 'Remove'
	String get remove => 'Remove';

	/// en: 'Remove ${name}? It will need a new code to connect again.'
	String removeConfirm({required Object name}) => 'Remove ${name}? It will need a new code to connect again.';

	/// en: 'Ready to pair'
	String get readyToPair => 'Ready to pair';

	/// en: 'Devices showing a pairing code. Pick one and type the code it shows.'
	String get readyToPairHint => 'Devices showing a pairing code. Pick one and type the code it shows.';

	/// en: 'Type the code shown on ${name}'
	String enterCode({required Object name}) => 'Type the code shown on ${name}';

	/// en: 'Pairing code'
	String get codeLabel => 'Pairing code';

	/// en: 'Pairing code (first time only)'
	String get codeOptional => 'Pairing code (first time only)';

	/// en: 'Pair'
	String get pair => 'Pair';

	/// en: 'Pairing...'
	String get pairing => 'Pairing...';

	/// en: 'That code didn't match. The device now shows a new one; try that.'
	String get wrongCode => 'That code didn\'t match. The device now shows a new one; try that.';

	/// en: 'That device isn't showing a code any more. Start pairing on it again.'
	String get notShowing => 'That device isn\'t showing a code any more. Start pairing on it again.';

	/// en: 'No answer. Make sure both devices are on the same WiFi.'
	String get timedOut => 'No answer. Make sure both devices are on the same WiFi.';

	/// en: 'Couldn't reach that device.'
	String get unreachable => 'Couldn\'t reach that device.';

	/// en: 'Pairing failed.'
	String get failed => 'Pairing failed.';

	/// en: 'Paired. Connecting to ${name}...'
	String pairedConnecting({required Object name}) => 'Paired. Connecting to ${name}...';

	/// en: 'Another device is pairing with it right now. Try again in a moment.'
	String get busy => 'Another device is pairing with it right now. Try again in a moment.';

	/// en: 'Enter all 6 digits.'
	String get codeIncomplete => 'Enter all 6 digits.';
}

// Path: trackers.services
class TranslationsTrackersServicesEn {
	TranslationsTrackersServicesEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Simkl'
	String get simkl => 'Simkl';

	/// en: 'Scrob'
	String get scrob => 'Scrob';
}

// Path: trackers.deviceCode
class TranslationsTrackersDeviceCodeEn {
	TranslationsTrackersDeviceCodeEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Activate Scrunchee on ${service}'
	String title({required Object service}) => 'Activate Scrunchee on ${service}';

	/// en: 'Visit ${url} and enter this code:'
	String body({required Object url}) => 'Visit ${url} and enter this code:';

	/// en: 'Open ${service} to activate'
	String openToActivate({required Object service}) => 'Open ${service} to activate';

	/// en: 'Waiting for authorisation…'
	String get waitingForAuthorization => 'Waiting for authorisation…';

	/// en: 'Code copied'
	String get codeCopied => 'Code copied';
}

// Path: trackers.oauthProxy
class TranslationsTrackersOauthProxyEn {
	TranslationsTrackersOauthProxyEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Sign in to ${service}'
	String title({required Object service}) => 'Sign in to ${service}';

	/// en: 'Scan this QR code or open the URL on any device.'
	String get body => 'Scan this QR code or open the URL on any device.';

	/// en: 'Open ${service} to sign in'
	String openToSignIn({required Object service}) => 'Open ${service} to sign in';

	/// en: 'URL copied'
	String get urlCopied => 'URL copied';
}

// Path: trackers.libraryFilter
class TranslationsTrackersLibraryFilterEn {
	TranslationsTrackersLibraryFilterEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Library filter'
	String get title => 'Library filter';

	/// en: 'Syncing all libraries'
	String get subtitleAllSyncing => 'Syncing all libraries';

	/// en: 'Nothing syncing'
	String get subtitleNoneSyncing => 'Nothing syncing';

	/// en: '${count} blocked'
	String subtitleBlocked({required Object count}) => '${count} blocked';

	/// en: '${count} allowed'
	String subtitleAllowed({required Object count}) => '${count} allowed';

	/// en: 'Filter mode'
	String get mode => 'Filter mode';

	/// en: 'Blacklist'
	String get modeBlacklist => 'Blacklist';

	/// en: 'Whitelist'
	String get modeWhitelist => 'Whitelist';

	/// en: 'Sync every library except the ones checked below.'
	String get modeHintBlacklist => 'Sync every library except the ones checked below.';

	/// en: 'Sync only the libraries checked below.'
	String get modeHintWhitelist => 'Sync only the libraries checked below.';

	/// en: 'Libraries'
	String get libraries => 'Libraries';

	/// en: 'No libraries available'
	String get noLibraries => 'No libraries available';
}

// Path: trackers.capability
class TranslationsTrackersCapabilityEn {
	TranslationsTrackersCapabilityEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Scrobble playback'
	String get scrobble => 'Scrobble playback';

	/// en: 'Send what you play in Scrunchee to ${service} as it plays.'
	String scrobbleDescription({required Object service}) => 'Send what you play in Scrunchee to ${service} as it plays.';

	/// en: 'Watch state'
	String get watchState => 'Watch state';

	/// en: 'Send Mark as watched / unwatched to ${service}.'
	String watchStateDescription({required Object service}) => 'Send Mark as watched / unwatched to ${service}.';

	/// en: 'Ratings'
	String get rate => 'Ratings';

	/// en: 'Rate on ${service} from the rating sheet.'
	String rateDescription({required Object service}) => 'Rate on ${service} from the rating sheet.';

	/// en: 'Read comments'
	String get readComments => 'Read comments';

	/// en: 'Show ${service} comments on detail pages.'
	String readCommentsDescription({required Object service}) => 'Show ${service} comments on detail pages.';

	/// en: 'Post comments'
	String get writeComments => 'Post comments';

	/// en: 'Send new comments to ${service} too.'
	String writeCommentsDescription({required Object service}) => 'Send new comments to ${service} too.';
}

// Path: trackers.watchScope
class TranslationsTrackersWatchScopeEn {
	TranslationsTrackersWatchScopeEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Off'
	String get off => 'Off';

	/// en: 'Library items'
	String get library => 'Library items';

	/// en: 'Discovery titles'
	String get discovery => 'Discovery titles';

	/// en: 'Library and Discovery'
	String get both => 'Library and Discovery';
}

// Path: comments.composer
class TranslationsCommentsComposerEn {
	TranslationsCommentsComposerEn.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Add comment'
	String get add => 'Add comment';

	/// en: 'Edit comment'
	String get edit => 'Edit comment';

	/// en: 'Posts to ${services}'
	String postingTo({required Object services}) => 'Posts to ${services}';

	/// en: 'No tracker has Post comments turned on'
	String get noDestinations => 'No tracker has Post comments turned on';

	/// en: 'Your rating (optional, sent to every tracker with Ratings on)'
	String get ratePrompt => 'Your rating (optional, sent to every tracker with Ratings on)';

	/// en: 'Couldn't post: ${services}'
	String postFailed({required Object services}) => 'Couldn\'t post: ${services}';

	/// en: 'Posted. Failed on ${services}'
	String partlyPosted({required Object services}) => 'Posted. Failed on ${services}';

	/// en: 'Couldn't save: ${error}'
	String saveFailed({required Object error}) => 'Couldn\'t save: ${error}';
}

/// The flat map containing all translations for locale <en>.
/// Only for edge cases! For simple maps, use the map function of this library.
///
/// The Dart AOT compiler has issues with very large switch statements,
/// so the map is split into smaller functions (512 entries each).
extension on Translations {
	dynamic _flatMapFunction(String path) {
		return switch (path) {
			'app.title' => 'Scrunchee',
			'discoveryHero.releasedOn' => ({required Object date}) => 'Released ${date}',
			'discoveryHero.releasingOn' => ({required Object date}) => 'Releasing ${date}',
			'discoveryHero.released' => 'Released',
			'discoveryHero.comingSoon' => 'Coming soon',
			'discoveryHero.recommended' => 'Recommended',
			'mediaSourceBadges.replaceAction' => 'Replace this version',
			'mediaSourceBadges.replaceConfirmTitle' => 'Replace this version?',
			'mediaSourceBadges.replaceConfirmMessage' => 'This removes this version of the title first, then requests it again. If the new version can\'t be found you\'ll be left with neither.',
			'mediaSourceBadges.replaceConfirmButton' => 'Remove and request',
			'mediaSourceBadges.replaceDone' => 'Version removed and a new one requested.',
			'mediaSourceBadges.replaceFailed' => ({required Object reason}) => 'Couldn\'t replace the version: ${reason}',
			'auth.signIn' => 'Sign in',
			'auth.signInWithPlex' => 'Sign in with Plex',
			'auth.showQRCode' => 'Show QR code',
			'auth.authenticate' => 'Authenticate',
			'auth.authenticationTimeout' => 'Authentication timed out. Please try again.',
			'auth.scanQRToSignIn' => 'Scan this QR code to sign in',
			'auth.waitingForAuth' => 'Waiting for authentication...\nSign in from your browser.',
			'auth.useBrowser' => 'Use browser',
			'auth.or' => 'or',
			'auth.connectToJellyfin' => 'Connect to Jellyfin',
			'auth.useQuickConnect' => 'Use Quick Connect',
			'auth.quickConnectInstructions' => 'Open Quick Connect in Jellyfin and enter this code.',
			'auth.quickConnectWaiting' => 'Waiting for approval…',
			'auth.quickConnectCancel' => 'Cancel',
			'auth.quickConnectExpired' => 'Quick Connect expired. Try again.',
			'auth.advanced' => 'Advanced',
			'auth.advancedOptions' => 'Other sign-in options',
			'auth.advancedScreenTitle' => 'Advanced sign-in',
			'common.cancel' => 'Cancel',
			'common.save' => 'Save',
			'common.close' => 'Close',
			'common.readMore' => 'Read more',
			'common.clear' => 'Clear',
			'common.reset' => 'Reset',
			'common.later' => 'Later',
			'common.submit' => 'Submit',
			'common.confirm' => 'Confirm',
			'common.retry' => 'Retry',
			'common.logout' => 'Logout',
			'common.unknown' => 'Unknown',
			'common.refresh' => 'Refresh',
			'common.yes' => 'Yes',
			'common.no' => 'No',
			'common.delete' => 'Delete',
			'common.edit' => 'Edit',
			'common.shuffle' => 'Shuffle',
			'common.addTo' => 'Add to...',
			'common.createNew' => 'Create new',
			'common.connect' => 'Connect',
			'common.disconnect' => 'Disconnect',
			'common.play' => 'Play',
			'common.pause' => 'Pause',
			'common.resume' => 'Resume',
			'common.error' => 'Error',
			'common.search' => 'Search',
			'common.home' => 'Home',
			'common.back' => 'Back',
			'common.upOneLevel' => 'Up one level',
			'common.settings' => 'Settings',
			'common.mute' => 'Mute',
			'common.ok' => 'OK',
			'common.off' => 'Off',
			'common.seasonNumber' => ({required Object number}) => 'Season ${number}',
			'common.episodeNumberTitle' => ({required Object number, required Object title}) => 'Episode ${number} - ${title}',
			'common.chapterNumber' => ({required Object number}) => 'Chapter ${number}',
			'common.reconnect' => 'Reconnect',
			'common.exit' => 'Exit',
			'common.viewAll' => 'View all',
			'common.checkingNetwork' => 'Checking network...',
			'common.refreshingServers' => 'Refreshing servers...',
			'common.loadingServers' => 'Loading servers...',
			'common.connectingToServers' => 'Connecting to servers...',
			'common.startingOfflineMode' => 'Starting offline mode...',
			'common.skipToOffline' => 'Taking a while? Continue offline',
			'common.loading' => 'Loading...',
			'common.fullscreen' => 'Fullscreen',
			'common.exitFullscreen' => 'Exit fullscreen',
			'common.pressBackAgainToExit' => 'Press back again to exit',
			'common.undo' => 'Undo',
			'screens.licenses' => 'Licences',
			'screens.switchProfile' => 'Switch profile',
			'screens.subtitleStyling' => 'Subtitle styling',
			'screens.mpvConfig' => 'mpv.conf',
			'screens.logs' => 'Logs',
			'update.available' => 'Update available',
			'update.versionAvailable' => ({required Object version}) => 'Version ${version} is available',
			'update.currentVersion' => ({required Object version}) => 'Current: ${version}',
			'update.releasedOn' => ({required Object date}) => 'Released ${date}',
			'update.skipVersion' => 'Skip this version',
			'update.viewReleaseNotes' => 'View release notes',
			'update.viewReleasePage' => 'View release page',
			'update.releaseDetailsTitle' => 'Release details',
			'update.install' => 'Install',
			'update.downloadInstaller' => 'Download installer',
			'update.downloadPackage' => ({required Object format}) => 'Download (${format})',
			'update.downloading' => 'Downloading update…',
			'update.installFailed' => 'Failed to install update',
			'update.installRejected' => 'The download isn\'t a genuine Scrunchee update, so it wasn\'t installed',
			'update.installerNoChecksum' => 'This release has no checksum, so it can\'t be installed from here. Use View release page instead.',
			'update.installerOpened' => 'The installer is open. It closes Scrunchee to update it.',
			'update.linuxRestarting' => 'Update installed. Restarting Scrunchee…',
			'update.linuxNotWritable' => 'Scrunchee can\'t update this folder itself. Move Scrunchee into your home folder, or use View release page.',
			'update.installPermissionNeeded' => 'Allow Scrunchee to install updates, then try again',
			'update.latestVersion' => 'You are on the latest version',
			'update.checkFailed' => 'Failed to check for updates',
			'settings.downloadsOnThisDevice' => 'Downloads on this device',
			'settings.downloadsOnThisDeviceDescription' => 'Off hides Downloads and every download button here. Nothing already downloaded is deleted.',
			'settings.tagRules' => 'Tag rules',
			'settings.tagRulesDescription' => 'Give your tags a meaning: a badge, an explanation, and what happens when someone downloads the title.',
			'settings.tagRulesCount' => ({required Object count}) => '${count} rules',
			'settings.tagRulesManaged' => 'These rules are set by the plugin. Turn the override on under Managed by plugin to edit them here.',
			'settings.tagRulesEmpty' => 'No rules yet. Add one to put a badge, or a download behaviour, on a tag.',
			'settings.addTagRule' => 'Add a rule',
			'settings.editTagRule' => 'Edit rule',
			'settings.tagRuleName' => 'Name',
			'settings.tagRuleNameHint' => 'e.g. Kids',
			'settings.tagRuleTags' => 'Tags or labels',
			'settings.tagRuleTagsHint' => 'Comma separated, e.g. kids, family',
			'settings.tagRuleExplanation' => 'Explanation (shown when the badge is tapped)',
			'settings.tagRuleIcon' => 'Icon',
			'settings.tagRuleColor' => 'Colour',
			'settings.tagRuleShowBadge' => 'Show a badge',
			'settings.tagRuleDownload' => 'Downloading to the device',
			'settings.tagRuleDownloadAllow' => 'Allowed',
			'settings.tagRuleDownloadWarn' => 'Ask first',
			'settings.tagRuleDownloadBlock' => 'Blocked',
			'settings.tagRuleMessage' => 'Message when asking or blocking (optional)',
			'settings.tagRuleOffersReplacement' => 'Offer to replace this version',
			'settings.tagRuleOffersReplacementDescription' => 'Adds a Replace this version button to the badge\'s sheet (needs the plugin\'s permission).',
			'settings.tagRuleDelete' => 'Delete rule',
			'settings.tagRuleNeedsNameAndTag' => 'A rule needs a name and at least one tag.',
			'settings.showBadges' => 'Show badges on posters',
			'settings.badgePosition' => 'Badge position',
			'settings.badgePositionTopLeft' => 'Top left',
			'settings.badgePositionTopRight' => 'Top right',
			'settings.badgePositionMiddleLeft' => 'Middle left',
			'settings.badgePositionMiddleRight' => 'Middle right',
			'settings.badgePositionBottomLeft' => 'Bottom left',
			'settings.badgePositionBottomRight' => 'Bottom right',
			'settings.requestLabels' => 'Request button names',
			'settings.requestLabelsDescription' => 'Names for the two request buttons. Leave blank for the usual wording.',
			'settings.requestLabelNormal' => 'First button',
			'settings.requestLabelAlternative' => 'Second button (for accounts that can request 4K)',
			'settings.requestLabelHintNormal' => 'Request',
			'settings.requestLabelHintAlternative' => 'Request in 4K',
			'settings.title' => 'Settings',
			'settings.language' => 'Language',
			'settings.theme' => 'Theme',
			'settings.themePreset' => 'Colour theme',
			'settings.depthStyle' => 'Depth style',
			'settings.depthStyleAuto' => 'Auto',
			'settings.depthStyleAutoDescription' => 'Matches whatever the current Colour theme already ships',
			'settings.depthStyleFlat' => 'Flat',
			'settings.depthStyleElevated' => 'Elevated',
			'settings.depthStyleGlass' => 'Glass',
			'settings.themePageDescription' => 'How Scrunchee looks. Choose one option in each section; changes apply straight away.',
			'settings.baseStyle' => 'Base style',
			'settings.baseStyleDescription' => 'Light or dark. System follows your device.',
			'settings.baseStyleSystemDescription' => 'Follows your device\'s light or dark setting',
			'settings.baseStyleLightDescription' => 'A light background',
			'settings.baseStyleDarkDescription' => 'A dark background',
			'settings.baseStyleOledDescription' => 'Pure black, which saves power on OLED screens',
			'settings.colourStyle' => 'Colour style',
			'settings.colourStyleDescription' => 'The accent colour and tint used across the app.',
			'settings.colourStyleMonoDescription' => 'Neutral greys with no accent colour',
			'settings.colourStylePlumDescription' => 'Aubergine tones with a mauve accent',
			'settings.colourStyleFrostDescription' => 'Cool blue-grey with a blue accent',
			'settings.colourStyleCrimsonDescription' => 'Near-black with a bold red accent',
			'settings.colourStyleAmberDescription' => 'Warm brown with a gold accent',
			'settings.depthStyleDescription' => 'How raised cards and panels look.',
			'settings.depthStyleAutoHint' => 'Follows your Colour style: Frost is glass, the others are flat',
			'settings.depthStyleFlatDescription' => 'Flat cards with no shadows',
			'settings.depthStyleElevatedDescription' => 'Soft shadows lift cards and panels',
			'settings.depthStyleGlassDescription' => 'Frosted, see-through panels',
			'settings.appearance' => 'Appearance',
			'settings.videoPlayback' => 'Video playback',
			'settings.videoPlaybackDescription' => 'Configure playback behaviour',
			'settings.advanced' => 'Advanced',
			'settings.episodePosterMode' => 'Episode poster style',
			'settings.seriesPoster' => 'Series poster',
			'settings.seasonPoster' => 'Season poster',
			'settings.episodeThumbnail' => 'Thumbnail',
			'settings.showHeroSectionDescription' => 'Display featured content carousel on home screen',
			'settings.showSeerrRowsOnHome' => 'Show Discovery rows',
			'settings.showSeerrRowsOnHomeDescription' => 'Display Discover Movies/TV and My requests rows on the home screen',
			'settings.showTraktIntegration' => 'Show Trakt',
			'settings.showTraktIntegrationDescription' => 'Show the Trakt row in the Trackers list',
			'settings.showSimklIntegration' => 'Show Simkl',
			'settings.showSimklIntegrationDescription' => 'Show the Simkl row in the Trackers list',
			'settings.includeSeerrInHero' => 'Include trending in hero',
			'settings.includeSeerrInHeroDescription' => 'Show trending Seerr movies/TV shows alongside Continue watching in the home hero carousel',
			'settings.seerrHeroMovieCount' => 'Trending movies in hero',
			'settings.seerrHeroMovieCountDescription' => ({required Object count}) => '${count} movies',
			'settings.seerrHeroTvCount' => 'Trending TV shows in hero',
			'settings.seerrHeroTvCountDescription' => ({required Object count}) => '${count} shows',
			'settings.continueWatchingActionLockedBySeerrHero' => 'Set to Details while trending titles are shown in the hero — not every title there can be played directly',
			'settings.secondsLabel' => 'Seconds',
			'settings.minutesLabel' => 'Minutes',
			'settings.secondsShort' => 's',
			'settings.minutesShort' => 'm',
			'settings.durationHint' => ({required Object min, required Object max}) => 'Enter duration (${min}-${max})',
			'settings.systemTheme' => 'System',
			'settings.lightTheme' => 'Light',
			'settings.darkTheme' => 'Dark',
			'settings.oledTheme' => 'OLED',
			'settings.libraryDensity' => 'Library grid',
			'settings.libraryDensityDescription' => 'How many columns grid pages show.',
			'settings.rowDensity' => 'Row density',
			'settings.rowDensityDescription' => 'How many cards fit in each TV row.',
			'settings.rowItemLimit' => 'Titles per row',
			'settings.rowItemLimitDescription' => 'How many titles every row shows before its View all card.',
			'settings.rowItemLimitValue' => ({required Object count}) => '${count} titles',
			'settings.compact' => 'Compact',
			'settings.stepValue' => ({required Object value, required Object max}) => '${value} of ${max}',
			'settings.libraryDensityTitleHint' => 'Fewer, larger posters at 1; more, smaller ones at 5',
			'settings.comfortable' => 'Comfortable',
			'settings.viewMode' => 'View mode',
			'settings.gridView' => 'Grid',
			'settings.listView' => 'List',
			'settings.showHeroSection' => 'Show hero section',
			'settings.continueWatchingAction' => 'Continue watching action',
			'settings.continueWatchingPlay' => 'Play',
			'settings.continueWatchingDetails' => 'Open details',
			'settings.episodeAction' => 'Episode action',
			'settings.episodePlay' => 'Play',
			'settings.episodeDetails' => 'Open details',
			'settings.useGlobalHubs' => 'Use Home layout',
			'settings.useGlobalHubsDescription' => 'Show unified home hubs. Otherwise use library recommendations.',
			'settings.showServerNameOnHubs' => 'Show server name on hubs',
			'settings.showServerNameOnHubsDescription' => 'Always show server names in hub titles.',
			'settings.showJellyfinCollectionRows' => 'Show Jellyfin collections',
			'settings.homeRowOrder' => 'Home row order',
			'settings.homeRowOrderDescription' => 'Drag to reorder the rows on your Home screen, or hide the ones you don\'t want.',
			'settings.homeRowShow' => 'Show row',
			'settings.homeRowHide' => 'Hide row',
			'settings.homeRowMoveUp' => 'Move up',
			'settings.homeRowMoveDown' => 'Move down',
			'settings.homeRowGroupHome' => 'Home',
			'settings.homeRowSeasonsSlot' => 'Seasons',
			'settings.homeRowTagRowsSlot' => 'Tag rows',
			'settings.homeRowGroupDiscovery' => 'Discovery',
			'settings.taggedRowSource' => 'Row source',
			'settings.taggedRowSourceDescription' => 'Choose what powers the row: a tagged collection, a tagged playlist, or an item-level tag.',
			'settings.taggedRowSourceCollections' => 'Collections',
			'settings.taggedRowSourcePlaylists' => 'Playlists',
			'settings.taggedRowSourceTags' => 'Tags',
			'settings.taggedRowInstructionsCollections' => 'In Jellyfin, tag a collection (Edit Metadata → Tags) with “home”, “lib-movies”, or “lib-tv” to show it there. Add your Jellyfin username as an extra tag to restrict it to only you.',
			'settings.taggedRowInstructionsPlaylists' => 'In Jellyfin, tag a playlist (Edit Metadata → Tags) the same way as collections: “home”, “lib-movies”, or “lib-tv”, plus your username to restrict it to only you. Note: TV playlists show individual episodes, not show posters — Jellyfin playlists can’t contain whole series.',
			'settings.taggedRowInstructionsTags' => 'Pick a tag below that’s already used on your movies or shows. The row shows the latest items with that tag, automatically split into a movies-only row and a TV-only row where relevant.',
			'settings.taggedRowTagName' => 'Row tag',
			'settings.taggedRowTagNameDescription' => 'Pick an existing tag, or type one.',
			'settings.taggedRowTagNameHint' => 'e.g. Christmas',
			'settings.taggedRowTagPickerEmpty' => 'No matching tags found on your server.',
			'settings.taggedRowTagLimit' => 'Items to show',
			'settings.taggedRowTagLimitDescription' => ({required Object count}) => 'Show up to ${count} items in the tag row.',
			'settings.pluginManagedFieldNotice' => 'Currently managed by the plugin.',
			'settings.groupLibrariesByServer' => 'Group libraries by server',
			'settings.groupLibrariesByServerDescription' => 'Group sidebar libraries under each media server.',
			'settings.flatLibraryNavigation' => 'Flat library navigation',
			'settings.flatLibraryNavigationDescription' => 'List each library on its own instead of in a Libraries group.',
			'settings.libraryTabSettingsDescription' => 'Show or hide the Genres/Collections/Playlists tabs, and set their order',
			'settings.showHiddenLibrariesSection' => 'Show "Hidden libraries" section',
			'settings.showHiddenLibrariesSectionDescription' => 'Show the Hidden Libraries section in the sidebar.',
			'settings.alwaysKeepSidebarOpen' => 'Always keep sidebar open',
			'settings.alwaysKeepSidebarOpenDescription' => 'Sidebar stays expanded and content area adjusts to fit',
			'settings.keepNavOnContentPages' => 'Keep navigation on content pages',
			'settings.keepNavOnContentPagesDescription' => 'Pages open inside their tab, so the sidebar or bottom bar stays. Off: they open full screen.',
			'settings.navigationStyle' => 'Navigation style',
			'settings.navigationStyleFaded' => 'Faded',
			'settings.navigationStyleSolid' => 'Solid',
			'settings.emptySearchRows' => 'Rows on the empty Search page',
			'settings.emptySearchRowsBoth' => 'New in library and Trending',
			'settings.emptySearchRowsLibrary' => 'New in library',
			'settings.emptySearchRowsTrending' => 'Trending',
			'settings.emptySearchRowsNone' => 'None',
			'settings.keepRecentSearches' => 'Recent searches',
			'settings.keepRecentSearchesDescription' => 'Kept on this device only. Turning this off also clears the saved ones.',
			'settings.clock' => 'Clock',
			'settings.clockDescription' => 'Show the time at the end of the top bar',
			'settings.clock24Hour' => '24-hour clock',
			'settings.clock24HourDescription' => 'Off shows 12-hour time with AM/PM',
			'settings.clock12Hour' => '12-hour',
			'settings.clockOff' => 'Off',
			'settings.clockOn' => 'On',
			'settings.showCompanionRemote' => 'Send to & Remote',
			'settings.showCompanionRemoteDescription' => 'Send titles to your TV or desktop, or use your phone as a remote. Works with devices you pair by code, or your account with Scrunchee Sync.',
			'settings.showUnwatchedCount' => 'Show unwatched count',
			'settings.showUnwatchedCountDescription' => 'Display unwatched episode count on shows and seasons',
			'settings.showEpisodeNumberOnCards' => 'Show episode number on cards',
			'settings.showEpisodeNumberOnCardsDescription' => 'Show season and episode number on episode cards',
			'settings.showSeasonPostersOnTabs' => 'Show season posters on tabs',
			'settings.showSeasonPostersOnTabsDescription' => 'Show each season\'s poster above its tab',
			'settings.showMediaSourceBadges' => 'Show media source badges',
			'settings.showMediaSourceBadgesDescription' => 'Overlay a badge on posters for items tagged streaming-only or local copy',
			'settings.mediaSourceBadgePosition' => 'Badge position',
			'settings.mediaSourceBadgePositionDescription' => 'Where the media source badge appears on posters',
			'settings.mediaSourceBadgePositionTopLeft' => 'Top left',
			'settings.mediaSourceBadgePositionTopRight' => 'Top right',
			'settings.mediaSourceBadgePositionMiddleLeft' => 'Middle left',
			'settings.mediaSourceBadgePositionMiddleRight' => 'Middle right',
			'settings.mediaSourceBadgePositionBottomLeft' => 'Bottom left',
			'settings.mediaSourceBadgePositionBottomRight' => 'Bottom right',
			'settings.tvFullCardLayout' => 'Full TV cards',
			'settings.tvFullCardLayoutDescription' => 'Use image-only TV cards with actor names overlaid',
			'settings.splashScreen' => 'Splash screen',
			'settings.splashScreenDescription' => 'Play the animated logo on launch instead of just showing the static logo',
			'settings.splashScreenDuration' => 'Minimum duration',
			'settings.splashScreenDurationSeconds' => ({required Object seconds}) => '${seconds}s',
			'settings.focusGlow' => 'Focus glow',
			'settings.focusGlowDescription' => 'Draw a soft glow around the focused card',
			'settings.focusPopOut' => 'Focus pop-out',
			'settings.focusPopOutDescription' => 'Posters and cards grow when selected. Off: they only get the ring.',
			'settings.focusPopOutSection' => 'Focus pop-out',
			'settings.focusPopOutSectionDescription' => 'How a poster or row card shows that the remote or mouse is on it.',
			'settings.focusPopOutOptions' => 'Pop-out size',
			'settings.focusPopOutOptionsDescription' => 'How much the picture grows. Its title stays where it is.',
			'settings.focusPopOutSize' => 'Size',
			'settings.focusPopOutSmall' => 'Small',
			'settings.focusPopOutMedium' => 'Medium',
			'settings.focusPopOutLarge' => 'Large',
			'settings.visualEffects' => 'Visual effects',
			'settings.visualEffectsAuto' => 'Auto',
			'settings.visualEffectsAutoDescription' => 'Reduce effects automatically on low-power devices',
			'settings.visualEffectsFull' => 'Full',
			'settings.visualEffectsReduced' => 'Reduced',
			'settings.visualEffectsReducedDescription' => 'Fewer animations and lower-resolution artwork',
			'settings.hideSpoilers' => 'Hide spoilers for unwatched episodes',
			'settings.hideSpoilersDescription' => 'Blur thumbnails and descriptions for unwatched episodes',
			'settings.discoveryRestrictions' => 'Discovery restrictions',
			'settings.discoveryRestrictionsDescription' => 'Apply the rating cap and excluded genres set in Scrunchee Sync to Discovery, Server requests and Search.',
			'settings.hideWatchedContent' => 'Hide watched content',
			'settings.hideWatchedContentDescription' => 'Hide fully-watched movies and shows from Home rails, Library Browse, and Discovery',
			'settings.hideWatchedScope.off' => 'Off',
			'settings.hideWatchedScope.library' => 'Library only',
			'settings.hideWatchedScope.discovery' => 'Discovery only',
			'settings.hideWatchedScope.both' => 'Library and Discovery',
			'settings.hideWatchedScope.description' => 'Library: Home rows and Browse. Discovery: Discovery, Search and cast pages.',
			'settings.hideNotInterestedEverywhere' => 'Hide Not interested everywhere',
			'settings.hideNotInterestedEverywhereDescription' => 'Not interested titles also leave Search and cast pages, and can\'t be brought back from the app.',
			'settings.playerBackend' => 'Player backend',
			'settings.exoPlayer' => 'ExoPlayer',
			'settings.mpv' => 'mpv',
			'settings.hardwareDecoding' => 'Hardware decoding',
			'settings.hardwareDecodingDescription' => 'Use hardware acceleration when available',
			'settings.bufferSize' => 'Buffer size',
			'settings.bufferSizeMB' => ({required Object size}) => '${size}MB',
			'settings.bufferSizeAuto' => 'Auto (Recommended)',
			'settings.bufferSizeWarning' => ({required Object heap, required Object size}) => '${heap}MB memory available. A ${size}MB buffer may affect playback.',
			'settings.defaultQualityTitle' => 'Default quality',
			'settings.defaultQualityDescription' => 'Used when starting playback. Lower values reduce bandwidth.',
			'settings.subtitleStyling' => 'Subtitle styling',
			'settings.subtitleStylingDescription' => 'Customise subtitle appearance',
			'settings.smallSkipDuration' => 'Small skip duration',
			'settings.largeSkipDuration' => 'Large skip duration',
			'settings.rewindOnResume' => 'Rewind on resume',
			'settings.secondsUnit' => ({required Object seconds}) => '${seconds} seconds',
			'settings.defaultSleepTimer' => 'Default sleep timer',
			'settings.minutesUnit' => ({required Object minutes}) => '${minutes} minutes',
			'settings.rememberTrackSelections' => 'Remember track selections per show/movie',
			'settings.rememberTrackSelectionsDescription' => 'Remember audio and subtitle choices per title',
			'settings.showChapterMarkersOnTimeline' => 'Show chapter markers on seek bar',
			'settings.showChapterMarkersOnTimelineDescription' => 'Segment the seek bar at chapter boundaries',
			'settings.showTrailers' => 'Show trailers',
			'settings.showTrailersDescription' => 'Show a trailer button on movie and show detail pages, sourced from TMDB',
			'settings.tmdbApiKey' => 'TMDB API key',
			'settings.tmdbApiKeyDescription' => 'Required for trailers. Get a free key at themoviedb.org/settings/api',
			'settings.tmdbApiKeyHint' => 'Paste your TMDB API key',
			'settings.clickVideoTogglesPlayback' => 'Click on video to toggle play/pause',
			'settings.clickVideoTogglesPlaybackDescription' => 'Click video to play/pause instead of showing controls.',
			'settings.videoPlayerControls' => 'Video player controls',
			'settings.keyboardShortcuts' => 'Keyboard shortcuts',
			'settings.keyboardShortcutsDescription' => 'Customise keyboard shortcuts',
			'settings.videoPlayerNavigation' => 'Video player navigation',
			'settings.videoPlayerNavigationDescription' => 'Use arrow keys to navigate video player controls',
			'settings.debugLogging' => 'Debug logging',
			'settings.debugLoggingDescription' => 'Enable detailed logging for troubleshooting',
			'settings.viewLogs' => 'View logs',
			'settings.viewLogsDescription' => 'View application logs',
			'settings.clearCache' => 'Clear cache',
			'settings.clearCacheDescription' => 'Clear cached images and data. Content may load slower.',
			'settings.clearCacheSuccess' => 'Cache cleared successfully',
			'settings.resetSettings' => 'Reset settings',
			'settings.resetSettingsDescription' => 'Restore default settings. This can\'t be undone.',
			'settings.resetSettingsSuccess' => 'Settings reset successfully',
			'settings.backup' => 'Backup',
			'settings.exportSettings' => 'Export settings',
			'settings.exportSettingsDescription' => 'Save your preferences to a file',
			'settings.exportSettingsSuccess' => 'Settings exported',
			'settings.exportSettingsFailed' => 'Could not export settings',
			'settings.importSettings' => 'Import settings',
			'settings.importSettingsDescription' => 'Restore preferences from a file',
			'settings.importSettingsConfirm' => 'This will replace your current settings. Continue?',
			'settings.importSettingsSuccess' => 'Settings imported',
			'settings.importSettingsFailed' => 'Could not import settings',
			'settings.importSettingsInvalidFile' => 'This file isn\'t a valid Scrunchee settings export',
			'settings.importSettingsNoUser' => 'Sign in before importing settings',
			'settings.shortcutsReset' => 'Shortcuts reset to defaults',
			'settings.about' => 'About',
			'settings.aboutDescription' => 'App information and licences',
			'settings.updates' => 'Updates',
			'settings.updateAvailable' => 'Update available',
			'settings.checkForUpdates' => 'Check for updates',
			'settings.autoCheckUpdatesOnStartup' => 'Automatically check for updates on startup',
			'settings.autoCheckUpdatesOnStartupDescription' => 'Notify when an update is available at launch',
			'settings.updateChannel' => 'Update channel',
			'settings.updateChannelDescription' => 'Stable: finished releases. Beta: new features a little early. Pre-release: test builds too.',
			'settings.updateChannelStable' => 'Stable',
			'settings.updateChannelBeta' => 'Beta',
			'settings.updateChannelPrerelease' => 'Prerelease',
			'settings.forgejoBaseUrl' => 'Forgejo server URL',
			'settings.forgejoBaseUrlDescription' => 'The web address of your Forgejo instance',
			'settings.forgejoBaseUrlHint' => 'Your Forgejo instance URL',
			'settings.forgejoToken' => 'Forgejo access token',
			'settings.forgejoTokenDescription' => 'A read-only Personal Access Token scoped to the scrunchee-dev repo',
			'settings.forgejoTokenConfigured' => 'Configured',
			'settings.forgejoTokenHint' => 'Paste your Forgejo PAT',
			'settings.githubRepo' => 'GitHub repository',
			'settings.githubRepoDescription' => 'owner/repo to check for Stable releases, e.g. migingermohawk/scrunchee',
			'settings.githubRepoHint' => 'owner/repo',
			'settings.githubToken' => 'GitHub access token',
			'settings.githubTokenDescription' => 'Optional — only needed if the repo above is private',
			'settings.githubTokenConfigured' => 'Configured',
			'settings.githubTokenHint' => 'Paste your GitHub PAT (optional)',
			'settings.validationErrorEnterNumber' => 'Please enter a valid number',
			'settings.validationErrorDuration' => ({required Object min, required Object max, required Object unit}) => 'Duration must be between ${min} and ${max} ${unit}',
			'settings.shortcutAlreadyAssigned' => ({required Object action}) => 'Shortcut already assigned to ${action}',
			'settings.shortcutUpdated' => ({required Object action}) => 'Shortcut updated for ${action}',
			'settings.autoSkip' => 'Auto skip',
			'settings.autoSkipIntro' => 'Auto skip intro',
			'settings.autoSkipIntroDescription' => 'Automatically skip intro markers after a few seconds',
			'settings.autoSkipCredits' => 'Auto skip credits',
			'settings.autoSkipCreditsDescription' => 'Automatically skip credits and play next episode',
			'settings.forceSkipMarkerFallback' => 'Force fallback markers',
			'settings.forceSkipMarkerFallbackDescription' => 'Use chapter title patterns even when Plex has markers',
			'settings.autoSkipDelay' => 'Auto skip delay',
			'settings.autoSkipDelayDescription' => ({required Object seconds}) => 'Wait ${seconds} seconds before auto-skipping',
			'settings.introPattern' => 'Intro marker pattern',
			'settings.introPatternDescription' => 'Regex pattern to match intro markers in chapter titles',
			'settings.creditsPattern' => 'Credits marker pattern',
			'settings.creditsPatternDescription' => 'Regex pattern to match credits markers in chapter titles',
			'settings.invalidRegex' => 'Invalid regular expression',
			'settings.downloads' => 'Downloads',
			'settings.downloadLocationDescription' => 'Choose where to store downloaded content',
			'settings.downloadLocationDefault' => 'Default (App storage)',
			'settings.downloadLocationCustom' => 'Custom location',
			'settings.selectFolder' => 'Select folder',
			'settings.resetToDefault' => 'Reset to default',
			'settings.currentPath' => ({required Object path}) => 'Current: ${path}',
			'settings.downloadLocationChanged' => 'Download location changed',
			'settings.downloadLocationReset' => 'Download location reset to default',
			'settings.downloadLocationInvalid' => 'Selected folder is not writable',
			'settings.downloadLocationSelectError' => 'Failed to select folder',
			'settings.downloadOnWifiOnly' => 'Download on WiFi only',
			'settings.downloadOnWifiOnlyDescription' => 'Prevent downloads when on cellular data',
			'settings.autoRemoveWatchedDownloads' => 'Auto-remove watched downloads',
			'settings.autoRemoveWatchedDownloadsDescription' => 'Delete watched downloads automatically',
			'settings.jellyfinChunkedDownloads' => 'Chunked downloads (Jellyfin)',
			'settings.jellyfinChunkedDownloadsDescription' => 'Download in several parts at once for faster transfers.',
			'settings.jellyfinDownloadChunksLabel' => 'Chunks',
			'settings.jellyfinDownloadChunksValue' => ({required Object chunks}) => '${chunks}',
			'settings.mediaSourceBadges' => 'Media source badges',
			'settings.mediaSourceBadgesDescription' => 'Show tag-based badges on posters for streaming-only and local-copy items',
			'settings.badgeStreamingLabel' => 'Streaming tag/label',
			'settings.badgeStreamingLabelHint' => 'e.g. stream',
			'settings.localCopyLabel' => 'Local copy tag/label',
			'settings.localCopyLabelHint' => 'e.g. download',
			'settings.cellularDownloadBlocked' => 'Downloads are blocked on cellular. Use WiFi or change the setting.',
			'settings.maxVolume' => 'Maximum volume',
			'settings.maxVolumeDescription' => 'Allow volume boost above 100% for quiet media',
			'settings.maxVolumePercent' => ({required Object percent}) => '${percent}%',
			'settings.trakt' => 'Trakt',
			'settings.traktDescription' => 'Sync watch history with Trakt',
			'settings.trackers' => 'Trackers',
			'settings.trackersDescription' => 'Sync progress to Trakt and Simkl',
			'settings.integrations' => 'Integrations',
			'settings.integrationsDescription' => 'Seerr and tracker connections',
			'settings.comments' => 'Comments & ratings',
			'settings.commentsDescription' => 'Trakt, TMDB, and Scrob comments and ratings',
			'settings.showTraktComments' => 'Show Trakt comments',
			'settings.showTraktCommentsDescription' => 'Public comments from Trakt. No Trakt account needed.',
			'settings.showTmdbComments' => 'Show TMDB comments',
			'settings.showTmdbCommentsDescription' => 'Public reviews from TMDB. Works through Scrunchee Sync, or with your own TMDB key under Keys.',
			'settings.showScrobComments' => 'Show Scrob comments',
			'settings.showScrobCommentsDescription' => 'Comments from your self-hosted Scrob instance, from users with a public profile',
			'settings.showScrobRecommendations' => 'Show Scrob recommendations',
			'settings.showScrobRecommendationsDescription' => 'Personal picks from Scrob. Needs a Seerr connection to show.',
			'settings.showScrobFriendsRatings' => 'Show Scrob ratings',
			'settings.showScrobFriendsRatingsDescription' => 'Rate titles on Scrob and see the ratings of people you follow on title pages.',
			'settings.jellyfinPicturesForScrobHeader' => 'Profile pictures',
			'settings.jellyfinPicturesForScrob' => 'Jellyfin profile pictures',
			'settings.jellyfinPicturesForScrobDescription' => 'Use Jellyfin pictures instead of Scrob ones on Social, profiles and comments. Nothing changes in Scrob.',
			'settings.jellyfinPicturesForScrobOff' => 'Off (Scrob pictures only)',
			'settings.jellyfinPicturesForScrobMissing' => 'Only when Scrob has none',
			'settings.jellyfinPicturesForScrobAlways' => 'Always',
			'settings.jellyfinPicturesForScrobScope' => 'Scrob only (Social is built on Scrob); display only',
			'settings.commentsFriendsCrossReference' => 'Comments from people you follow are automatically highlighted below. For a dedicated feed of what friends watched/rated, see Integrations → Trackers → Trakt → Friends Activity.',
			'settings.scrobBaseUrl' => 'Scrob server URL',
			'settings.scrobBaseUrlDescription' => 'Your self-hosted Scrob instance\'s address',
			'settings.scrobApiKey' => 'Scrob API key',
			'settings.scrobApiKeyDescription' => 'Your own account\'s API key, from Scrob\'s account settings',
			'settings.scrobUsername' => 'Scrob username',
			'settings.scrobUsernameDescription' => 'Your Scrob username - only needed to highlight comments from people you follow',
			'settings.scrunchSyncNow' => 'Sync from Jellyfin plugin',
			'settings.scrunchSyncNowDescription' => 'Pull everything the Scrunchee Sync plugin has configured for you on your Jellyfin server',
			'settings.scrunchSyncNoJellyfin' => 'Not connected to a Jellyfin server',
			'settings.scrunchSyncNothingFound' => 'No Scrunchee Sync plugin found, or nothing is set there yet',
			'settings.scrunchSyncUnreachable' => ({required Object reason}) => 'Couldn\'t reach Scrunchee Sync (${reason})',
			'settings.scrunchSyncReasonSignIn' => 'the server refused the sign-in',
			'settings.scrunchSyncReasonServer' => ({required Object status}) => 'server error ${status}',
			'settings.scrunchSyncReasonTimeout' => 'no answer in time',
			_ => null,
		} ?? switch (path) {
			'settings.scrunchSyncReasonNetwork' => 'no connection to the server',
			'settings.scrunchSyncReasonBadAnswer' => 'unexpected answer from the server',
			'settings.scrunchSyncSuccess' => 'Keys synced from Jellyfin',
			'settings.managedByPlugin' => 'Managed by Scrunchee plugin',
			'settings.managedByPluginDescription' => 'Everything a Jellyfin plugin is currently managing for this profile',
			'settings.managedByPluginNotFound' => 'No Scrunchee Sync plugin found for this profile yet.',
			'settings.managedByPluginFoundNothingManaged' => 'Plugin found, but nothing is currently configured for this Jellyfin user.',
			'settings.managedByPluginOverride' => 'Manual override',
			'settings.managedByPluginOverrideDescription' => 'Set this yourself. Scrunchee Sync stops changing it until you turn this off.',
			'settings.requestNotifications' => 'Request notifications',
			'settings.requestNotificationsDescription' => 'Tell me in the app when a request of mine is approved, declined or available.',
			'settings.requestNotificationsSection' => 'Notifications',
			'settings.requestNotificationsSectionDescription' => 'The bell on Home shows what happened to your own requests.',
			'settings.managedByPluginAll' => 'Let the plugin manage my settings',
			'settings.managedByPluginAllDescription' => 'On: Scrunchee Sync sets everything below. Off: you set it all yourself.',
			'settings.managedByPluginAllMixed' => 'Mixed: you have taken over some of the settings below. Turn this on to give them all back to the plugin.',
			'settings.managedByPluginLockedNote' => 'Settings with a padlock are locked by your admin and can\'t be changed here.',
			'settings.managedFieldMediaSourceBadges' => 'Media source badges',
			'settings.managedFieldCollectionRows' => 'Home screen collection rows',
			'settings.managedFieldSeerrConnection' => 'Seerr connection',
			'settings.manageLibrariesDescription' => 'Reorder and hide libraries',
			'settings.connectionsHubDescription' => 'Manage servers, profiles, and connections',
			'settings.downloadsHubDescription' => 'Download location, Wi-Fi only, auto-remove watched',
			'settings.keyboardShortcutsHubDescription' => 'Customise keyboard shortcuts and controller navigation',
			'settings.advancedHubDescription' => 'Debug logging, crash logs, updates, cache, reset',
			'settings.updatesHubDescription' => 'Check for and manage app updates',
			'settings.backupHubDescription' => 'Export or import your settings',
			'settings.companionRemoteServer' => 'Receive from your phone',
			'settings.companionRemoteServerDescription' => 'Let your phone send titles to this device and control it (paired devices, or your account with Scrunchee Sync)',
			'settings.autoPip' => 'Auto Picture-in-Picture',
			'settings.autoPipDescription' => 'Enter picture-in-picture when leaving during playback',
			'settings.matchContentFrameRate' => 'Match content frame rate',
			'settings.matchContentFrameRateDescription' => 'Match display refresh rate to video content',
			'settings.matchRefreshRate' => 'Match refresh rate',
			'settings.matchRefreshRateDescription' => 'Match display refresh rate in fullscreen',
			'settings.matchDynamicRange' => 'Match dynamic range',
			'settings.matchDynamicRangeDescription' => 'Switch HDR on for HDR content, then back to SDR',
			'settings.displaySwitchDelay' => 'Display switch delay',
			'settings.tunneledPlayback' => 'Tunneled playback',
			'settings.tunneledPlaybackDescription' => 'Use video tunneling. Disable if HDR playback shows black video.',
			'settings.audioPassthrough' => 'Audio passthrough',
			'settings.audioPassthroughDescription' => 'Send Dolby and DTS audio to your receiver or TV untouched, for surround sound. Turn off if there\'s no sound.',
			'settings.dvConversionMode' => 'Dolby Vision conversion',
			'settings.dvConversionModeDescription' => 'Choose how ExoPlayer handles Dolby Vision Profile 7 files.',
			'settings.dvConversionAuto' => 'Auto',
			'settings.dvConversionNative' => 'Native / disabled',
			'settings.dvConversionDv81' => 'P7 → P8.1',
			'settings.dvConversionHevcStrip' => 'P7 → HEVC',
			'settings.dvConversionAutoDescription' => 'Use device capability detection and normal fallback behaviour',
			'settings.dvConversionNativeDescription' => 'Force native DV7 and suppress DV conversion retry',
			'settings.dvConversionDv81Description' => 'Force inline RPU conversion to Dolby Vision profile 8.1',
			'settings.dvConversionHevcStripDescription' => 'Strip Dolby Vision RPU/EL layers and present plain HEVC',
			'settings.requireProfileSelectionOnOpen' => 'Ask for profile on app open',
			'settings.requireProfileSelectionOnOpenDescription' => 'Show profile selection every time the app is opened',
			'settings.forceTvMode' => 'Force TV mode',
			'settings.forceTvModeDescription' => 'Force TV layout. For devices that don\'t auto-detect. Requires restart.',
			'settings.startInFullscreen' => 'Start in fullscreen',
			'settings.startInFullscreenDescription' => 'Open Scrunchee in fullscreen mode at launch',
			'settings.exitFullscreenOnPlayerClose' => 'Exit fullscreen on player close',
			'settings.exitFullscreenOnPlayerCloseDescription' => 'Automatically exit fullscreen when closing the video player',
			'settings.autoHidePerformanceOverlay' => 'Auto-hide performance overlay',
			'settings.autoHidePerformanceOverlayDescription' => 'Fade the performance overlay with the playback controls',
			'settings.showNavBarLabels' => 'Show navigation bar labels',
			'settings.showNavBarLabelsDescription' => 'Display text labels under navigation bar icons',
			'settings.startupSection' => 'Startup section',
			'settings.startupSectionDescription' => 'Choose which section Scrunchee opens to when it starts',
			'settings.reorderNavTabs' => 'Reorder navigation tabs',
			'settings.reorderNavTabsDescription' => 'Change the order of Libraries, Live TV, Discovery, Search, and Downloads',
			'settings.liveTvDefaultFavorites' => 'Default to favourite channels',
			'settings.liveTvDefaultFavoritesDescription' => 'Show only favourite channels when opening Live TV',
			'settings.display' => 'Display',
			'settings.displayGroupThemeLanguage' => 'Theme & language',
			'settings.displayGroupCardsLayout' => 'Cards & layout',
			'settings.displayGroupStartup' => 'Startup',
			'settings.displayDescription' => 'Language, card sizes, layout and poster options',
			'settings.homeScreen' => 'Home screen',
			'settings.homeScreenDescription' => 'Hero carousel, continue watching, and home hub options',
			'settings.navigation' => 'Navigation',
			'settings.navigationDescription' => 'Startup section, sidebar, and library navigation options',
			'settings.window' => 'Window',
			'settings.windowDescription' => 'Fullscreen and window behaviour',
			'settings.content' => 'Content',
			'settings.contentDescription' => 'Live TV, spoilers, and episode/profile behaviour',
			'settings.player' => 'Player',
			'settings.playerDescription' => 'Playback engine, hardware decoding, and quality options',
			'settings.subtitlesAndConfig' => 'Subtitles & configuration',
			'settings.subtitlesAndConfigDescription' => 'Subtitle styling and advanced mpv configuration',
			'settings.seekAndTiming' => 'Seek & timing',
			'settings.seekAndTimingDescription' => 'Skip durations, resume rewind, sleep timer, and volume',
			'settings.behavior' => 'Behaviour',
			'settings.behaviorDescription' => 'Companion remote and other playback behaviour',
			'settings.autoSkipDescription' => 'Automatically skip intros and credits',
			'settings.seasonalContent' => 'Seasonal content',
			'settings.seasonalRows' => 'Seasonal rows',
			'settings.seasonalRowsDescription' => 'During a season such as Halloween or Christmas, Home and Discovery show its titles.',
			'settings.seasonalRequestRows' => 'Seasonal rows to request',
			'settings.seasonalRequestRowsDescription' => 'Show the season\'s titles to request on Home, even with Seerr rows turned off.',
			'settings.seasonalEffects' => 'Seasonal effects',
			'settings.seasonalEffectsDescription' => 'Snow, cobwebs, confetti and more over Home and Discovery while a season is on',
			'settings.traktClientId' => 'Trakt client ID',
			'settings.traktClientIdDescription' => 'From your own Trakt app at trakt.tv/oauth/applications. Needed to sign in to Trakt.',
			'settings.traktClientIdHint' => 'Paste your Trakt client ID',
			'settings.traktClientSecret' => 'Trakt client secret',
			'settings.traktClientSecretDescription' => 'The secret of the same Trakt app. Needed to sign in to Trakt.',
			'settings.traktClientSecretHint' => 'Paste your Trakt client secret',
			'settings.simklClientId' => 'Simkl client ID',
			'settings.simklClientIdDescription' => 'From your own Simkl app at simkl.com/settings/developer. Needed to sign in to Simkl.',
			'settings.simklClientIdHint' => 'Paste your Simkl client ID',
			'settings.updateSources' => 'Update sources',
			'settings.updateSourcesDescription' => 'Where Stable, Beta and Pre-release updates come from',
			'settings.updateSourcesStable' => 'Stable',
			'settings.updateSourcesStableNote' => 'Stable releases come from the Scrunchee GitHub repository.',
			'settings.updateSourcesBeta' => 'Beta (minor releases)',
			'settings.betaFromForgejo' => 'Use Forgejo for Beta',
			'settings.betaFromForgejoDescription' => 'Off: Beta comes from GitHub. On: from your Forgejo server.',
			'settings.updateSourcesPrerelease' => 'Pre-release',
			'settings.updateSourcesPrereleaseNote' => 'Pre-release builds always come from Forgejo, never from GitHub.',
			'settings.updateSourcesForgejo' => 'Forgejo server',
			'settings.trackerApps' => 'Tracker apps',
			'settings.areaLookAndFeel' => 'Look & feel',
			'settings.areaLookAndFeelDescription' => 'How Scrunchee looks: theme, posters, cards and the window.',
			'settings.areaHomeNavigation' => 'Home and navigation',
			'settings.areaHomeNavigationDescription' => 'What the home screen shows and how you move around the app.',
			'settings.areaPlayback' => 'Playback',
			'settings.areaPlaybackDescription' => 'The player, subtitles, skipping and the controls you play with.',
			'settings.areaDownloads' => 'Downloads',
			'settings.areaDownloadsDescription' => 'Saving videos to watch offline.',
			'settings.areaAccounts' => 'Accounts and services',
			'settings.areaAccountsDescription' => 'Your servers, profiles, requests, trackers and comments.',
			'settings.areaServer' => 'Server settings',
			'settings.areaServerDescription' => 'Settings your Scrunchee plugin controls for you.',
			'settings.areaUpdatesAbout' => 'Updates and about',
			'settings.areaUpdatesAboutDescription' => 'Keep the app up to date and see what version you have.',
			'settings.areaAdvanced' => 'Advanced',
			'settings.areaAdvancedDescription' => 'Logs, backups, cache and resetting. For fixing things.',
			'settings.sectionAppearance' => 'Appearance',
			'settings.sectionAppearanceDescription' => 'Colours, layout and how items are drawn.',
			'settings.sectionLibrary' => 'Library',
			'settings.sectionLibraryDescription' => 'How titles are shown and labelled.',
			'settings.sectionHomeScreen' => 'Home screen',
			'settings.sectionHomeScreenDescription' => 'The rows and start-up choices on the home screen.',
			'settings.sectionMoving' => 'Moving around',
			'settings.sectionMovingDescription' => 'Menus, tabs and the sidebar.',
			'settings.sectionPlayer' => 'Player',
			'settings.sectionPlayerDescription' => 'How video plays.',
			'settings.sectionSubtitles' => 'Subtitles',
			'settings.sectionSubtitlesDescription' => 'Subtitle look and language.',
			'settings.sectionControls' => 'Controls and skipping',
			'settings.sectionControlsDescription' => 'Seeking, auto-skip and keys.',
			'settings.sectionServers' => 'Servers and people',
			'settings.sectionServersDescription' => 'Where your media comes from and who is using the app.',
			'settings.sectionRequests' => 'Requests and tracking',
			'settings.sectionRequestsDescription' => 'Ask for new titles and keep your watch history in sync.',
			'settings.sectionKeys' => 'Keys',
			'settings.sectionKeysDescription' => 'Keys other services need to work with Scrunchee.',
			'settings.sectionUpdates' => 'Updates',
			'settings.sectionUpdatesDescription' => 'Where new versions come from.',
			'settings.sectionAbout' => 'About',
			'settings.sectionAboutDescription' => 'Version and licences.',
			'settings.settingsSearchHint' => 'Search settings',
			'settings.settingsSearchNone' => ({required Object query}) => 'No settings match "${query}".',
			'settings.settingsSearchResultIn' => ({required Object area}) => 'In ${area}',
			'settings.apiKeys' => 'API keys',
			'settings.apiKeysDescription' => 'Keys for TMDB and the Trakt and Simkl apps.',
			'settings.themeSummaryHint' => 'Light or dark, colours and depth',
			'settings.apiKeysScreenDescription' => 'Keys for other services. Leave blank unless you were given one.',
			'settings.apiKeysTmdb' => 'TMDB',
			'settings.apiKeysTmdbDescription' => 'Used for comments, ratings and artwork details.',
			'settings.trackerAppsDescription' => 'The app keys for the trackers you have switched on.',
			'settings.displayGroupLanguage' => 'Language',
			'settings.displayGroupLanguageDescription' => 'The language the app\'s own menus and buttons use.',
			'settings.managedByPluginPageDescription' => 'Settings Scrunchee Sync on your server sets for you. They\'re hidden elsewhere; turn one on to set it yourself.',
			'settings.scrobMissingTitle' => 'Not on this Scrob server',
			'settings.scrobMissingDescription' => 'Some features need the Scrunchee version of Scrob. This server doesn\'t have it, so they\'re hidden.',
			'settings.scrobMissingRecommendations' => 'Picked for you',
			'settings.scrobMissingRecommendationsDescription' => 'Recommendations from what you watch and rate.',
			'settings.scrobMissingWatchedIds' => 'Hide titles you\'ve watched',
			'settings.scrobMissingWatchedIdsDescription' => 'Keeps what you\'ve already seen out of Discovery.',
			'settings.scrobMissingWatchers' => 'Watched by',
			'settings.scrobMissingWatchersDescription' => 'Which of your friends watched a title.',
			'settings.scrobMissingFriendRatings' => 'Friends\' ratings',
			'settings.scrobMissingFriendRatingsDescription' => 'A friend\'s rating next to a title.',
			'settings.scrobMissingFollowLists' => 'Your full friends list',
			'settings.scrobMissingFollowListsDescription' => 'Without it only your first eight friends appear.',
			'settings.scrobMissingCommentWrite' => 'Posting comments to Scrob',
			'settings.scrobMissingCommentWriteDescription' => 'Writing, editing and deleting comments.',
			'settings.scrobMissingCheckAgain' => 'Check again',
			'settings.scrobMissingCheckAgainDescription' => 'Ask this server again which of these it has, for example after updating it.',
			'settings.scrobMissingGetFork' => 'Get the Scrunchee fork of Scrob',
			'settings.scrobMissingGetForkDescription' => 'Adds these features to Scrob; everything else stays the same.',
			'settings.displayGroupStartupDescription' => 'What happens when the app opens.',
			'settings.splashScreenOptions' => 'Logo length',
			'settings.splashScreenOptionsDescription' => 'How long the animated logo plays at start-up.',
			'settings.downloadsChunkedTitle' => 'Faster downloads',
			'settings.downloadsChunkedDescription' => 'Download in several parts at once. Helps with slow servers.',
			'settings.downloadsChunkedOptions' => 'Chunks',
			'settings.downloadsChunkedOptionsDescription' => 'How many parts a download is split into.',
			'settings.clockSection' => 'Clock',
			'settings.clockSectionDescription' => 'Show the time on the home screen.',
			'settings.clockOptions' => 'Clock format',
			'settings.clockOptionsDescription' => 'How the time is written.',
			'settings.companionRemoteSection' => 'Send to and Remote',
			'settings.companionRemoteSectionDescription' => 'Control this device from another one, or play something here from another device.',
			'settings.companionRemoteOptions' => 'Receiving',
			'settings.companionRemoteOptionsDescription' => 'Let other devices play on this one.',
			'settings.badgesSection' => 'Badges',
			'settings.badgesSectionDescription' => 'A small icon on posters that shows where a title comes from.',
			'settings.badgePositionSection' => 'Badge position',
			'settings.badgePositionSectionDescription' => 'Which corner of the poster the badge sits in.',
			'settings.autoSkipSection' => 'Skipping',
			'settings.autoSkipSectionDescription' => 'Skip intros and credits on their own.',
			'settings.autoSkipFineTuning' => 'Fine tuning',
			'settings.autoSkipFineTuningDescription' => 'When skipping happens and how the intro and credits are found.',
			'settings.seerrHomeSection' => 'Home screen',
			'settings.seerrHomeSectionDescription' => 'Where Seerr\'s trending and request rows show on the home screen.',
			'settings.seerrHeroSection' => 'Home hero',
			'settings.seerrHeroSectionDescription' => 'Show Seerr\'s trending titles in the big carousel at the top of the home screen.',
			'settings.seerrHeroOptions' => 'Titles in the hero',
			'settings.seerrHeroOptionsDescription' => 'How many movies and shows join the carousel.',
			'settings.seerrRequestButtonsSection' => 'Request buttons',
			'settings.seerrRequestButtonsSectionDescription' => 'What the request buttons are called.',
			'settings.commentsScrobSection' => 'Scrob',
			'settings.commentsScrobSectionDescription' => 'The Scrob server these switches use is set up under Trackers.',
			'settings.commentsScrobConnection' => 'Scrob connection',
			'settings.commentsScrobConnectionDescription' => 'Server address and API key, under Trackers',
			'search.hint' => 'Search movies, shows, people',
			'search.recentSearches' => 'Recent searches',
			'search.newInLibrary' => 'New in library',
			'search.trendingMovies' => 'Trending movies',
			'search.trendingTv' => 'Trending TV',
			'search.tryDifferentTerm' => 'Try a different search term',
			'search.noPeopleFound' => 'No people match this search',
			'search.noDiscoverFound' => 'Nothing to request matches this search',
			'search.searchYourMedia' => 'Search your media',
			'search.enterTitleActorOrKeyword' => 'Enter a title, actor, or keyword',
			'search.loadMoreResults' => 'Load more results',
			'search.people' => 'People',
			'search.categoryAll' => 'All',
			'search.categoryMovies' => 'Movies',
			'search.categoryTv' => 'TV shows',
			'search.categoryDiscover' => 'Discover',
			'search.themeInLibrary' => ({required Object theme}) => '${theme} in your library',
			'search.themeToRequest' => ({required Object theme}) => '${theme} to request',
			'search.themeMovies' => ({required Object theme}) => '${theme} movies',
			'search.themeShows' => ({required Object theme}) => '${theme} shows',
			'search.voiceSearch' => 'Search by voice',
			'search.listening' => 'Listening…',
			'search.voiceUnavailable' => 'Voice search isn’t available on this device',
			'hotkeys.setShortcutFor' => ({required Object actionName}) => 'Set shortcut for ${actionName}',
			'hotkeys.clearShortcut' => 'Clear shortcut',
			'hotkeys.noShortcutSet' => 'No shortcut set',
			'hotkeys.currentShortcut' => 'Current shortcut:',
			'hotkeys.actions.playPause' => 'Play/pause',
			'hotkeys.actions.volumeUp' => 'Volume up',
			'hotkeys.actions.volumeDown' => 'Volume down',
			'hotkeys.actions.seekForward' => ({required Object seconds}) => 'Seek forward (${seconds}s)',
			'hotkeys.actions.seekBackward' => ({required Object seconds}) => 'Seek backward (${seconds}s)',
			'hotkeys.actions.fullscreenToggle' => 'Toggle fullscreen',
			'hotkeys.actions.muteToggle' => 'Toggle mute',
			'hotkeys.actions.subtitleToggle' => 'Toggle subtitles',
			'hotkeys.actions.audioTrackNext' => 'Next audio track',
			'hotkeys.actions.subtitleTrackNext' => 'Next subtitle track',
			'hotkeys.actions.chapterNext' => 'Next chapter',
			'hotkeys.actions.chapterPrevious' => 'Previous chapter',
			'hotkeys.actions.episodeNext' => 'Next episode',
			'hotkeys.actions.episodePrevious' => 'Previous episode',
			'hotkeys.actions.speedIncrease' => 'Increase speed',
			'hotkeys.actions.speedDecrease' => 'Decrease speed',
			'hotkeys.actions.speedReset' => 'Reset speed',
			'hotkeys.actions.zoomIn' => 'Zoom in',
			'hotkeys.actions.zoomOut' => 'Zoom out',
			'hotkeys.actions.zoomReset' => 'Reset zoom',
			'hotkeys.actions.subSeekNext' => 'Seek to next subtitle',
			'hotkeys.actions.subSeekPrev' => 'Seek to previous subtitle',
			'hotkeys.actions.shaderToggle' => 'Toggle shaders',
			'hotkeys.actions.skipMarker' => 'Skip intro/credits',
			'hotkeys.actions.screenshot' => 'Take screenshot',
			'fileInfo.title' => 'File info',
			'fileInfo.video' => 'Video',
			'fileInfo.audio' => 'Audio',
			'fileInfo.file' => 'File',
			'fileInfo.advanced' => 'Advanced',
			'fileInfo.codec' => 'Codec',
			'fileInfo.resolution' => 'Resolution',
			'fileInfo.bitrate' => 'Bitrate',
			'fileInfo.frameRate' => 'Frame rate',
			'fileInfo.aspectRatio' => 'Aspect ratio',
			'fileInfo.profile' => 'Profile',
			'fileInfo.bitDepth' => 'Bit depth',
			'fileInfo.colorSpace' => 'Colour space',
			'fileInfo.colorRange' => 'Colour range',
			'fileInfo.colorPrimaries' => 'Colour primaries',
			'fileInfo.chromaSubsampling' => 'Chroma subsampling',
			'fileInfo.channels' => 'Channels',
			'fileInfo.subtitles' => 'Subtitles',
			'fileInfo.overallBitrate' => 'Overall bitrate',
			'fileInfo.path' => 'Path',
			'fileInfo.size' => 'Size',
			'fileInfo.container' => 'Container',
			'fileInfo.duration' => 'Duration',
			'fileInfo.optimizedForStreaming' => 'Optimised for streaming',
			'fileInfo.has64bitOffsets' => '64-bit offsets',
			'landing.inLibrary' => 'In your library',
			'landing.popular' => 'Popular',
			'landing.topRated' => 'Top rated',
			'landing.newReleases' => 'New releases',
			'landing.comingSoon' => 'Coming soon',
			'landing.knownFor' => 'Known for',
			'landing.movies' => 'Movies',
			'landing.tv' => 'TV shows',
			'landing.crew' => 'Directed & crew',
			'landing.empty' => 'Nothing to show here yet.',
			'landing.rowOf' => ({required Object row, required Object name}) => '${row} · ${name}',
			'discoverGrid.sort.popularity' => 'Popularity',
			'discoverGrid.sort.rating' => 'Rating',
			'discoverGrid.sort.releaseDate' => 'Release date',
			'discoverGrid.filter.decade' => 'Decade',
			'discoverGrid.filter.decadeValue' => ({required Object decade}) => '${decade}s',
			'discoverGrid.filter.older' => 'Before 1980',
			'discoverGrid.filter.ageRating' => 'Age rating',
			'discoverGrid.filter.ratingUpTo' => ({required Object rating}) => 'Up to ${rating}',
			'discoverGrid.filter.runtime' => 'Runtime',
			'discoverGrid.filter.movieShort' => 'Under 90 min',
			'discoverGrid.filter.movieMedium' => '90 min to 2 hours',
			'discoverGrid.filter.movieLong' => 'Over 2 hours',
			'discoverGrid.filter.tvShort' => 'Episodes under 30 min',
			'discoverGrid.filter.tvMedium' => 'Episodes 30 to 60 min',
			'discoverGrid.filter.tvLong' => 'Episodes over an hour',
			'discoverGrid.filter.score' => 'Minimum rating',
			'discoverGrid.filter.scoreValue' => ({required Object score}) => 'Rated ${score} or higher',
			'discoverGrid.filter.genre' => 'Genre',
			'discoverGrid.filter.watched' => 'Watched',
			'discoverGrid.filter.notWatched' => 'Not watched',
			'discoverGrid.filter.watchedOnly' => 'Watched',
			'discoverGrid.noMatches' => 'Nothing matches these filters.',
			'fixVersion.reasonPrompt' => 'What\'s wrong with this version?',
			'fixVersion.reason.wontPlay' => 'Won\'t play',
			'fixVersion.reason.badQuality' => 'Bad video quality',
			'fixVersion.reason.wrongLanguage' => 'Wrong language',
			'fixVersion.reason.badAudioOrSubs' => 'Bad audio or subtitles',
			'fixVersion.confirmTitle' => 'Replace this file?',
			'fixVersion.confirmMessage' => 'The file is deleted now and its release is blocked, then a different release is searched for. Nothing plays until one is found, which can take a while.',
			'fixVersion.confirmButton' => 'Replace',
			'fixVersion.working' => 'Replacing this version…\nBlocking the old release, deleting the file, and starting a new search. This can take a minute or two.',
			'fixVersion.started' => ({required Object title}) => 'Finding a better version of ${title}…',
			'fixVersion.startedNoBlocklist' => ({required Object title}) => 'Finding a better version of ${title}… The old release couldn\'t be blocked, so it may come back.',
			'fixVersion.failed' => ({required Object reason}) => 'Couldn\'t fix this version: ${reason}',
			'fixVersion.ready' => ({required Object title}) => 'A better version of ${title} is ready',
			'mediaMenu.markAsWatched' => 'Mark as watched',
			'mediaMenu.markAsUnwatched' => 'Mark as unwatched',
			'mediaMenu.removeFromContinueWatching' => 'Remove from Continue watching',
			'mediaMenu.viewDetails' => 'View details',
			'mediaMenu.goToSeries' => 'Go to series',
			'mediaMenu.goToShow' => 'Go to TV show',
			'mediaMenu.goToMovie' => 'Go to movie details',
			'mediaMenu.shufflePlay' => 'Shuffle play',
			'mediaMenu.shuffleNotAvailableOffline' => 'Shuffle not available offline',
			'mediaMenu.fileInfo' => 'File info',
			'mediaMenu.fixVersion' => 'Fix this version',
			'mediaMenu.deleteFromServer' => 'Delete from server',
			'mediaMenu.confirmDelete' => 'Delete this media and its files from your server?',
			'mediaMenu.deleteMultipleWarning' => 'This includes all episodes and their files.',
			'mediaMenu.mediaDeletedSuccessfully' => 'Media item deleted successfully',
			'mediaMenu.mediaFailedToDelete' => 'Failed to delete media item',
			'mediaMenu.rate' => 'Rate',
			'mediaMenu.playFromBeginning' => 'Play from beginning',
			'mediaMenu.playVersion' => 'Play Version...',
			'mediaMenu.notInterested' => 'Not interested',
			'mediaMenu.interestedAgain' => 'Interested again',
			'rateSheet.title' => 'Rate',
			'rateSheet.server' => 'Server',
			'rateSheet.starValue' => ({required Object rating}) => '${rating} / 5',
			'rateSheet.scoreValue' => ({required Object score}) => '${score} / 10',
			'rateSheet.setScore' => 'Set a score',
			'rateSheet.favorite' => 'Favourite',
			'rateSheet.favorited' => 'Favourited',
			'rateSheet.saved' => 'Saved',
			'rateSheet.notAvailable' => 'No match found',
			'rateSheet.noConnectedTrackers' => 'Connect a tracker in Settings to rate there.',
			'accessibility.mediaCardMovie' => ({required Object title}) => '${title}, movie',
			'accessibility.mediaCardShow' => ({required Object title}) => '${title}, TV show',
			'accessibility.mediaCardEpisode' => ({required Object title, required Object episodeInfo}) => '${title}, ${episodeInfo}',
			'accessibility.mediaCardSeason' => ({required Object title, required Object seasonInfo}) => '${title}, ${seasonInfo}',
			'accessibility.mediaCardWatched' => 'watched',
			'accessibility.mediaCardPartiallyWatched' => ({required Object percent}) => '${percent} percent watched',
			'accessibility.mediaCardUnwatched' => 'unwatched',
			'accessibility.tapToPlay' => 'Tap to play',
			'accessibility.tapForDetails' => 'Tap for details',
			'tooltips.shufflePlay' => 'Shuffle play',
			'tooltips.playTrailer' => 'Play trailer',
			'tooltips.markAsWatched' => 'Mark as watched',
			'tooltips.markAsUnwatched' => 'Mark as unwatched',
			'tooltips.moreOptions' => 'More options',
			'videoControls.goToShow' => 'Go to TV show',
			'videoControls.goToMovie' => 'Go to movie details',
			'videoControls.audioLabel' => 'Audio',
			'videoControls.subtitlesLabel' => 'Subtitles',
			'videoControls.resetToZero' => 'Reset to 0ms',
			'videoControls.addTime' => ({required Object amount, required Object unit}) => '+${amount}${unit}',
			'videoControls.minusTime' => ({required Object amount, required Object unit}) => '-${amount}${unit}',
			'videoControls.playsLater' => ({required Object label}) => '${label} plays later',
			'videoControls.playsEarlier' => ({required Object label}) => '${label} plays earlier',
			'videoControls.noOffset' => 'No offset',
			'videoControls.letterbox' => 'Letterbox',
			'videoControls.fillScreen' => 'Fill screen',
			'videoControls.stretch' => 'Stretch',
			'videoControls.lockRotation' => 'Lock rotation',
			'videoControls.unlockRotation' => 'Unlock rotation',
			'videoControls.timerActive' => 'Timer active',
			'videoControls.playbackWillPauseIn' => ({required Object duration}) => 'Playback will pause in ${duration}',
			'videoControls.sleepTimerEndOfVideo' => 'End of current video',
			'videoControls.sleepTimerStopAtHeader' => 'Stop at',
			'videoControls.sleepTimerDurationHeader' => 'Timer',
			'videoControls.playbackWillPauseAtEnd' => 'Playback will pause at the end of this video',
			'videoControls.stillWatching' => 'Still watching?',
			'videoControls.pausingIn' => ({required Object seconds}) => 'Pausing in ${seconds}s',
			'videoControls.continueWatching' => 'Continue',
			'videoControls.autoPlayNext' => 'Auto-play next',
			'videoControls.playNext' => 'Play next',
			'videoControls.playButton' => 'Play',
			'videoControls.pauseButton' => 'Pause',
			'videoControls.seekBackwardButton' => ({required Object seconds}) => 'Seek backward ${seconds} seconds',
			'videoControls.seekForwardButton' => ({required Object seconds}) => 'Seek forward ${seconds} seconds',
			'videoControls.previousButton' => 'Previous episode',
			'videoControls.nextButton' => 'Next episode',
			'videoControls.nextEpisodeHeading' => 'Next episode',
			'videoControls.seasonEpisode' => ({required Object season, required Object episode}) => 'S${season}E${episode}',
			'videoControls.skipIntro' => 'Skip intro',
			'videoControls.skipCredits' => 'Skip credits',
			'videoControls.skipToNextEpisode' => 'Next episode',
			'videoControls.previousChapterButton' => 'Previous chapter',
			'videoControls.nextChapterButton' => 'Next chapter',
			'videoControls.muteButton' => 'Mute',
			'videoControls.unmuteButton' => 'Unmute',
			'videoControls.settingsButton' => 'Playback settings',
			'videoControls.tracksButton' => 'Audio & subtitles',
			'videoControls.chaptersButton' => 'Chapters',
			'videoControls.versionsButton' => 'Video versions',
			'videoControls.versionQualityButton' => 'Version & quality',
			'videoControls.versionColumnHeader' => 'Version',
			'videoControls.qualityColumnHeader' => 'Quality',
			'videoControls.qualityOriginal' => 'Original',
			'videoControls.qualityPresetLabel' => ({required Object resolution, required Object bitrate}) => '${resolution}p ${bitrate} Mbps',
			'videoControls.qualityBandwidthEstimate' => ({required Object bitrate}) => '~${bitrate} Mbps',
			'videoControls.transcodeUnavailableFallback' => 'Transcoding unavailable — playing original quality',
			'videoControls.pipButton' => 'Picture-in-Picture mode',
			'videoControls.aspectRatioButton' => 'Aspect ratio',
			'videoControls.ambientLighting' => 'Ambient lighting',
			'videoControls.fullscreenButton' => 'Enter fullscreen',
			'videoControls.exitFullscreenButton' => 'Exit fullscreen',
			'videoControls.alwaysOnTopButton' => 'Always on top',
			'videoControls.rotationLockButton' => 'Rotation lock',
			'videoControls.lockScreen' => 'Lock screen',
			'videoControls.screenLockButton' => 'Screen lock',
			'videoControls.longPressToUnlock' => 'Long press to unlock',
			'videoControls.timelineSlider' => 'Video timeline',
			'videoControls.volumeSlider' => 'Volume level',
			'videoControls.endsAt' => ({required Object time}) => 'Ends at ${time}',
			'videoControls.pipActive' => 'Playing in Picture-in-Picture',
			'videoControls.pipFailed' => 'Picture-in-picture failed to start',
			'videoControls.screenshotSaved' => 'Screenshot saved',
			'videoControls.zoomPercent' => ({required Object percent}) => 'Zoom ${percent}%',
			'videoControls.pipErrors.androidVersion' => 'Requires Android 8.0 or newer',
			'videoControls.pipErrors.iosVersion' => 'Requires iOS 15.0 or newer',
			'videoControls.pipErrors.permissionDisabled' => 'Picture-in-picture is disabled. Enable it in system settings.',
			'videoControls.pipErrors.notSupported' => 'Device doesn\'t support picture-in-picture mode',
			'videoControls.pipErrors.voSwitchFailed' => 'Failed to switch video output for picture-in-picture',
			'videoControls.pipErrors.failed' => 'Picture-in-picture failed to start',
			'videoControls.pipErrors.unknown' => ({required Object error}) => 'An error occurred: ${error}',
			'videoControls.chapters' => 'Chapters',
			'videoControls.noChaptersAvailable' => 'No chapters available',
			'videoControls.queue' => 'Queue',
			'videoControls.noQueueItems' => 'No items in queue',
			'videoControls.searchSubtitles' => 'Search subtitles',
			'videoControls.language' => 'Language',
			'videoControls.noSubtitlesFound' => 'No subtitles found',
			'videoControls.downloadedSubtitle' => 'Downloaded',
			'videoControls.noSubtitlesAvailable' => 'No subtitles available',
			'videoControls.noAudioTracksAvailable' => 'No audio tracks available',
			'videoControls.noTracksAvailable' => 'No tracks available',
			'videoControls.subtitleDownloaded' => 'Subtitle downloaded',
			'videoControls.subtitleDownloadFailed' => 'Failed to download subtitle',
			'videoControls.searchLanguages' => 'Search languages...',
			'userStatus.admin' => 'Admin',
			'userStatus.restricted' => 'Restricted',
			'userStatus.protected' => 'Protected',
			'userStatus.current' => 'CURRENT',
			'messages.markedAsWatched' => 'Marked as watched',
			'messages.markedAsUnwatched' => 'Marked as unwatched',
			'messages.markedAsWatchedOffline' => 'Marked as watched (will sync when online)',
			'messages.markedAsUnwatchedOffline' => 'Marked as unwatched (will sync when online)',
			'messages.autoRemovedWatchedDownload' => ({required Object title}) => 'Auto-removed: ${title}',
			'messages.removedFromContinueWatching' => 'Removed from Continue watching',
			'messages.errorLoading' => ({required Object error}) => 'Error: ${error}',
			'messages.fileInfoNotAvailable' => 'File information not available',
			'messages.errorLoadingFileInfo' => ({required Object error}) => 'Error loading file info: ${error}',
			'messages.errorLoadingSeries' => 'Error loading series',
			'messages.musicNotSupported' => 'Music playback is not yet supported',
			'messages.noDescriptionAvailable' => 'No description available',
			'messages.noProfilesAvailable' => 'No profiles available',
			'messages.contactAdminForProfiles' => 'Contact your server administrator to add profiles',
			'messages.unableToDetermineLibrarySection' => 'Unable to determine library section for this item',
			'messages.logsCleared' => 'Logs cleared',
			'messages.logsCopied' => 'Logs copied to clipboard',
			'messages.noLogsAvailable' => 'No logs available',
			'messages.crashReportDeleted' => 'Crash report deleted',
			'messages.crashReportsCleared' => 'Crash reports cleared',
			'messages.logUploaded' => 'Log uploaded as a Forgejo issue',
			'messages.forgejoNotConfigured' => 'Set up a Forgejo server in Settings → Updates first',
			'messages.libraryScanning' => ({required Object title}) => 'Scanning "${title}"...',
			'messages.libraryScanStarted' => ({required Object title}) => 'Library scan started for "${title}"',
			'messages.libraryScanFailed' => ({required Object error}) => 'Failed to scan library: ${error}',
			_ => null,
		} ?? switch (path) {
			'messages.metadataRefreshing' => ({required Object title}) => 'Refreshing metadata for "${title}"...',
			'messages.metadataRefreshStarted' => ({required Object title}) => 'Metadata refresh started for "${title}"',
			'messages.metadataRefreshFailed' => ({required Object error}) => 'Failed to refresh metadata: ${error}',
			'messages.logoutConfirm' => 'Are you sure you want to logout?',
			'messages.noSeasonsFound' => 'No seasons found',
			'messages.seasonsLoadFailed' => 'Couldn\'t load seasons',
			'messages.noEpisodesFound' => 'No episodes found in first season',
			'messages.noEpisodesFoundGeneral' => 'No episodes found',
			'messages.episodesLoadFailed' => 'Couldn\'t load episodes',
			'messages.noResultsFound' => 'No results found',
			'messages.sleepTimerSet' => ({required Object label}) => 'Sleep timer set for ${label}',
			'messages.noItemsAvailable' => 'No items available',
			'messages.failedToCreatePlayQueueNoItems' => 'Failed to create play queue - no items',
			'messages.failedPlayback' => ({required Object action, required Object error}) => 'Failed to ${action}: ${error}',
			'messages.switchingToCompatiblePlayer' => 'Switching to compatible player...',
			'messages.serverLimitTitle' => 'Playback failed',
			'messages.serverLimitBody' => 'Server error (HTTP 500). A bandwidth/transcoding limit likely rejected this session. Ask the owner to adjust it.',
			'subtitlingStyling.text' => 'Text',
			'subtitlingStyling.border' => 'Border',
			'subtitlingStyling.background' => 'Background',
			'subtitlingStyling.fontSize' => 'Font size',
			'subtitlingStyling.textColor' => 'Text colour',
			'subtitlingStyling.borderSize' => 'Border size',
			'subtitlingStyling.borderColor' => 'Border colour',
			'subtitlingStyling.backgroundOpacity' => 'Background opacity',
			'subtitlingStyling.backgroundColor' => 'Background colour',
			'subtitlingStyling.position' => 'Position',
			'subtitlingStyling.assOverride' => 'ASS override',
			'subtitlingStyling.bold' => 'Bold',
			'subtitlingStyling.italic' => 'Italic',
			'subtitlingStyling.renderResolution' => 'Render resolution',
			'subtitlingStyling.renderResolutionScreen' => 'Screen resolution',
			'subtitlingStyling.renderResolutionVideo' => 'Video resolution',
			'subtitlingStyling.assOverrideNo' => 'No',
			'subtitlingStyling.assOverrideYes' => 'Yes',
			'subtitlingStyling.assOverrideScale' => 'Scale',
			'subtitlingStyling.assOverrideForce' => 'Force',
			'subtitlingStyling.assOverrideStrip' => 'Strip',
			'subtitlingStyling.positionTop' => 'Top',
			'subtitlingStyling.positionBottom' => 'Bottom',
			'subtitlingStyling.previewText' => 'This is how your subtitles will look',
			'subtitlingStyling.previewTextShort' => 'Subtitles',
			'subtitlingStyling.previewLabel' => 'Subtitle preview',
			'subtitlingStyling.previewNote' => 'Styled (ASS) subtitles may look different unless overridden.',
			'subtitlingStyling.reset' => 'Reset to defaults',
			'subtitlingStyling.resetConfirm' => 'Every setting on this page goes back to the app\'s default.',
			'subtitlingStyling.resetDone' => 'Subtitle styling reset.',
			'mpvConfig.title' => 'mpv.conf',
			'mpvConfig.description' => 'Advanced video player settings',
			'mpvConfig.presets' => 'Presets',
			'mpvConfig.noPresets' => 'No saved presets',
			'mpvConfig.saveAsPreset' => 'Save as Preset...',
			'mpvConfig.presetName' => 'Preset name',
			'mpvConfig.presetNameHint' => 'Enter a name for this preset',
			'mpvConfig.loadPreset' => 'Load',
			'mpvConfig.deletePreset' => 'Delete',
			'mpvConfig.presetSaved' => 'Preset saved',
			'mpvConfig.presetLoaded' => 'Preset loaded',
			'mpvConfig.presetDeleted' => 'Preset deleted',
			'mpvConfig.confirmDeletePreset' => 'Are you sure you want to delete this preset?',
			'mpvConfig.configPlaceholder' => 'gpu-api=vulkan\nhwdec=auto\n# comment',
			'dialog.confirmAction' => 'Confirm action',
			'profiles.addScruncheeProfile' => 'Add Scrunchee profile',
			'profiles.switchingProfile' => 'Switching profile…',
			'profiles.deleteThisProfileTitle' => 'Sign out of this profile?',
			'profiles.deleteThisProfileMessage' => ({required Object displayName}) => 'Signs ${displayName} out on this device and removes its downloads and settings here. Your Jellyfin account and server are not changed.',
			'profiles.active' => 'Active',
			'profiles.manage' => 'Manage',
			'profiles.delete' => 'Sign out',
			'profiles.signOut' => 'Sign out',
			'profiles.signOutPlexTitle' => 'Sign out of Plex?',
			'profiles.signOutPlexMessage' => ({required Object displayName}) => 'Remove ${displayName} and all Plex Home users? Sign back in anytime.',
			'profiles.signedOutPlex' => 'Signed out of Plex.',
			'profiles.signOutFailed' => 'Sign out failed.',
			'profiles.sectionTitle' => 'Profiles',
			'profiles.summarySingle' => 'Add profiles to mix managed users and local identities',
			'profiles.summaryMultipleWithActive' => ({required Object count, required Object activeName}) => '${count} profiles · active: ${activeName}',
			'profiles.summaryMultiple' => ({required Object count}) => '${count} profiles',
			'profiles.removeConnectionTitle' => 'Remove connection?',
			'profiles.removeConnectionMessage' => ({required Object displayName, required Object connectionLabel}) => 'Remove ${displayName}\'s access to ${connectionLabel}. Other profiles keep it.',
			'profiles.deleteProfileTitle' => 'Sign out of this profile?',
			'profiles.deleteProfileMessage' => ({required Object displayName}) => 'Signs ${displayName} out on this device and removes its downloads and settings here. Your Jellyfin account and server are not changed.',
			'profiles.profileNameLabel' => 'Profile name',
			'profiles.pinProtectionLabel' => 'PIN protection',
			'profiles.pinManagedByPlex' => 'PIN managed by Plex. Edit on plex.tv.',
			'profiles.noPinSetEditOnPlex' => 'No PIN set. To require one, edit the home user on plex.tv.',
			'profiles.pinManagedByJellyfin' => 'Asks for this user\'s Jellyfin password when one is set on your Jellyfin server.',
			'profiles.pinLocalHint' => 'This device asks for the PIN before switching to this profile. Your Jellyfin password is not changed.',
			'profiles.setPin' => 'Set PIN',
			'profiles.setPinTitle' => 'Set PIN',
			'profiles.confirmPinTitle' => 'Confirm PIN',
			'profiles.pinSet' => 'PIN set',
			'profiles.changePin' => 'Change',
			'profiles.removePin' => 'Remove',
			'profiles.connectionsLabel' => 'Connections',
			'profiles.add' => 'Add',
			'profiles.deleteProfileButton' => 'Sign out of this profile',
			'profiles.changePicture' => 'Change picture',
			'profiles.switchProfile' => 'Switch profile',
			'profiles.myProfile' => 'My profile',
			'profiles.removeAllAccounts' => 'Remove all accounts and profiles from this device',
			'profiles.removeAllAccountsDescription' => 'Signs every profile out on this device and returns to the sign-in screen.',
			'profiles.removeAllAccountsConfirm' => 'This removes every profile, server connection and saved setting from this device, then returns to the sign-in screen. Nothing is changed on your servers. To stop using one profile, sign out of just that profile instead.',
			'profiles.pictureChanged' => 'Profile picture changed.',
			'profiles.pictureChangeFailed' => ({required Object error}) => 'Couldn\'t change the picture: ${error}',
			'profiles.pictureUnsupportedType' => 'Pick a JPEG, PNG or WebP picture.',
			'profiles.nameFromAccount' => 'The name comes from your account and can\'t be changed here.',
			'profiles.noConnectionsHint' => 'No connections — add one to use this profile.',
			'profiles.noConnections' => 'No connections',
			'profiles.plexHomeAccount' => 'Plex Home account',
			'profiles.connectionDefault' => 'Default',
			'profiles.connectionAs' => ({required Object displayName}) => 'as ${displayName}',
			'profiles.makeDefault' => 'Make default',
			'profiles.removeConnection' => 'Remove',
			'profiles.profileRenamed' => 'Profile renamed.',
			'profiles.borrowAddTo' => ({required Object displayName}) => 'Add to ${displayName}',
			'profiles.borrowExplain' => 'Borrow another profile\'s connection. PIN-protected profiles require a PIN.',
			'profiles.borrowEmpty' => 'Nothing to borrow yet.',
			'profiles.borrowEmptySubtitle' => 'Connect Plex or Jellyfin to another profile first.',
			'profiles.borrowFromProfile' => ({required Object displayName}) => 'From ${displayName}',
			'profiles.borrowConnectionBorrowed' => 'Connection borrowed.',
			'profiles.borrowFailed' => 'Failed to borrow connection.',
			'profiles.incorrectPin' => 'Incorrect PIN.',
			'profiles.incorrectPinTryAgain' => 'Incorrect PIN. Please try again.',
			'profiles.sourceProfileMissingParentAccount' => 'Source profile is missing its parent account.',
			'profiles.failedToLoadHomeUsers' => 'Could not load your Plex Home users. Check your connection and try again.',
			'profiles.failedToVerifyPin' => 'Failed to verify PIN.',
			'profiles.newProfile' => 'New profile',
			'profiles.profileNameHint' => 'e.g. Guests, Kids, Family Room',
			'profiles.pinProtectionOptional' => 'PIN protection (optional)',
			'profiles.pinExplain' => '4-digit PIN required to switch profiles.',
			'profiles.continueButton' => 'Continue',
			'profiles.pinsDontMatch' => 'PINs don\'t match',
			'profiles.initializeServicesFailed' => 'Failed to initialise profile services',
			'connections.sectionTitle' => 'Server connection & profiles',
			'connections.addConnection' => 'Add connection',
			'connections.addConnectionSubtitleNoProfile' => 'Sign in with Plex or connect a Jellyfin server',
			'connections.addConnectionSubtitleScoped' => ({required Object displayName}) => 'Add to ${displayName}: Plex, Jellyfin, or another profile connection',
			'connections.sessionExpiredOne' => ({required Object name}) => 'Session expired for ${name}',
			'connections.sessionExpiredMany' => ({required Object count}) => 'Session expired for ${count} servers',
			'connections.signInAgain' => 'Sign in again',
			'connections.editJellyfinTitle' => 'Edit Jellyfin connection',
			'connections.editJellyfinIntro' => ({required Object serverName}) => 'Add or remove URLs for ${serverName}. Scrunchee will use the reachable URL with the lowest latency.',
			'discover.title' => 'Discover',
			'discover.switchProfile' => 'Switch profile',
			'discover.noContentAvailable' => 'No content available',
			'discover.addMediaToLibraries' => 'Add some media to your libraries',
			'discover.continueWatching' => 'Continue watching',
			'discover.continueWatchingIn' => ({required Object library}) => 'Continue watching in ${library}',
			'discover.nextUp' => 'Next up',
			'discover.nextUpIn' => ({required Object library}) => 'Next up in ${library}',
			'discover.recentlyAdded' => 'Recently added',
			'discover.recentlyAddedIn' => ({required Object library}) => 'Recently added in ${library}',
			'discover.unwatchedIn' => ({required Object library}) => 'Unwatched in ${library}',
			'discover.topRatedIn' => ({required Object library}) => 'Top rated in ${library}',
			'discover.favouritesIn' => ({required Object library}) => 'Favourites in ${library}',
			'discover.becauseYouWatched' => ({required Object title}) => 'Because you watched ${title}',
			'discover.becauseYouLiked' => ({required Object title}) => 'Because you liked ${title}',
			'discover.starring' => ({required Object name}) => 'Starring ${name}',
			'discover.directedBy' => ({required Object name}) => 'Directed by ${name}',
			'discover.playEpisode' => ({required Object season, required Object episode}) => 'S${season}E${episode}',
			'discover.playEpisodeLabel' => ({required Object episode}) => 'Play ${episode}',
			'discover.resumeEpisodeLabel' => ({required Object episode}) => 'Resume ${episode}',
			'discover.resumeTimeLeft' => ({required Object timeLeft}) => 'Resume · ${timeLeft}',
			'discover.resumeEpisodeTimeLeft' => ({required Object episode, required Object timeLeft}) => 'Resume ${episode} · ${timeLeft}',
			'discover.overview' => 'Overview',
			'discover.cast' => 'Cast',
			'discover.extras' => 'Trailers & extras',
			'discover.studio' => 'Studio',
			'discover.rating' => 'Rating',
			'discover.movie' => 'Movie',
			'discover.tvShow' => 'TV show',
			'discover.minutesLeft' => ({required Object minutes}) => '${minutes} min left',
			'discover.hoursLeft' => ({required Object hours}) => '${hours} h left',
			'discover.hoursMinutesLeft' => ({required Object hours, required Object minutes}) => '${hours} h ${minutes} min left',
			'discover.moreLikeThis' => 'More like this',
			'discover.hiddenNotInterested' => 'Hidden from Discovery',
			'discover.notInterestedScrobFailed' => 'Hidden from Discovery, but Scrob wasn\'t updated',
			'discover.watchedBy' => 'Watched by',
			'discover.watchedByMore' => ({required Object count}) => '+${count}',
			'errors.searchFailed' => ({required Object error}) => 'Search failed: ${error}',
			'errors.connectionTimeout' => ({required Object context}) => 'Connection timeout while loading ${context}',
			'errors.connectionFailed' => 'Unable to connect to media server',
			'errors.failedToLoad' => ({required Object context, required Object error}) => 'Failed to load ${context}: ${error}',
			'errors.noClientAvailable' => 'No client available',
			'errors.authenticationFailed' => ({required Object error}) => 'Authentication failed: ${error}',
			'errors.couldNotLaunchUrl' => 'Could not launch auth URL',
			'errors.pleaseEnterToken' => 'Please enter a token',
			'errors.invalidToken' => 'Invalid token',
			'errors.failedToVerifyToken' => ({required Object error}) => 'Failed to verify token: ${error}',
			'errors.failedToSwitchProfile' => ({required Object displayName}) => 'Failed to switch to ${displayName}',
			'errors.failedToDeleteProfile' => ({required Object displayName}) => 'Failed to delete ${displayName}',
			'errors.failedToRate' => 'Couldn\'t update rating',
			'libraries.title' => 'Libraries',
			'libraries.fallbackTitle' => 'Library',
			'libraries.scanLibraryFiles' => 'Scan library files',
			'libraries.scanLibrary' => 'Scan library',
			'libraries.scanForNewFiles' => 'Scan for new files',
			'libraries.scanChoiceTitle' => ({required Object title}) => 'Scan "${title}"',
			'libraries.scanModeScan' => 'Scan for new and changed files',
			'libraries.scanModeScanDescription' => 'Looks through this library\'s folders for files that were added, changed or removed.',
			'libraries.scanModeMetadata' => 'Refresh metadata',
			'libraries.scanModeMetadataDescription' => 'Scans, and also searches for missing metadata and images. Metadata you already have is kept.',
			'libraries.scanStarting' => 'Starting the scan…',
			'libraries.scanRunning' => 'Scanning your libraries for new files. You can close this — the scan carries on.',
			'libraries.scanAlreadyRunning' => 'A scan is already running. You can close this — it carries on.',
			'libraries.scanFinished' => 'Scan finished. New titles are in your libraries.',
			'libraries.scanCoolingDown' => ({required Object minutes}) => 'A scan ran recently. You can start another in ${minutes} min.',
			'libraries.scanFailed' => ({required Object reason}) => 'Couldn\'t start the scan: ${reason}',
			'libraries.analyze' => 'Analyse',
			'libraries.analyzeLibrary' => 'Analyse library',
			'libraries.refreshMetadata' => 'Refresh metadata',
			'libraries.emptyTrash' => 'Empty trash',
			'libraries.emptyingTrash' => ({required Object title}) => 'Emptying trash for "${title}"...',
			'libraries.trashEmptied' => ({required Object title}) => 'Trash emptied for "${title}"',
			'libraries.failedToEmptyTrash' => ({required Object error}) => 'Failed to empty trash: ${error}',
			'libraries.analyzing' => ({required Object title}) => 'Analysing "${title}"...',
			'libraries.analysisStarted' => ({required Object title}) => 'Analysis started for "${title}"',
			'libraries.failedToAnalyze' => ({required Object error}) => 'Failed to analyse library: ${error}',
			'libraries.noLibrariesFound' => 'No libraries found',
			'libraries.allLibrariesHidden' => 'All libraries are hidden',
			'libraries.hiddenLibrariesCount' => ({required Object count}) => 'Hidden libraries (${count})',
			'libraries.thisLibraryIsEmpty' => 'This library is empty',
			'libraries.noItemsMatchFilters' => 'No items match the active filters',
			'libraries.resetFilters' => 'Reset filters',
			'libraries.all' => 'All',
			'libraries.clearAll' => 'Clear all',
			'libraries.scanLibraryConfirm' => ({required Object title}) => 'Are you sure you want to scan "${title}"?',
			'libraries.analyzeLibraryConfirm' => ({required Object title}) => 'Are you sure you want to analyse "${title}"?',
			'libraries.refreshMetadataConfirm' => ({required Object title}) => 'Are you sure you want to refresh metadata for "${title}"?',
			'libraries.emptyTrashConfirm' => ({required Object title}) => 'Are you sure you want to empty trash for "${title}"?',
			'libraries.manageLibraries' => 'Manage libraries',
			'libraries.sort' => 'Sort',
			'libraries.sortBy' => 'Sort by',
			'libraries.filters' => 'Filters',
			'libraries.confirmActionMessage' => 'Are you sure you want to perform this action?',
			'libraries.showLibrary' => 'Show library',
			'libraries.hideLibrary' => 'Hide library',
			'libraries.libraryOptions' => 'Library options',
			'libraries.libraryTabSettings' => 'Library tabs',
			'libraries.tabOrderForLibrary' => ({required Object title}) => '${title} tabs',
			'libraries.customizeTabs' => 'Customise tabs',
			'libraries.tabOffGlobally' => 'Turned off globally',
			'libraries.resetToGlobalOrder' => 'Reset to global order',
			'libraries.content' => 'library content',
			'libraries.selectLibrary' => 'Select library',
			'libraries.filtersWithCount' => ({required Object count}) => 'Filters (${count})',
			'libraries.letterFilterActive' => ({required Object letter}) => 'Letter: ${letter}',
			'libraries.noRecommendations' => 'No recommendations available',
			'libraries.noCollections' => 'No collections in this library',
			'libraries.noGenres' => 'No genres found in this library',
			'libraries.noWatched' => 'No watched items in this library',
			'libraries.noFoldersFound' => 'No folders found',
			'libraries.folders' => 'folders',
			'libraries.tabs.recommended' => 'Recommended',
			'libraries.tabs.browse' => 'Browse',
			'libraries.tabs.genres' => 'Genres',
			'libraries.tabs.collections' => 'Collections',
			'libraries.tabs.playlists' => 'Playlists',
			'libraries.tabs.watched' => 'Watched',
			'libraries.groupings.title' => 'Grouping',
			'libraries.groupings.all' => 'All',
			'libraries.groupings.movies' => 'Movies',
			'libraries.groupings.shows' => 'TV shows',
			'libraries.groupings.seasons' => 'Seasons',
			'libraries.groupings.episodes' => 'Episodes',
			'libraries.groupings.folders' => 'Folders',
			'libraries.filterCategories.genre' => 'Genre',
			'libraries.filterCategories.year' => 'Year',
			'libraries.filterCategories.contentRating' => 'Content rating',
			'libraries.filterCategories.tag' => 'Tag',
			'libraries.filterCategories.unwatched' => 'Unwatched',
			'libraries.filterCategories.favorites' => 'Favourites',
			'libraries.sortLabels.title' => 'Title',
			'libraries.sortLabels.dateAdded' => 'Date added',
			'libraries.sortLabels.releaseDate' => 'Release date',
			'libraries.sortLabels.rating' => 'Rating',
			'libraries.sortLabels.communityRating' => 'Community rating',
			'libraries.sortLabels.criticRating' => 'Critic rating',
			'libraries.sortLabels.userRating' => 'User rating',
			'libraries.sortLabels.lastPlayed' => 'Last played',
			'libraries.sortLabels.datePlayed' => 'Date played',
			'libraries.sortLabels.playCount' => 'Play count',
			'libraries.sortLabels.productionYear' => 'Production year',
			'libraries.sortLabels.runtime' => 'Runtime',
			'libraries.sortLabels.officialRating' => 'Official rating',
			'libraries.sortLabels.premiereDate' => 'Premiere date',
			'libraries.sortLabels.startDate' => 'Start date',
			'libraries.sortLabels.airTime' => 'Air time',
			'libraries.sortLabels.studio' => 'Studio',
			'libraries.sortLabels.random' => 'Random',
			'libraries.sortLabels.dateShared' => 'Date shared',
			'libraries.sortLabels.latestEpisodeAirDate' => 'Latest episode air date',
			'libraries.sortLabels.lastEpisodeDateAdded' => 'Last episode date added',
			'about.title' => 'About',
			'about.openSourceLicenses' => 'Open source licences',
			'about.versionLabel' => ({required Object version}) => 'Version ${version}',
			'about.appDescription' => 'Your Jellyfin library and Seerr requests, on TV, phone and desktop',
			'about.viewLicensesDescription' => 'View licences of third-party libraries',
			'about.tmdbAttribution' => 'This product uses the TMDB API but is not endorsed or certified by TMDB.',
			'serverSelection.allServerConnectionsFailed' => 'Couldn\'t connect to any servers. Check your network.',
			'serverSelection.noServersFoundForAccount' => ({required Object username, required Object email}) => 'No servers found for ${username} (${email})',
			'serverSelection.failedToLoadServers' => ({required Object error}) => 'Failed to load servers: ${error}',
			'hubDetail.title' => 'Title',
			'hubDetail.releaseYear' => 'Release year',
			'hubDetail.dateAdded' => 'Date added',
			'hubDetail.rating' => 'Rating',
			'hubDetail.noItemsFound' => 'No items found',
			'logs.clearLogs' => 'Clear logs',
			'logs.copyLogs' => 'Copy logs',
			'logs.shareLogs' => 'Share logs',
			'logs.crashReports' => 'Crash reports',
			'logs.viewCrashReport' => 'Crash report',
			'logs.shareCrashReport' => 'Share crash report',
			'logs.deleteCrashReport' => 'Delete crash report',
			'logs.clearCrashReports' => 'Clear crash reports',
			'logs.uploadLog' => 'Upload to Forgejo',
			'licenses.relatedPackages' => 'Related packages',
			'licenses.license' => 'Licence',
			'licenses.licenseNumber' => ({required Object number}) => 'Licence ${number}',
			'licenses.licensesCount' => ({required Object count}) => '${count} licences',
			'navigation.libraries' => 'Libraries',
			'navigation.downloads' => 'Downloads',
			'navigation.liveTv' => 'Live TV',
			'navigation.discovery' => 'Discovery',
			'navigation.social' => 'Social',
			'navigation.tabOrderSheetTitle' => 'Navigation tab order',
			'navigation.resetToDefaultOrder' => 'Reset to default order',
			'liveTv.title' => 'Live TV',
			'liveTv.guide' => 'Guide',
			'liveTv.noChannels' => 'No channels available',
			'liveTv.noDvr' => 'No DVR configured on any server',
			'liveTv.noPrograms' => 'No programme data available',
			'liveTv.liveStreamFailed' => 'Live stream failed',
			'liveTv.unknownProgram' => 'Unknown programme',
			'liveTv.unknownHub' => 'Unknown',
			'liveTv.unknownError' => 'Unknown error',
			'liveTv.channelNumber' => ({required Object number}) => 'Channel ${number}',
			'liveTv.unknownChannel' => 'Unknown channel',
			'liveTv.live' => 'LIVE',
			'liveTv.reloadGuide' => 'Reload guide',
			'liveTv.now' => 'Now',
			'liveTv.today' => 'Today',
			'liveTv.tomorrow' => 'Tomorrow',
			'liveTv.midnight' => 'Midnight',
			'liveTv.overnight' => 'Overnight',
			'liveTv.morning' => 'Morning',
			'liveTv.daytime' => 'Daytime',
			'liveTv.evening' => 'Evening',
			'liveTv.lateNight' => 'Late night',
			'liveTv.whatsOn' => 'What\'s on',
			'liveTv.watchChannel' => 'Watch channel',
			'liveTv.favorites' => 'Favourites',
			'liveTv.reorderFavorites' => 'Reorder favourites',
			'liveTv.joinSession' => 'Join session in progress',
			'liveTv.watchFromStart' => ({required Object minutes}) => 'Watch from start (${minutes} min ago)',
			'liveTv.watchLive' => 'Watch live',
			'liveTv.goToLive' => 'Go to live',
			'liveTv.record' => 'Record',
			'liveTv.recordEpisode' => 'Record episode',
			'liveTv.recordSeries' => 'Record series',
			'liveTv.recordOptions' => 'Record options',
			'liveTv.recordings' => 'Recordings',
			'liveTv.scheduledRecordings' => 'Scheduled',
			'liveTv.recordingRules' => 'Recording rules',
			'liveTv.noScheduledRecordings' => 'Nothing scheduled to record',
			'liveTv.noRecordingRules' => 'No recording rules yet',
			'liveTv.manageRecording' => 'Manage recording',
			'liveTv.cancelRecording' => 'Cancel recording',
			'liveTv.cancelRecordingTitle' => 'Cancel this recording?',
			'liveTv.cancelRecordingMessage' => ({required Object title}) => '${title} will no longer be recorded.',
			'liveTv.deleteRule' => 'Delete rule',
			'liveTv.deleteRuleTitle' => 'Delete recording rule?',
			'liveTv.deleteRuleMessage' => ({required Object title}) => 'Future episodes of ${title} will not be recorded.',
			'liveTv.recordingScheduled' => 'Recording scheduled',
			'liveTv.alreadyScheduled' => 'This programme is already scheduled',
			'liveTv.dvrAdminRequired' => 'DVR settings require an admin account',
			'liveTv.recordingFailed' => 'Couldn\'t schedule recording',
			'liveTv.recordingTargetMissing' => 'Couldn\'t determine recording library',
			'liveTv.recordNotAvailable' => 'Recording not available for this programme',
			'liveTv.recordingCancelled' => 'Recording cancelled',
			'liveTv.recordingRuleDeleted' => 'Recording rule deleted',
			'liveTv.processRecordingRules' => 'Re-evaluate rules',
			'liveTv.loadingRecordings' => 'Loading recordings...',
			'liveTv.recordingInProgress' => 'Recording now',
			'liveTv.recordingsCount' => ({required Object count}) => '${count} scheduled',
			'liveTv.editRule' => 'Edit rule',
			'liveTv.editRuleAction' => 'Edit',
			'liveTv.recordingRuleUpdated' => 'Recording rule updated',
			'liveTv.guideReloadRequested' => 'Guide refresh requested',
			'liveTv.rulesProcessRequested' => 'Rule re-evaluation requested',
			'liveTv.recordShow' => 'Record show',
			'liveTv.minutesLeft' => ({required Object minutes}) => '${minutes} min left',
			'liveTv.startingIn' => ({required Object minutes}) => 'Starting in ${minutes} min',
			'liveTv.dayAtTime' => ({required Object day, required Object time}) => '${day} at ${time}',
			'collections.title' => 'Collections',
			'collections.collection' => 'Collection',
			'collections.empty' => 'Collection is empty',
			'collections.unknownLibrarySection' => 'Cannot delete: Unknown library section',
			'collections.deleteCollection' => 'Delete collection',
			'collections.deleteConfirm' => ({required Object title}) => 'Delete "${title}"? This can\'t be undone.',
			'collections.deleted' => 'Collection deleted',
			'collections.deleteFailed' => 'Failed to delete collection',
			'collections.deleteFailedWithError' => ({required Object error}) => 'Failed to delete collection: ${error}',
			'collections.failedToLoadItems' => ({required Object error}) => 'Failed to load collection items: ${error}',
			'collections.selectCollection' => 'Select collection',
			'collections.collectionName' => 'Collection name',
			'collections.enterCollectionName' => 'Enter collection name',
			'collections.addedToCollection' => 'Added to collection',
			'collections.errorAddingToCollection' => 'Failed to add to collection',
			'collections.created' => 'Collection created',
			'collections.removeFromCollection' => 'Remove from collection',
			'collections.removeFromCollectionConfirm' => ({required Object title}) => 'Remove "${title}" from this collection?',
			'collections.removedFromCollection' => 'Removed from collection',
			'collections.removeFromCollectionFailed' => 'Failed to remove from collection',
			'collections.removeFromCollectionError' => ({required Object error}) => 'Error removing from collection: ${error}',
			'collections.searchCollections' => 'Search collections...',
			'playlists.title' => 'Playlists',
			'playlists.playlist' => 'Playlist',
			'playlists.noPlaylists' => 'No playlists found',
			'playlists.create' => 'Create playlist',
			'playlists.playlistName' => 'Playlist name',
			'playlists.enterPlaylistName' => 'Enter playlist name',
			'playlists.delete' => 'Delete playlist',
			'playlists.removeItem' => 'Remove from playlist',
			'playlists.smartPlaylist' => 'Smart playlist',
			'playlists.itemCount' => ({required Object count}) => '${count} items',
			'playlists.oneItem' => '1 item',
			'playlists.emptyPlaylist' => 'This playlist is empty',
			'playlists.deleteConfirm' => 'Delete playlist?',
			'playlists.deleteMessage' => ({required Object name}) => 'Are you sure you want to delete "${name}"?',
			'playlists.created' => 'Playlist created',
			'playlists.deleted' => 'Playlist deleted',
			'playlists.itemAdded' => 'Added to playlist',
			'playlists.itemRemoved' => 'Removed from playlist',
			'playlists.selectPlaylist' => 'Select playlist',
			'playlists.errorCreating' => 'Failed to create playlist',
			'playlists.errorDeleting' => 'Failed to delete playlist',
			'playlists.errorLoading' => 'Failed to load playlists',
			'playlists.errorAdding' => 'Failed to add to playlist',
			'playlists.errorReordering' => 'Failed to reorder playlist item',
			'playlists.errorRemoving' => 'Failed to remove from playlist',
			'downloads.title' => 'Downloads',
			'downloads.manage' => 'Manage',
			'downloads.tvShows' => 'TV shows',
			'downloads.movies' => 'Movies',
			'downloads.noDownloads' => 'No downloads yet',
			'downloads.noDownloadsDescription' => 'Downloaded content will appear here for offline viewing',
			'downloads.downloadNow' => 'Download',
			'downloads.deleteDownload' => 'Delete download',
			'downloads.retryDownload' => 'Retry download',
			'downloads.downloadQueued' => 'Download queued',
			'downloads.downloadResumed' => 'Download resumed',
			'downloads.tagRuleBlocked' => ({required Object name}) => '${name} titles can\'t be downloaded to this device',
			'downloads.tagRuleWarnTitle' => 'Download anyway?',
			'downloads.tagRuleWarnMessage' => ({required Object name}) => 'This title is marked ${name}.',
			'downloads.tagRuleWarnConfirm' => 'Download anyway',
			'downloads.tagRuleBulkTitle' => 'Some titles can\'t be downloaded',
			'downloads.tagRuleBulkBlocked' => ({required Object blocked, required Object total, required Object names}) => '${blocked} of ${total} can\'t be downloaded: ${names}.',
			'downloads.tagRuleBulkWarned' => ({required Object count, required Object names}) => '${count} are marked and ask before downloading: ${names}.',
			'downloads.tagRuleAskAdmin' => 'Ask an admin if you need the blocked ones.',
			'downloads.tagRuleContinueWithRest' => 'Continue with the rest',
			'downloads.tagRuleAndMore' => ({required Object count}) => 'and ${count} more',
			'downloads.serverErrorBitrate' => 'Server error: file may exceed the remote bitrate limit',
			'downloads.episodesQueued' => ({required Object count}) => '${count} episodes queued for download',
			'downloads.downloadDeleted' => 'Download deleted',
			'downloads.deleteConfirm' => ({required Object title}) => 'Delete "${title}" from this device?',
			'downloads.cancelledDownloadTitle' => 'Cancelled download',
			'downloads.cancelledDownloadMessage' => 'This download was cancelled. What would you like to do?',
			'downloads.allEpisodesAlreadyDownloaded' => 'All episodes already downloaded',
			'downloads.resumeDownload' => 'Resume download',
			'downloads.cancelledDownload' => 'Cancelled download',
			'downloads.syncingFile' => ({required Object file, required Object status}) => '${file} (syncing ${status})',
			'downloads.downloadedFileClickToComplete' => ({required Object file}) => 'Downloaded ${file} - click to complete',
			'downloads.partialDownloadClickToComplete' => 'Partially downloaded - click to complete',
			'downloads.deleting' => 'Deleting...',
			'downloads.deletingWithProgress' => ({required Object title, required Object current, required Object total}) => 'Deleting ${title}... (${current} of ${total})',
			'downloads.queuedTooltip' => 'Queued',
			'downloads.queuedFilesTooltip' => ({required Object files}) => 'Queued ${files}',
			'downloads.downloadingTooltip' => 'Downloading...',
			'downloads.downloadingFilesTooltip' => ({required Object files}) => 'Downloading ${files}',
			'downloads.noDownloadsTree' => 'No downloads',
			'downloads.pauseAll' => 'Pause all',
			'downloads.resumeAll' => 'Resume all',
			'downloads.deleteAll' => 'Delete all',
			'downloads.selectVersion' => 'Select version',
			'downloads.allEpisodes' => 'All episodes',
			'downloads.unwatchedOnly' => 'Unwatched only',
			'downloads.nextNUnwatched' => ({required Object count}) => 'Next ${count} unwatched',
			'downloads.customAmount' => 'Custom amount...',
			'downloads.includeSpecials' => 'Include specials',
			'downloads.howManyEpisodes' => 'How many episodes?',
			'downloads.itemsQueued' => ({required Object count}) => '${count} items queued for download',
			'downloads.keepSynced' => 'Keep synced',
			'downloads.downloadOnce' => 'Download once',
			'downloads.keepNUnwatched' => ({required Object count}) => 'Keep ${count} unwatched',
			'downloads.editSyncRule' => 'Edit sync rule',
			'downloads.removeSyncRule' => 'Remove sync rule',
			'downloads.removeSyncRuleConfirm' => ({required Object title}) => 'Stop syncing "${title}"? Downloaded episodes will be kept.',
			'downloads.syncRuleCreated' => ({required Object count}) => 'Sync rule created — keeping ${count} unwatched episodes',
			'downloads.syncRuleUpdated' => 'Sync rule updated',
			'downloads.syncRuleRemoved' => 'Sync rule removed',
			'downloads.syncedNewEpisodes' => ({required Object count, required Object title}) => 'Synced ${count} new episodes for ${title}',
			'downloads.activeSyncRules' => 'Sync rules',
			'downloads.noSyncRules' => 'No sync rules',
			'downloads.manageSyncRule' => 'Manage sync',
			'downloads.editEpisodeCount' => 'Episode count',
			'downloads.editSyncFilter' => 'Sync filter',
			'downloads.syncAllItems' => 'Syncing all items',
			'downloads.syncUnwatchedItems' => 'Syncing unwatched items',
			'downloads.syncRuleServerContext' => ({required Object server, required Object status}) => 'Server: ${server} • ${status}',
			'downloads.syncRuleAvailable' => 'Available',
			_ => null,
		} ?? switch (path) {
			'downloads.syncRuleOffline' => 'Offline',
			'downloads.syncRuleSignInRequired' => 'Sign in required',
			'downloads.syncRuleNotAvailableForProfile' => 'Not available for current profile',
			'downloads.syncRuleUnknownServer' => 'Unknown server',
			'downloads.syncRuleListCreated' => 'Sync rule created',
			'shaders.title' => 'Shaders',
			'shaders.noShaderDescription' => 'No video enhancement',
			'shaders.nvscalerDescription' => 'NVIDIA image scaling for sharper video',
			'shaders.artcnnVariantNeutral' => 'Neutral',
			'shaders.artcnnVariantDenoise' => 'Denoise',
			'shaders.artcnnVariantDenoiseSharpen' => 'Denoise + sharpen',
			'shaders.qualityFast' => 'Fast',
			'shaders.qualityHQ' => 'High quality',
			'shaders.mode' => 'Mode',
			'shaders.importShader' => 'Import shader',
			'shaders.customShaderDescription' => 'Custom GLSL shader',
			'shaders.shaderImported' => 'Shader imported',
			'shaders.shaderImportFailed' => 'Failed to import shader',
			'shaders.deleteShader' => 'Delete shader',
			'shaders.deleteShaderConfirm' => ({required Object name}) => 'Delete "${name}"?',
			'companionRemote.send.title' => 'Send to a device',
			'companionRemote.send.sendTo' => 'Send to…',
			'companionRemote.send.notice' => 'Works with devices you\'ve paired by code, or signed in to your account on a server with Scrunchee Sync.',
			'companionRemote.send.sending' => ({required Object title}) => 'Sending: ${title}',
			'companionRemote.send.playingOn' => ({required Object name}) => 'Playing on ${name}',
			'companionRemote.send.playingFromRemote' => ({required Object title}) => 'Playing ${title}',
			'companionRemote.send.serverUnavailable' => 'This device isn\'t connected to that title\'s server',
			'companionRemote.send.itemNotFound' => 'This device can\'t find that title',
			'companionRemote.send.notPlayable' => 'That can\'t be played here',
			'companionRemote.title' => 'Send to & Remote',
			'companionRemote.connectedTo' => ({required Object name}) => 'Connected to ${name}',
			'companionRemote.unknownDevice' => 'Unknown device',
			'companionRemote.session.startingServer' => 'Starting remote server...',
			'companionRemote.session.failedToCreate' => 'Failed to start remote server:',
			'companionRemote.session.hostAddress' => 'Host address',
			'companionRemote.session.connected' => 'Connected',
			'companionRemote.session.serverRunning' => 'Receiving',
			'companionRemote.session.serverStopped' => 'Not receiving',
			'companionRemote.session.serverRunningDescription' => 'Your phone can send titles to this device and control it. Only paired devices, or your account on a server with Scrunchee Sync, can.',
			'companionRemote.session.serverStoppedDescription' => 'Start it so your phone can send titles here and control this device',
			'companionRemote.session.usePhoneToControl' => 'Send titles here from your phone, or use it as a remote',
			'companionRemote.session.startServer' => 'Let my phone control this',
			'companionRemote.session.stopServer' => 'Stop receiving',
			'companionRemote.session.minimize' => 'Minimise',
			'companionRemote.pairing.discoveryDescription' => 'Your TV or desktop appears here when Scrunchee is open on it, on the same WiFi, and it\'s paired with this device, or signed in to the same account on a server with Scrunchee Sync.',
			'companionRemote.pairing.hostAddressHint' => '192.0.2.100:48632',
			'companionRemote.pairing.connecting' => 'Connecting...',
			'companionRemote.pairing.searchingForDevices' => 'Looking for devices...',
			'companionRemote.pairing.noDevicesFound' => 'No devices found on your network',
			'companionRemote.pairing.noDevicesHint' => 'Open Scrunchee on your TV or desktop on the same WiFi. To use one for the first time, pair it: on the TV or desktop choose Pair a device under Send to and Remote, then pick it below.',
			'companionRemote.pairing.availableDevices' => 'Available devices',
			'companionRemote.pairing.manualConnection' => 'Manual connection',
			'companionRemote.pairing.cryptoInitFailed' => 'Nothing to connect with yet. Pair a device, or sign in on a server with Scrunchee Sync.',
			'companionRemote.pairing.validationHostRequired' => 'Please enter host address',
			'companionRemote.pairing.validationHostFormat' => 'Format must be IP:port (e.g., 192.0.2.100:48632)',
			'companionRemote.pairing.connectionTimedOut' => 'Connection timed out. Use the same network on both devices.',
			'companionRemote.pairing.sessionNotFound' => 'Device not found. Make sure Scrunchee is running on the host.',
			'companionRemote.pairing.authFailed' => 'Authentication failed. Pair the two devices again.',
			'companionRemote.pairing.failedToConnect' => ({required Object error}) => 'Failed to connect: ${error}',
			'companionRemote.remote.disconnectConfirm' => 'Do you want to disconnect from the remote session?',
			'companionRemote.remote.reconnecting' => 'Reconnecting...',
			'companionRemote.remote.attemptOf' => ({required Object current}) => 'Attempt ${current} of 5',
			'companionRemote.remote.retryNow' => 'Retry now',
			'companionRemote.remote.tabRemote' => 'Remote',
			'companionRemote.remote.tabPlay' => 'Play',
			'companionRemote.remote.tabMore' => 'More',
			'companionRemote.remote.menu' => 'Menu',
			'companionRemote.remote.tabNavigation' => 'Tab navigation',
			'companionRemote.remote.tabDiscover' => 'Discover',
			'companionRemote.remote.tabLibraries' => 'Libraries',
			'companionRemote.remote.tabSearch' => 'Search',
			'companionRemote.remote.tabDownloads' => 'Downloads',
			'companionRemote.remote.tabSettings' => 'Settings',
			'companionRemote.remote.previous' => 'Previous',
			'companionRemote.remote.playPause' => 'Play/pause',
			'companionRemote.remote.next' => 'Next',
			'companionRemote.remote.seekBack' => 'Seek back',
			'companionRemote.remote.stop' => 'Stop',
			'companionRemote.remote.stopConfirmTitle' => 'Stop playback?',
			'companionRemote.remote.stopConfirmMessage' => ({required Object name}) => 'This closes the player on ${name}. Your place is kept.',
			'companionRemote.remote.stopConfirmMessageNoName' => 'This closes the player on the other device. Your place is kept.',
			'companionRemote.remote.seekForward' => 'Seek fwd',
			'companionRemote.remote.volume' => 'Volume',
			'companionRemote.remote.volumeDown' => 'Down',
			'companionRemote.remote.volumeUp' => 'Up',
			'companionRemote.remote.fullscreen' => 'Fullscreen',
			'companionRemote.remote.subtitles' => 'Subtitles',
			'companionRemote.remote.audio' => 'Audio',
			'companionRemote.remote.searchHint' => 'Search on desktop...',
			'companionRemote.errors.noNetworkInterface' => 'No network interface found',
			'companionRemote.errors.authenticationFailed' => 'Authentication failed',
			'companionRemote.errors.joinTimedOut' => 'Timed out joining session',
			'companionRemote.errors.failedToConnectAnyAddress' => 'Failed to connect to any address',
			'companionRemote.errors.connectionLostAfterAttempts' => ({required Object attempts}) => 'Connection lost after ${attempts} attempts',
			'companionRemote.errors.connectionLost' => 'Connection lost',
			'companionRemote.pairCode.title' => 'Pair a device',
			'companionRemote.pairCode.description' => 'Show a code to type on your phone. Only needed when your server doesn\'t have Scrunchee Sync.',
			'companionRemote.pairCode.instructions' => ({required Object name}) => 'On your phone, open Send to and Remote, pick ${name} under Ready to pair, and type this code.',
			'companionRemote.pairCode.address' => ({required Object address}) => 'Address: ${address}',
			'companionRemote.pairCode.expiresIn' => ({required Object seconds}) => 'The code changes in ${seconds} s',
			'companionRemote.pairCode.paired' => ({required Object name}) => 'Paired with ${name}',
			'companionRemote.pairCode.closed' => 'Pairing has stopped. Start again for a new code.',
			'companionRemote.pairCode.startFailed' => 'Couldn\'t start pairing. Check this device is on WiFi.',
			'companionRemote.pairCode.pairedDevices' => 'Paired devices',
			'companionRemote.pairCode.pairedDevicesDescription' => 'Devices paired by code. Remove one to stop it connecting.',
			'companionRemote.pairCode.noPairedDevices' => 'No devices paired by code.',
			'companionRemote.pairCode.remove' => 'Remove',
			'companionRemote.pairCode.removeConfirm' => ({required Object name}) => 'Remove ${name}? It will need a new code to connect again.',
			'companionRemote.pairCode.readyToPair' => 'Ready to pair',
			'companionRemote.pairCode.readyToPairHint' => 'Devices showing a pairing code. Pick one and type the code it shows.',
			'companionRemote.pairCode.enterCode' => ({required Object name}) => 'Type the code shown on ${name}',
			'companionRemote.pairCode.codeLabel' => 'Pairing code',
			'companionRemote.pairCode.codeOptional' => 'Pairing code (first time only)',
			'companionRemote.pairCode.pair' => 'Pair',
			'companionRemote.pairCode.pairing' => 'Pairing...',
			'companionRemote.pairCode.wrongCode' => 'That code didn\'t match. The device now shows a new one; try that.',
			'companionRemote.pairCode.notShowing' => 'That device isn\'t showing a code any more. Start pairing on it again.',
			'companionRemote.pairCode.timedOut' => 'No answer. Make sure both devices are on the same WiFi.',
			'companionRemote.pairCode.unreachable' => 'Couldn\'t reach that device.',
			'companionRemote.pairCode.failed' => 'Pairing failed.',
			'companionRemote.pairCode.pairedConnecting' => ({required Object name}) => 'Paired. Connecting to ${name}...',
			'companionRemote.pairCode.busy' => 'Another device is pairing with it right now. Try again in a moment.',
			'companionRemote.pairCode.codeIncomplete' => 'Enter all 6 digits.',
			'videoSettings.playbackSpeed' => 'Playback speed',
			'videoSettings.zoom' => 'Zoom',
			'videoSettings.sleepTimer' => 'Sleep timer',
			'videoSettings.audioSync' => 'Audio sync',
			'videoSettings.subtitleSync' => 'Subtitle sync',
			'videoSettings.hdr' => 'HDR',
			'videoSettings.audioOutput' => 'Audio output',
			'videoSettings.performanceOverlay' => 'Performance overlay',
			'videoSettings.audioPassthrough' => 'Audio passthrough',
			'videoSettings.audioNormalization' => 'Normalise loudness',
			'videoSettings.subtitleStyle' => 'Subtitle style',
			'videoSettings.subtitleStyleDefault' => 'Default',
			'videoSettings.subtitleStyleChanged' => 'Changed',
			'videoSettings.subtitleStyleNote' => 'Changes apply to this video only.',
			'videoSettings.positionBottom' => 'bottom',
			'videoSettings.positionTop' => 'top',
			'videoSettings.colorWhite' => 'White',
			'videoSettings.colorYellow' => 'Yellow',
			'videoSettings.colorGrey' => 'Light grey',
			'videoSettings.colorCyan' => 'Cyan',
			'videoSettings.colorGreen' => 'Green',
			'videoSettings.colorOrange' => 'Orange',
			'videoSettings.colorPink' => 'Pink',
			'videoSettings.colorBlack' => 'Black',
			'videoSettings.colorDarkGrey' => 'Dark grey',
			'performanceOverlay.color' => 'Colour',
			'performanceOverlay.performance' => 'Performance',
			'performanceOverlay.buffer' => 'Buffer',
			'performanceOverlay.app' => 'App',
			'performanceOverlay.decoder' => 'Decoder',
			'performanceOverlay.rawDecoder' => 'Raw decoder',
			'performanceOverlay.tunneling' => 'Tunneling',
			'performanceOverlay.aspect' => 'Aspect',
			'performanceOverlay.rotation' => 'Rotation',
			'performanceOverlay.dvSource' => 'DV source',
			'performanceOverlay.dvPath' => 'DV path',
			'performanceOverlay.p7Conversion' => 'P7 conv',
			'performanceOverlay.sampleRate' => 'Sample rate',
			'performanceOverlay.pixelFormat' => 'Pixel fmt',
			'performanceOverlay.hwFormat' => 'HW fmt',
			'performanceOverlay.matrix' => 'Matrix',
			'performanceOverlay.primaries' => 'Primaries',
			'performanceOverlay.transfer' => 'Transfer',
			'performanceOverlay.renderFps' => 'Render FPS',
			'performanceOverlay.displayFps' => 'Display FPS',
			'performanceOverlay.avSync' => 'A/V sync',
			'performanceOverlay.dropped' => 'Dropped',
			'performanceOverlay.dvRpus' => 'DV RPUs',
			'performanceOverlay.dvRpuAverage' => 'DV RPU avg',
			'performanceOverlay.dvSampleAverage' => 'DV sample avg',
			'performanceOverlay.maxLuma' => 'Max luma',
			'performanceOverlay.minLuma' => 'Min luma',
			'performanceOverlay.maxCll' => 'MaxCLL',
			'performanceOverlay.maxFall' => 'MaxFALL',
			'performanceOverlay.cacheUsed' => 'Cache used',
			'performanceOverlay.cacheLimit' => 'Cache limit',
			'performanceOverlay.speed' => 'Speed',
			'performanceOverlay.player' => 'Player',
			'performanceOverlay.memory' => 'Memory',
			'performanceOverlay.uiFps' => 'App redraws',
			'externalPlayer.title' => 'External player',
			'externalPlayer.useExternalPlayer' => 'Use external player',
			'externalPlayer.useExternalPlayerDescription' => 'Open videos in another app',
			'externalPlayer.selectPlayer' => 'Select player',
			'externalPlayer.customPlayers' => 'Custom players',
			'externalPlayer.systemDefault' => 'System default',
			'externalPlayer.addCustomPlayer' => 'Add custom player',
			'externalPlayer.playerName' => 'Player name',
			'externalPlayer.playerNameHint' => 'My player',
			'externalPlayer.playerCommand' => 'Command',
			'externalPlayer.playerPackage' => 'Package name',
			'externalPlayer.playerUrlScheme' => 'URL scheme',
			'externalPlayer.off' => 'Off',
			'externalPlayer.launchFailed' => 'Failed to open external player',
			'externalPlayer.appNotInstalled' => ({required Object name}) => '${name} is not installed',
			'externalPlayer.playInExternalPlayer' => 'Play in external player',
			'metadataEdit.editMetadata' => 'Edit...',
			'metadataEdit.screenTitle' => 'Edit metadata',
			'metadataEdit.basicInfo' => 'Basic info',
			'metadataEdit.artwork' => 'Artwork',
			'metadataEdit.advancedSettings' => 'Advanced settings',
			'metadataEdit.title' => 'Title',
			'metadataEdit.sortTitle' => 'Sort title',
			'metadataEdit.originalTitle' => 'Original title',
			'metadataEdit.releaseDate' => 'Release date',
			'metadataEdit.contentRating' => 'Content rating',
			'metadataEdit.studio' => 'Studio',
			'metadataEdit.tagline' => 'Tagline',
			'metadataEdit.summary' => 'Summary',
			'metadataEdit.poster' => 'Poster',
			'metadataEdit.background' => 'Background',
			'metadataEdit.logo' => 'Logo',
			'metadataEdit.squareArt' => 'Square art',
			'metadataEdit.selectPoster' => 'Select poster',
			'metadataEdit.selectBackground' => 'Select background',
			'metadataEdit.selectLogo' => 'Select logo',
			'metadataEdit.selectSquareArt' => 'Select square art',
			'metadataEdit.fromUrl' => 'From URL',
			'metadataEdit.uploadFile' => 'Upload file',
			'metadataEdit.enterImageUrl' => 'Enter image URL',
			'metadataEdit.imageUrl' => 'Image URL',
			'metadataEdit.metadataUpdated' => 'Metadata updated',
			'metadataEdit.metadataUpdateFailed' => 'Failed to update metadata',
			'metadataEdit.artworkUpdated' => 'Artwork updated',
			'metadataEdit.artworkUpdateFailed' => 'Failed to update artwork',
			'metadataEdit.noArtworkAvailable' => 'No artwork available',
			'metadataEdit.notSet' => 'Not set',
			'metadataEdit.libraryDefault' => 'Library default',
			'metadataEdit.accountDefault' => 'Account default',
			'metadataEdit.seriesDefault' => 'Series default',
			'metadataEdit.episodeSorting' => 'Episode sorting',
			'metadataEdit.oldestFirst' => 'Oldest first',
			'metadataEdit.newestFirst' => 'Newest first',
			'metadataEdit.keep' => 'Keep',
			'metadataEdit.allEpisodes' => 'All episodes',
			'metadataEdit.latestEpisodes' => ({required Object count}) => '${count} latest episodes',
			'metadataEdit.latestEpisode' => 'Latest episode',
			'metadataEdit.episodesAddedPastDays' => ({required Object count}) => 'Episodes added in the past ${count} days',
			'metadataEdit.deleteAfterPlaying' => 'Delete episodes after playing',
			'metadataEdit.never' => 'Never',
			'metadataEdit.afterADay' => 'After a day',
			'metadataEdit.afterAWeek' => 'After a week',
			'metadataEdit.afterAMonth' => 'After a month',
			'metadataEdit.onNextRefresh' => 'On next refresh',
			'metadataEdit.seasons' => 'Seasons',
			'metadataEdit.show' => 'Show',
			'metadataEdit.hide' => 'Hide',
			'metadataEdit.episodeOrdering' => 'Episode ordering',
			'metadataEdit.tmdbAiring' => 'The Movie Database (aired)',
			'metadataEdit.tvdbAiring' => 'TheTVDB (Aired)',
			'metadataEdit.tvdbAbsolute' => 'TheTVDB (Absolute)',
			'metadataEdit.metadataLanguage' => 'Metadata language',
			'metadataEdit.useOriginalTitle' => 'Use original title',
			'metadataEdit.preferredAudioLanguage' => 'Preferred audio language',
			'metadataEdit.preferredSubtitleLanguage' => 'Preferred subtitle language',
			'metadataEdit.subtitleMode' => 'Auto-select subtitle mode',
			'metadataEdit.manuallySelected' => 'Manually selected',
			'metadataEdit.shownWithForeignAudio' => 'Shown with foreign audio',
			'metadataEdit.alwaysEnabled' => 'Always enabled',
			'metadataEdit.tags' => 'Tags',
			'metadataEdit.addTag' => 'Add tag',
			'metadataEdit.genre' => 'Genre',
			'metadataEdit.director' => 'Director',
			'metadataEdit.writer' => 'Writer',
			'metadataEdit.producer' => 'Producer',
			'metadataEdit.country' => 'Country',
			'metadataEdit.collection' => 'Collection',
			'metadataEdit.label' => 'Label',
			'metadataEdit.style' => 'Style',
			'metadataEdit.mood' => 'Mood',
			'matchScreen.match' => 'Match...',
			'matchScreen.fixMatch' => 'Fix Match...',
			'matchScreen.unmatch' => 'Unmatch',
			'matchScreen.unmatchConfirm' => 'Clear this match? Plex treats it as unmatched until rematched.',
			'matchScreen.unmatchSuccess' => 'Item unmatched',
			'matchScreen.unmatchFailed' => 'Failed to unmatch item',
			'matchScreen.matchApplied' => 'Match applied',
			'matchScreen.matchFailed' => 'Failed to apply match',
			'matchScreen.titleHint' => 'Title',
			'matchScreen.yearHint' => 'Year',
			'matchScreen.search' => 'Search',
			'matchScreen.noMatchesFound' => 'No matches found',
			'serverTasks.title' => 'Server tasks',
			'serverTasks.failedToLoad' => 'Failed to load tasks',
			'serverTasks.noTasks' => 'No tasks running',
			'trakt.title' => 'Trakt',
			'trakt.connected' => 'Connected',
			'trakt.connectedAs' => ({required Object username}) => 'Connected as @${username}',
			'trakt.disconnectConfirm' => 'Disconnect Trakt account?',
			'trakt.disconnectConfirmBody' => 'Scrunchee will stop sending events to Trakt. You can reconnect any time.',
			'trakt.scrobble' => 'Real-time scrobbling',
			'trakt.scrobbleDescription' => 'Send play, pause, and stop events to Trakt during playback.',
			'trakt.watchedSync' => 'Sync watched status',
			'trakt.watchedSyncDescription' => 'When you mark items watched in Scrunchee, mark them on Trakt.',
			'trakt.enableWatchStateWarningTitle' => 'Enable watch-state sync?',
			'trakt.enableWatchStateWarningBody' => 'This sends watch history to Trakt directly from Scrunchee. If your media server already syncs to Trakt through a plugin (e.g. Jellyfin\'s Trakt plugin), enabling this too can cause duplicate or conflicting history. Only enable this if Scrunchee is your one source of Trakt sync.',
			'trakt.recommendations' => 'Show recommendations',
			'trakt.recommendationsDescription' => 'Personalized picks powered by Trakt, based on what you\'ve watched. Requires a Seerr connection to show up.',
			'trakt.recommendationsRowTitle' => ({required Object name}) => '${name} Recommendations',
			'trakt.scrobRecommendationsRowTitle' => 'Picked for you',
			'trakt.markWatchedDone' => 'Marked as watched on Trakt',
			'trakt.unmarkWatchedDone' => 'Marked as unwatched on Trakt',
			'trakt.watchStateChangeFailed' => ({required Object error}) => 'Couldn\'t update watched status: ${error}',
			'trakt.comments' => 'Show comments',
			'trakt.commentsDescription' => 'Community comments and ratings from Trakt, shown on media detail pages.',
			'trakt.commentsSectionTitle' => 'Comments',
			'trakt.followingSectionTitle' => 'Following',
			'trakt.commentsEmpty' => 'No comments yet',
			'trakt.commentsLoadFailed' => 'Couldn\'t load comments',
			'trakt.repliesLoadFailed' => 'Couldn\'t load replies',
			'trakt.spoilerWarning' => 'Spoiler — tap to reveal',
			'trakt.spoilerWarningSelect' => 'Spoiler — select to reveal',
			'trakt.viewReplies' => ({required Object count}) => 'View replies (${count})',
			'trakt.friendBadge' => 'Friend',
			'trakt.likeFailed' => 'Couldn\'t update like',
			'trakt.addComment' => 'Add comment',
			'trakt.commentHint' => 'Share your thoughts...',
			'trakt.markAsSpoiler' => 'Mark as spoiler',
			'trakt.post' => 'Post',
			'trakt.postCommentFailed' => 'Couldn\'t post comment',
			'trakt.yourRating' => ({required Object rating}) => 'Your rating: ${rating}/10',
			'trakt.rateBeforePosting' => 'Rate this title (optional)',
			'trakt.deleteComment' => 'Delete comment',
			'trakt.deleteCommentConfirm' => 'This can\'t be undone.',
			'trakt.deleteCommentFailed' => 'Couldn\'t delete comment',
			'trakt.minWordsHint' => ({required Object min, required Object count}) => 'Needs at least ${min} words (${count}/${min})',
			'trakt.sortComments' => 'Sort comments',
			'trakt.sortNewest' => 'Newest',
			'trakt.sortOldest' => 'Oldest',
			'trakt.sortHighestRating' => 'Highest rating',
			'trakt.sortLowestRating' => 'Lowest rating',
			'trakt.sortBySource' => 'Group by source',
			'trakt.sourceFilterAll' => 'All',
			'trakt.sourceFilterFollowing' => 'Following',
			'trakt.loadMoreComments' => 'Load more comments',
			'trakt.friendsActivity' => 'Show friends\' activity',
			'trakt.friendsActivityDescription' => 'Show which friends watched or rated a title, on media detail pages. Comments from people you follow are separately highlighted under Integrations → Comments.',
			'trakt.friendsActivitySectionTitle' => 'Friends',
			'trakt.friendWatched' => 'Watched',
			'trakt.friendsWatchedCount' => ({required Object count}) => '${count} watched',
			'trakt.clearFriendsActivityCache' => 'Clear friends cache',
			'trakt.clearFriendsActivityCacheDescription' => 'Clear cached friend watch/rating data. It\'s fetched again automatically when needed.',
			'trakt.scrobRatingsSectionTitle' => 'Scrob ratings',
			'trakt.scrobRateAction' => 'Rate on Scrob',
			'trakt.scrobYourRating' => ({required Object rating}) => 'Your rating: ${rating}/10',
			'trakt.scrobRateTitle' => 'Rate on Scrob',
			'trakt.scrobRatePrompt' => 'Rate this title',
			'trakt.scrobReviewHint' => 'Add a review (optional)...',
			'trakt.scrobSubmitRatingFailed' => 'Couldn\'t save your rating',
			'trakt.scrobAddComment' => 'Add comment (Scrob)',
			'trakt.scrobPostCommentFailed' => 'Couldn\'t post comment to Scrob',
			'trakt.scrobEditComment' => 'Edit comment',
			'trakt.scrobUpdateCommentFailed' => 'Couldn\'t update comment',
			'trakt.scrobDeleteCommentFailed' => 'Couldn\'t delete comment',
			'trakt.postCommentChooseDestination' => 'Post to',
			'trakt.postCommentToTrakt' => 'Trakt',
			'trakt.postCommentToScrob' => 'Scrob',
			'trackers.title' => 'Trackers',
			'trackers.hubSubtitle' => 'Sync watch progress with Trakt and other services.',
			'trackers.notConnected' => 'Not connected',
			'trackers.connectedAs' => ({required Object username}) => 'Connected as @${username}',
			'trackers.scrobble' => 'Track progress automatically',
			'trackers.scrobbleDescription' => 'Update your list when you finish an episode or movie.',
			'trackers.disconnectConfirm' => ({required Object service}) => 'Disconnect ${service}?',
			'trackers.disconnectConfirmBody' => ({required Object service}) => 'Scrunchee will stop updating ${service}. Reconnect any time.',
			'trackers.connectFailed' => ({required Object service}) => 'Couldn\'t connect to ${service}. Try again.',
			'trackers.services.simkl' => 'Simkl',
			'trackers.services.scrob' => 'Scrob',
			'trackers.deviceCode.title' => ({required Object service}) => 'Activate Scrunchee on ${service}',
			'trackers.deviceCode.body' => ({required Object url}) => 'Visit ${url} and enter this code:',
			'trackers.deviceCode.openToActivate' => ({required Object service}) => 'Open ${service} to activate',
			'trackers.deviceCode.waitingForAuthorization' => 'Waiting for authorisation…',
			'trackers.deviceCode.codeCopied' => 'Code copied',
			'trackers.oauthProxy.title' => ({required Object service}) => 'Sign in to ${service}',
			'trackers.oauthProxy.body' => 'Scan this QR code or open the URL on any device.',
			'trackers.oauthProxy.openToSignIn' => ({required Object service}) => 'Open ${service} to sign in',
			'trackers.oauthProxy.urlCopied' => 'URL copied',
			'trackers.libraryFilter.title' => 'Library filter',
			'trackers.libraryFilter.subtitleAllSyncing' => 'Syncing all libraries',
			'trackers.libraryFilter.subtitleNoneSyncing' => 'Nothing syncing',
			'trackers.libraryFilter.subtitleBlocked' => ({required Object count}) => '${count} blocked',
			'trackers.libraryFilter.subtitleAllowed' => ({required Object count}) => '${count} allowed',
			'trackers.libraryFilter.mode' => 'Filter mode',
			'trackers.libraryFilter.modeBlacklist' => 'Blacklist',
			'trackers.libraryFilter.modeWhitelist' => 'Whitelist',
			'trackers.libraryFilter.modeHintBlacklist' => 'Sync every library except the ones checked below.',
			'trackers.libraryFilter.modeHintWhitelist' => 'Sync only the libraries checked below.',
			'trackers.libraryFilter.libraries' => 'Libraries',
			'trackers.libraryFilter.noLibraries' => 'No libraries available',
			'trackers.defaultTracker' => 'Default tracker',
			'trackers.defaultTrackerNone' => 'None — Discovery keeps its own list',
			'trackers.defaultTrackerDescription' => 'Discovery hides titles this tracker has as watched. Marks you make in Discovery always reach it.',
			'trackers.defaultTrackerNotConnected' => ({required Object service}) => '${service} (not connected)',
			'trackers.defaultTrackerMoved' => ({required Object count, required Object service}) => 'Moved ${count} titles to ${service}',
			'trackers.capabilitiesHeader' => ({required Object service}) => 'What ${service} does',
			'trackers.capabilitiesHint' => ({required Object service}) => 'Each one only runs while ${service} is connected. Trackers that already get your library watches another way (e.g. through a media-server plugin or Crosswatch) can be limited to Discovery so nothing is sent twice.',
			'trackers.capability.scrobble' => 'Scrobble playback',
			'trackers.capability.scrobbleDescription' => ({required Object service}) => 'Send what you play in Scrunchee to ${service} as it plays.',
			'trackers.capability.watchState' => 'Watch state',
			'trackers.capability.watchStateDescription' => ({required Object service}) => 'Send Mark as watched / unwatched to ${service}.',
			'trackers.capability.rate' => 'Ratings',
			'trackers.capability.rateDescription' => ({required Object service}) => 'Rate on ${service} from the rating sheet.',
			'trackers.capability.readComments' => 'Read comments',
			'trackers.capability.readCommentsDescription' => ({required Object service}) => 'Show ${service} comments on detail pages.',
			'trackers.capability.writeComments' => 'Post comments',
			'trackers.capability.writeCommentsDescription' => ({required Object service}) => 'Send new comments to ${service} too.',
			'trackers.watchScope.off' => 'Off',
			'trackers.watchScope.library' => 'Library items',
			'trackers.watchScope.discovery' => 'Discovery titles',
			'trackers.watchScope.both' => 'Library and Discovery',
			'trackers.scrobNotSetUp' => 'Not set up',
			'trackers.scrobConfigured' => 'Configured',
			'trackers.scrobConnectionHeader' => 'Connection',
			'seerr.seasonCountOne' => '1 season',
			'seerr.seasonCountMany' => ({required Object count}) => '${count} seasons',
			'seerr.sectionTitle' => 'Seerr settings',
			'seerr.sectionDescription' => 'Seerr (Jellyseerr or its Seerr fork) lets you discover trending movies and TV shows and request new titles for your media server.',
			'seerr.connectionStatusNotSet' => 'Not set',
			'seerr.connectionStatusNotConnected' => 'Not connected',
			'seerr.connectionStatusConnected' => ({required Object baseUrl}) => 'Connected to ${baseUrl}',
			'seerr.screenTitle' => 'Seerr settings',
			'seerr.connectViaPlugin' => 'Connect via Jellyfin plugin',
			'seerr.connectViaPluginDescription' => 'Connects you to Seerr using this account\'s Seerr user mapping, set up once by the admin in the Jellyfin plugin\'s config page — no password needed, and your Seerr account stays fully independent.',
			'seerr.connectNoJellyfin' => 'Not connected to a Jellyfin server',
			'seerr.connectNotConfigured' => 'No Scrunchee Sync plugin found, or no Seerr base URL/API key is set there yet',
			'seerr.connectNoMapping' => 'This account isn\'t mapped to a Seerr user yet — add it in the Jellyfin plugin\'s admin config page',
			'seerr.connectSuccess' => 'Connected to Seerr',
			'seerr.connectFailed' => ({required Object error}) => 'Couldn\'t connect: ${error}',
			'seerr.connectManually' => 'Connect manually',
			'seerr.connectManuallyDescription' => 'No Jellyfin plugin installed? Enter Seerr\'s own admin API key (Seerr Settings → General → API Key) and your existing Seerr account\'s user id yourself — still no password needed.',
			'seerr.manualBaseUrl' => 'Seerr base URL',
			'seerr.manualBaseUrlHint' => 'http://seerr.example.com:5055',
			'seerr.manualApiKey' => 'Seerr API key',
			'seerr.manualSeerrUserId' => 'Seerr user ID',
			'seerr.manualSeerrUserIdHint' => 'Find it on Seerr\'s own Users admin page',
			'seerr.manualFieldsRequired' => 'Enter the base URL, API key, and Seerr user id first',
			'seerr.remove' => 'Remove connection',
			'seerr.removed' => 'Seerr connection removed',
			'seerr.discoverMovies' => 'Movies',
			'seerr.discoverTv' => 'TV shows',
			'seerr.friends' => 'Friends',
			'seerr.homeTrendingMovies' => 'Trending movies',
			'seerr.homeTrendingTv' => 'Trending TV shows',
			'seerr.myRequests' => 'My requests',
			'seerr.noRequestsYet' => 'No requests yet',
			'seerr.serverRequestsNote' => 'Only active requests from everyone on the server are shown here. Anything that has been added to the library is removed from this list.',
			'seerr.refreshRequest' => 'Refresh request',
			'seerr.refreshRequestMessage' => ({required Object title, required Object name}) => 'This removes ${title} from the download manager and files the request again as ${name}, with the same settings. Use it when a request is stuck.',
			'seerr.refreshDone' => 'Request refreshed',
			'seerr.refreshFailed' => ({required Object reason}) => 'Couldn\'t refresh the request: ${reason}',
			'seerr.myRequestsNote' => 'Only active requests are shown here. Anything that has been added to the library is removed from this list.',
			'seerr.cancelRequest' => 'Cancel request',
			'seerr.cancelRequestHint' => 'Also removes it from the download manager if it hasn\'t downloaded yet.',
			'seerr.notificationsTitle' => 'Notifications',
			'seerr.notificationsEmpty' => 'Nothing new',
			'seerr.notificationsCurrent' => 'Current',
			'seerr.notificationsHistoryEmpty' => 'No read notifications yet',
			'seerr.notificationsHistory' => 'History',
			'seerr.notificationsHistoryHint' => 'Notifications you have read are kept here for 30 days.',
			'seerr.notificationsMarkAllRead' => 'Mark all read',
			'seerr.notificationApproved' => 'Approved. Waiting for the download.',
			'seerr.notificationDeclined' => 'Declined',
			'seerr.notificationPartiallyAvailable' => 'Partly available. Some of it is in your library.',
			'seerr.notificationAvailable' => 'Available in your library',
			'seerr.notificationDownloading' => ({required Object percent}) => 'Downloading, ${percent}%',
			'seerr.notificationExpected' => ({required Object time}) => 'Expected around ${time}',
			'seerr.notificationNotInLibrary' => 'It is not in your library yet.',
			'seerr.cancelAndDeleteMedia' => 'Cancel and delete downloaded media',
			'seerr.cancelAndDeleteMediaHint' => 'Deletes the downloaded files from the server too. This can\'t be undone.',
			'seerr.cancelDeleteConfirmTitle' => 'Delete the downloaded media?',
			'seerr.cancelDeleteConfirmMessage' => 'This cancels your request and permanently deletes the downloaded files from the server.',
			'seerr.cancelDeleteConfirmButton' => 'Delete',
			'seerr.cancelDone' => 'Request cancelled.',
			'seerr.cancelFailed' => ({required Object reason}) => 'Couldn\'t cancel the request: ${reason}',
			'seerr.serverRequests' => 'Server requests',
			'seerr.noServerRequests' => 'No current requests from anyone on the server',
			'seerr.overview' => 'Overview',
			'seerr.request' => 'Request',
			'seerr.availableToWatch' => 'Available to watch',
			'seerr.watchNow' => 'Watch now',
			'seerr.requestSuccess' => 'Requested',
			'seerr.requestFailed' => ({required Object error}) => 'Couldn\'t request: ${error}',
			'seerr.requestSeasonsLabel' => 'Seasons',
			'seerr.requestAllSeasonsLabel' => 'All seasons',
			'seerr.request4kLabel' => 'Request in 4K',
			'seerr.requestWaitsForApproval' => 'Waits for approval',
			'seerr.requestSentForApproval' => 'Sent for approval',
			'seerr.noRequestPermission' => 'Your account can\'t make requests. Ask whoever runs Seerr.',
			'seerr.requestOptions' => 'Options',
			'seerr.requestOptionsLoadFailed' => 'Couldn\'t load Seerr\'s options; the request will use its defaults.',
			'seerr.requestOptionDefault' => 'Default',
			'seerr.requestOptionServer' => 'Server',
			'seerr.requestOptionQuality' => 'Quality profile',
			'seerr.requestOptionFolder' => 'Folder',
			'seerr.requestOptionTags' => 'Tags',
			'seerr.requestBack' => 'Back',
			'seerr.requestSelectAtLeastOneSeason' => 'Select at least one season to request',
			'seerr.statusPending' => 'Pending',
			'seerr.statusApproved' => 'Approved',
			'seerr.statusProcessing' => 'Processing',
			'seerr.statusPartiallyAvailable' => 'Partially available',
			'seerr.statusAvailable' => 'Available',
			'seerr.statusUnknown' => 'Unknown',
			'seerr.statusDeclined' => 'Declined',
			'seerr.statusWithRequester' => ({required Object status, required Object name}) => '${status} · ${name}',
			'seerr.captionWaitingForApproval' => 'Waiting for approval',
			'seerr.captionApproved' => 'Approved, not downloading yet',
			'seerr.captionDownloading' => 'Downloading',
			'seerr.captionDownloadingPercent' => ({required Object percent}) => 'Downloading, ${percent}%',
			_ => null,
		} ?? switch (path) {
			'seerr.captionPartlyInLibrary' => 'Partly in the library',
			'seerr.captionInLibrary' => 'In the library',
			'seerr.captionRequestedBy' => ({required Object name}) => 'Requested by ${name}',
			'seerr.requestedByName' => ({required Object name, required Object date}) => 'Requested by ${name} on ${date}',
			'seerr.requestedOn' => ({required Object date}) => 'Requested on ${date}',
			'seerr.addedViaRadarr' => 'Added via Radarr',
			'seerr.addedViaSonarr' => 'Added via Sonarr',
			'seerr.searchSectionTitle' => 'Discover & request',
			'seerr.trending' => 'Trending',
			'seerr.popularMovies' => 'Popular movies',
			'seerr.popularTv' => 'Popular TV',
			'seerr.genres' => 'Genres',
			'seerr.studios' => 'Studios',
			'seerr.networks' => 'Networks',
			'seerr.streamingPlatforms' => 'Streaming platforms',
			'addServer.addJellyfinTitle' => 'Add Jellyfin server',
			'addServer.serverUrls' => 'Server URLs',
			'addServer.serverUrlsHelper' => 'Multiple URLs allowed, separated by commas.',
			'addServer.findServer' => 'Find server',
			'addServer.searchingLocalServers' => 'Looking for local Jellyfin servers...',
			'addServer.localServers' => 'Local Jellyfin servers',
			'addServer.username' => 'Username',
			'addServer.password' => 'Password',
			'addServer.signIn' => 'Sign in',
			'addServer.change' => 'Change',
			'addServer.required' => 'Required',
			'addServer.couldNotReachServer' => ({required Object error}) => 'Could not reach the server: ${error}',
			'addServer.signInFailed' => ({required Object error}) => 'Sign-in failed: ${error}',
			'addServer.quickConnectFailed' => ({required Object error}) => 'Quick Connect failed: ${error}',
			'addServer.addPlexTitle' => 'Sign in with Plex',
			'addServer.pinExpired' => 'PIN expired before sign-in. Please try again.',
			'addServer.duplicatePlexAccount' => 'Already signed in to Plex. Sign out to switch accounts.',
			'addServer.failedToRegisterAccount' => ({required Object error}) => 'Failed to register account: ${error}',
			'addServer.enterJellyfinUrlError' => 'Enter your Jellyfin server URL',
			'addServer.addConnectionTitle' => 'Add connection',
			'addServer.addConnectionTitleScoped' => ({required Object name}) => 'Add to ${name}',
			'addServer.signInWithPlexCard' => 'Sign in with Plex',
			'addServer.signInWithPlexCardSubtitle' => 'Authorise this device. Shared servers are added.',
			'addServer.signInWithPlexCardSubtitleScoped' => 'Authorise a Plex account. Home users become profiles.',
			'addServer.connectToJellyfinCard' => 'Connect to Jellyfin',
			'addServer.connectToJellyfinCardSubtitle' => 'Enter your server URL, username, and password.',
			'addServer.connectToJellyfinCardSubtitleScoped' => ({required Object name}) => 'Sign in to a Jellyfin server. Binds to ${name}.',
			'addServer.borrowFromAnotherProfile' => 'Borrow from another profile',
			'addServer.borrowFromAnotherProfileSubtitle' => 'Reuse another profile\'s connection. PIN-protected profiles require a PIN.',
			'addServer.selectUser' => 'Select a user',
			'addServer.otherUser' => 'Other',
			'social.title' => 'Social',
			'social.following' => 'People you follow',
			'social.socialProfile' => 'Social profile',
			'social.socialProfileFailed' => 'Couldn\'t open your Social profile. Scrob didn\'t answer.',
			'social.yourProfile' => 'Your profile',
			'social.watchedMovies' => 'Friends watched: Movies',
			'social.watchedShows' => 'Friends watched: TV',
			'social.comments' => 'Friends\' comments',
			'social.empty' => 'Nothing from your friends in this time yet.',
			'social.notConnected' => 'Connect Scrob in Settings to see what your friends are watching.',
			'social.agoNow' => 'just now',
			'social.agoMinutes' => ({required Object count}) => '${count}m ago',
			'social.agoHours' => ({required Object count}) => '${count}h ago',
			'social.agoDays' => ({required Object count}) => '${count}d ago',
			'social.andOthers' => ({required Object first, required Object count}) => '${first} +${count}',
			'social.onTitle' => ({required Object title}) => 'On ${title}',
			'social.openTitle' => 'Open title',
			'social.comment' => 'Comment',
			'social.tmdbUser' => 'TMDB user',
			'scrobProfile.notConnected' => 'Connect Scrob in Settings to see friends and activity.',
			'scrobProfile.private' => 'This profile is private.',
			'scrobProfile.notFound' => 'Profile not found.',
			'scrobProfile.statsWatched' => 'Watched',
			'scrobProfile.statsMovies' => 'Movies',
			'scrobProfile.statsShows' => 'TV',
			'scrobProfile.statsRated' => 'Rated',
			'scrobProfile.watchTimeTitle' => 'Watch time',
			'scrobProfile.watchTimeHoursMinutes' => ({required Object hours, required Object minutes}) => '${hours}h ${minutes}m',
			'scrobProfile.watchTimeMovies' => 'Movies',
			'scrobProfile.watchTimeShows' => 'TV',
			'scrobProfile.genreBreakdownMovies' => 'Top movie genres',
			'scrobProfile.genreBreakdownShows' => 'Top TV genres',
			'scrobProfile.recentlyWatchedMovies' => 'Recently watched movies',
			'scrobProfile.recentlyWatchedShows' => 'Recently watched TV',
			'scrobProfile.topRatedMovies' => 'Top rated movies',
			'scrobProfile.topRatedShows' => 'Top rated TV',
			'scrobProfile.recentComments' => 'Recent comments',
			'scrobProfile.followerCount' => ({required Object count}) => '${count} Followers',
			'scrobProfile.followingCount' => ({required Object count}) => '${count} Following',
			'scrobProfile.tabActivity' => 'Activity',
			'scrobProfile.tabInsights' => 'Insights',
			'scrobProfile.insightActivityTitle' => 'Watched over time',
			'scrobProfile.insightWeekdayTitle' => 'Average per weekday',
			'scrobProfile.insightRatingsTitle' => 'Ratings given',
			'scrobProfile.insightShows' => 'TV',
			'scrobProfile.insightAvgMovie' => ({required Object rating}) => 'Average movie rating: ${rating}',
			'scrobProfile.insightAvgShow' => ({required Object rating}) => 'Average TV rating: ${rating}',
			'scrobProfile.insightsEmpty' => 'Not enough activity yet.',
			'scrobProfile.yourProfile' => 'Your profile',
			'scrobProfile.friendsEmpty' => 'Not following anyone on Scrob yet.',
			'scrobProfile.noData' => 'Nothing here yet.',
			'watchState.nothingToMark' => 'Nothing to mark: no library copy, and no tracker has watch state on for this',
			'watchState.failed' => ({required Object services}) => 'Couldn\'t update ${services}',
			'watchState.partlyFailed' => ({required Object message, required Object services}) => '${message} · ${services} failed',
			'comments.composer.add' => 'Add comment',
			'comments.composer.edit' => 'Edit comment',
			'comments.composer.postingTo' => ({required Object services}) => 'Posts to ${services}',
			'comments.composer.noDestinations' => 'No tracker has Post comments turned on',
			'comments.composer.ratePrompt' => 'Your rating (optional, sent to every tracker with Ratings on)',
			'comments.composer.postFailed' => ({required Object services}) => 'Couldn\'t post: ${services}',
			'comments.composer.partlyPosted' => ({required Object services}) => 'Posted. Failed on ${services}',
			'comments.composer.saveFailed' => ({required Object error}) => 'Couldn\'t save: ${error}',
			'seasons.newYear' => 'New Year',
			'seasons.valentines' => 'Valentine\'s Day',
			'seasons.easter' => 'Easter',
			'seasons.summer' => 'Summer holidays',
			'seasons.halloween' => 'Halloween',
			'seasons.bonfire' => 'Bonfire Night',
			'seasons.christmas' => 'Christmas',
			'seasons.inLibrary' => ({required Object season}) => '${season} in your library',
			'seasons.toRequest' => ({required Object season}) => '${season} to request',
			'seasons.movies' => ({required Object season}) => '${season} movies',
			'seasons.shows' => ({required Object season}) => '${season} shows',
			_ => null,
		};
	}
}
