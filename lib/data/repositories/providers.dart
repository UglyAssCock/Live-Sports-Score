import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/api_key.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../db/app_database.dart';
import '../models/models.dart';
import 'api_sports_repository.dart';
import 'sports_repository.dart';

// ---------------------------------------------------------------------------
// Infrastructure (overridden in main / tests)
// ---------------------------------------------------------------------------

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient(apiKey: ref.watch(apiKeyProvider)));

/// Device IANA time zone, resolved before `runApp`.
final timezoneProvider = Provider<String>((ref) => 'UTC');

final repositoryProvider = Provider<SportsRepository>(
  (ref) => ApiSportsRepository(
    api: ref.watch(apiClientProvider),
    db: ref.watch(databaseProvider),
    timezone: ref.watch(timezoneProvider),
  ),
);

/// False while the app is in the background: pollers stop, nothing is fetched.
final appForegroundProvider = NotifierProvider<_BoolNotifier, bool>(() => _BoolNotifier(true));

class _BoolNotifier extends Notifier<bool> {
  _BoolNotifier(this._initial);
  final bool _initial;
  @override
  bool build() => _initial;
  void set(bool v) => state = v;
}

// ---------------------------------------------------------------------------
// Polling base
// ---------------------------------------------------------------------------

/// Async notifier that re-fetches on an interval decided from its own data,
/// pauses in the background and keeps showing the last value when a refresh
/// fails (the error is exposed via [lastError]).
abstract class PollingNotifier<T> extends AsyncNotifier<Fetched<T>> {
  Timer? _timer;
  Object? lastError;

  Future<Fetched<T>> load({required bool force});

  /// Interval until the next refresh, or null for none.
  Duration? pollInterval(T data);

  @override
  Future<Fetched<T>> build() async {
    final foreground = ref.watch(appForegroundProvider);
    ref.watch(repositoryProvider); // rebuild when the data source changes
    ref.onDispose(() => _timer?.cancel());
    final result = await load(force: false);
    if (foreground) _schedule(result.data);
    return result;
  }

  void _schedule(T data) {
    _timer?.cancel();
    final every = pollInterval(data);
    if (every == null) return;
    _timer = Timer(every, () => refresh(force: false));
  }

  /// Pull-to-refresh / manual refresh passes `force: true`.
  Future<void> refresh({bool force = true}) async {
    try {
      final r = await load(force: force);
      lastError = null;
      state = AsyncData(r);
      if (ref.read(appForegroundProvider)) _schedule(r.data);
    } catch (e, st) {
      lastError = e;
      if (!state.hasValue) {
        state = AsyncError(e, st);
      } else {
        // keep data, retry later with back-off
        _timer?.cancel();
        final wait = e is AppException && e.kind == AppErrorKind.rateLimited
            ? const Duration(seconds: 60)
            : const Duration(seconds: 45);
        _timer = Timer(wait, () => refresh(force: false));
        state = AsyncData(state.requireValue);
      }
    }
  }
}

// ---------------------------------------------------------------------------
// Home: matches of a day
// ---------------------------------------------------------------------------

typedef DayKey = ({Sport sport, DateTime day});

final dayMatchesProvider = AsyncNotifierProvider.autoDispose
    .family<DayMatchesNotifier, Fetched<List<MatchSummary>>, DayKey>(DayMatchesNotifier.new);

class DayMatchesNotifier extends PollingNotifier<List<MatchSummary>> {
  DayMatchesNotifier(this.key);
  final DayKey key;

  bool get _isToday {
    final n = DateTime.now();
    return key.day.year == n.year && key.day.month == n.month && key.day.day == n.day;
  }

  @override
  Future<Fetched<List<MatchSummary>>> load({required bool force}) async {
    final repo = ref.read(repositoryProvider);
    final day = await repo.matchesOn(key.sport, key.day, force: force);
    if (key.sport != Sport.football || !_isToday || !day.data.any((m) => m.status.isLive)) return day;
    // Overlay `live=all`, which carries events (cards) the date list lacks.
    try {
      final live = await repo.liveMatches(key.sport, force: force);
      final byId = {for (final m in live.data) m.id: m};
      return day.map((list) => [for (final m in list) byId[m.id] ?? m]);
    } on AppException {
      return day;
    }
  }

  @override
  Duration? pollInterval(List<MatchSummary> data) {
    if (data.any((m) => m.status.isLive)) return const Duration(seconds: 30);
    if (!_isToday) return null;
    final now = DateTime.now().toUtc();
    final startingSoon = data.any((m) => m.status.isScheduled && m.kickoff.difference(now).inMinutes.abs() <= 15);
    return startingSoon ? const Duration(minutes: 1) : const Duration(minutes: 5);
  }
}

// ---------------------------------------------------------------------------
// Match centre
// ---------------------------------------------------------------------------

typedef MatchKey = ({Sport sport, int id});

final matchDetailProvider = AsyncNotifierProvider.autoDispose
    .family<MatchDetailNotifier, Fetched<MatchDetail>, MatchKey>(MatchDetailNotifier.new);

class MatchDetailNotifier extends PollingNotifier<MatchDetail> {
  MatchDetailNotifier(this.key);
  final MatchKey key;

  @override
  Future<Fetched<MatchDetail>> load({required bool force}) =>
      ref.read(repositoryProvider).matchDetail(key.sport, key.id, force: force);

  @override
  Duration? pollInterval(MatchDetail data) {
    final s = data.summary.status;
    if (s.isLive) return const Duration(seconds: 20);
    if (s.isScheduled && data.summary.kickoff.difference(DateTime.now().toUtc()).inMinutes < 30) {
      return const Duration(minutes: 1);
    }
    return null;
  }
}

final h2hProvider = FutureProvider.autoDispose.family<Fetched<List<MatchSummary>>, ({Sport sport, int home, int away})>(
  (ref, k) => ref.watch(repositoryProvider).headToHead(k.sport, k.home, k.away),
);

final predictionProvider = FutureProvider.autoDispose.family<Prediction?, int>(
  (ref, id) => ref.watch(repositoryProvider).prediction(id),
);

/// For a knockout second leg, finds the first leg to compute the aggregate.
final aggregateProvider = FutureProvider.autoDispose.family<(int, int)?, MatchSummary>((ref, m) async {
  final round = (m.league.round ?? '').toLowerCase();
  if (m.sport != Sport.football || !round.contains('2nd leg') || !m.status.hasScore) return null;
  final h2h = await ref.watch(repositoryProvider).headToHead(m.sport, m.home.id, m.away.id);
  final first = h2h.data.where(
    (x) =>
        x.id != m.id &&
        x.league.id == m.league.id &&
        x.league.season == m.league.season &&
        (x.league.round ?? '').toLowerCase().contains('1st leg'),
  );
  if (first.isEmpty) return null;
  final f = first.first;
  // first leg had the teams swapped (usually); add by team id
  final homeFirst = f.home.id == m.home.id ? (f.homeScore ?? 0) : (f.awayScore ?? 0);
  final awayFirst = f.home.id == m.home.id ? (f.awayScore ?? 0) : (f.homeScore ?? 0);
  return ((m.homeScore ?? 0) + homeFirst, (m.awayScore ?? 0) + awayFirst);
});

// ---------------------------------------------------------------------------
// Competitions
// ---------------------------------------------------------------------------

final leaguesProvider = FutureProvider.family<Fetched<List<LeagueInfo>>, Sport>(
  (ref, sport) => ref.watch(repositoryProvider).leagues(sport),
);

final leagueProvider = FutureProvider.autoDispose.family<Fetched<LeagueInfo?>, ({Sport sport, int id})>(
  (ref, k) => ref.watch(repositoryProvider).league(k.sport, k.id),
);

typedef SeasonKey = ({Sport sport, int league, String season});

final standingsProvider = FutureProvider.autoDispose.family<Fetched<List<StandingGroup>>, SeasonKey>(
  (ref, k) => ref.watch(repositoryProvider).standings(k.sport, k.league, k.season),
);

final leagueMatchesProvider = AsyncNotifierProvider.autoDispose
    .family<LeagueMatchesNotifier, Fetched<List<MatchSummary>>, SeasonKey>(LeagueMatchesNotifier.new);

class LeagueMatchesNotifier extends PollingNotifier<List<MatchSummary>> {
  LeagueMatchesNotifier(this.key);
  final SeasonKey key;

  @override
  Future<Fetched<List<MatchSummary>>> load({required bool force}) =>
      ref.read(repositoryProvider).leagueMatches(key.sport, key.league, key.season, force: force);

  @override
  Duration? pollInterval(List<MatchSummary> data) =>
      data.any((m) => m.status.isLive) ? const Duration(minutes: 1) : null;
}

final topScorersProvider = FutureProvider.autoDispose.family<Fetched<List<TopPlayer>>, ({int league, int season})>(
  (ref, k) => ref.watch(repositoryProvider).topScorers(k.league, k.season),
);

final topAssistsProvider = FutureProvider.autoDispose.family<Fetched<List<TopPlayer>>, ({int league, int season})>(
  (ref, k) => ref.watch(repositoryProvider).topAssists(k.league, k.season),
);

// ---------------------------------------------------------------------------
// Teams & players
// ---------------------------------------------------------------------------

final teamProvider = FutureProvider.autoDispose.family<Fetched<TeamInfo?>, int>(
  (ref, id) => ref.watch(repositoryProvider).team(Sport.football, id),
);

final teamMatchesProvider = FutureProvider.autoDispose.family<Fetched<List<MatchSummary>>, ({int team, bool upcoming})>(
  (ref, k) => ref.watch(repositoryProvider).teamMatches(Sport.football, k.team, upcoming: k.upcoming),
);

final squadProvider = FutureProvider.autoDispose.family<Fetched<List<SquadPlayer>>, int>(
  (ref, id) => ref.watch(repositoryProvider).squad(id),
);

final coachProvider = FutureProvider.autoDispose.family<Coach?, int>(
  (ref, id) => ref.watch(repositoryProvider).coach(id),
);

/// The team's main domestic league (type League) for the current season.
final teamLeagueProvider = FutureProvider.autoDispose.family<LeagueInfo?, int>((ref, id) async {
  final f = await ref.watch(repositoryProvider).teamLeagues(id);
  final list = f.data;
  if (list.isEmpty) return null;
  return list.firstWhere((l) => (l.league.type ?? '').toLowerCase() == 'league', orElse: () => list.first);
});

final teamStatsProvider = FutureProvider.autoDispose
    .family<Fetched<TeamSeasonStats?>, ({int team, int league, int season})>(
      (ref, k) => ref.watch(repositoryProvider).teamStats(k.team, k.league, k.season),
    );

final playerSeasonsProvider = FutureProvider.autoDispose.family<List<int>, int>(
  (ref, id) => ref.watch(repositoryProvider).playerSeasons(id),
);

final playerProvider = FutureProvider.autoDispose.family<Fetched<PlayerProfile?>, ({int id, int season})>(
  (ref, k) => ref.watch(repositoryProvider).player(k.id, k.season),
);

final playerCareerProvider = FutureProvider.autoDispose.family<Fetched<List<CareerEntry>>, int>(
  (ref, id) => ref.watch(repositoryProvider).playerCareer(id),
);

// ---------------------------------------------------------------------------
// Favourites
// ---------------------------------------------------------------------------

enum FavType { team, player, league, match }

final favouritesProvider = StreamProvider<List<Favourite>>((ref) => ref.watch(databaseProvider).watchFavourites());

/// Quick membership check: `ref.watch(isFavouriteProvider((type: .., sport: .., id: ..)))`.
final isFavouriteProvider = Provider.autoDispose.family<bool, ({FavType type, Sport sport, int id})>((ref, k) {
  final favs = ref.watch(favouritesProvider).value ?? const [];
  return favs.any((f) => f.type == k.type.name && f.sport == k.sport.proxyPath && f.entityId == k.id);
});

/// Encodes a match so it can be shown from favourites without a request.
String encodeMatchExtra(MatchSummary m) => jsonEncode({
  'kickoff': m.kickoff.millisecondsSinceEpoch,
  'home': m.home.id,
  'away': m.away.id,
  'homeName': m.home.name,
  'awayName': m.away.name,
  'homeLogo': m.home.logo,
  'awayLogo': m.away.logo,
  'league': m.league.id,
});
