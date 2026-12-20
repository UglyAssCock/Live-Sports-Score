import '../../models/models.dart';
import 'json.dart';

/// Parsers for API-Sports payloads.
///
/// Football follows API-Football v3 (https://www.api-football.com/documentation-v3).
/// Other sports follow the v1 APIs (basketball, hockey, baseball, rugby,
/// volleyball, handball, american-football, formula-1, mma), whose game
/// objects share a common shape with small differences handled below.
abstract final class ApiSportsParsers {
  // -------------------------------------------------------------------------
  // Football
  // -------------------------------------------------------------------------

  static TeamRef team(Object? v) {
    final j = jMap(v);
    return TeamRef(
      id: jInt(j['id']) ?? 0,
      name: jStr(j['name']) ?? '—',
      logo: jStr(j['logo']),
      winner: j['winner'] is bool ? j['winner'] as bool : null,
    );
  }

  static LeagueRef league(Object? v, [Object? countryObj]) {
    final j = jMap(v);
    final c = jMap(countryObj);
    final cj = j['country'];
    return LeagueRef(
      id: jInt(j['id']) ?? 0,
      name: jStr(j['name']) ?? '—',
      logo: jStr(j['logo']),
      country: cj is String ? jStr(cj) : jStr(jMap(cj)['name']) ?? jStr(c['name']),
      countryCode: jStr(jMap(cj)['code']) ?? jStr(c['code']),
      flag: jStr(j['flag']) ?? jStr(jMap(cj)['flag']) ?? jStr(c['flag']),
      season: jInt(j['season']) ?? jInt('${j['season']}'.split('-').first),
      seasonParam: jStr(j['season']),
      round: jStr(j['round']),
      type: jStr(j['type']),
    );
  }

  static PeriodScore? _pair(String label, Object? v) {
    final j = jMap(v);
    final h = jInt(j['home']);
    final a = jInt(j['away']);
    if (h == null && a == null) return null;
    return PeriodScore(label, h, a);
  }

  static MatchSummary fixture(Json j) {
    final f = jMap(j['fixture']);
    final st = jMap(f['status']);
    final venue = jMap(f['venue']);
    final goals = jMap(j['goals']);
    final score = jMap(j['score']);
    final teams = jMap(j['teams']);
    final home = team(teams['home']);
    final away = team(teams['away']);
    var summary = MatchSummary(
      id: jInt(f['id']) ?? 0,
      sport: Sport.football,
      kickoff: jDate(f['timestamp'], f['date']) ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      status: MatchStatus.fromCode(
        st['short'],
        long: jStr(st['long']),
        elapsed: jInt(st['elapsed']),
        extra: jInt(st['extra']),
      ),
      home: home,
      away: away,
      league: league(j['league']),
      homeScore: jInt(goals['home']),
      awayScore: jInt(goals['away']),
      halfTime: _pair('HT', score['halftime']),
      extraTime: _pair('ET', score['extratime']),
      penalties: _pair('PEN', score['penalty']),
      venue: jStr(venue['name']),
      venueCity: jStr(venue['city']),
      referee: jStr(f['referee']),
    );
    // `/fixtures?live=all` and `/fixtures?id=` embed events; use them for card counts.
    final evs = jList(j['events']);
    if (evs.isNotEmpty) {
      var hr = 0, ar = 0, hy = 0, ay = 0;
      for (final e in events(evs)) {
        final isHome = e.teamId == home.id;
        if (e.kind == EventKind.red || e.kind == EventKind.secondYellow) {
          isHome ? hr++ : ar++;
        } else if (e.kind == EventKind.yellow) {
          isHome ? hy++ : ay++;
        }
      }
      summary = summary.copyWith(homeRed: hr, awayRed: ar, homeYellow: hy, awayYellow: ay);
    }
    return summary;
  }

  static EventKind _eventKind(String? type, String? detail) {
    final t = (type ?? '').toLowerCase();
    final d = (detail ?? '').toLowerCase();
    if (t == 'goal') {
      if (d.contains('own')) return EventKind.ownGoal;
      if (d.contains('missed')) return EventKind.missedPenalty;
      if (d.contains('penalty')) return EventKind.penaltyGoal;
      return EventKind.goal;
    }
    if (t == 'card') {
      if (d.contains('second')) return EventKind.secondYellow;
      if (d.contains('red')) return EventKind.red;
      return EventKind.yellow;
    }
    if (t == 'subst') return EventKind.substitution;
    if (t == 'var') return EventKind.varDecision;
    return EventKind.other;
  }

  /// Parses and de-duplicates events, ordered chronologically.
  static List<MatchEvent> events(List<dynamic> list) {
    final seen = <String>{};
    final out = <MatchEvent>[];
    for (final raw in list) {
      final e = jMap(raw);
      final time = jMap(e['time']);
      final player = jMap(e['player']);
      final assist = jMap(e['assist']);
      final ev = MatchEvent(
        minute: jInt(time['elapsed']) ?? 0,
        extra: jInt(time['extra']),
        kind: _eventKind(jStr(e['type']), jStr(e['detail'])),
        teamId: jInt(jMap(e['team'])['id']) ?? 0,
        playerId: jInt(player['id']),
        playerName: jStr(player['name']),
        assistId: jInt(assist['id']),
        assistName: jStr(assist['name']),
        detail: jStr(e['detail']),
        comments: jStr(e['comments']),
      );
      if (seen.add(ev.identity)) out.add(ev);
    }
    out.sort((a, b) {
      final c = a.minute.compareTo(b.minute);
      return c != 0 ? c : (a.extra ?? 0).compareTo(b.extra ?? 0);
    });
    return out;
  }

  static List<StatLine> statistics(List<dynamic> list) {
    if (list.length < 2) return const [];
    final home = jList(jMap(list[0])['statistics']);
    final away = jList(jMap(list[1])['statistics']);
    final awayByType = {for (final s in away) jStr(jMap(s)['type']): jMap(s)['value']};
    return [
      for (final s in home)
        if (jStr(jMap(s)['type']) case final String type)
          StatLine(type: type, home: jMap(s)['value'], away: awayByType[type]),
    ];
  }

  static LineupPlayer _lineupPlayer(Object? raw) {
    final p = jMap(jMap(raw)['player']);
    return LineupPlayer(
      id: jInt(p['id']),
      name: jStr(p['name']) ?? '—',
      number: jInt(p['number']),
      position: jStr(p['pos']),
      grid: jStr(p['grid']),
    );
  }

  static List<Lineup> lineups(List<dynamic> list, {Map<int, double> ratings = const {}}) {
    LineupPlayer rated(LineupPlayer p) => p.id != null && ratings.containsKey(p.id) ? p.withRating(ratings[p.id]) : p;
    return [
      for (final raw in list)
        () {
          final l = jMap(raw);
          final coach = jMap(l['coach']);
          return Lineup(
            team: team(l['team']),
            formation: jStr(l['formation']),
            coachName: jStr(coach['name']),
            coachPhoto: jStr(coach['photo']),
            startXI: jList(l['startXI']).map(_lineupPlayer).map(rated).toList(),
            substitutes: jList(l['substitutes']).map(_lineupPlayer).map(rated).toList(),
          );
        }(),
    ];
  }

  /// Player ratings from the `players` block of `/fixtures?id=`.
  static Map<int, double> ratings(List<dynamic> list) {
    final out = <int, double>{};
    for (final t in list) {
      for (final p in jList(jMap(t)['players'])) {
        final id = jInt(jMap(jMap(p)['player'])['id']);
        final stats = jList(jMap(p)['statistics']);
        if (id == null || stats.isEmpty) continue;
        final r = jDouble(jMap(jMap(stats.first)['games'])['rating']);
        if (r != null) out[id] = r;
      }
    }
    return out;
  }

  static MatchDetail fixtureDetail(Json j) {
    final r = ratings(jList(j['players']));
    return MatchDetail(
      summary: fixture(j),
      events: events(jList(j['events'])),
      statistics: statistics(jList(j['statistics'])),
      lineups: lineups(jList(j['lineups']), ratings: r),
    );
  }

  static Prediction? prediction(List<dynamic> list) {
    if (list.isEmpty) return null;
    final p = jMap(jMap(list.first)['predictions']);
    final pct = jMap(p['percent']);
    return Prediction(
      advice: jStr(p['advice']),
      homePercent: jInt(pct['home']),
      drawPercent: jInt(pct['draw']),
      awayPercent: jInt(pct['away']),
      winnerName: jStr(jMap(p['winner'])['name']),
    );
  }

  static LeagueInfo leagueInfo(Json j) {
    final seasons = <Season>[];
    for (final s in jList(j['seasons'])) {
      final m = jMap(s);
      final cov = jMap(m['coverage']);
      final fx = jMap(cov['fixtures']);
      final rawSeason = m['year'] ?? m['season'];
      seasons.add(
        Season(
          year: jInt(rawSeason) ?? jInt('$rawSeason'.split('-').first) ?? 0,
          param: '$rawSeason',
          start: DateTime.tryParse(jStr(m['start']) ?? ''),
          end: DateTime.tryParse(jStr(m['end']) ?? ''),
          current: jBool(m['current']),
          coverage: SeasonCoverage(
            standings: jBool(cov['standings']),
            events: jBool(fx['events']),
            lineups: jBool(fx['lineups']),
            statistics: jBool(fx['statistics_fixtures']),
            players: jBool(cov['players']),
            topScorers: jBool(cov['top_scorers']),
            topAssists: jBool(cov['top_assists']),
            predictions: jBool(cov['predictions']),
          ),
        ),
      );
    }
    seasons.sort((a, b) => b.year.compareTo(a.year));
    // Football nests the league under `league`; other sports return it flat.
    final hasNested = j['league'] is Map;
    return LeagueInfo(league: league(hasNested ? j['league'] : j, j['country']), seasons: seasons);
  }

  static List<StandingGroup> footballStandings(List<dynamic> list) {
    if (list.isEmpty) return const [];
    final groups = jList(jMap(jMap(list.first)['league'])['standings']);
    return [
      for (final g in groups)
        () {
          final rows = jList(g).map((r) {
            final m = jMap(r);
            final all = jMap(m['all']);
            final goals = jMap(all['goals']);
            return StandingRow(
              rank: jInt(m['rank']) ?? 0,
              team: team(m['team']),
              points: jInt(m['points']) ?? 0,
              played: jInt(all['played']) ?? 0,
              win: jInt(all['win']) ?? 0,
              draw: jInt(all['draw']) ?? 0,
              lose: jInt(all['lose']) ?? 0,
              goalsFor: jInt(goals['for']) ?? 0,
              goalsAgainst: jInt(goals['against']) ?? 0,
              goalDiff: jInt(m['goalsDiff']) ?? 0,
              form: jStr(m['form']),
              description: jStr(m['description']),
              group: jStr(m['group']),
            );
          }).toList();
          return StandingGroup(name: rows.isEmpty ? '' : rows.first.group ?? '', rows: rows);
        }(),
    ];
  }

  static List<TopPlayer> topPlayers(List<dynamic> list) => [
    for (final raw in list)
      () {
        final p = jMap(jMap(raw)['player']);
        final stats = jList(jMap(raw)['statistics']);
        final s = stats.isEmpty ? const <String, dynamic>{} : jMap(stats.first);
        final g = jMap(s['goals']);
        return TopPlayer(
          id: jInt(p['id']) ?? 0,
          name: jStr(p['name']) ?? '—',
          photo: jStr(p['photo']),
          team: s['team'] == null ? null : team(s['team']),
          goals: jInt(g['total']),
          assists: jInt(g['assists']),
          appearances: jInt(jMap(s['games'])['appearences']),
          penalties: jInt(jMap(s['penalty'])['scored']),
        );
      }(),
  ];

  static TeamInfo teamInfo(Json j) {
    final t = jMap(j['team']);
    final v = jMap(j['venue']);
    return TeamInfo(
      team: team(t),
      code: jStr(t['code']),
      country: jStr(t['country']),
      founded: jInt(t['founded']),
      national: jBool(t['national']),
      venueName: jStr(v['name']),
      venueCity: jStr(v['city']),
      venueCapacity: jInt(v['capacity']),
      venueImage: jStr(v['image']),
    );
  }

  static List<SquadPlayer> squad(List<dynamic> list) {
    if (list.isEmpty) return const [];
    return [
      for (final p in jList(jMap(list.first)['players']))
        SquadPlayer(
          id: jInt(jMap(p)['id']) ?? 0,
          name: jStr(jMap(p)['name']) ?? '—',
          age: jInt(jMap(p)['age']),
          number: jInt(jMap(p)['number']),
          position: jStr(jMap(p)['position']),
          photo: jStr(jMap(p)['photo']),
        ),
    ];
  }

  /// `/coachs?team=` returns every coach the team had; the current one has a
  /// career entry for this team without an end date.
  static Coach? currentCoach(List<dynamic> list, int teamId) {
    for (final raw in list) {
      final c = jMap(raw);
      final career = jList(c['career']);
      final current = career.any((e) => jInt(jMap(jMap(e)['team'])['id']) == teamId && jMap(e)['end'] == null);
      if (current) {
        return Coach(
          id: jInt(c['id']) ?? 0,
          name: jStr(c['name']) ?? '—',
          photo: jStr(c['photo']),
          nationality: jStr(c['nationality']),
          age: jInt(c['age']),
        );
      }
    }
    return null;
  }

  static TeamSeasonStats teamStats(Json j) {
    int total(Object? v) => jInt(jMap(v)['total']) ?? 0;
    final fx = jMap(j['fixtures']);
    final goals = jMap(j['goals']);
    final biggest = jMap(jMap(j['biggest'])['wins']);
    return TeamSeasonStats(
      played: total(fx['played']),
      wins: total(fx['wins']),
      draws: total(fx['draws']),
      losses: total(fx['loses']),
      goalsFor: jInt(jMap(jMap(goals['for'])['total'])['total']) ?? 0,
      goalsAgainst: jInt(jMap(jMap(goals['against'])['total'])['total']) ?? 0,
      cleanSheets: total(j['clean_sheet']),
      failedToScore: total(j['failed_to_score']),
      form: jStr(j['form']),
      homeWins: jInt(jMap(fx['wins'])['home']) ?? 0,
      awayWins: jInt(jMap(fx['wins'])['away']) ?? 0,
      biggestWin: jStr(biggest['home']) ?? jStr(biggest['away']),
    );
  }

  static PlayerProfile player(Json j) {
    final p = jMap(j['player']);
    final birth = jMap(p['birth']);
    final stats = <PlayerSeasonStat>[];
    for (final raw in jList(j['statistics'])) {
      final s = jMap(raw);
      final games = jMap(s['games']);
      final goals = jMap(s['goals']);
      final shots = jMap(s['shots']);
      final passes = jMap(s['passes']);
      final cards = jMap(s['cards']);
      final lg = jMap(s['league']);
      stats.add(
        PlayerSeasonStat(
          season: jInt(lg['season']) ?? 0,
          team: s['team'] == null ? null : team(s['team']),
          league: s['league'] == null ? null : league(s['league']),
          appearances: jInt(games['appearences']),
          lineups: jInt(games['lineups']),
          minutes: jInt(games['minutes']),
          rating: jDouble(games['rating']),
          position: jStr(games['position']),
          number: jInt(games['number']),
          goals: jInt(goals['total']),
          assists: jInt(goals['assists']),
          saves: jInt(goals['saves']),
          conceded: jInt(goals['conceded']),
          shots: jInt(shots['total']),
          shotsOn: jInt(shots['on']),
          passes: jInt(passes['total']),
          keyPasses: jInt(passes['key']),
          passAccuracy: jInt(passes['accuracy']),
          yellow: (jInt(cards['yellow']) ?? 0) + (jInt(cards['yellowred']) ?? 0),
          red: jInt(cards['red']),
        ),
      );
    }
    final main = stats.isEmpty ? null : stats.reduce((a, b) => (a.appearances ?? 0) >= (b.appearances ?? 0) ? a : b);
    return PlayerProfile(
      id: jInt(p['id']) ?? 0,
      name: jStr(p['name']) ?? '—',
      firstname: jStr(p['firstname']),
      lastname: jStr(p['lastname']),
      age: jInt(p['age']),
      birthDate: jStr(birth['date']),
      birthPlace: jStr(birth['place']),
      birthCountry: jStr(birth['country']),
      nationality: jStr(p['nationality']),
      height: jStr(p['height']),
      weight: jStr(p['weight']),
      photo: jStr(p['photo']),
      injured: jBool(p['injured']),
      position: jStr(p['position']) ?? main?.position,
      number: jInt(p['number']) ?? main?.number,
      stats: stats,
    );
  }

  static List<CareerEntry> career(List<dynamic> list) => [
    for (final raw in list)
      CareerEntry(
        team: team(jMap(raw)['team']),
        seasons: jList(jMap(raw)['seasons']).map(jInt).whereType<int>().toList()..sort((a, b) => b - a),
      ),
  ];

  static CountryRef country(Object? raw) {
    final c = jMap(raw);
    return CountryRef(name: jStr(c['name']) ?? '—', code: jStr(c['code']), flag: jStr(c['flag']));
  }

  // -------------------------------------------------------------------------
  // Other sports (v1 APIs)
  // -------------------------------------------------------------------------

  static int? _total(Object? v) => v is Map ? jInt(v['total']) : jInt(v);

  static List<PeriodScore> _periods(Sport sport, Json j) {
    final out = <PeriodScore>[];
    final scores = jMap(j['scores']);
    final h = jMap(scores['home']);
    final a = jMap(scores['away']);
    if (h.isNotEmpty || a.isNotEmpty) {
      // basketball / american-football quarters, baseball innings
      const quarterKeys = ['quarter_1', 'quarter_2', 'quarter_3', 'quarter_4', 'over_time', 'overtime'];
      for (final k in quarterKeys) {
        if (h.containsKey(k) || a.containsKey(k)) {
          final hv = jInt(h[k]);
          final av = jInt(a[k]);
          if (hv == null && av == null) continue;
          out.add(PeriodScore(k.startsWith('q') ? 'Q${k.substring(8)}' : 'OT', hv, av));
        }
      }
      final hi = jMap(h['innings']);
      final ai = jMap(a['innings']);
      for (final k in hi.keys) {
        final hv = jInt(hi[k]);
        final av = jInt(ai[k]);
        if (hv == null && av == null) continue;
        out.add(PeriodScore(k == 'extra' ? 'E' : k, hv, av));
      }
    }
    final periods = jMap(j['periods']);
    const labels = {
      'first': '1',
      'second': '2',
      'third': '3',
      'fourth': '4',
      'fifth': '5',
      'overtime': 'OT',
      'second_overtime': 'OT2',
      'penalties': 'P',
    };
    for (final e in labels.entries) {
      final v = periods[e.key];
      if (v is Map) {
        final p = _pair(e.value, v);
        if (p != null) out.add(p);
      } else if (v is String && v.contains('-')) {
        // hockey: "1-0"
        final parts = v.split('-');
        out.add(PeriodScore(e.value, int.tryParse(parts[0].trim()), int.tryParse(parts[1].trim())));
      }
    }
    return out;
  }

  static MatchSummary game(Sport sport, Json raw) {
    if (sport == Sport.formula1) return _race(raw);
    if (sport == Sport.mma) return _fight(raw);
    // american-football nests id/date/status/venue under `game`.
    final g = raw['game'] is Map ? jMap(raw['game']) : raw;
    final date = g['date'];
    final status = jMap(g['status']);
    final teams = jMap(raw['teams']);
    final scores = jMap(raw['scores']);
    final venue = g['venue'] is Map ? jMap(g['venue']) : const <String, dynamic>{};
    final leagueObj = jMap(raw['league']);
    final countryObj = raw['country'] ?? leagueObj['country'];
    final short = jStr(status['short']);
    return MatchSummary(
      id: jInt(g['id']) ?? 0,
      sport: sport,
      kickoff:
          (date is Map ? jDate(date['timestamp']) : jDate(g['timestamp'], date)) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      status: MatchStatus.fromCode(short, long: jStr(status['long']), elapsed: jInt(status['timer'])),
      home: team(teams['home']),
      away: team(teams['away']),
      league: league(leagueObj, countryObj),
      homeScore: _total(scores['home']),
      awayScore: _total(scores['away']),
      periods: _periods(sport, raw),
      venue: jStr(venue['name']),
      venueCity: jStr(venue['city']),
    );
  }

  static MatchSummary _race(Json j) {
    final comp = jMap(j['competition']);
    final loc = jMap(comp['location']);
    final circuit = jMap(j['circuit']);
    final st = (jStr(j['status']) ?? '').toLowerCase();
    final code = switch (st) {
      'completed' => 'FT',
      'live' => 'LIVE',
      'cancelled' => 'CANC',
      'postponed' => 'PST',
      _ => 'NS',
    };
    return MatchSummary(
      id: jInt(j['id']) ?? 0,
      sport: Sport.formula1,
      kickoff: jDate(null, j['date']) ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      status: MatchStatus.fromCode(code, long: jStr(j['status'])),
      home: TeamRef(id: jInt(circuit['id']) ?? 0, name: jStr(circuit['name']) ?? '—', logo: jStr(circuit['image'])),
      away: const TeamRef(id: 0, name: ''),
      league: LeagueRef(
        id: jInt(comp['id']) ?? 0,
        name: jStr(comp['name']) ?? 'Formula 1',
        country: jStr(loc['country']),
        season: jInt(j['season']),
      ),
      title: jStr(j['type']),
      venue: jStr(circuit['name']),
      venueCity: jStr(loc['city']),
    );
  }

  static MatchSummary _fight(Json j) {
    final st = jMap(j['status']);
    final fighters = jMap(j['fighters']);
    final short = (jStr(st['short']) ?? '').toUpperCase();
    final code = switch (short) {
      'IN' || 'LIVE' => 'LIVE',
      'PF' || 'FT' => 'FT',
      _ => short,
    };
    return MatchSummary(
      id: jInt(j['id']) ?? 0,
      sport: Sport.mma,
      kickoff: jDate(j['timestamp'], j['date']) ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      status: MatchStatus.fromCode(code, long: jStr(st['long'])),
      home: team(fighters['first']),
      away: team(fighters['second']),
      league: LeagueRef(id: 0, name: jStr(j['slug']) ?? 'MMA'),
      title: jStr(j['category']),
    );
  }

  static List<StandingGroup> gameStandings(List<dynamic> list) {
    final groups = <StandingGroup>[];
    for (final g in list) {
      final rows = <StandingRow>[];
      for (final r in (g is List ? g : [g])) {
        final m = jMap(r);
        final games = jMap(m['games']);
        final goals = jMap(m['goals']);
        final pts = m['points'];
        final scored = pts is Map ? jMap(pts) : goals;
        final win = _total(games['win']) ?? 0;
        final lose = _total(games['lose']) ?? 0;
        final gf = jInt(scored['for']) ?? 0;
        final ga = jInt(scored['against']) ?? 0;
        rows.add(
          StandingRow(
            rank: jInt(m['position']) ?? 0,
            team: team(m['team']),
            points: pts is Map ? win : (jInt(pts) ?? 0),
            played: jInt(games['played']) ?? 0,
            win: win,
            draw: _total(games['draw']) ?? 0,
            lose: lose,
            goalsFor: gf,
            goalsAgainst: ga,
            goalDiff: gf - ga,
            form: jStr(m['form']),
            description: jStr(m['description']),
            group: jStr(jMap(m['group'])['name']) ?? jStr(m['stage']),
          ),
        );
      }
      if (rows.isNotEmpty) groups.add(StandingGroup(name: rows.first.group ?? '', rows: rows));
    }
    return groups;
  }
}
