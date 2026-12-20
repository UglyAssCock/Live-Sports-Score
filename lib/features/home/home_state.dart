import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/models.dart';

enum MatchFilter { all, live, upcoming, finished, favourites }

class _ValueNotifier<T> extends Notifier<T> {
  _ValueNotifier(this._initial);
  final T _initial;
  @override
  T build() => _initial;
  void set(T v) => state = v;
}

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

final selectedSportProvider = NotifierProvider<_ValueNotifier<Sport>, Sport>(() => _ValueNotifier(Sport.football));
final selectedDayProvider = NotifierProvider<_ValueNotifier<DateTime>, DateTime>(() => _ValueNotifier(_today()));
final matchFilterProvider = NotifierProvider<_ValueNotifier<MatchFilter>, MatchFilter>(
  () => _ValueNotifier(MatchFilter.all),
);

/// Competitions shown first, in this order (API-Sports ids).
/// Football: UCL, UEL, UECL, Premier League, La Liga, Serie A, Bundesliga,
/// Ligue 1, World Cup, Euro, Copa América, AFCON, Saudi Pro League,
/// Algerian Ligue 1, MLS, Primeira Liga, Eredivisie, Süper Lig,
/// Brasileirão, Liga Profesional (ARG), Liga MX, CAF CL, AFC CL, Libertadores.
const popularLeagueIds = <Sport, List<int>>{
  Sport.football: [2, 3, 848, 39, 140, 135, 78, 61, 1, 4, 9, 6, 307, 186, 253, 94, 88, 203, 71, 128, 262, 12, 17, 13],
  Sport.basketball: [12, 120],
};

/// Groups matches by competition, ordering favourite leagues, then popular
/// ones, then by country and name.
List<(LeagueRef, List<MatchSummary>)> groupByLeague(
  Sport sport,
  List<MatchSummary> matches, {
  Set<int> favouriteLeagues = const {},
}) {
  final map = <int, (LeagueRef, List<MatchSummary>)>{};
  for (final m in matches) {
    final key = m.league.id == 0 ? m.league.name.hashCode : m.league.id;
    (map[key] ??= (m.league, <MatchSummary>[])).$2.add(m);
  }
  final popular = popularLeagueIds[sport] ?? const [];
  int rank(LeagueRef l) {
    if (favouriteLeagues.contains(l.id)) return -1000 + popular.indexOf(l.id);
    final i = popular.indexOf(l.id);
    return i >= 0 ? i : 1000;
  }

  final list = map.values.toList()
    ..sort((a, b) {
      final r = rank(a.$1).compareTo(rank(b.$1));
      if (r != 0) return r;
      final c = (a.$1.country ?? '').compareTo(b.$1.country ?? '');
      return c != 0 ? c : a.$1.name.compareTo(b.$1.name);
    });
  return list;
}

List<MatchSummary> applyFilter(
  List<MatchSummary> list,
  MatchFilter f,
  Set<int> favMatchIds,
  Set<int> favTeamIds,
  Set<int> favLeagueIds,
) {
  bool isFav(MatchSummary m) =>
      favMatchIds.contains(m.id) ||
      favTeamIds.contains(m.home.id) ||
      favTeamIds.contains(m.away.id) ||
      favLeagueIds.contains(m.league.id);
  return switch (f) {
    MatchFilter.all => list,
    MatchFilter.live => list.where((m) => m.status.isLive).toList(),
    MatchFilter.upcoming => list.where((m) => m.status.isScheduled).toList(),
    MatchFilter.finished => list.where((m) => m.status.isFinished).toList(),
    MatchFilter.favourites => list.where(isFav).toList(),
  };
}
