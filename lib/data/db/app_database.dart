import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// Raw provider JSON keyed by request. Used for offline mode and to avoid
/// calling the API for data that has not expired.
class CacheEntries extends Table {
  TextColumn get key => text()();
  TextColumn get payload => text()();
  DateTimeColumn get fetchedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {key};
}

/// Favourite teams, players, competitions and matches.
class Favourites extends Table {
  /// team | player | league | match
  TextColumn get type => text()();
  TextColumn get sport => text().withDefault(const Constant('football'))();
  IntColumn get entityId => integer()();
  TextColumn get name => text()();
  TextColumn get imageUrl => text().nullable()();
  TextColumn get subtitle => text().nullable()();

  /// Extra data (e.g. kick-off timestamp for matches, season for leagues).
  TextColumn get extra => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {type, sport, entityId};
}

@DataClassName('RecentSearch')
class RecentSearches extends Table {
  TextColumn get query => text()();
  DateTimeColumn get searchedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {query};
}

@DriftDatabase(tables: [CacheEntries, Favourites, RecentSearches])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? driftDatabase(name: 'scorvia'));

  @override
  int get schemaVersion => 1;

  // ---- cache ---------------------------------------------------------------

  Future<CacheEntry?> readCache(String key) =>
      (select(cacheEntries)..where((t) => t.key.equals(key))).getSingleOrNull();

  Future<void> writeCache(String key, String payload) =>
      into(cacheEntries)
          .insertOnConflictUpdate(CacheEntriesCompanion.insert(key: key, payload: payload, fetchedAt: DateTime.now()));

  /// Drops entries older than [maxAge]; called on start-up.
  Future<int> pruneCache(Duration maxAge) =>
      (delete(cacheEntries)..where((t) => t.fetchedAt.isSmallerThanValue(DateTime.now().subtract(maxAge)))).go();

  Future<int> clearCache() => delete(cacheEntries).go();

  Future<int> cacheSizeBytes() async {
    final row = await customSelect('SELECT COALESCE(SUM(LENGTH(payload)),0) AS s FROM cache_entries').getSingle();
    return row.read<int>('s');
  }

  // ---- favourites ----------------------------------------------------------

  Stream<List<Favourite>> watchFavourites() =>
      (select(favourites)..orderBy([(t) => OrderingTerm.desc(t.createdAt)])).watch();

  Future<List<Favourite>> allFavourites() => select(favourites).get();

  Future<void> addFavourite(FavouritesCompanion f) => into(favourites).insertOnConflictUpdate(f);

  Future<void> removeFavourite(String type, String sport, int id) =>
      (delete(favourites)..where((t) => t.type.equals(type) & t.sport.equals(sport) & t.entityId.equals(id))).go();

  // ---- recent searches -----------------------------------------------------

  Stream<List<RecentSearch>> watchRecentSearches() =>
      (select(recentSearches)
            ..orderBy([(t) => OrderingTerm.desc(t.searchedAt)])
            ..limit(12))
          .watch();

  Future<void> addRecentSearch(String q) async {
    await into(recentSearches)
        .insertOnConflictUpdate(RecentSearchesCompanion.insert(query: q, searchedAt: DateTime.now()));
    // keep the table small
    await customStatement(
      'DELETE FROM recent_searches WHERE query NOT IN (SELECT query FROM recent_searches ORDER BY searched_at DESC LIMIT 30)',
    );
  }

  Future<void> removeRecentSearch(String q) => (delete(recentSearches)..where((t) => t.query.equals(q))).go();

  Future<int> clearRecentSearches() => delete(recentSearches).go();
}
