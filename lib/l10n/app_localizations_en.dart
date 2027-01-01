// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get nav_home => 'Home';

  @override
  String get nav_ebadat => 'Ebadat';

  @override
  String get nav_calendar => 'Calendar';

  @override
  String get nav_qibla => 'Qibla';

  @override
  String get nav_others => 'Others';

  @override
  String get qibla_title => 'Qibla Direction';

  @override
  String qibla_bearingFromNorth(String degrees) {
    return '$degrees° from North';
  }

  @override
  String get qibla_facingQibla => 'You are facing the Qibla';

  @override
  String qibla_turnRight(String degrees) {
    return 'Turn $degrees° to your right';
  }

  @override
  String qibla_turnLeft(String degrees) {
    return 'Turn $degrees° to your left';
  }

  @override
  String get qibla_northLabel => 'N';

  @override
  String get qibla_eastLabel => 'E';

  @override
  String get qibla_southLabel => 'S';

  @override
  String get qibla_westLabel => 'W';

  @override
  String get qibla_holdFlatTitle => 'Hold your phone flat';

  @override
  String get qibla_holdFlatBody =>
      'Lay the phone flat in your palm, parallel to the ground. Tilted upright, the compass cannot read your direction accurately.';

  @override
  String get qibla_calibrateTitle => 'Compass needs calibration';

  @override
  String get qibla_calibrateBody =>
      'Move your phone in a figure-8 motion a few times, away from metal and magnets.';

  @override
  String get qibla_noCompassTitle => 'No compass sensor';

  @override
  String get qibla_noCompassBody =>
      'This device has no compass, so the dial cannot turn on its own. Face the direction shown above using a compass or a map.';

  @override
  String get qibla_locationMissingTitle => 'Location needed';

  @override
  String get qibla_locationMissingBody =>
      'The Qibla is calculated from your location. Turn on GPS or set your city in Settings.';

  @override
  String get qibla_enableLocation => 'Turn on location';

  @override
  String get qibla_retry => 'Try again';

  @override
  String get settings_languageSection => 'Language';

  @override
  String get settings_languageSubtitle => 'Choose the app display language.';

  @override
  String get settings_languageLabel => 'App language';

  @override
  String get settings_languageBangla => 'বাংলা';

  @override
  String get settings_languageEnglish => 'English';

  @override
  String get widget_jamaatNA => 'Jamaat N/A';

  @override
  String get widget_jamaatOver => 'Jamaat ended';

  @override
  String get widget_jamaatOngoing => 'Jamaat ongoing';

  @override
  String get widget_jamaatInSuffix => 'Jamaat in';

  @override
  String get widget_comingDhuhr => 'Coming Dhuhr';

  @override
  String get widget_prayerEndsIn => 'Prayer ends in';

  @override
  String widget_nextPrayerIn(String prayer) {
    return '$prayer in';
  }

  @override
  String widget_nextPrayerJamaatAt(String prayer, String time) {
    return '$prayer Jamaat at $time';
  }

  @override
  String widget_timeRemaining(String prayer) {
    return '$prayer Time Remaining';
  }

  @override
  String get prayer_fajr => 'Fajr';

  @override
  String get prayer_sunrise => 'Sunrise';

  @override
  String get prayer_dhuhr => 'Dhuhr';

  @override
  String get prayer_asr => 'Asr';

  @override
  String get prayer_maghrib => 'Maghrib';

  @override
  String get prayer_isha => 'Isha';

  @override
  String notification_prayerTitle(String prayer) {
    return '$prayer Prayer';
  }

  @override
  String notification_prayerBody(String prayer) {
    return '$prayer time remaining 20 minutes.';
  }

  @override
  String notification_fajrStartBody(String prayer) {
    return 'It\'s time for $prayer prayer.';
  }

  @override
  String notification_jamaatTitle(String prayer) {
    return '$prayer Jamaat';
  }

  @override
  String notification_jamaatBody(String prayer) {
    return '$prayer Jamaat is in 10 minutes.';
  }

  @override
  String get ebadat_monajatCopyTooltip => 'Copy';

  @override
  String get ebadat_monajatPronunciationLabel => 'Pronunciation';

  @override
  String get ebadat_monajatMeaningLabel => 'Meaning';

  @override
  String get ebadat_monajatContextLabel => 'Context & Benefit';

  @override
  String get ebadat_monajatContextShortLabel => 'Context';

  @override
  String get ebadat_monajatCopyButton => 'Copy Full Dua';

  @override
  String get ebadat_monajatCopySuccess => 'Copied to clipboard';

  @override
  String get ebadat_monajatCopyFailed => 'Failed to copy';

  @override
  String get ebadat_transliterationLabel => 'Transliteration';

  @override
  String get ebadat_meaningLabel => 'Meaning';

  @override
  String get ebadat_referencesTitle => 'References';

  @override
  String get familySafetyTitle => 'Family Safety';

  @override
  String get familySafetySubtitle =>
      'Help protect your family from harmful and distracting online content.';

  @override
  String get familySafetyIntro =>
      'Optional on-device tools for family-friendly browsing habits and safer setup guidance.';

  @override
  String get basicWebsiteProtectionTitle => 'Basic Website Protection';

  @override
  String get basicWebsiteProtectionSubtitle =>
      'Set up family-friendly Private DNS for basic website filtering.';

  @override
  String get safeSearchSetupTitle => 'Other Safety Guide';

  @override
  String get safeSearchSetupSubtitle =>
      'Enable Google SafeSearch, YouTube Restricted Mode, and browser safety settings.';

  @override
  String get safeSearchSetupPlaceholder =>
      'Safe Search and Private DNS guidance will be added in the next phase.';

  @override
  String get safeSearchSetupIntro =>
      'Use these device and account settings to make search, video, and browsing safer for family use.';

  @override
  String get safeSearchGoogleTitle => 'Google SafeSearch';

  @override
  String get safeSearchGoogleBody =>
      'Turn on SafeSearch in Google Search settings for each signed-in account and browser profile your family uses.';

  @override
  String get safeSearchYoutubeTitle => 'YouTube Restricted Mode';

  @override
  String get safeSearchYoutubeBody =>
      'Open YouTube settings and enable Restricted Mode. Repeat this for each browser, app profile, and child account.';

  @override
  String get safeSearchPrivateDnsTitle => 'Android Private DNS';

  @override
  String get safeSearchPrivateDnsBody =>
      'For stronger family filtering, set Android Private DNS to the CleanBrowsing family host shown below. This app only opens the settings screen; it does not change the system setting.';

  @override
  String get safeSearchBrowserTitle => 'Browser Safe Mode';

  @override
  String get safeSearchBrowserBody =>
      'Use child profiles, disable private browsing where your browser allows it, and keep safe browsing protection enabled.';

  @override
  String get privateDnsStatusTitle => 'Current Private DNS';

  @override
  String get privateDnsLoading => 'Checking Private DNS status...';

  @override
  String get privateDnsModeLabel => 'Mode';

  @override
  String get privateDnsHostLabel => 'Host';

  @override
  String get privateDnsHostNotSet => 'Not set';

  @override
  String get privateDnsModeOff => 'Off';

  @override
  String get privateDnsModeAutomatic => 'Automatic';

  @override
  String get privateDnsModeHostname => 'Private DNS provider hostname';

  @override
  String get privateDnsModeUnsupported => 'Unavailable on this platform';

  @override
  String get privateDnsModeUnknown => 'Unknown';

  @override
  String get privateDnsDohProviderWarning =>
      'Private DNS is set to a DoH provider. Website Protection (when enabled later) cannot inspect DoH traffic — consider switching Private DNS to Off or to family-filter-dns.cleanbrowsing.org for stronger filtering.';

  @override
  String get privateDnsStatusUnavailable =>
      'Private DNS status is unavailable on this device.';

  @override
  String get privateDnsRecommendedHostLabel => 'Recommended family DNS host';

  @override
  String get safeSearchCopyDnsHostCta => 'Copy DNS host';

  @override
  String get safeSearchOpenNetworkSettingsCta => 'Open Network Settings';

  @override
  String get safeSearchRefreshStatusCta => 'Refresh status';

  @override
  String get safeSearchCopiedDnsHostMessage => 'DNS host copied to clipboard.';

  @override
  String get safeSearchNetworkSettingsUnavailable =>
      'Network settings could not be opened on this device.';

  @override
  String get privacyExplanationTitle => 'Privacy';

  @override
  String get privacyExplanationSubtitle =>
      'Understand what Family Safety does locally on this device.';

  @override
  String get familySafetyPrivacyExplanation =>
      'Family Safety is optional and off by default. It only shows you how to use settings that already exist on your device and in your accounts. The app does not use a VPN, Accessibility services, or screen overlays, does not read or upload your browsing, does not intercept HTTPS, and asks for no extra permissions.';

  @override
  String get familySafetyNotNowCta => 'Not now';

  @override
  String get familySafetyContinueGrantPermissionCta =>
      'Continue and grant permission';

  @override
  String get websiteProtectionLimitsTitle => 'Limits of Website Protection';

  @override
  String get websiteProtectionLimitsBullets =>
      '• Filtering works only while the family DNS server stays set in Android\'s Private DNS setting.\n• Browsers with their own encrypted DNS (DoH) turned on, such as Firefox or Brave, bypass it.\n• Apps with hardcoded DNS servers cannot be filtered.\n• Another network, a VPN app, or a different user profile on the device can bypass it.\n• Anyone who can open Android Settings can turn it off.\nThis is a helpful guard, not a guarantee.';

  @override
  String get appUpdateAvailableTitle => 'Update available';

  @override
  String appUpdateAvailableBody(String version) {
    return 'Version $version is available.';
  }

  @override
  String appUpdateSize(String size) {
    return 'Download size: $size MB';
  }

  @override
  String get appUpdateDownloadingTitle => 'Downloading update';

  @override
  String appUpdateProgress(int percent, String received, String total) {
    return '$percent% · $received of $total MB';
  }

  @override
  String get appUpdateReadyTitle => 'Update ready';

  @override
  String appUpdateReadyBody(String version) {
    return 'Version $version has been downloaded and verified.';
  }

  @override
  String get appUpdateInstallHint =>
      'Android will ask you to confirm the install. If asked, allow Jamaat Time to install apps from this source.';

  @override
  String get appUpdateFailedTitle => 'Update failed';

  @override
  String get appUpdateErrorNetwork =>
      'The update could not be downloaded. Check your connection and try again.';

  @override
  String get appUpdateErrorStorage =>
      'Not enough storage to download the update.';

  @override
  String get appUpdateErrorVerification =>
      'The downloaded file did not pass verification. Please try again.';

  @override
  String get appUpdateErrorSave =>
      'The update could not be saved. Please try again.';

  @override
  String get appUpdateErrorInstaller => 'The installer could not be opened.';

  @override
  String get appUpdateLater => 'Later';

  @override
  String get appUpdateUpdate => 'Update';

  @override
  String get appUpdateCancel => 'Cancel';

  @override
  String get appUpdateInstall => 'Install';

  @override
  String get appUpdateClose => 'Close';

  @override
  String get appUpdateRetry => 'Retry';

  @override
  String get appUpdateCheck => 'Check for Updates';

  @override
  String get appUpdateChecking => 'Checking...';

  @override
  String get appUpdateUpToDate => 'You are using the latest version';

  @override
  String get appUpdateIncompatible =>
      'A new version exists, but it does not support this phone.';

  @override
  String get appUpdateCheckFailed => 'Could not check for updates';

  @override
  String get appUpdateOpenDownloadPage => 'Open download page';
}
