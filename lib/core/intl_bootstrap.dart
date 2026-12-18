import 'package:intl/date_symbol_data_local.dart';

bool _initialized = false;

/// `DateFormat(pattern, 'en'|'bn')` throws `LocaleDataException` until locale
/// data is loaded — `UninitializedLocaleData.containsKey` throws for anything
/// that does not canonicalize to `en_US` instead of returning false.
///
/// In the app this happens as a side effect of `GlobalMaterialLocalizations`.
/// Background isolates have no delegate, so the widget write threw on its first
/// `DateFormat` and the empty catch swallowed it — the widget payload was only
/// ever written from the foreground.
Future<void> ensureDateFormattingInitialized() async {
  if (_initialized) {
    return;
  }
  await initializeDateFormatting('en');
  await initializeDateFormatting('bn');
  _initialized = true;
}
