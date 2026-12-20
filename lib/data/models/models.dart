import 'package:flutter/foundation.dart';

import 'sport.dart';

export 'sport.dart';

// ---------------------------------------------------------------------------
// Status
// ---------------------------------------------------------------------------

enum MatchPhase { scheduled, live, paused, finished, postponed, cancelled, abandoned, suspended, unknown }

@immutable
class MatchStatus {
  const MatchStatus({required this.phase, required this.short, this.long, this.elapsed, this.extra});

  final MatchPhase phase;

  /// Provider short code (NS, 1H, HT, FT, AET, PEN, Q1, P2...).
  final String short;
  final String? long;
  final int? elapsed;
  final int? extra;

  bool get isLive => phase == MatchPhase.live || phase == MatchPhase.paused;
  bool get isFinished => phase == MatchPhase.finished;
  bool get isScheduled => phase == MatchPhase.scheduled;
  bool get hasScore => isLive || isFinished || phase == MatchPhase.suspended || phase == MatchPhase.abandoned;
  bool get wentToExtraTime => const {'ET', 'BT', 'P', 'AET', 'PEN', 'OT', 'AOT'}.contains(short);
  bool get wentToPenalties => const {'P', 'PEN', 'AP', 'PT'}.contains(short);

  /// Football status codes (https://www.api-football.com/documentation-v3#tag/Fixtures)
  /// plus the period codes used by the other API-Sports APIs.
  static MatchStatus fromCode(String? code, {String? long, int? elapsed, int? extra}) {
    final s = (code ?? '').toUpperCase();
    final phase = switch (s) {
      'TBD' || 'NS' => MatchPhase.scheduled,
      '1H' ||
      '2H' ||
      'ET' ||
      'P' ||
      'LIVE' ||
      'Q1' ||
      'Q2' ||
      'Q3' ||
      'Q4' ||
      'OT' ||
      'P1' ||
      'P2' ||
      'P3' ||
      'PT' ||
      'S1' ||
      'S2' ||
      'S3' ||
      'S4' ||
      'S5' ||
      'IN1' ||
      'IN2' ||
      'IN3' ||
      'IN4' ||
      'IN5' ||
      'IN6' ||
      'IN7' ||
      'IN8' ||
      'IN9' ||
      'IN10' => MatchPhase.live,
      'HT' || 'BT' || 'INT' => MatchPhase.paused,
      'FT' || 'AET' || 'PEN' || 'AOT' || 'AP' || 'AW' || 'AWD' || 'WO' => MatchPhase.finished,
      'PST' || 'POST' => MatchPhase.postponed,
      'CANC' => MatchPhase.cancelled,
      'ABD' => MatchPhase.abandoned,
      'SUSP' => MatchPhase.suspended,
      _ => MatchPhase.unknown,
    };
    return MatchStatus(phase: phase, short: s, long: long, elapsed: elapsed, extra: extra);
  }
}

// ---------------------------------------------------------------------------
// Core entities
// ---------------------------------------------------------------------------

@immutable
class TeamRef {
  const TeamRef({required this.id, required this.name, this.logo, this.winner});
  final int id;
  final String name;
  final String? logo;
  final bool? winner;
}

@immutable
class LeagueRef {
  const LeagueRef({
    required this.id,
    required this.name,
    this.logo,
    this.country,
    this.countryCode,
    this.flag,
    this.season,
    this.seasonParam,
    this.round,
    this.type,
  });

  final int id;
  final String name;
  final String? logo;
  final String? country;
  final String? countryCode;
  final String? flag;
  final int? season;

  /// Season as the provider expects it in queries ("2024" or "2024-2025").
  final String? seasonParam;
  final String? round;
  final String? type;
}

@immutable
class PeriodScore {
  const PeriodScore(this.label, this.home, this.away);
  final String label;
  final int? home;
  final int? away;
}

@immutable
class MatchSummary {
  const MatchSummary({
    required this.id,
    required this.sport,
    required this.kickoff,
    required this.status,
    required this.home,
    required this.away,
    required this.league,
    this.homeScore,
    this.awayScore,
    this.halfTime,
    this.extraTime,
    this.penalties,
    this.periods = const [],
    this.venue,
    this.venueCity,
    this.referee,
    this.homeRed = 0,
    this.awayRed = 0,
    this.homeYellow = 0,
    this.awayYellow = 0,
    this.title,
  });

  final int id;
  final Sport sport;

  /// Kick-off instant in UTC. Convert with `toLocal()` for display.
  final DateTime kickoff;
  final MatchStatus status;
  final TeamRef home;
  final TeamRef away;
  final LeagueRef league;
  final int? homeScore;
  final int? awayScore;
  final PeriodScore? halfTime;
  final PeriodScore? extraTime;
  final PeriodScore? penalties;
  final List<PeriodScore> periods;
  final String? venue;
  final String? venueCity;
  final String? referee;
  final int homeRed;
  final int awayRed;
  final int homeYellow;
  final int awayYellow;

  /// For events without two teams (F1 race name, MMA bout category).
  final String? title;

  String get scoreLabel => status.hasScore ? '${homeScore ?? 0} - ${awayScore ?? 0}' : '-';

  MatchSummary copyWith({int? homeRed, int? awayRed, int? homeYellow, int? awayYellow}) => MatchSummary(
    id: id,
    sport: sport,
    kickoff: kickoff,
    status: status,
    home: home,
    away: away,
    league: league,
    homeScore: homeScore,
    awayScore: awayScore,
    halfTime: halfTime,
    extraTime: extraTime,
    penalties: penalties,
    periods: periods,
    venue: venue,
    venueCity: venueCity,
    referee: referee,
    homeRed: homeRed ?? this.homeRed,
    awayRed: awayRed ?? this.awayRed,
    homeYellow: homeYellow ?? this.homeYellow,
    awayYellow: awayYellow ?? this.awayYellow,
    title: title,
  );
}

// ---------------------------------------------------------------------------
// Match centre
// ---------------------------------------------------------------------------

enum EventKind {
  goal,
  ownGoal,
  penaltyGoal,
  missedPenalty,
  yellow,
  secondYellow,
  red,
  substitution,
  varDecision,
  other,
}

@immutable
class MatchEvent {
  const MatchEvent({
    required this.minute,
    required this.kind,
    required this.teamId,
    this.extra,
    this.playerId,
    this.playerName,
    this.assistId,
    this.assistName,
    this.detail,
    this.comments,
  });

  final int minute;
  final int? extra;
  final EventKind kind;
  final int teamId;
  final int? playerId;
  final String? playerName;
  final int? assistId;
  final String? assistName;
  final String? detail;
  final String? comments;

  String get minuteLabel => extra != null && extra! > 0 ? "$minute+$extra'" : "$minute'";

  bool get isGoal => kind == EventKind.goal || kind == EventKind.ownGoal || kind == EventKind.penaltyGoal;

  /// Stable identity used to drop duplicates the provider sometimes returns.
  String get identity => '$minute|${extra ?? 0}|$kind|$teamId|${playerId ?? playerName}|${assistId ?? assistName}';
}

@immutable
class StatLine {
  const StatLine({required this.type, this.home, this.away});
  final String type;
  final Object? home;
  final Object? away;

  /// Numeric value for comparison bars; percent strings ("55%") become 55.
  static double numeric(Object? v) {
    if (v == null) return 0;
    if (v is num) return v.toDouble();
    return double.tryParse('$v'.replaceAll('%', '').trim()) ?? 0;
  }

  static String display(Object? v) => v == null ? '0' : '$v';
}

@immutable
class LineupPlayer {
  const LineupPlayer({required this.id, required this.name, this.number, this.position, this.grid, this.rating});
  final int? id;
  final String name;
  final int? number;

  /// G, D, M, F
  final String? position;

  /// "row:col" as given by API-Football, used to draw the formation.
  final String? grid;
  final double? rating;

  LineupPlayer withRating(double? r) =>
      LineupPlayer(id: id, name: name, number: number, position: position, grid: grid, rating: r);
}

@immutable
class Lineup {
  const Lineup({
    required this.team,
    required this.startXI,
    required this.substitutes,
    this.formation,
    this.coachName,
    this.coachPhoto,
  });

  final TeamRef team;
  final String? formation;
  final String? coachName;
  final String? coachPhoto;
  final List<LineupPlayer> startXI;
  final List<LineupPlayer> substitutes;
}

@immutable
class Prediction {
  const Prediction({this.advice, this.homePercent, this.drawPercent, this.awayPercent, this.winnerName});
  final String? advice;
  final int? homePercent;
  final int? drawPercent;
  final int? awayPercent;
  final String? winnerName;
}

@immutable
class MatchDetail {
  const MatchDetail({
    required this.summary,
    this.events = const [],
    this.statistics = const [],
    this.lineups = const [],
  });

  final MatchSummary summary;
  final List<MatchEvent> events;
  final List<StatLine> statistics;
  final List<Lineup> lineups;
}

// ---------------------------------------------------------------------------
// Competitions
// ---------------------------------------------------------------------------

@immutable
class SeasonCoverage {
  const SeasonCoverage({
    this.standings = false,
    this.events = false,
    this.lineups = false,
    this.statistics = false,
    this.players = false,
    this.topScorers = false,
    this.topAssists = false,
    this.predictions = false,
  });

  final bool standings;
  final bool events;
  final bool lineups;
  final bool statistics;
  final bool players;
  final bool topScorers;
  final bool topAssists;
  final bool predictions;
}

@immutable
class Season {
  const Season({
    required this.year,
    required this.param,
    this.start,
    this.end,
    this.current = false,
    this.coverage = const SeasonCoverage(),
  });
  final int year;

  /// Value to send as `season=` (int for football, "2024-2025" for some v1 APIs).
  final String param;
  final DateTime? start;
  final DateTime? end;
  final bool current;
  final SeasonCoverage coverage;

  String get label {
    if (start != null && end != null && start!.year != end!.year) {
      return '${start!.year}/${(end!.year % 100).toString().padLeft(2, '0')}';
    }
    return '$year';
  }
}

@immutable
class LeagueInfo {
  const LeagueInfo({required this.league, this.seasons = const []});
  final LeagueRef league;
  final List<Season> seasons;

  Season? get currentSeason {
    if (seasons.isEmpty) return null;
    return seasons.firstWhere((s) => s.current, orElse: () => seasons.reduce((a, b) => a.year >= b.year ? a : b));
  }
}

@immutable
class StandingRow {
  const StandingRow({
    required this.rank,
    required this.team,
    required this.points,
    this.played = 0,
    this.win = 0,
    this.draw = 0,
    this.lose = 0,
    this.goalsFor = 0,
    this.goalsAgainst = 0,
    this.goalDiff = 0,
    this.form,
    this.description,
    this.group,
  });

  final int rank;
  final TeamRef team;
  final int points;
  final int played;
  final int win;
  final int draw;
  final int lose;
  final int goalsFor;
  final int goalsAgainst;
  final int goalDiff;
  final String? form;

  /// e.g. "Promotion - Champions League (League phase: )", "Relegation - Championship".
  final String? description;
  final String? group;
}

@immutable
class StandingGroup {
  const StandingGroup({required this.name, required this.rows});
  final String name;
  final List<StandingRow> rows;
}

@immutable
class TopPlayer {
  const TopPlayer({
    required this.id,
    required this.name,
    this.photo,
    this.team,
    this.goals,
    this.assists,
    this.appearances,
    this.penalties,
  });

  final int id;
  final String name;
  final String? photo;
  final TeamRef? team;
  final int? goals;
  final int? assists;
  final int? appearances;
  final int? penalties;
}

// ---------------------------------------------------------------------------
// Teams & players
// ---------------------------------------------------------------------------

@immutable
class TeamInfo {
  const TeamInfo({
    required this.team,
    this.code,
    this.country,
    this.founded,
    this.national = false,
    this.venueName,
    this.venueCity,
    this.venueCapacity,
    this.venueImage,
  });

  final TeamRef team;
  final String? code;
  final String? country;
  final int? founded;
  final bool national;
  final String? venueName;
  final String? venueCity;
  final int? venueCapacity;
  final String? venueImage;
}

@immutable
class SquadPlayer {
  const SquadPlayer({required this.id, required this.name, this.age, this.number, this.position, this.photo});
  final int id;
  final String name;
  final int? age;
  final int? number;
  final String? position;
  final String? photo;
}

@immutable
class Coach {
  const Coach({required this.id, required this.name, this.photo, this.nationality, this.age});
  final int id;
  final String name;
  final String? photo;
  final String? nationality;
  final int? age;
}

@immutable
class TeamSeasonStats {
  const TeamSeasonStats({
    this.played = 0,
    this.wins = 0,
    this.draws = 0,
    this.losses = 0,
    this.goalsFor = 0,
    this.goalsAgainst = 0,
    this.cleanSheets = 0,
    this.failedToScore = 0,
    this.form,
    this.homeWins = 0,
    this.awayWins = 0,
    this.biggestWin,
  });

  final int played;
  final int wins;
  final int draws;
  final int losses;
  final int goalsFor;
  final int goalsAgainst;
  final int cleanSheets;
  final int failedToScore;
  final String? form;
  final int homeWins;
  final int awayWins;
  final String? biggestWin;
}

@immutable
class PlayerSeasonStat {
  const PlayerSeasonStat({
    required this.season,
    this.team,
    this.league,
    this.appearances,
    this.lineups,
    this.minutes,
    this.rating,
    this.goals,
    this.assists,
    this.shots,
    this.shotsOn,
    this.passes,
    this.keyPasses,
    this.passAccuracy,
    this.yellow,
    this.red,
    this.saves,
    this.conceded,
    this.position,
    this.number,
  });

  final int season;
  final TeamRef? team;
  final LeagueRef? league;
  final int? appearances;
  final int? lineups;
  final int? minutes;
  final double? rating;
  final int? goals;
  final int? assists;
  final int? shots;
  final int? shotsOn;
  final int? passes;
  final int? keyPasses;
  final int? passAccuracy;
  final int? yellow;
  final int? red;
  final int? saves;
  final int? conceded;
  final String? position;
  final int? number;
}

@immutable
class PlayerProfile {
  const PlayerProfile({
    required this.id,
    required this.name,
    this.firstname,
    this.lastname,
    this.age,
    this.birthDate,
    this.birthPlace,
    this.birthCountry,
    this.nationality,
    this.height,
    this.weight,
    this.photo,
    this.injured = false,
    this.position,
    this.number,
    this.stats = const [],
  });

  final int id;
  final String name;
  final String? firstname;
  final String? lastname;
  final int? age;
  final String? birthDate;
  final String? birthPlace;
  final String? birthCountry;
  final String? nationality;
  final String? height;
  final String? weight;
  final String? photo;
  final bool injured;
  final String? position;
  final int? number;
  final List<PlayerSeasonStat> stats;

  String get fullName {
    final f = [firstname, lastname].whereType<String>().where((s) => s.trim().isNotEmpty).join(' ');
    return f.isEmpty ? name : f;
  }
}

@immutable
class CareerEntry {
  const CareerEntry({required this.team, required this.seasons});
  final TeamRef team;
  final List<int> seasons;
}

@immutable
class CountryRef {
  const CountryRef({required this.name, this.code, this.flag});
  final String name;
  final String? code;
  final String? flag;
}

/// Result of a global search across entity kinds.
@immutable
class SearchResults {
  const SearchResults({
    this.teams = const [],
    this.leagues = const [],
    this.players = const [],
    this.countries = const [],
  });
  final List<TeamInfo> teams;
  final List<LeagueInfo> leagues;
  final List<PlayerProfile> players;
  final List<CountryRef> countries;

  bool get isEmpty => teams.isEmpty && leagues.isEmpty && players.isEmpty && countries.isEmpty;
}
