// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Bengali Bangla (`bn`).
class AppLocalizationsBn extends AppLocalizations {
  AppLocalizationsBn([String locale = 'bn']) : super(locale);

  @override
  String get nav_home => 'হোম';

  @override
  String get nav_ebadat => 'ইবাদত';

  @override
  String get nav_calendar => 'ক্যালেন্ডার';

  @override
  String get nav_qibla => 'কিবলা';

  @override
  String get nav_others => 'অন্যান্য';

  @override
  String get qibla_title => 'কিবলার দিক';

  @override
  String qibla_bearingFromNorth(String degrees) {
    return 'উত্তর থেকে $degrees°';
  }

  @override
  String get qibla_facingQibla => 'আপনি কিবলামুখী আছেন';

  @override
  String qibla_turnRight(String degrees) {
    return '$degrees° ডানে ঘুরুন';
  }

  @override
  String qibla_turnLeft(String degrees) {
    return '$degrees° বামে ঘুরুন';
  }

  @override
  String get qibla_northLabel => 'উ';

  @override
  String get qibla_eastLabel => 'পূ';

  @override
  String get qibla_southLabel => 'দ';

  @override
  String get qibla_westLabel => 'প';

  @override
  String get qibla_holdFlatTitle => 'ফোনটি সমতলভাবে ধরুন';

  @override
  String get qibla_holdFlatBody =>
      'ফোনটি হাতের তালুতে মাটির সমান্তরালভাবে রাখুন। খাড়া করে ধরলে কম্পাস সঠিক দিক নির্ণয় করতে পারে না।';

  @override
  String get qibla_calibrateTitle => 'কম্পাস ক্যালিব্রেট করা প্রয়োজন';

  @override
  String get qibla_calibrateBody =>
      'ধাতব বস্তু ও চুম্বক থেকে দূরে গিয়ে ফোনটি কয়েকবার ৮ আকৃতিতে ঘোরান।';

  @override
  String get qibla_noCompassTitle => 'কম্পাস সেন্সর নেই';

  @override
  String get qibla_noCompassBody =>
      'এই ফোনে কম্পাস নেই, তাই কাঁটা নিজে থেকে ঘুরবে না। উপরে দেখানো দিকটি কম্পাস বা মানচিত্র দিয়ে মিলিয়ে নিন।';

  @override
  String get qibla_locationMissingTitle => 'অবস্থান প্রয়োজন';

  @override
  String get qibla_locationMissingBody =>
      'আপনার অবস্থান থেকে কিবলা নির্ণয় করা হয়। জিপিএস চালু করুন অথবা সেটিংসে আপনার শহর নির্বাচন করুন।';

  @override
  String get qibla_enableLocation => 'লোকেশন চালু করুন';

  @override
  String get qibla_retry => 'আবার চেষ্টা করুন';

  @override
  String get settings_languageSection => 'ভাষা';

  @override
  String get settings_languageSubtitle => 'অ্যাপের প্রদর্শন ভাষা বেছে নিন।';

  @override
  String get settings_languageLabel => 'অ্যাপের ভাষা';

  @override
  String get settings_languageBangla => 'বাংলা';

  @override
  String get settings_languageEnglish => 'English';

  @override
  String get widget_jamaatNA => 'জামাত নেই';

  @override
  String get widget_jamaatOver => 'জামাত শেষ';

  @override
  String get widget_jamaatOngoing => 'জামাত চলমান';

  @override
  String get widget_jamaatInSuffix => 'জামাত শুরু হতে বাকি';

  @override
  String get widget_comingDhuhr => 'আসছে যোহর';

  @override
  String get widget_prayerEndsIn => 'ওয়াক্ত শেষ হতে বাকি';

  @override
  String widget_nextPrayerIn(String prayer) {
    return '$prayer শুরু হবে';
  }

  @override
  String widget_nextPrayerJamaatAt(String prayer, String time) {
    return '$prayer জামাত $time';
  }

  @override
  String widget_timeRemaining(String prayer) {
    return '$prayer বাকি';
  }

  @override
  String get prayer_fajr => 'ফজর';

  @override
  String get prayer_sunrise => 'সূর্যোদয়';

  @override
  String get prayer_dhuhr => 'যোহর';

  @override
  String get prayer_asr => 'আসর';

  @override
  String get prayer_maghrib => 'মাগরিব';

  @override
  String get prayer_isha => 'এশা';

  @override
  String notification_prayerTitle(String prayer) {
    return '$prayer নামাজ';
  }

  @override
  String notification_prayerBody(String prayer) {
    return '$prayer নামাজের সময় আর ২০ মিনিট বাকি।';
  }

  @override
  String notification_fajrStartBody(String prayer) {
    return '$prayer নামাজের সময় হয়েছে।';
  }

  @override
  String notification_jamaatTitle(String prayer) {
    return '$prayer জামাত';
  }

  @override
  String notification_jamaatBody(String prayer) {
    return '$prayer জামাত শুরু হবে ১০ মিনিট পরে।';
  }

  @override
  String get ebadat_monajatCopyTooltip => 'কপি করুন';

  @override
  String get ebadat_monajatPronunciationLabel => 'উচ্চারণ';

  @override
  String get ebadat_monajatMeaningLabel => 'অর্থ';

  @override
  String get ebadat_monajatContextLabel => 'প্রসঙ্গ ও ফযিলত';

  @override
  String get ebadat_monajatContextShortLabel => 'প্রসঙ্গ';

  @override
  String get ebadat_monajatCopyButton => 'সম্পূর্ণ দোয়া কপি করুন';

  @override
  String get ebadat_monajatCopySuccess => 'ক্লিপবোর্ডে কপি হয়েছে';

  @override
  String get ebadat_monajatCopyFailed => 'কপি করতে সমস্যা হয়েছে';

  @override
  String get ebadat_transliterationLabel => 'উচ্চারণ';

  @override
  String get ebadat_meaningLabel => 'অর্থ';

  @override
  String get ebadat_referencesTitle => 'সূত্রসমূহ';

  @override
  String get familySafetyTitle => 'ফ্যামিলি সেফটি';

  @override
  String get familySafetySubtitle =>
      'ক্ষতিকর ও মনোযোগ নষ্ট করা অনলাইন কনটেন্ট থেকে পরিবারকে সুরক্ষিত রাখতে সহায়তা করুন।';

  @override
  String get familySafetyIntro =>
      'পরিবারবান্ধব ব্রাউজিং অভ্যাস ও নিরাপদ সেটআপের জন্য ঐচ্ছিক অন-ডিভাইস টুল।';

  @override
  String get basicWebsiteProtectionTitle => 'বেসিক ওয়েবসাইট প্রোটেকশন';

  @override
  String get basicWebsiteProtectionSubtitle =>
      'বেসিক ওয়েবসাইট ফিল্টারিংয়ের জন্য পরিবারবান্ধব Private DNS সেটআপ করুন।';

  @override
  String get safeSearchSetupTitle => 'অন্যান্য সেফটি গাইড';

  @override
  String get safeSearchSetupSubtitle =>
      'Google SafeSearch, YouTube Restricted Mode, এবং ব্রাউজার সেফটি সেটিংস চালু করুন।';

  @override
  String get safeSearchSetupPlaceholder =>
      'সেফ সার্চ ও Private DNS নির্দেশনা পরের ধাপে যোগ করা হবে।';

  @override
  String get safeSearchSetupIntro =>
      'পরিবারের ব্যবহারের জন্য সার্চ, ভিডিও, এবং ব্রাউজিং আরও নিরাপদ করতে এই ডিভাইস ও অ্যাকাউন্ট সেটিংস ব্যবহার করুন।';

  @override
  String get safeSearchGoogleTitle => 'Google SafeSearch';

  @override
  String get safeSearchGoogleBody =>
      'আপনার পরিবার যে প্রতিটি সাইন-ইন করা অ্যাকাউন্ট ও ব্রাউজার প্রোফাইল ব্যবহার করে, সেগুলোর Google Search settings থেকে SafeSearch চালু করুন।';

  @override
  String get safeSearchYoutubeTitle => 'YouTube Restricted Mode';

  @override
  String get safeSearchYoutubeBody =>
      'YouTube settings খুলে Restricted Mode চালু করুন। প্রতিটি ব্রাউজার, অ্যাপ প্রোফাইল, এবং শিশুর অ্যাকাউন্টের জন্য এটি আবার করুন।';

  @override
  String get safeSearchPrivateDnsTitle => 'Android Private DNS';

  @override
  String get safeSearchPrivateDnsBody =>
      'আরও শক্তিশালী পরিবার-ফিল্টারিংয়ের জন্য Android Private DNS-এ নিচের CleanBrowsing family host সেট করুন। এই অ্যাপ শুধু settings screen খুলে; সিস্টেম সেটিং বদলায় না।';

  @override
  String get safeSearchBrowserTitle => 'ব্রাউজার সেফ মোড';

  @override
  String get safeSearchBrowserBody =>
      'চাইল্ড প্রোফাইল ব্যবহার করুন, ব্রাউজার অনুমতি দিলে private browsing বন্ধ করুন, এবং safe browsing protection চালু রাখুন।';

  @override
  String get privateDnsStatusTitle => 'বর্তমান Private DNS';

  @override
  String get privateDnsLoading => 'Private DNS status দেখা হচ্ছে...';

  @override
  String get privateDnsModeLabel => 'মোড';

  @override
  String get privateDnsHostLabel => 'হোস্ট';

  @override
  String get privateDnsHostNotSet => 'সেট করা নেই';

  @override
  String get privateDnsModeOff => 'বন্ধ';

  @override
  String get privateDnsModeAutomatic => 'অটোমেটিক';

  @override
  String get privateDnsModeHostname => 'Private DNS provider hostname';

  @override
  String get privateDnsModeUnsupported => 'এই প্ল্যাটফর্মে নেই';

  @override
  String get privateDnsModeUnknown => 'অজানা';

  @override
  String get privateDnsDohProviderWarning =>
      'Private DNS একটি DoH provider-এ সেট করা আছে। Website Protection (পরে চালু হলে) DoH traffic দেখতে পারবে না — শক্তিশালী filtering-এর জন্য Private DNS Off করুন অথবা family-filter-dns.cleanbrowsing.org ব্যবহার করুন।';

  @override
  String get privateDnsStatusUnavailable =>
      'এই ডিভাইসে Private DNS status পাওয়া যাচ্ছে না।';

  @override
  String get privateDnsRecommendedHostLabel => 'প্রস্তাবিত family DNS host';

  @override
  String get safeSearchCopyDnsHostCta => 'DNS host কপি করুন';

  @override
  String get safeSearchOpenNetworkSettingsCta => 'Network Settings খুলুন';

  @override
  String get safeSearchRefreshStatusCta => 'Status refresh করুন';

  @override
  String get safeSearchCopiedDnsHostMessage =>
      'DNS host clipboard-এ কপি হয়েছে।';

  @override
  String get safeSearchNetworkSettingsUnavailable =>
      'এই ডিভাইসে Network settings খোলা যায়নি।';

  @override
  String get privacyExplanationTitle => 'প্রাইভেসি';

  @override
  String get privacyExplanationSubtitle =>
      'এই ডিভাইসে ফ্যামিলি সেফটি লোকালি কী করে তা জানুন।';

  @override
  String get familySafetyPrivacyExplanation =>
      'ফ্যামিলি সেফটি ঐচ্ছিক এবং ডিফল্টভাবে বন্ধ। এটি শুধু দেখিয়ে দেয় কীভাবে আপনার ডিভাইস ও অ্যাকাউন্টে আগে থেকেই থাকা সেটিংস ব্যবহার করবেন। অ্যাপটি কোনো VPN, Accessibility সার্ভিস বা overlay ব্যবহার করে না, আপনার ব্রাউজিং পড়ে না বা আপলোড করে না, HTTPS interception করে না, এবং কোনো বাড়তি পারমিশন চায় না।';

  @override
  String get familySafetyNotNowCta => 'এখন নয়';

  @override
  String get familySafetyContinueGrantPermissionCta =>
      'চালিয়ে যান এবং পারমিশন দিন';

  @override
  String get websiteProtectionLimitsTitle => 'ওয়েবসাইট প্রোটেকশনের সীমাবদ্ধতা';

  @override
  String get websiteProtectionLimitsBullets =>
      '• Android-এর Private DNS সেটিংসে ফ্যামিলি DNS সার্ভার সেট থাকা অবস্থায়ই কেবল ফিল্টারিং কাজ করে।\n• Firefox বা Brave-এর মতো ব্রাউজারে নিজস্ব এনক্রিপ্টেড DNS (DoH) চালু থাকলে তা এড়িয়ে যায়।\n• হার্ডকোডেড DNS সার্ভার থাকা অ্যাপ ফিল্টার করা যায় না।\n• অন্য নেটওয়ার্ক, কোনো VPN অ্যাপ, বা ডিভাইসের অন্য ইউজার প্রোফাইল দিয়ে এড়ানো সম্ভব।\n• যে কেউ Android Settings খুলতে পারলে এটি বন্ধ করে দিতে পারে।\nএটি একটি সহায়ক সুরক্ষা, পূর্ণ গ্যারান্টি নয়।';

  @override
  String get appUpdateAvailableTitle => 'আপডেট পাওয়া গেছে';

  @override
  String appUpdateAvailableBody(String version) {
    return 'নতুন ভার্সন $version পাওয়া যাচ্ছে।';
  }

  @override
  String appUpdateSize(String size) {
    return 'ডাউনলোড সাইজ: $size MB';
  }

  @override
  String get appUpdateDownloadingTitle => 'আপডেট ডাউনলোড হচ্ছে';

  @override
  String appUpdateProgress(int percent, String received, String total) {
    return '$percent% · $total MB-এর মধ্যে $received MB';
  }

  @override
  String get appUpdateReadyTitle => 'আপডেট প্রস্তুত';

  @override
  String appUpdateReadyBody(String version) {
    return 'ভার্সন $version ডাউনলোড ও যাচাই করা হয়েছে।';
  }

  @override
  String get appUpdateInstallHint =>
      'ইনস্টল নিশ্চিত করতে Android অনুমতি চাইবে। চাইলে Jamaat Time-কে এই উৎস থেকে অ্যাপ ইনস্টলের অনুমতি দিন।';

  @override
  String get appUpdateFailedTitle => 'আপডেট হয়নি';

  @override
  String get appUpdateErrorNetwork =>
      'আপডেট ডাউনলোড করা যায়নি। ইন্টারনেট সংযোগ দেখে আবার চেষ্টা করুন।';

  @override
  String get appUpdateErrorStorage =>
      'আপডেট ডাউনলোডের জন্য ফোনে যথেষ্ট জায়গা নেই।';

  @override
  String get appUpdateErrorVerification =>
      'ডাউনলোড করা ফাইলটি যাচাইয়ে উত্তীর্ণ হয়নি। আবার চেষ্টা করুন।';

  @override
  String get appUpdateErrorSave =>
      'আপডেট সংরক্ষণ করা যায়নি। আবার চেষ্টা করুন।';

  @override
  String get appUpdateErrorInstaller => 'ইনস্টলার খোলা যায়নি।';

  @override
  String get appUpdateLater => 'পরে';

  @override
  String get appUpdateUpdate => 'আপডেট করুন';

  @override
  String get appUpdateCancel => 'বাতিল';

  @override
  String get appUpdateInstall => 'ইনস্টল করুন';

  @override
  String get appUpdateClose => 'বন্ধ করুন';

  @override
  String get appUpdateRetry => 'আবার চেষ্টা করুন';

  @override
  String get appUpdateCheck => 'আপডেট দেখুন';

  @override
  String get appUpdateChecking => 'দেখা হচ্ছে...';

  @override
  String get appUpdateUpToDate => 'আপনি সর্বশেষ ভার্সন ব্যবহার করছেন';

  @override
  String get appUpdateIncompatible =>
      'নতুন ভার্সন আছে, কিন্তু এই ফোনে চলবে না।';

  @override
  String get appUpdateCheckFailed => 'আপডেট দেখা যায়নি';

  @override
  String get appUpdateOpenDownloadPage => 'ডাউনলোড পেজ খুলুন';
}
