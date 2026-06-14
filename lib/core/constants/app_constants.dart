class AppConstants {
  static const String appName = 'SendMoney';
  static const String currency = 'XAF';
  static const String currencySymbol = 'FCFA';
  static const String backofficeWebUrl = String.fromEnvironment(
    'BACKOFFICE_WEB_URL',
    defaultValue: '',
  );

  static const int otpLength = 6;
  static const int pinLength = 4;
  static const int maxLoginAttempts = 5;
  static const int otpExpiryMinutes = 10;
  static const int withdrawalCodeExpiryMinutes = 5;

  static const double transferFeePercent = 1.0;
  static const double withdrawalFeePercent = 1.5;
  static const double merchantPayFeePercent = 0.5;
  static const double minimumFee = 50;

  static const double tier1MaxBalance = 200000;
  static const double tier1MaxTransaction = 50000;
  static const double tier1MaxDailyTransaction = 100000;
  static const double tier2MaxBalance = 5000000;
  static const double tier2MaxTransaction = 1000000;
  static const double tier2MaxDailyTransaction = 3000000;

  static const String baseUrl = 'https://api.sendmoney.cg/v1';

  static const String keyAuthToken = 'auth_token';
  static const String keyRefreshToken = 'refresh_token';
  static const String keyUserId = 'user_id';
  static const String keyIsLoggedIn = 'is_logged_in';
  static const String keyTrustedUserId = 'trusted_user_id';
  static const String keyUnlockPinHash = 'unlock_pin_hash';
  static const String keyBiometricUnlockEnabled = 'biometric_unlock_enabled';

  static bool get hasBackofficeWebUrl => backofficeWebUrl.trim().isNotEmpty;
}
