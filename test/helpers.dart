import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:scorvia/app/app.dart';
import 'package:scorvia/core/network/api_exception.dart';
import 'package:scorvia/data/db/app_database.dart';
import 'package:scorvia/data/models/models.dart';
import 'package:scorvia/data/repositories/providers.dart';
import 'package:scorvia/data/repositories/sports_repository.dart';
import 'package:scorvia/features/settings/app_settings.dart';
import 'package:scorvia/services/ads_manager.dart';
import 'package:scorvia/services/app_info.dart';
import 'package:scorvia/services/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Test double: deterministic data, no network. Test-only.
class FakeRepository implements SportsRepository {
  FakeRepository({this.fail});

  final AppException? fail;
  final requestedDays = <DateTime>[];
  final _now = DateTime.now().toUtc();

  static const pl = LeagueRef(
    id: 39,
    name: 'Premier League',
    country: 'England',
    season: 2026,
    seasonParam: '2026',
    round: 'Regular Season - 17',
  );
  static const liga = LeagueRef(id: 140, name: 'La Liga', country: 'Spain', season: 2026, seasonParam: '2026');

  List<MatchSummary> get matches => [
    MatchSummary(
      id: 1,
      sport: Sport.football,
      kickoff: _now.subtract(const Duration(minutes: 60)),
      status: MatchStatus.fromCode('2H', elapsed: 63),
      home: const TeamRef(id: 33, name: 'North City'),
      away: const TeamRef(id: 40, name: 'South United'),
      league: pl,
      homeScore: 2,
      awayScore: 1,
      homeRed: 1,
    ),
    MatchSummary(
      id: 2,
      sport: Sport.football,
      kickoff: _now.add(const Duration(hours: 3)),
      status: MatchStatus.fromCode('NS'),
      home: const TeamRef(id: 50, name: 'East Rovers'),
      away: const TeamRef(id: 51, name: 'West Athletic'),
      league: liga,
    ),
    MatchSummary(
      id: 3,
      sport: Sport.football,
      kickoff: _now.subtract(const Duration(hours: 4)),
      status: MatchStatus.fromCode('FT', elapsed: 90),
      home: const TeamRef(id: 60, name: 'Harbour FC', winner: false),
      away: const TeamRef(id: 61, name: 'Valley Town', winner: true),
      league: liga,
      homeScore: 0,
      awayScore: 3,
    ),
  ];

  Fetched<T> _f<T>(T v) => Fetched(v, fetchedAt: DateTime.now());

  Future<Fetched<T>> _ok<T>(T v) async {
    if (fail != null) throw fail!;
    return _f(v);
  }

  @override
  Future<Fetched<List<MatchSummary>>> matchesOn(Sport sport, DateTime localDay, {bool force = false}) {
    requestedDays.add(localDay);
    return _ok(sport == Sport.football ? matches : const []);
  }

  @override
  Future<Fetched<List<MatchSummary>>> liveMatches(Sport sport, {bool force = false}) =>
      _ok(matches.where((m) => m.status.isLive).toList());

  @override
  Future<Fetched<MatchDetail>> matchDetail(Sport sport, int id, {bool force = false}) => _ok(
    MatchDetail(
      summary: matches.firstWhere((m) => m.id == id),
      events: const [
        MatchEvent(minute: 12, kind: EventKind.goal, teamId: 33, playerName: 'A. Striker', assistName: 'B. Winger'),
        MatchEvent(minute: 40, kind: EventKind.yellow, teamId: 40, playerName: 'C. Back'),
        MatchEvent(minute: 55, kind: EventKind.red, teamId: 33, playerName: 'D. Mid'),
      ],
      statistics: const [
        StatLine(type: 'Ball Possession', home: '55%', away: '45%'),
        StatLine(type: 'Total Shots', home: 12, away: 7),
      ],
    ),
  );

  @override
  Future<Fetched<List<MatchSummary>>> headToHead(Sport sport, int homeId, int awayId) => _ok(const []);

  @override
  Future<Prediction?> prediction(int fixtureId) async => null;

  @override
  Future<Fetched<List<LeagueInfo>>> leagues(Sport sport) => _ok(const [
    LeagueInfo(
      league: pl,
      seasons: [Season(year: 2026, param: '2026', current: true)],
    ),
    LeagueInfo(
      league: liga,
      seasons: [Season(year: 2026, param: '2026', current: true)],
    ),
  ]);

  @override
  Future<Fetched<LeagueInfo?>> league(Sport sport, int id) => _ok(
    LeagueInfo(
      league: id == 39 ? pl : liga,
      seasons: const [Season(year: 2026, param: '2026', current: true)],
    ),
  );

  @override
  Future<Fetched<List<StandingGroup>>> standings(Sport sport, int leagueId, String season, {bool force = false}) =>
      _ok(const [
        StandingGroup(
          name: 'Premier League',
          rows: [
            StandingRow(
              rank: 1,
              team: TeamRef(id: 33, name: 'North City'),
              points: 40,
              played: 17,
              win: 12,
              draw: 4,
              lose: 1,
              description: 'Promotion - Champions League',
            ),
            StandingRow(
              rank: 2,
              team: TeamRef(id: 40, name: 'South United'),
              points: 36,
              played: 17,
              win: 11,
              draw: 3,
              lose: 3,
            ),
          ],
        ),
      ]);

  @override
  Future<Fetched<List<MatchSummary>>> leagueMatches(Sport sport, int leagueId, String season, {bool force = false}) =>
      _ok(matches.where((m) => m.league.id == leagueId).toList());

  @override
  Future<Fetched<List<TopPlayer>>> topScorers(int leagueId, int season) => _ok(const []);

  @override
  Future<Fetched<List<TopPlayer>>> topAssists(int leagueId, int season) => _ok(const []);

  @override
  Future<Fetched<TeamInfo?>> team(Sport sport, int id) => _ok(
    TeamInfo(
      team: TeamRef(id: id, name: 'North City'),
      country: 'England',
      founded: 1880,
    ),
  );

  @override
  Future<Fetched<List<MatchSummary>>> teamMatches(Sport sport, int teamId, {required bool upcoming}) => _ok(const []);

  @override
  Future<Fetched<List<SquadPlayer>>> squad(int teamId) => _ok(const []);

  @override
  Future<Coach?> coach(int teamId) async => null;

  @override
  Future<Fetched<List<LeagueInfo>>> teamLeagues(int teamId) => _ok(const []);

  @override
  Future<Fetched<TeamSeasonStats?>> teamStats(int teamId, int leagueId, int season) => _ok(null);

  @override
  Future<List<int>> playerSeasons(int playerId) async => const [2026];

  @override
  Future<Fetched<PlayerProfile?>> player(int playerId, int season) => _ok(null);

  @override
  Future<Fetched<List<CareerEntry>>> playerCareer(int playerId) => _ok(const []);

  @override
  Future<SearchResults> search(String query) async => SearchResults(
    teams: query.toLowerCase().contains('nor')
        ? const [
            TeamInfo(
              team: TeamRef(id: 33, name: 'North City'),
              country: 'England',
            ),
          ]
        : const [],
  );

  @override
  Future<void> clearCache() async {}
}

class FakeAds extends AdsManager {
  int transitions = 0;
  @override
  Future<void> init({required bool firstLaunch}) async {}
  @override
  void onNaturalTransition({bool fromLiveMatch = false}) => transitions++;
  @override
  void onForeground({required bool viewingLiveMatch}) {}
  @override
  Future<bool> privacyOptionsRequired() async => false;
}

class FakeNotifications extends NotificationService {
  FakeNotifications(super.prefs);
  final topics = <String>{};
  @override
  Future<void> init() async {}
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<bool> permissionGranted() async => true;
  @override
  Future<void> subscribe(String topic) async => topics.add(topic);
  @override
  Future<void> unsubscribe(String topic) async => topics.remove(topic);
  @override
  Future<void> cancelReminder(int matchId) async {}
}

class TestApp {
  TestApp(this.repo, this.db, this.prefs, this.notifications, this.ads);
  final FakeRepository repo;
  final AppDatabase db;
  final SharedPreferences prefs;
  final FakeNotifications notifications;
  final FakeAds ads;
}

Future<TestApp> pumpApp(
  WidgetTester tester, {
  bool onboardingDone = true,
  bool exitConfirm = true,
  FakeRepository? repo,
  Size? size,
  bool dark = false,
}) async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  SharedPreferences.setMockInitialValues({
    'settings.onboardingDone': onboardingDone,
    'settings.exitConfirm': exitConfirm,
    'settings.reduceMotion': true,
    'settings.themeMode': dark ? ThemeMode.dark.index : ThemeMode.light.index,
    'settings.locale': 'en',
  });
  final prefs = await SharedPreferences.getInstance();
  final db = AppDatabase(NativeDatabase.memory());
  final r = repo ?? FakeRepository();
  final notif = FakeNotifications(prefs);
  final ads = FakeAds();
  size ??= const Size(430, 2400);
  {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = size.width > 700 ? 2 : 1;
    addTearDown(tester.view.reset);
  }
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        packageInfoProvider.overrideWithValue(
          PackageInfo(appName: 'Scorvia', packageName: 'com.scorvia.app', version: '1.0.0', buildNumber: '1'),
        ),
        databaseProvider.overrideWithValue(db),
        repositoryProvider.overrideWithValue(r),
        notificationServiceProvider.overrideWithValue(notif),
        adsManagerProvider.overrideWithValue(ads),
        timezoneProvider.overrideWithValue('UTC'),
      ],
      child: const ScorviaApp(),
    ),
  );
  await settle(tester);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await db.close();
  });
  return TestApp(r, db, prefs, notif, ads);
}

/// Pumps frames for a while without waiting for repeating animations to end.
Future<void> settle(WidgetTester tester, [int frames = 12]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
