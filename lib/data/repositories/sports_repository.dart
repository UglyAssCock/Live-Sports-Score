import '../models/models.dart';

/// A value together with where it came from.
class Fetched<T> {
  const Fetched(this.data, {required this.fetchedAt, this.stale = false});

  final T data;
  final DateTime fetchedAt;

  /// True when the network failed and this is an older cached copy.
  final bool stale;

  Fetched<R> map<R>(R Function(T) f) => Fetched(f(data), fetchedAt: fetchedAt, stale: stale);
}

/// Provider-agnostic data contract used by the UI layer.
///
/// To add another data provider (Sportmonks, a tennis or cricket API...),
/// implement this interface and register it in `repository_providers.dart`.
abstract interface class SportsRepository {
  Future<Fetched<List<MatchSummary>>> matchesOn(Sport sport, DateTime localDay, {bool force = false});
  Future<Fetched<List<MatchSummary>>> liveMatches(Sport sport, {bool force = false});
  Future<Fetched<MatchDetail>> matchDetail(Sport sport, int id, {bool force = false});
  Future<Fetched<List<MatchSummary>>> headToHead(Sport sport, int homeId, int awayId);
  Future<Prediction?> prediction(int fixtureId);

  Future<Fetched<List<LeagueInfo>>> leagues(Sport sport);
  Future<Fetched<LeagueInfo?>> league(Sport sport, int id);
  Future<Fetched<List<StandingGroup>>> standings(Sport sport, int leagueId, String season, {bool force = false});
  Future<Fetched<List<MatchSummary>>> leagueMatches(Sport sport, int leagueId, String season, {bool force = false});
  Future<Fetched<List<TopPlayer>>> topScorers(int leagueId, int season);
  Future<Fetched<List<TopPlayer>>> topAssists(int leagueId, int season);

  Future<Fetched<TeamInfo?>> team(Sport sport, int id);
  Future<Fetched<List<MatchSummary>>> teamMatches(Sport sport, int teamId, {required bool upcoming});
  Future<Fetched<List<SquadPlayer>>> squad(int teamId);
  Future<Coach?> coach(int teamId);
  Future<Fetched<List<LeagueInfo>>> teamLeagues(int teamId);
  Future<Fetched<TeamSeasonStats?>> teamStats(int teamId, int leagueId, int season);

  Future<List<int>> playerSeasons(int playerId);
  Future<Fetched<PlayerProfile?>> player(int playerId, int season);
  Future<Fetched<List<CareerEntry>>> playerCareer(int playerId);

  Future<SearchResults> search(String query);

  Future<void> clearCache();
}
