import 'dart:convert';

import 'package:intl/intl.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/utils/logger.dart';
import '../db/app_database.dart';
import '../models/models.dart';
import '../sources/api_sports/json.dart';
import '../sources/api_sports/parsers.dart';
import 'sports_repository.dart';

/// [SportsRepository] backed by API-Sports (through the Scorvia proxy) with a
/// Drift cache. Every request goes through [_fetch], which:
///  1. returns cached JSON while it is fresh (per-request TTL),
///  2. otherwise calls the network and stores the result,
///  3. falls back to stale cache when the network fails (offline mode).
class ApiSportsRepository implements SportsRepository {
  ApiSportsRepository({required this.api, required this.db, required this.timezone, DateTime Function()? clock})
    : _now = clock ?? DateTime.now;

  final ApiClient api;
  final AppDatabase db;

  /// IANA zone of the device, sent to the API so "matches on a day" uses
  /// local day boundaries and DST correctly.
  final String timezone;
  final DateTime Function() _now;

  static final _day = DateFormat('yyyy-MM-dd');

  Future<Fetched<T>> _fetch<T>(
    Sport sport,
    String path,
    Map<String, Object?> params, {
    required T Function(List<dynamic> response) parse,
    required Duration Function(T data) ttl,
    bool force = false,
  }) async {
    final key = ApiClient.requestKey(sport.proxyPath, path, params);
    final cached = await db.readCache(key);
    T? cachedData;
    if (cached != null) {
      try {
        cachedData = parse(jsonDecode(cached.payload) as List<dynamic>);
        final age = _now().difference(cached.fetchedAt);
        if (!force && age < ttl(cachedData as T)) {
          return Fetched(cachedData, fetchedAt: cached.fetchedAt);
        }
      } catch (e, st) {
        log.w('Dropping unreadable cache entry $key', e, st);
        cachedData = null;
      }
    }
    try {
      final raw = await api.get(sport.proxyPath, path, params);
      final data = parse(raw);
      await db.writeCache(key, jsonEncode(raw));
      return Fetched(data, fetchedAt: _now());
    } on AppException catch (e) {
      if (cachedData != null && cached != null && e.kind != AppErrorKind.notConfigured) {
        return Fetched(cachedData as T, fetchedAt: cached.fetchedAt, stale: true);
      }
      rethrow;
    }
  }

  // ---- TTL policies ------------------------------------------------------

  Duration _listTtl(List<MatchSummary> list) {
    if (list.any((m) => m.status.isLive)) return const Duration(seconds: 30);
    final now = _now().toUtc();
    final soon = list.any((m) => m.status.isScheduled && m.kickoff.difference(now).inMinutes.abs() < 20);
    if (soon) return const Duration(minutes: 1);
    if (list.isNotEmpty &&
        list.every((m) => m.status.isFinished || m.kickoff.isBefore(now.subtract(const Duration(hours: 6))))) {
      return const Duration(hours: 6);
    }
    return const Duration(minutes: 10);
  }

  Duration _dayTtl(DateTime localDay, List<MatchSummary> list) {
    final today = DateTime(_now().year, _now().month, _now().day);
    final d = DateTime(localDay.year, localDay.month, localDay.day);
    if (d.isBefore(today.subtract(const Duration(days: 1)))) return const Duration(hours: 24);
    if (d.isAfter(today.add(const Duration(days: 1)))) return const Duration(hours: 1);
    return _listTtl(list);
  }

  // ---- Matches -----------------------------------------------------------

  String _gamesPath(Sport s) => switch (s) {
    Sport.football => '/fixtures',
    Sport.formula1 => '/races',
    Sport.mma => '/fights',
    _ => '/games',
  };

  List<MatchSummary> _parseMatches(Sport sport, List<dynamic> raw) {
    final out = <MatchSummary>[];
    for (final r in raw) {
      try {
        out.add(sport == Sport.football ? ApiSportsParsers.fixture(jMap(r)) : ApiSportsParsers.game(sport, jMap(r)));
      } catch (e, st) {
        log.w('Skipping unparseable ${sport.name} match', e, st);
      }
    }
    out.sort((a, b) => a.kickoff.compareTo(b.kickoff));
    return out;
  }

  @override
  Future<Fetched<List<MatchSummary>>> matchesOn(Sport sport, DateTime localDay, {bool force = false}) => _fetch(
    sport,
    _gamesPath(sport),
    {'date': _day.format(localDay), 'timezone': timezone},
    parse: (r) => _parseMatches(sport, r),
    ttl: (l) => _dayTtl(localDay, l),
    force: force,
  );

  @override
  Future<Fetched<List<MatchSummary>>> liveMatches(Sport sport, {bool force = false}) {
    if (sport != Sport.football) {
      // The v1 APIs are polled through today's list and filtered locally.
      return matchesOn(sport, _now(), force: force).then((f) => f.map((l) => l.where((m) => m.status.isLive).toList()));
    }
    return _fetch(
      sport,
      _gamesPath(sport),
      {'live': 'all', 'timezone': timezone},
      parse: (r) => _parseMatches(sport, r),
      ttl: (_) => const Duration(seconds: 15),
      force: force,
    );
  }

  @override
  Future<Fetched<MatchDetail>> matchDetail(Sport sport, int id, {bool force = false}) => _fetch(
    sport,
    _gamesPath(sport),
    {'id': id, 'timezone': timezone},
    parse: (r) {
      if (r.isEmpty) throw const AppException(AppErrorKind.provider, 'Match not found');
      if (sport == Sport.football) return ApiSportsParsers.fixtureDetail(jMap(r.first));
      return MatchDetail(summary: ApiSportsParsers.game(sport, jMap(r.first)));
    },
    ttl: (d) {
      final s = d.summary.status;
      if (s.isLive) return const Duration(seconds: 15);
      if (s.isFinished) return const Duration(hours: 12);
      final until = d.summary.kickoff.difference(_now().toUtc());
      return until.inMinutes < 60 ? const Duration(minutes: 2) : const Duration(minutes: 20);
    },
    force: force,
  );

  @override
  Future<Fetched<List<MatchSummary>>> headToHead(Sport sport, int homeId, int awayId) {
    return _fetch(
      sport,
      '/fixtures/headtohead',
      {'h2h': '$homeId-$awayId', 'last': 15, 'timezone': timezone},
      parse: (r) => _parseMatches(sport, r).reversed.toList(),
      ttl: (_) => const Duration(hours: 12),
    );
  }

  @override
  Future<Prediction?> prediction(int fixtureId) async {
    try {
      final f = await _fetch(
        Sport.football,
        '/predictions',
        {'fixture': fixtureId},
        parse: ApiSportsParsers.prediction,
        ttl: (_) => const Duration(hours: 6),
      );
      return f.data;
    } on AppException {
      return null;
    }
  }

  // ---- Competitions ------------------------------------------------------

  List<LeagueInfo> _parseLeagues(List<dynamic> r) => r.map((e) => ApiSportsParsers.leagueInfo(jMap(e))).toList();

  @override
  Future<Fetched<List<LeagueInfo>>> leagues(Sport sport) => _fetch(
    sport,
    '/leagues',
    {if (sport == Sport.football) 'current': 'true'},
    parse: _parseLeagues,
    ttl: (_) => const Duration(days: 3),
  );

  @override
  Future<Fetched<LeagueInfo?>> league(Sport sport, int id) => _fetch(
    sport,
    '/leagues',
    {'id': id},
    parse: (r) => r.isEmpty ? null : ApiSportsParsers.leagueInfo(jMap(r.first)),
    ttl: (_) => const Duration(days: 1),
  );

  @override
  Future<Fetched<List<StandingGroup>>> standings(Sport sport, int leagueId, String season, {bool force = false}) =>
      _fetch(
        sport,
        '/standings',
        {'league': leagueId, 'season': season},
        parse: sport == Sport.football ? ApiSportsParsers.footballStandings : ApiSportsParsers.gameStandings,
        ttl: (_) => const Duration(minutes: 20),
        force: force,
      );

  @override
  Future<Fetched<List<MatchSummary>>> leagueMatches(Sport sport, int leagueId, String season, {bool force = false}) =>
      _fetch(
        sport,
        _gamesPath(sport),
        {'league': leagueId, 'season': season, 'timezone': timezone},
        parse: (r) => _parseMatches(sport, r),
        ttl: (l) => l.any((m) => m.status.isLive) ? const Duration(minutes: 1) : const Duration(minutes: 30),
        force: force,
      );

  @override
  Future<Fetched<List<TopPlayer>>> topScorers(int leagueId, int season) => _fetch(
    Sport.football,
    '/players/topscorers',
    {'league': leagueId, 'season': season},
    parse: ApiSportsParsers.topPlayers,
    ttl: (_) => const Duration(hours: 6),
  );

  @override
  Future<Fetched<List<TopPlayer>>> topAssists(int leagueId, int season) => _fetch(
    Sport.football,
    '/players/topassists',
    {'league': leagueId, 'season': season},
    parse: ApiSportsParsers.topPlayers,
    ttl: (_) => const Duration(hours: 6),
  );

  // ---- Teams -------------------------------------------------------------

  @override
  Future<Fetched<TeamInfo?>> team(Sport sport, int id) => _fetch(
    sport,
    '/teams',
    {'id': id},
    parse: (r) {
      if (r.isEmpty) return null;
      final j = jMap(r.first);
      // v1 APIs return the team object flat.
      if (j['team'] is Map) return ApiSportsParsers.teamInfo(j);
      return TeamInfo(team: ApiSportsParsers.team(j), country: jStr(jMap(j['country'])['name']));
    },
    ttl: (_) => const Duration(days: 7),
  );

  @override
  Future<Fetched<List<MatchSummary>>> teamMatches(Sport sport, int teamId, {required bool upcoming}) {
    if (sport == Sport.football) {
      return _fetch(
        sport,
        '/fixtures',
        {'team': teamId, upcoming ? 'next' : 'last': 10, 'timezone': timezone},
        parse: (r) {
          final l = _parseMatches(sport, r);
          return upcoming ? l : l.reversed.toList();
        },
        ttl: (l) => _listTtl(l),
      );
    }
    // Team pages are provided for football only (see SportCapabilities).
    return Future.error(const AppException(AppErrorKind.provider, 'Not supported for this sport'));
  }

  @override
  Future<Fetched<List<SquadPlayer>>> squad(int teamId) => _fetch(
    Sport.football,
    '/players/squads',
    {'team': teamId},
    parse: ApiSportsParsers.squad,
    ttl: (_) => const Duration(days: 1),
  );

  @override
  Future<Coach?> coach(int teamId) async {
    try {
      final f = await _fetch(
        Sport.football,
        '/coachs',
        {'team': teamId},
        parse: (r) => ApiSportsParsers.currentCoach(r, teamId),
        ttl: (_) => const Duration(days: 3),
      );
      return f.data;
    } on AppException {
      return null;
    }
  }

  @override
  Future<Fetched<List<LeagueInfo>>> teamLeagues(int teamId) => _fetch(
    Sport.football,
    '/leagues',
    {'team': teamId, 'current': 'true'},
    parse: _parseLeagues,
    ttl: (_) => const Duration(days: 1),
  );

  @override
  Future<Fetched<TeamSeasonStats?>> teamStats(int teamId, int leagueId, int season) => _fetch(
    Sport.football,
    '/teams/statistics',
    {'team': teamId, 'league': leagueId, 'season': season},
    parse: (r) => r.isEmpty ? null : ApiSportsParsers.teamStats(jMap(r.first)),
    ttl: (_) => const Duration(hours: 6),
  );

  // ---- Players -----------------------------------------------------------

  @override
  Future<List<int>> playerSeasons(int playerId) async {
    final f = await _fetch(
      Sport.football,
      '/players/seasons',
      {'player': playerId},
      parse: (r) => r.map(jInt).whereType<int>().toList()..sort((a, b) => b - a),
      ttl: (_) => const Duration(days: 1),
    );
    return f.data;
  }

  @override
  Future<Fetched<PlayerProfile?>> player(int playerId, int season) => _fetch(
    Sport.football,
    '/players',
    {'id': playerId, 'season': season},
    parse: (r) => r.isEmpty ? null : ApiSportsParsers.player(jMap(r.first)),
    ttl: (_) => const Duration(hours: 12),
  );

  @override
  Future<Fetched<List<CareerEntry>>> playerCareer(int playerId) => _fetch(
    Sport.football,
    '/players/teams',
    {'player': playerId},
    parse: ApiSportsParsers.career,
    ttl: (_) => const Duration(days: 3),
  );

  // ---- Search ------------------------------------------------------------

  /// API-Sports search parameters accept letters, digits and spaces only and
  /// need at least 3 characters.
  static String? sanitizeQuery(String q) {
    final cleaned = q.replaceAll(RegExp(r'[^\p{L}\p{N} ]', unicode: true), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    return cleaned.length >= 3 ? cleaned : null;
  }

  @override
  Future<SearchResults> search(String query) async {
    final q = sanitizeQuery(query);
    if (q == null) return const SearchResults();
    const ttl = Duration(days: 1);
    Future<List<T>> safe<T>(Future<Fetched<List<T>>> f) async {
      try {
        return (await f).data;
      } on AppException catch (e) {
        if (e.kind == AppErrorKind.notConfigured || e.kind == AppErrorKind.offline) rethrow;
        return <T>[];
      }
    }

    final results = await Future.wait([
      safe(
        _fetch(
          Sport.football,
          '/teams',
          {'search': q},
          parse: (r) => r.map((e) => ApiSportsParsers.teamInfo(jMap(e))).toList(),
          ttl: (_) => ttl,
        ),
      ),
      safe(_fetch(Sport.football, '/leagues', {'search': q}, parse: _parseLeagues, ttl: (_) => ttl)),
      safe(
        _fetch(
          Sport.football,
          '/players/profiles',
          {'search': q},
          parse: (r) => r.map((e) => ApiSportsParsers.player(jMap(e))).toList(),
          ttl: (_) => ttl,
        ),
      ),
      safe(
        _fetch(
          Sport.football,
          '/countries',
          {'search': q},
          parse: (r) => r.map(ApiSportsParsers.country).toList(),
          ttl: (_) => const Duration(days: 7),
        ),
      ),
    ]);
    return SearchResults(
      teams: results[0].cast<TeamInfo>(),
      leagues: results[1].cast<LeagueInfo>(),
      players: results[2].cast<PlayerProfile>(),
      countries: results[3].cast<CountryRef>(),
    );
  }

  @override
  Future<void> clearCache() => db.clearCache();
}
