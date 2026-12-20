import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models/models.dart';
import '../features/competitions/competition_screen.dart';
import '../features/competitions/competitions_screen.dart';
import '../features/favourites/favourites_screen.dart';
import '../features/home/home_screen.dart';
import '../features/match/match_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/player/player_screen.dart';
import '../features/search/search_screen.dart';
import '../features/settings/app_settings.dart';
import '../features/settings/api_key_screen.dart';
import '../features/settings/notifications_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/shell/shell_scaffold.dart';
import '../features/team/team_screen.dart';
import '../services/ads_manager.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

/// Shows an interstitial (subject to AdsManager's caps) when the user leaves
/// a detail page — a natural break — but never when leaving a live match.
class _AdTransitionObserver extends NavigatorObserver {
  _AdTransitionObserver(this.ref);
  final Ref ref;

  static const _detailRoutes = {'team', 'competition', 'player', 'match'};

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    final name = route.settings.name;
    if (name == null || !_detailRoutes.contains(name)) return;
    // Only when returning to a tab (not detail -> detail).
    final prev = previousRoute?.settings.name;
    if (prev != null && _detailRoutes.contains(prev)) return;
    final fromLive = name == 'match' && ref.read(viewingLiveMatchProvider);
    Future.delayed(const Duration(milliseconds: 350), () {
      ref.read(adsManagerProvider).onNaturalTransition(fromLiveMatch: fromLive);
    });
  }
}

int? _int(String? v) => v == null ? null : int.tryParse(v);

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/',
    observers: [_AdTransitionObserver(ref)],
    redirect: (context, state) {
      final done = ref.read(settingsProvider).onboardingDone;
      if (!done && state.matchedLocation != '/onboarding') return '/onboarding';
      return null;
    },
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(),
      body: Center(child: Text(state.error?.toString() ?? '')),
    ),
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => ShellScaffold(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [GoRoute(path: '/', builder: (_, _) => const HomeScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/favourites', builder: (_, _) => const FavouritesScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/competitions', builder: (_, _) => const CompetitionsScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/search', builder: (_, _) => const SearchScreen())],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                builder: (_, _) => const SettingsScreen(),
                routes: [
                  GoRoute(
                    path: 'api-key',
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (_, _) => const ApiKeyScreen(),
                  ),
                  GoRoute(
                    path: 'favourites',
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (_, _) => const FavouritesScreen(manage: true),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/match/:sport/:id',
        name: 'match',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => MatchScreen(
          sport: Sport.fromPath(state.pathParameters['sport']),
          id: _int(state.pathParameters['id']) ?? 0,
          initial: state.extra is MatchSummary ? state.extra as MatchSummary : null,
        ),
      ),
      GoRoute(
        path: '/team/:id',
        name: 'team',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => TeamScreen(
          id: _int(state.pathParameters['id']) ?? 0,
          initial: state.extra is TeamRef ? state.extra as TeamRef : null,
        ),
      ),
      GoRoute(
        path: '/player/:id',
        name: 'player',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => PlayerScreen(id: _int(state.pathParameters['id']) ?? 0),
      ),
      GoRoute(
        path: '/competition/:sport/:id',
        name: 'competition',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => CompetitionScreen(
          sport: Sport.fromPath(state.pathParameters['sport']),
          id: _int(state.pathParameters['id']) ?? 0,
          initial: state.extra is LeagueRef ? state.extra as LeagueRef : null,
        ),
      ),
      GoRoute(
        path: '/notifications',
        parentNavigatorKey: rootNavigatorKey,
        builder: (_, _) => const NotificationsScreen(),
      ),
      GoRoute(path: '/onboarding', parentNavigatorKey: rootNavigatorKey, builder: (_, _) => const OnboardingScreen()),
    ],
  );
});
