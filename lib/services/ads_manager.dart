import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../core/config/env.dart';
import '../core/utils/logger.dart';

/// Central AdMob manager.
///
/// Placement rules (AdMob / Google Play policy friendly):
///  * Banners sit in their own slot under content; they never overlay scores.
///  * Interstitials only at natural transitions (leaving a team / competition /
///    player page back to a tab), never from a live match, at most one every
///    [interstitialMinGap] and every [interstitialEvery] transitions, and never
///    in the first minutes of a session.
///  * App-open ads only when returning from background after a while, at most
///    once per [appOpenMinGap], never on the first launch.
///  * Rewarded ads are optional and only unlock cosmetic extras.
///  * Nothing is requested before the UMP consent flow allows it.
class AdsManager {
  AdsManager();

  // Google's official test ad unit ids (https://developers.google.com/admob/android/test-ads).
  static const _testBanner = 'ca-app-pub-3940256099942544/9214589741';
  static const _testInterstitial = 'ca-app-pub-3940256099942544/1033173712';
  static const _testAppOpen = 'ca-app-pub-3940256099942544/9257395921';
  static const _testRewarded = 'ca-app-pub-3940256099942544/5224354917';

  static String get bannerId => Env.admobBannerId.isNotEmpty ? Env.admobBannerId : _testBanner;
  static String get interstitialId => Env.admobInterstitialId.isNotEmpty ? Env.admobInterstitialId : _testInterstitial;
  static String get appOpenId => Env.admobAppOpenId.isNotEmpty ? Env.admobAppOpenId : _testAppOpen;
  static String get rewardedId => Env.admobRewardedId.isNotEmpty ? Env.admobRewardedId : _testRewarded;

  static const interstitialEvery = 4;
  static const interstitialMinGap = Duration(minutes: 4);
  static const sessionGrace = Duration(minutes: 2);
  static const appOpenMinGap = Duration(hours: 4);
  static const appOpenMinBackground = Duration(seconds: 45);
  static const _adMaxAge = Duration(hours: 4);

  final ValueNotifier<bool> ready = ValueNotifier(false);
  final DateTime _sessionStart = DateTime.now();

  bool _initialising = false;
  bool _firstLaunch = false;
  bool _fullScreenShowing = false;

  InterstitialAd? _interstitial;
  DateTime? _interstitialLoadedAt;
  DateTime? _lastInterstitial;
  int _transitions = 0;

  AppOpenAd? _appOpen;
  DateTime? _appOpenLoadedAt;
  DateTime? _lastAppOpen;
  DateTime? _backgroundedAt;

  RewardedAd? _rewarded;

  bool get _supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Runs the consent flow, then initialises the SDK and preloads ads.
  Future<void> init({required bool firstLaunch}) async {
    if (!_supported || _initialising || ready.value) return;
    _initialising = true;
    _firstLaunch = firstLaunch;
    try {
      await _gatherConsent();
      if (!await ConsentInformation.instance.canRequestAds()) {
        log.d('Ads: consent does not allow requests');
        return;
      }
      await MobileAds.instance.initialize();
      ready.value = true;
      _loadInterstitial();
      _loadAppOpen();
      _loadRewarded();
    } catch (e, st) {
      log.w('Ads init failed', e, st);
    } finally {
      _initialising = false;
    }
  }

  Future<void> _gatherConsent() {
    final done = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () async {
        await ConsentForm.loadAndShowConsentFormIfRequired((error) {
          if (error != null) log.w('Consent form: ${error.message}');
          if (!done.isCompleted) done.complete();
        });
      },
      (error) {
        log.w('Consent info update failed: ${error.message}');
        if (!done.isCompleted) done.complete();
      },
    );
    return done.future.timeout(const Duration(seconds: 12), onTimeout: () {});
  }

  Future<bool> privacyOptionsRequired() async {
    if (!_supported) return false;
    try {
      return await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
          PrivacyOptionsRequirementStatus.required;
    } catch (_) {
      return false;
    }
  }

  Future<void> showPrivacyOptions() async {
    await ConsentForm.showPrivacyOptionsForm((error) {
      if (error != null) log.w('Privacy options: ${error.message}');
    });
  }

  // ---- Interstitial -------------------------------------------------------

  void _loadInterstitial() {
    if (!ready.value) return;
    InterstitialAd.load(
      adUnitId: interstitialId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _interstitial = ad;
          _interstitialLoadedAt = DateTime.now();
        },
        onAdFailedToLoad: (e) {
          log.d('Interstitial failed: ${e.message}');
          _interstitial = null;
        },
      ),
    );
  }

  /// Call when the user finishes a "natural" navigation step. Shows an
  /// interstitial only when every frequency rule allows it.
  void onNaturalTransition({bool fromLiveMatch = false}) {
    if (!ready.value || fromLiveMatch || _fullScreenShowing) return;
    _transitions++;
    final now = DateTime.now();
    if (_firstLaunch) return;
    if (now.difference(_sessionStart) < sessionGrace) return;
    if (_transitions < interstitialEvery) return;
    if (_lastInterstitial != null && now.difference(_lastInterstitial!) < interstitialMinGap) return;
    final ad = _interstitial;
    if (ad == null) {
      _loadInterstitial();
      return;
    }
    if (_interstitialLoadedAt != null && now.difference(_interstitialLoadedAt!) > _adMaxAge) {
      ad.dispose();
      _interstitial = null;
      _loadInterstitial();
      return;
    }
    _interstitial = null;
    _transitions = 0;
    _lastInterstitial = now;
    _fullScreenShowing = true;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        _fullScreenShowing = false;
        _loadInterstitial();
      },
      onAdFailedToShowFullScreenContent: (a, e) {
        a.dispose();
        _fullScreenShowing = false;
        _loadInterstitial();
      },
    );
    ad.show();
  }

  // ---- App open ------------------------------------------------------------

  void _loadAppOpen() {
    if (!ready.value) return;
    AppOpenAd.load(
      adUnitId: appOpenId,
      request: const AdRequest(),
      adLoadCallback: AppOpenAdLoadCallback(
        onAdLoaded: (ad) {
          _appOpen = ad;
          _appOpenLoadedAt = DateTime.now();
        },
        onAdFailedToLoad: (e) => log.d('App open failed: ${e.message}'),
      ),
    );
  }

  void onBackground() => _backgroundedAt = DateTime.now();

  /// Called when the app returns to the foreground.
  void onForeground({required bool viewingLiveMatch}) {
    final since = _backgroundedAt;
    _backgroundedAt = null;
    if (!ready.value || _firstLaunch || _fullScreenShowing || viewingLiveMatch || since == null) return;
    final now = DateTime.now();
    if (now.difference(since) < appOpenMinBackground) return;
    if (_lastAppOpen != null && now.difference(_lastAppOpen!) < appOpenMinGap) return;
    final ad = _appOpen;
    if (ad == null || (_appOpenLoadedAt != null && now.difference(_appOpenLoadedAt!) > _adMaxAge)) {
      ad?.dispose();
      _appOpen = null;
      _loadAppOpen();
      return;
    }
    _appOpen = null;
    _lastAppOpen = now;
    _fullScreenShowing = true;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        _fullScreenShowing = false;
        _loadAppOpen();
      },
      onAdFailedToShowFullScreenContent: (a, e) {
        a.dispose();
        _fullScreenShowing = false;
        _loadAppOpen();
      },
    );
    ad.show();
  }

  // ---- Rewarded ------------------------------------------------------------

  void _loadRewarded() {
    if (!ready.value) return;
    RewardedAd.load(
      adUnitId: rewardedId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) => _rewarded = ad,
        onAdFailedToLoad: (e) {
          log.d('Rewarded failed: ${e.message}');
          _rewarded = null;
        },
      ),
    );
  }

  bool get rewardedReady => _rewarded != null;

  /// Shows the rewarded ad; completes with true when the reward was earned.
  Future<bool> showRewarded() async {
    final ad = _rewarded;
    if (ad == null) {
      _loadRewarded();
      return false;
    }
    _rewarded = null;
    final earned = Completer<bool>();
    _fullScreenShowing = true;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        _fullScreenShowing = false;
        if (!earned.isCompleted) earned.complete(false);
        _loadRewarded();
      },
      onAdFailedToShowFullScreenContent: (a, e) {
        a.dispose();
        _fullScreenShowing = false;
        if (!earned.isCompleted) earned.complete(false);
        _loadRewarded();
      },
    );
    await ad.show(
      onUserEarnedReward: (_, _) {
        if (!earned.isCompleted) earned.complete(true);
      },
    );
    return earned.future;
  }
}

final adsManagerProvider = Provider<AdsManager>((ref) => AdsManager());
