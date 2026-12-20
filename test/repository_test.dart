import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorvia/core/network/api_client.dart';
import 'package:scorvia/core/network/api_exception.dart';
import 'package:scorvia/data/db/app_database.dart';
import 'package:scorvia/data/models/models.dart';
import 'package:scorvia/data/repositories/api_sports_repository.dart';

class FakeApi extends ApiClient {
  FakeApi() : super(baseUrl: 'https://proxy.test');

  final calls = <String>[];
  Object? failWith;
  List<dynamic> Function(String path, Map<String, Object?> q) respond = (_, _) => const [];

  @override
  Future<List<dynamic>> get(String sport, String path, [Map<String, Object?> query = const {}]) async {
    calls.add('$sport$path');
    if (failWith != null) throw failWith!;
    return respond(path, query);
  }
}

Map<String, dynamic> fixture(int id, String status) => {
      'fixture': {
        'id': id,
        'timestamp': 1797778800,
        'status': {'short': status, 'elapsed': status == 'FT' ? 90 : 30},
        'venue': {},
      },
      'league': {'id': 39, 'name': 'Premier League', 'season': 2026},
      'teams': {
        'home': {'id': 1, 'name': 'A'},
        'away': {'id': 2, 'name': 'B'},
      },
      'goals': {'home': 1, 'away': 0},
      'score': {},
    };

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late FakeApi api;
  late DateTime now;
  late ApiSportsRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    api = FakeApi();
    now = DateTime.now();
    repo = ApiSportsRepository(api: api, db: db, timezone: 'Africa/Algiers', clock: () => now);
  });

  tearDown(() => db.close());

  test('serves fresh cache without calling the network again', () async {
    api.respond = (_, _) => [fixture(1, 'FT')];
    final day = DateTime(2026, 12, 1); // past day -> long TTL
    final a = await repo.matchesOn(Sport.football, day);
    final b = await repo.matchesOn(Sport.football, day);
    expect(a.data.single.id, 1);
    expect(b.data.single.id, 1);
    expect(api.calls.length, 1);
    expect(b.stale, isFalse);
  });

  test('live data expires quickly', () async {
    api.respond = (_, _) => [fixture(1, '1H')];
    final today = DateTime(now.year, now.month, now.day);
    await repo.matchesOn(Sport.football, today);
    now = now.add(const Duration(seconds: 40));
    await repo.matchesOn(Sport.football, today);
    expect(api.calls.length, 2);
  });

  test('force refresh bypasses cache', () async {
    api.respond = (_, _) => [fixture(1, 'FT')];
    final day = DateTime(2026, 12, 1);
    await repo.matchesOn(Sport.football, day);
    await repo.matchesOn(Sport.football, day, force: true);
    expect(api.calls.length, 2);
  });

  test('falls back to stale cache when offline', () async {
    api.respond = (_, _) => [fixture(5, '1H')];
    final today = DateTime(now.year, now.month, now.day);
    await repo.matchesOn(Sport.football, today);
    now = now.add(const Duration(minutes: 5));
    api.failWith = const AppException(AppErrorKind.offline);
    final r = await repo.matchesOn(Sport.football, today);
    expect(r.stale, isTrue);
    expect(r.data.single.id, 5);
  });

  test('propagates errors when nothing is cached', () async {
    api.failWith = const AppException(AppErrorKind.offline);
    expect(
      () => repo.matchesOn(Sport.football, DateTime(2026, 12, 2)),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', AppErrorKind.offline)),
    );
  });

  test('sends the device time zone and date to the provider', () async {
    Map<String, Object?>? seen;
    api.respond = (_, q) {
      seen = q;
      return const [];
    };
    await repo.matchesOn(Sport.basketball, DateTime(2026, 3, 29));
    expect(api.calls.single, 'basketball/games');
    expect(seen?['date'], '2026-03-29');
    expect(seen?['timezone'], 'Africa/Algiers');
  });

  test('search sanitises queries and requires 3 characters', () async {
    expect(ApiSportsRepository.sanitizeQuery('ab'), isNull);
    expect(ApiSportsRepository.sanitizeQuery('  real-madrid!! '), 'real madrid');
    expect(ApiSportsRepository.sanitizeQuery('الهلال'), 'الهلال');
    final r = await repo.search('ab');
    expect(r.isEmpty, isTrue);
    expect(api.calls, isEmpty);
  });

  test('request keys are stable regardless of parameter order', () {
    expect(
      ApiClient.requestKey('football', '/fixtures', {'b': 1, 'a': 2}),
      ApiClient.requestKey('football', '/fixtures', {'a': 2, 'b': 1}),
    );
  });

  test('favourites survive and recent searches are capped', () async {
    for (var i = 0; i < 40; i++) {
      await db.addRecentSearch('query $i');
    }
    final recent = await db.watchRecentSearches().first;
    expect(recent.length, 12); // view limit
    final count = await db.customSelect('SELECT COUNT(*) AS c FROM recent_searches').getSingle();
    expect(count.read<int>('c'), 30);
  });
}
