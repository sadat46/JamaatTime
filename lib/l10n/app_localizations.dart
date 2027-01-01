import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_bn.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('bn'),
    Locale('en'),
  ];

  /// Bottom navigation label for the Home tab
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get nav_home;

  /// Bottom navigation label for the Ebadat tab
  ///
  /// In en, this message translates to:
  /// **'Ebadat'**
  String get nav_ebadat;

  /// Bottom navigation label for the Calendar tab
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get nav_calendar;

  /// Bottom navigation label for the Qibla finder tab
  ///
  /// In en, this message translates to:
  /// **'Qibla'**
  String get nav_qibla;

  /// Bottom navigation label for the Others tab
  ///
  /// In en, this message translates to:
  /// **'Others'**
  String get nav_others;

  /// App bar title on the Qibla finder screen
  ///
  /// In en, this message translates to:
  /// **'Qibla Direction'**
  String get qibla_title;

  /// Numeric Qibla bearing readout, e.g. 278° from North
  ///
  /// In en, this message translates to:
  /// **'{degrees}° from North'**
  String qibla_bearingFromNorth(String degrees);

  /// Confirmation shown when the device points at the Kaaba
  ///
  /// In en, this message translates to:
  /// **'You are facing the Qibla'**
  String get qibla_facingQibla;

  /// Instruction to rotate clockwise toward the Qibla
  ///
  /// In en, this message translates to:
  /// **'Turn {degrees}° to your right'**
  String qibla_turnRight(String degrees);

  /// Instruction to rotate counter-clockwise toward the Qibla
  ///
  /// In en, this message translates to:
  /// **'Turn {degrees}° to your left'**
  String qibla_turnLeft(String degrees);

  /// Single-letter north marker on the compass dial
  ///
  /// In en, this message translates to:
  /// **'N'**
  String get qibla_northLabel;

  /// Single-letter east marker on the compass dial
  ///
  /// In en, this message translates to:
  /// **'E'**
  String get qibla_eastLabel;

  /// Single-letter south marker on the compass dial
  ///
  /// In en, this message translates to:
  /// **'S'**
  String get qibla_southLabel;

  /// Single-letter west marker on the compass dial
  ///
  /// In en, this message translates to:
  /// **'W'**
  String get qibla_westLabel;

  /// Heading shown when the phone is tilted too far from level
  ///
  /// In en, this message translates to:
  /// **'Hold your phone flat'**
  String get qibla_holdFlatTitle;

  /// Explains why a level phone is required for an accurate heading
  ///
  /// In en, this message translates to:
  /// **'Lay the phone flat in your palm, parallel to the ground. Tilted upright, the compass cannot read your direction accurately.'**
  String get qibla_holdFlatBody;

  /// Heading shown when sensor accuracy is low
  ///
  /// In en, this message translates to:
  /// **'Compass needs calibration'**
  String get qibla_calibrateTitle;

  /// Figure-8 calibration instruction
  ///
  /// In en, this message translates to:
  /// **'Move your phone in a figure-8 motion a few times, away from metal and magnets.'**
  String get qibla_calibrateBody;

  /// Heading shown on devices without a magnetometer
  ///
  /// In en, this message translates to:
  /// **'No compass sensor'**
  String get qibla_noCompassTitle;

  /// Explanation and workaround when no magnetometer exists
  ///
  /// In en, this message translates to:
  /// **'This device has no compass, so the dial cannot turn on its own. Face the direction shown above using a compass or a map.'**
  String get qibla_noCompassBody;

  /// Heading shown when no coordinates are available
  ///
  /// In en, this message translates to:
  /// **'Location needed'**
  String get qibla_locationMissingTitle;

  /// Explanation when the Qibla bearing cannot be computed
  ///
  /// In en, this message translates to:
  /// **'The Qibla is calculated from your location. Turn on GPS or set your city in Settings.'**
  String get qibla_locationMissingBody;

  /// Button that opens the system location settings
  ///
  /// In en, this message translates to:
  /// **'Turn on location'**
  String get qibla_enableLocation;

  /// Button that retries resolving the location
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get qibla_retry;

  /// Section header for the language picker in Settings
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settings_languageSection;

  /// Subtitle under the Language section header
  ///
  /// In en, this message translates to:
  /// **'Choose the app display language.'**
  String get settings_languageSubtitle;

  /// Label above the language dropdown field
  ///
  /// In en, this message translates to:
  /// **'App language'**
  String get settings_languageLabel;

  /// Dropdown item label for Bengali
  ///
  /// In en, this message translates to:
  /// **'বাংলা'**
  String get settings_languageBangla;

  /// Dropdown item label for English
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get settings_languageEnglish;

  /// Home-screen widget label when no jamaat is scheduled
  ///
  /// In en, this message translates to:
  /// **'Jamaat N/A'**
  String get widget_jamaatNA;

  /// Home-screen widget label after jamaat window has passed
  ///
  /// In en, this message translates to:
  /// **'Jamaat ended'**
  String get widget_jamaatOver;

  /// Home-screen widget label while jamaat is ongoing
  ///
  /// In en, this message translates to:
  /// **'Jamaat ongoing'**
  String get widget_jamaatOngoing;

  /// Home-screen widget label prefix, e.g. 'Fajr Jamaat in 12m'
  ///
  /// In en, this message translates to:
  /// **'Jamaat in'**
  String get widget_jamaatInSuffix;

  /// Widget countdown label during Sunrise period
  ///
  /// In en, this message translates to:
  /// **'Coming Dhuhr'**
  String get widget_comingDhuhr;

  /// Widget countdown label for normal prayer periods
  ///
  /// In en, this message translates to:
  /// **'Prayer ends in'**
  String get widget_prayerEndsIn;

  /// Widget countdown label during Sunrise using next prayer name
  ///
  /// In en, this message translates to:
  /// **'{prayer} in'**
  String widget_nextPrayerIn(String prayer);

  /// Widget sunrise line showing next prayer jamaat time
  ///
  /// In en, this message translates to:
  /// **'{prayer} Jamaat at {time}'**
  String widget_nextPrayerJamaatAt(String prayer, String time);

  /// Widget countdown label for active prayer period
  ///
  /// In en, this message translates to:
  /// **'{prayer} Time Remaining'**
  String widget_timeRemaining(String prayer);

  /// Name of the Fajr prayer
  ///
  /// In en, this message translates to:
  /// **'Fajr'**
  String get prayer_fajr;

  /// Name of the Sunrise period
  ///
  /// In en, this message translates to:
  /// **'Sunrise'**
  String get prayer_sunrise;

  /// Name of the Dhuhr prayer
  ///
  /// In en, this message translates to:
  /// **'Dhuhr'**
  String get prayer_dhuhr;

  /// Name of the Asr prayer
  ///
  /// In en, this message translates to:
  /// **'Asr'**
  String get prayer_asr;

  /// Name of the Maghrib prayer
  ///
  /// In en, this message translates to:
  /// **'Maghrib'**
  String get prayer_maghrib;

  /// Name of the Isha prayer
  ///
  /// In en, this message translates to:
  /// **'Isha'**
  String get prayer_isha;

  /// Prayer notification title
  ///
  /// In en, this message translates to:
  /// **'{prayer} Prayer'**
  String notification_prayerTitle(String prayer);

  /// Prayer notification body
  ///
  /// In en, this message translates to:
  /// **'{prayer} time remaining 20 minutes.'**
  String notification_prayerBody(String prayer);

  /// Body for the Fajr-start voice notification (id=3101)
  ///
  /// In en, this message translates to:
  /// **'It\'s time for {prayer} prayer.'**
  String notification_fajrStartBody(String prayer);

  /// Jamaat notification title
  ///
  /// In en, this message translates to:
  /// **'{prayer} Jamaat'**
  String notification_jamaatTitle(String prayer);

  /// Jamaat notification body
  ///
  /// In en, this message translates to:
  /// **'{prayer} Jamaat is in 10 minutes.'**
  String notification_jamaatBody(String prayer);

  /// Tooltip on monajat detail copy icon button
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get ebadat_monajatCopyTooltip;

  /// Section label for pronunciation in monajat detail
  ///
  /// In en, this message translates to:
  /// **'Pronunciation'**
  String get ebadat_monajatPronunciationLabel;

  /// Section label for meaning in monajat detail
  ///
  /// In en, this message translates to:
  /// **'Meaning'**
  String get ebadat_monajatMeaningLabel;

  /// Section label for context/fadilat in monajat detail
  ///
  /// In en, this message translates to:
  /// **'Context & Benefit'**
  String get ebadat_monajatContextLabel;

  /// Short label for context line in copied monajat text
  ///
  /// In en, this message translates to:
  /// **'Context'**
  String get ebadat_monajatContextShortLabel;

  /// Primary button label in monajat detail for copy
  ///
  /// In en, this message translates to:
  /// **'Copy Full Dua'**
  String get ebadat_monajatCopyButton;

  /// Snackbar text when monajat copy succeeds
  ///
  /// In en, this message translates to:
  /// **'Copied to clipboard'**
  String get ebadat_monajatCopySuccess;

  /// Snackbar text when monajat copy fails
  ///
  /// In en, this message translates to:
  /// **'Failed to copy'**
  String get ebadat_monajatCopyFailed;

  /// Label for transliteration section in ebadat cards
  ///
  /// In en, this message translates to:
  /// **'Transliteration'**
  String get ebadat_transliterationLabel;

  /// Label for meaning section in ebadat cards
  ///
  /// In en, this message translates to:
  /// **'Meaning'**
  String get ebadat_meaningLabel;

  /// Default expandable references section title
  ///
  /// In en, this message translates to:
  /// **'References'**
  String get ebadat_referencesTitle;

  /// Settings entry and page title for Family Safety
  ///
  /// In en, this message translates to:
  /// **'Family Safety'**
  String get familySafetyTitle;

  /// Settings entry subtitle for Family Safety
  ///
  /// In en, this message translates to:
  /// **'Help protect your family from harmful and distracting online content.'**
  String get familySafetySubtitle;

  /// Intro text on the Family Safety landing page
  ///
  /// In en, this message translates to:
  /// **'Optional on-device tools for family-friendly browsing habits and safer setup guidance.'**
  String get familySafetyIntro;

  /// Family Safety section title for Private DNS based basic website protection
  ///
  /// In en, this message translates to:
  /// **'Basic Website Protection'**
  String get basicWebsiteProtectionTitle;

  /// Subtitle for Basic Website Protection
  ///
  /// In en, this message translates to:
  /// **'Set up family-friendly Private DNS for basic website filtering.'**
  String get basicWebsiteProtectionSubtitle;

  /// Family Safety section title for Other Safety Guide
  ///
  /// In en, this message translates to:
  /// **'Other Safety Guide'**
  String get safeSearchSetupTitle;

  /// Subtitle for Other Safety Guide
  ///
  /// In en, this message translates to:
  /// **'Enable Google SafeSearch, YouTube Restricted Mode, and browser safety settings.'**
  String get safeSearchSetupSubtitle;

  /// Placeholder text for Safe Search Setup during the UI shell phase
  ///
  /// In en, this message translates to:
  /// **'Safe Search and Private DNS guidance will be added in the next phase.'**
  String get safeSearchSetupPlaceholder;

  /// Intro text on the Safe Search Setup page
  ///
  /// In en, this message translates to:
  /// **'Use these device and account settings to make search, video, and browsing safer for family use.'**
  String get safeSearchSetupIntro;

  /// Guide card title for Google SafeSearch
  ///
  /// In en, this message translates to:
  /// **'Google SafeSearch'**
  String get safeSearchGoogleTitle;

  /// Guide text for Google SafeSearch
  ///
  /// In en, this message translates to:
  /// **'Turn on SafeSearch in Google Search settings for each signed-in account and browser profile your family uses.'**
  String get safeSearchGoogleBody;

  /// Guide card title for YouTube Restricted Mode
  ///
  /// In en, this message translates to:
  /// **'YouTube Restricted Mode'**
  String get safeSearchYoutubeTitle;

  /// Guide text for YouTube Restricted Mode
  ///
  /// In en, this message translates to:
  /// **'Open YouTube settings and enable Restricted Mode. Repeat this for each browser, app profile, and child account.'**
  String get safeSearchYoutubeBody;

  /// Guide card title for Android Private DNS
  ///
  /// In en, this message translates to:
  /// **'Android Private DNS'**
  String get safeSearchPrivateDnsTitle;

  /// Guide text for Android Private DNS
  ///
  /// In en, this message translates to:
  /// **'For stronger family filtering, set Android Private DNS to the CleanBrowsing family host shown below. This app only opens the settings screen; it does not change the system setting.'**
  String get safeSearchPrivateDnsBody;

  /// Guide card title for browser safe-mode tips
  ///
  /// In en, this message translates to:
  /// **'Browser Safe Mode'**
  String get safeSearchBrowserTitle;

  /// Guide text for browser safe-mode tips
  ///
  /// In en, this message translates to:
  /// **'Use child profiles, disable private browsing where your browser allows it, and keep safe browsing protection enabled.'**
  String get safeSearchBrowserBody;

  /// Private DNS status card title
  ///
  /// In en, this message translates to:
  /// **'Current Private DNS'**
  String get privateDnsStatusTitle;

  /// Loading text while reading Private DNS state
  ///
  /// In en, this message translates to:
  /// **'Checking Private DNS status...'**
  String get privateDnsLoading;

  /// Label for Private DNS mode
  ///
  /// In en, this message translates to:
  /// **'Mode'**
  String get privateDnsModeLabel;

  /// Label for Private DNS host
  ///
  /// In en, this message translates to:
  /// **'Host'**
  String get privateDnsHostLabel;

  /// Private DNS host value when no hostname is configured
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get privateDnsHostNotSet;

  /// Private DNS mode value for off
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get privateDnsModeOff;

  /// Private DNS mode value for opportunistic/automatic
  ///
  /// In en, this message translates to:
  /// **'Automatic'**
  String get privateDnsModeAutomatic;

  /// Private DNS mode value for hostname mode
  ///
  /// In en, this message translates to:
  /// **'Private DNS provider hostname'**
  String get privateDnsModeHostname;

  /// Private DNS mode value when platform channel is unavailable
  ///
  /// In en, this message translates to:
  /// **'Unavailable on this platform'**
  String get privateDnsModeUnsupported;

  /// Private DNS mode value when Android returns no recognized mode
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get privateDnsModeUnknown;

  /// Warning shown when Private DNS uses a known DoH/DoT provider hostname
  ///
  /// In en, this message translates to:
  /// **'Private DNS is set to a DoH provider. Website Protection (when enabled later) cannot inspect DoH traffic — consider switching Private DNS to Off or to family-filter-dns.cleanbrowsing.org for stronger filtering.'**
  String get privateDnsDohProviderWarning;

  /// Private DNS status unavailable message
  ///
  /// In en, this message translates to:
  /// **'Private DNS status is unavailable on this device.'**
  String get privateDnsStatusUnavailable;

  /// Label before the recommended CleanBrowsing family DNS hostname
  ///
  /// In en, this message translates to:
  /// **'Recommended family DNS host'**
  String get privateDnsRecommendedHostLabel;

  /// Button label for copying the recommended family DNS host
  ///
  /// In en, this message translates to:
  /// **'Copy DNS host'**
  String get safeSearchCopyDnsHostCta;

  /// Button label for opening Android network settings
  ///
  /// In en, this message translates to:
  /// **'Open Network Settings'**
  String get safeSearchOpenNetworkSettingsCta;

  /// Tooltip for refreshing Private DNS status
  ///
  /// In en, this message translates to:
  /// **'Refresh status'**
  String get safeSearchRefreshStatusCta;

  /// Snackbar message after copying DNS host
  ///
  /// In en, this message translates to:
  /// **'DNS host copied to clipboard.'**
  String get safeSearchCopiedDnsHostMessage;

  /// Snackbar message when network settings intent is unavailable
  ///
  /// In en, this message translates to:
  /// **'Network settings could not be opened on this device.'**
  String get safeSearchNetworkSettingsUnavailable;

  /// Family Safety privacy explanation page title
  ///
  /// In en, this message translates to:
  /// **'Privacy'**
  String get privacyExplanationTitle;

  /// Family Safety privacy explanation tile subtitle
  ///
  /// In en, this message translates to:
  /// **'Understand what Family Safety does locally on this device.'**
  String get privacyExplanationSubtitle;

  /// Privacy explanation for the Family Safety section
  ///
  /// In en, this message translates to:
  /// **'Family Safety is optional and off by default. It only shows you how to use settings that already exist on your device and in your accounts. The app does not use a VPN, Accessibility services, or screen overlays, does not read or upload your browsing, does not intercept HTTPS, and asks for no extra permissions.'**
  String get familySafetyPrivacyExplanation;

  /// Negative action on Family Safety disclosure dialogs
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get familySafetyNotNowCta;

  /// Positive action on Website Protection VPN disclosure dialog
  ///
  /// In en, this message translates to:
  /// **'Continue and grant permission'**
  String get familySafetyContinueGrantPermissionCta;

  /// Heading for the honesty paragraph on the privacy explanation page
  ///
  /// In en, this message translates to:
  /// **'Limits of Website Protection'**
  String get websiteProtectionLimitsTitle;

  /// Bullet list of Website Protection limitations
  ///
  /// In en, this message translates to:
  /// **'• Filtering works only while the family DNS server stays set in Android\'s Private DNS setting.\n• Browsers with their own encrypted DNS (DoH) turned on, such as Firefox or Brave, bypass it.\n• Apps with hardcoded DNS servers cannot be filtered.\n• Another network, a VPN app, or a different user profile on the device can bypass it.\n• Anyone who can open Android Settings can turn it off.\nThis is a helpful guard, not a guarantee.'**
  String get websiteProtectionLimitsBullets;

  /// In-app updater: AvailableTitle
  ///
  /// In en, this message translates to:
  /// **'Update available'**
  String get appUpdateAvailableTitle;

  /// In-app updater: AvailableBody
  ///
  /// In en, this message translates to:
  /// **'Version {version} is available.'**
  String appUpdateAvailableBody(String version);

  /// In-app updater: Size
  ///
  /// In en, this message translates to:
  /// **'Download size: {size} MB'**
  String appUpdateSize(String size);

  /// In-app updater: DownloadingTitle
  ///
  /// In en, this message translates to:
  /// **'Downloading update'**
  String get appUpdateDownloadingTitle;

  /// In-app updater: Progress
  ///
  /// In en, this message translates to:
  /// **'{percent}% · {received} of {total} MB'**
  String appUpdateProgress(int percent, String received, String total);

  /// In-app updater: ReadyTitle
  ///
  /// In en, this message translates to:
  /// **'Update ready'**
  String get appUpdateReadyTitle;

  /// In-app updater: ReadyBody
  ///
  /// In en, this message translates to:
  /// **'Version {version} has been downloaded and verified.'**
  String appUpdateReadyBody(String version);

  /// In-app updater: InstallHint
  ///
  /// In en, this message translates to:
  /// **'Android will ask you to confirm the install. If asked, allow Jamaat Time to install apps from this source.'**
  String get appUpdateInstallHint;

  /// In-app updater: FailedTitle
  ///
  /// In en, this message translates to:
  /// **'Update failed'**
  String get appUpdateFailedTitle;

  /// In-app updater: ErrorNetwork
  ///
  /// In en, this message translates to:
  /// **'The update could not be downloaded. Check your connection and try again.'**
  String get appUpdateErrorNetwork;

  /// In-app updater: ErrorStorage
  ///
  /// In en, this message translates to:
  /// **'Not enough storage to download the update.'**
  String get appUpdateErrorStorage;

  /// In-app updater: ErrorVerification
  ///
  /// In en, this message translates to:
  /// **'The downloaded file did not pass verification. Please try again.'**
  String get appUpdateErrorVerification;

  /// In-app updater: ErrorSave
  ///
  /// In en, this message translates to:
  /// **'The update could not be saved. Please try again.'**
  String get appUpdateErrorSave;

  /// In-app updater: ErrorInstaller
  ///
  /// In en, this message translates to:
  /// **'The installer could not be opened.'**
  String get appUpdateErrorInstaller;

  /// In-app updater: Later
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get appUpdateLater;

  /// In-app updater: Update
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get appUpdateUpdate;

  /// In-app updater: Cancel
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get appUpdateCancel;

  /// In-app updater: Install
  ///
  /// In en, this message translates to:
  /// **'Install'**
  String get appUpdateInstall;

  /// In-app updater: Close
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get appUpdateClose;

  /// In-app updater: Retry
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get appUpdateRetry;

  /// In-app updater: Check
  ///
  /// In en, this message translates to:
  /// **'Check for Updates'**
  String get appUpdateCheck;

  /// In-app updater: Checking
  ///
  /// In en, this message translates to:
  /// **'Checking...'**
  String get appUpdateChecking;

  /// In-app updater: UpToDate
  ///
  /// In en, this message translates to:
  /// **'You are using the latest version'**
  String get appUpdateUpToDate;

  /// In-app updater: Incompatible
  ///
  /// In en, this message translates to:
  /// **'A new version exists, but it does not support this phone.'**
  String get appUpdateIncompatible;

  /// In-app updater: CheckFailed
  ///
  /// In en, this message translates to:
  /// **'Could not check for updates'**
  String get appUpdateCheckFailed;

  /// In-app updater: OpenDownloadPage
  ///
  /// In en, this message translates to:
  /// **'Open download page'**
  String get appUpdateOpenDownloadPage;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['bn', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'bn':
      return AppLocalizationsBn();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
