/// Razorpay and Supabase payment configuration.
/// Pass secrets via --dart-define at build time (never commit live keys).
class PaymentConfig {
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://yvxlyfmjlvlkbznxitpt.supabase.co',
  );

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  static const String razorpayKeyId = String.fromEnvironment(
    'RAZORPAY_KEY_ID',
    defaultValue: '',
  );

  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );

  static String get functionsBaseUrl {
    final base = apiBaseUrl.isNotEmpty ? apiBaseUrl : supabaseUrl;
    return '$base/functions/v1';
  }

  static String get effectiveAnonKey =>
      supabaseAnonKey.isNotEmpty ? supabaseAnonKey : _fallbackAnonKey;

  static const String _fallbackAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: '');

  static bool get isConfigured => razorpayKeyId.isNotEmpty;
}
