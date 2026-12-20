/// Build-time configuration injected with `--dart-define` (see README).
///
/// Nothing in here is a secret: the API-Sports key lives only on the
/// backend proxy (`backend/`). The app talks to that proxy.
abstract final class Env {
  /// Base URL of the Scorvia proxy, e.g. `https://scorvia-api.example.workers.dev`.
  static const apiBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// Optional value sent as `X-Client-Token`; lets the proxy reject random
  /// traffic. It is visible to anyone who unpacks the APK, so it is a filter,
  /// not a secret.
  static const clientToken = String.fromEnvironment('CLIENT_TOKEN');

  /// AdMob ad unit ids. Empty -> Google's official test ids are used.
  static const admobBannerId = String.fromEnvironment('ADMOB_BANNER_ID');
  static const admobInterstitialId = String.fromEnvironment('ADMOB_INTERSTITIAL_ID');
  static const admobAppOpenId = String.fromEnvironment('ADMOB_APP_OPEN_ID');
  static const admobRewardedId = String.fromEnvironment('ADMOB_REWARDED_ID');

  /// Public URLs for the legal pages shown in Settings.
  static const privacyPolicyUrl = String.fromEnvironment(
    'PRIVACY_POLICY_URL',
    defaultValue: 'https://github.com/UglyAssCock/Live-Sports-Score/blob/main/docs/PRIVACY_POLICY.md',
  );
  static const termsUrl = String.fromEnvironment(
    'TERMS_URL',
    defaultValue: 'https://github.com/UglyAssCock/Live-Sports-Score/blob/main/docs/TERMS.md',
  );

  static bool get hasBackend => apiBaseUrl.isNotEmpty;
}
