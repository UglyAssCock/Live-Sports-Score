import 'dart:async';

import 'package:flutter_localizations/flutter_localizations.dart' hide GlobalMaterialLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/l10n/strings.dart';
import '../data/repositories/providers.dart';
import '../features/match/match_screen.dart';
import '../features/settings/app_settings.dart';
import '../services/ads_manager.dart';
import '../services/notification_service.dart';
import 'router.dart';
import 'theme/app_theme.dart';

class ScorviaApp extends ConsumerStatefulWidget {
  const ScorviaApp({super.key});

  @override
  ConsumerState<ScorviaApp> createState() => _ScorviaAppState();
}

class _ScorviaAppState extends ConsumerState<ScorviaApp> {
  late final AppLifecycleListener _lifecycle;
  StreamSubscription<String>? _taps;

  @override
  void initState() {
    super.initState();
    final ads = ref.read(adsManagerProvider);
    _lifecycle = AppLifecycleListener(
      onHide: () {
        ref.read(appForegroundProvider.notifier).set(false);
        ads.onBackground();
      },
      onShow: () {
        ref.read(appForegroundProvider.notifier).set(true);
        ads.onForeground(viewingLiveMatch: ref.read(viewingLiveMatchProvider));
      },
    );
    final notif = ref.read(notificationServiceProvider);
    final router = ref.read(routerProvider);
    _taps = notif.taps.stream.listen((route) => router.push(route));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final initial = notif.initialRoute;
      if (initial != null && initial.startsWith('/')) router.push(initial);
      notif.initialRoute = null;
      // Ads: consent + SDK init after the first frame so start-up stays fast.
      ads.init(firstLaunch: !ref.read(settingsProvider).onboardingDone);
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _taps?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final router = ref.watch(routerProvider);
    final arabic =
        s.localeCode == 'ar' ||
        (s.localeCode == 'system' && WidgetsBinding.instance.platformDispatcher.locale.languageCode == 'ar');
    return MaterialApp.router(
      title: 'Scorvia',
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      themeMode: s.themeMode,
      theme: AppTheme.build(Brightness.light, s.effectiveAccent, arabic: arabic),
      darkTheme: AppTheme.build(Brightness.dark, s.effectiveAccent, arabic: arabic),
      themeAnimationDuration: const Duration(milliseconds: 300),
      locale: s.locale,
      supportedLocales: L10n.supported,
      localizationsDelegates: const [
        L10nDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      localeResolutionCallback: (locale, supported) =>
          supported.firstWhere((l) => l.languageCode == locale?.languageCode, orElse: () => const Locale('en')),
      builder: (context, child) {
        // Respect the user's font scale but cap it so scoreboards stay readable.
        final mq = MediaQuery.of(context);
        final reduce = s.reduceMotion;
        return MediaQuery(
          data: mq.copyWith(
            textScaler: mq.textScaler.clamp(maxScaleFactor: 1.3),
            disableAnimations: mq.disableAnimations || reduce,
          ),
          child: child!,
        );
      },
    );
  }
}
