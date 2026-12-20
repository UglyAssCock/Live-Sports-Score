import 'package:flutter_test/flutter_test.dart';
import 'package:scorvia/data/models/models.dart';
import 'package:scorvia/data/sources/api_sports/parsers.dart';

/// Payload shapes follow the API-Football v3 / API-Sports v1 documentation.
Map<String, dynamic> fixtureJson({String status = '2H', int? elapsed = 67, List<dynamic>? events}) => {
  'fixture': {
    'id': 1035001,
    'referee': 'M. Oliver',
    'timezone': 'UTC',
    'date': '2026-12-20T15:00:00+00:00',
    'timestamp': 1797778800,
    'venue': {'id': 556, 'name': 'Old Trafford', 'city': 'Manchester'},
    'status': {'long': 'Second Half', 'short': status, 'elapsed': elapsed, 'extra': null},
  },
  'league': {
    'id': 39,
    'name': 'Premier League',
    'country': 'England',
    'logo': 'https://media.api-sports.io/football/leagues/39.png',
    'flag': 'https://media.api-sports.io/flags/gb-eng.svg',
    'season': 2026,
    'round': 'Regular Season - 17',
  },
  'teams': {
    'home': {'id': 33, 'name': 'Manchester United', 'logo': 'x', 'winner': true},
    'away': {'id': 40, 'name': 'Liverpool', 'logo': 'y', 'winner': false},
  },
  'goals': {'home': 2, 'away': 1},
  'score': {
    'halftime': {'home': 1, 'away': 0},
    'fulltime': {'home': null, 'away': null},
    'extratime': {'home': null, 'away': null},
    'penalty': {'home': null, 'away': null},
  },
  'events': ?events,
};

Map<String, dynamic> ev(
  int min,
  int team,
  String type,
  String detail, {
  int? extra,
  int? player,
  String? name,
  String? assist,
}) => {
  'time': {'elapsed': min, 'extra': extra},
  'team': {'id': team, 'name': 't', 'logo': null},
  'player': {'id': player, 'name': name},
  'assist': {'id': null, 'name': assist},
  'type': type,
  'detail': detail,
  'comments': null,
};

void main() {
  group('MatchStatus', () {
    test('maps football codes', () {
      expect(MatchStatus.fromCode('NS').phase, MatchPhase.scheduled);
      expect(MatchStatus.fromCode('1H').isLive, isTrue);
      expect(MatchStatus.fromCode('HT').phase, MatchPhase.paused);
      expect(MatchStatus.fromCode('HT').isLive, isTrue);
      expect(MatchStatus.fromCode('FT').isFinished, isTrue);
      expect(MatchStatus.fromCode('AET').wentToExtraTime, isTrue);
      expect(MatchStatus.fromCode('PEN').wentToPenalties, isTrue);
      expect(MatchStatus.fromCode('PST').phase, MatchPhase.postponed);
      expect(MatchStatus.fromCode('CANC').phase, MatchPhase.cancelled);
    });

    test('maps other-sport period codes', () {
      expect(MatchStatus.fromCode('Q3').isLive, isTrue);
      expect(MatchStatus.fromCode('P2').isLive, isTrue);
      expect(MatchStatus.fromCode('AOT').isFinished, isTrue);
    });
  });

  group('football fixture', () {
    test('parses core fields and converts kick-off to UTC', () {
      final m = ApiSportsParsers.fixture(fixtureJson());
      expect(m.id, 1035001);
      expect(m.kickoff.isUtc, isTrue);
      expect(m.kickoff, DateTime.utc(2026, 12, 20, 15));
      expect(m.home.name, 'Manchester United');
      expect(m.homeScore, 2);
      expect(m.awayScore, 1);
      expect(m.status.elapsed, 67);
      expect(m.halfTime?.home, 1);
      expect(m.penalties, isNull);
      expect(m.league.round, 'Regular Season - 17');
      expect(m.league.seasonParam, '2026');
      expect(m.venue, 'Old Trafford');
    });

    test('counts cards from embedded events', () {
      final m = ApiSportsParsers.fixture(
        fixtureJson(
          events: [
            ev(10, 33, 'Card', 'Yellow Card', player: 1),
            ev(55, 40, 'Card', 'Red Card', player: 2),
            ev(70, 40, 'Card', 'Second Yellow card', player: 3),
          ],
        ),
      );
      expect(m.homeYellow, 1);
      expect(m.awayRed, 2);
      expect(m.homeRed, 0);
    });

    test('events are classified, sorted and de-duplicated', () {
      final events = ApiSportsParsers.events([
        ev(90, 33, 'Goal', 'Normal Goal', extra: 3, player: 9, name: 'B', assist: 'C'),
        ev(12, 40, 'Goal', 'Penalty', player: 5, name: 'A'),
        ev(12, 40, 'Goal', 'Penalty', player: 5, name: 'A'), // duplicate
        ev(30, 33, 'Goal', 'Own Goal', player: 7, name: 'D'),
        ev(44, 40, 'Goal', 'Missed Penalty', player: 8, name: 'E'),
        ev(60, 33, 'subst', 'Substitution 1', player: 11, name: 'In', assist: 'Out'),
        ev(61, 33, 'Var', 'Goal cancelled', player: 9, name: 'B'),
      ]);
      expect(events.length, 6);
      expect(events.first.kind, EventKind.penaltyGoal);
      expect(events[1].kind, EventKind.ownGoal);
      expect(events[2].kind, EventKind.missedPenalty);
      expect(events[3].kind, EventKind.substitution);
      expect(events[4].kind, EventKind.varDecision);
      expect(events.last.minuteLabel, "90+3'");
      expect(events.last.assistName, 'C');
    });

    test('statistics pair home and away by type', () {
      final stats = ApiSportsParsers.statistics([
        {
          'team': {'id': 33},
          'statistics': [
            {'type': 'Ball Possession', 'value': '58%'},
            {'type': 'Total Shots', 'value': 14},
            {'type': 'expected_goals', 'value': '1.87'},
          ],
        },
        {
          'team': {'id': 40},
          'statistics': [
            {'type': 'Total Shots', 'value': 6},
            {'type': 'Ball Possession', 'value': '42%'},
            {'type': 'expected_goals', 'value': '0.64'},
          ],
        },
      ]);
      final poss = stats.firstWhere((s) => s.type == 'Ball Possession');
      expect(StatLine.numeric(poss.home), 58);
      expect(StatLine.numeric(poss.away), 42);
      expect(StatLine.numeric(stats.firstWhere((s) => s.type == 'expected_goals').away), closeTo(0.64, 1e-9));
    });

    test('lineups carry grid, formation and ratings', () {
      final lineups = ApiSportsParsers.lineups(
        [
          {
            'team': {'id': 33, 'name': 'MU', 'logo': null},
            'coach': {'id': 1, 'name': 'Coach A', 'photo': null},
            'formation': '4-2-3-1',
            'startXI': [
              {
                'player': {'id': 100, 'name': 'Keeper', 'number': 1, 'pos': 'G', 'grid': '1:1'},
              },
            ],
            'substitutes': [
              {
                'player': {'id': 101, 'name': 'Sub', 'number': 14, 'pos': 'M', 'grid': null},
              },
            ],
          },
        ],
        ratings: {100: 7.4},
      );
      expect(lineups.single.formation, '4-2-3-1');
      expect(lineups.single.coachName, 'Coach A');
      expect(lineups.single.startXI.single.rating, 7.4);
      expect(lineups.single.startXI.single.grid, '1:1');
      expect(lineups.single.substitutes.single.rating, isNull);
    });

    test('ratings are read from fixture players block', () {
      final r = ApiSportsParsers.ratings([
        {
          'team': {'id': 33},
          'players': [
            {
              'player': {'id': 100, 'name': 'Keeper'},
              'statistics': [
                {
                  'games': {'minutes': 90, 'rating': '6.9'},
                },
              ],
            },
          ],
        },
      ]);
      expect(r[100], 6.9);
    });
  });

  test('football standings with groups and zones', () {
    final groups = ApiSportsParsers.footballStandings([
      {
        'league': {
          'id': 39,
          'standings': [
            [
              {
                'rank': 1,
                'team': {'id': 40, 'name': 'Liverpool', 'logo': null},
                'points': 40,
                'goalsDiff': 22,
                'group': 'Premier League',
                'form': 'WWDWW',
                'description': 'Promotion - Champions League (League phase: )',
                'all': {
                  'played': 17,
                  'win': 12,
                  'draw': 4,
                  'lose': 1,
                  'goals': {'for': 38, 'against': 16},
                },
              },
            ],
          ],
        },
      },
    ]);
    expect(groups.single.rows.single.points, 40);
    expect(groups.single.rows.single.goalsFor, 38);
    expect(groups.single.rows.single.form, 'WWDWW');
    expect(groups.single.name, 'Premier League');
  });

  group('other sports', () {
    test('basketball game with quarters', () {
      final m = ApiSportsParsers.game(Sport.basketball, {
        'id': 400,
        'date': '2026-12-20T01:00:00+00:00',
        'timestamp': 1797728400,
        'status': {'long': 'Quarter 3', 'short': 'Q3', 'timer': '7'},
        'league': {'id': 12, 'name': 'NBA', 'type': 'League', 'season': '2026-2027', 'logo': null},
        'country': {'id': 5, 'name': 'USA', 'code': 'US', 'flag': null},
        'teams': {
          'home': {'id': 1, 'name': 'Home', 'logo': null},
          'away': {'id': 2, 'name': 'Away', 'logo': null},
        },
        'scores': {
          'home': {
            'quarter_1': 30,
            'quarter_2': 25,
            'quarter_3': 10,
            'quarter_4': null,
            'over_time': null,
            'total': 65,
          },
          'away': {'quarter_1': 22, 'quarter_2': 28, 'quarter_3': 8, 'quarter_4': null, 'over_time': null, 'total': 58},
        },
      });
      expect(m.status.isLive, isTrue);
      expect(m.homeScore, 65);
      expect(m.awayScore, 58);
      expect(m.periods.map((p) => p.label), ['Q1', 'Q2', 'Q3']);
      expect(m.league.season, 2026);
      expect(m.league.seasonParam, '2026-2027');
      expect(m.league.country, 'USA');
    });

    test('hockey periods given as strings', () {
      final m = ApiSportsParsers.game(Sport.hockey, {
        'id': 9,
        'date': '2026-12-20T00:00:00+00:00',
        'timestamp': 1797724800,
        'status': {'long': 'Finished', 'short': 'FT'},
        'league': {'id': 57, 'name': 'NHL', 'season': 2026},
        'country': {'name': 'USA'},
        'teams': {
          'home': {'id': 1, 'name': 'H'},
          'away': {'id': 2, 'name': 'A'},
        },
        'scores': {'home': 3, 'away': 2},
        'periods': {'first': '1-0', 'second': '1-1', 'third': '1-1', 'overtime': null, 'penalties': null},
      });
      expect(m.status.isFinished, isTrue);
      expect(m.homeScore, 3);
      expect(m.periods.length, 3);
      expect(m.periods.first.home, 1);
    });

    test('american football nests game data', () {
      final m = ApiSportsParsers.game(Sport.americanFootball, {
        'game': {
          'id': 77,
          'date': {'timezone': 'UTC', 'date': '2026-12-20', 'time': '18:00', 'timestamp': 1797789600},
          'venue': {'name': 'Stadium', 'city': 'City'},
          'status': {'short': 'Q2', 'long': 'Second Quarter', 'timer': '04'},
        },
        'league': {
          'id': 1,
          'name': 'NFL',
          'season': '2026',
          'logo': null,
          'country': {'name': 'USA', 'code': 'US', 'flag': null},
        },
        'teams': {
          'home': {'id': 1, 'name': 'H'},
          'away': {'id': 2, 'name': 'A'},
        },
        'scores': {
          'home': {'quarter_1': 7, 'quarter_2': 3, 'total': 10},
          'away': {'quarter_1': 0, 'quarter_2': 7, 'total': 7},
        },
      });
      expect(m.id, 77);
      expect(m.kickoff, DateTime.fromMillisecondsSinceEpoch(1797789600 * 1000, isUtc: true));
      expect(m.venue, 'Stadium');
      expect(m.homeScore, 10);
      expect(m.league.country, 'USA');
    });
  });

  test('player profile picks main competition for position/number', () {
    final p = ApiSportsParsers.player({
      'player': {
        'id': 276,
        'name': 'Neymar',
        'firstname': 'Neymar',
        'lastname': 'da Silva Santos Júnior',
        'age': 34,
        'birth': {'date': '1992-02-05', 'place': 'Mogi das Cruzes', 'country': 'Brazil'},
        'nationality': 'Brazil',
        'height': '175 cm',
        'weight': '68 kg',
        'injured': false,
        'photo': null,
      },
      'statistics': [
        {
          'team': {'id': 1, 'name': 'Club'},
          'league': {'id': 71, 'name': 'Serie A', 'season': 2026},
          'games': {'appearences': 20, 'minutes': 1500, 'number': 10, 'position': 'Attacker', 'rating': '7.2'},
          'goals': {'total': 8, 'assists': 6},
          'shots': {'total': 40, 'on': 20},
          'passes': {'total': 600, 'key': 30, 'accuracy': 81},
          'cards': {'yellow': 3, 'yellowred': 0, 'red': 0},
        },
        {
          'team': {'id': 1, 'name': 'Club'},
          'league': {'id': 73, 'name': 'Cup', 'season': 2026},
          'games': {'appearences': 2, 'minutes': 150, 'number': 10, 'position': 'Attacker', 'rating': null},
          'goals': {'total': 1, 'assists': null},
          'cards': {'yellow': 0, 'red': 0},
        },
      ],
    });
    expect(p.fullName, 'Neymar da Silva Santos Júnior');
    expect(p.position, 'Attacker');
    expect(p.number, 10);
    expect(p.stats.first.rating, 7.2);
    expect(p.stats.first.passAccuracy, 81);
  });

  test('current coach is the one without an end date at this team', () {
    final c = ApiSportsParsers.currentCoach([
      {
        'id': 1,
        'name': 'Old',
        'career': [
          {
            'team': {'id': 33},
            'start': '2020-01-01',
            'end': '2022-01-01',
          },
        ],
      },
      {
        'id': 2,
        'name': 'Current',
        'career': [
          {
            'team': {'id': 33},
            'start': '2024-01-01',
            'end': null,
          },
        ],
      },
    ], 33);
    expect(c?.name, 'Current');
  });
}
