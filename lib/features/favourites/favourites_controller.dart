import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/app_database.dart';
import '../../data/models/models.dart';
import '../../data/repositories/providers.dart';
import '../../services/notification_service.dart';
import '../settings/app_settings.dart';

/// Adds/removes favourites and keeps push topics and reminders in sync.
class FavouritesController {
  FavouritesController(this.ref);
  final Ref ref;

  AppDatabase get _db => ref.read(databaseProvider);
  NotificationService get _notif => ref.read(notificationServiceProvider);

  bool _isFav(FavType t, Sport s, int id) => ref.read(isFavouriteProvider((type: t, sport: s, id: id)));

  /// Returns true when the item is now a favourite.
  Future<bool> toggleTeam(TeamRef team, {Sport sport = Sport.football, String? subtitle}) async {
    if (_isFav(FavType.team, sport, team.id)) {
      await _db.removeFavourite(FavType.team.name, sport.proxyPath, team.id);
      await _notif.unsubscribe(Topics.team(team.id));
      return false;
    }
    await _db.addFavourite(
      FavouritesCompanion.insert(
        type: FavType.team.name,
        sport: Value(sport.proxyPath),
        entityId: team.id,
        name: team.name,
        imageUrl: Value(team.logo),
        subtitle: Value(subtitle),
      ),
    );
    if (sport == Sport.football) await _notif.subscribe(Topics.team(team.id));
    return true;
  }

  Future<bool> toggleLeague(LeagueRef league, {Sport sport = Sport.football, int? season}) async {
    if (_isFav(FavType.league, sport, league.id)) {
      await _db.removeFavourite(FavType.league.name, sport.proxyPath, league.id);
      await _notif.unsubscribe(Topics.league(league.id));
      return false;
    }
    await _db.addFavourite(
      FavouritesCompanion.insert(
        type: FavType.league.name,
        sport: Value(sport.proxyPath),
        entityId: league.id,
        name: league.name,
        imageUrl: Value(league.logo),
        subtitle: Value(league.country),
        extra: Value(season?.toString()),
      ),
    );
    if (sport == Sport.football) await _notif.subscribe(Topics.league(league.id));
    return true;
  }

  Future<bool> togglePlayer({required int id, required String name, String? photo, String? team}) async {
    if (_isFav(FavType.player, Sport.football, id)) {
      await _db.removeFavourite(FavType.player.name, Sport.football.proxyPath, id);
      return false;
    }
    await _db.addFavourite(
      FavouritesCompanion.insert(
        type: FavType.player.name,
        entityId: id,
        name: name,
        imageUrl: Value(photo),
        subtitle: Value(team),
      ),
    );
    return true;
  }

  Future<bool> toggleMatch(MatchSummary m) async {
    if (_isFav(FavType.match, m.sport, m.id)) {
      await removeMatch(m.sport, m.id);
      return false;
    }
    await _db.addFavourite(
      FavouritesCompanion.insert(
        type: FavType.match.name,
        sport: Value(m.sport.proxyPath),
        entityId: m.id,
        name: m.title ?? '${m.home.name} – ${m.away.name}',
        imageUrl: Value(m.league.logo),
        subtitle: Value(m.league.name),
        extra: Value(encodeMatchExtra(m)),
      ),
    );
    if (m.sport == Sport.football && !m.status.isFinished) await _notif.subscribe(Topics.match(m.id));
    final s = ref.read(settingsProvider);
    if (m.status.isScheduled && s.notif(NotifType.reminder)) {
      await _notif.scheduleReminder(
        matchId: m.id,
        kickoffUtc: m.kickoff,
        minutesBefore: s.reminderMinutes,
        title: m.title ?? '${m.home.name} – ${m.away.name}',
        body: '${m.league.name} · ${s.reminderMinutes} min',
        route: '/match/${m.sport.proxyPath}/${m.id}',
      );
    }
    return true;
  }

  Future<void> removeMatch(Sport sport, int id) async {
    await _db.removeFavourite(FavType.match.name, sport.proxyPath, id);
    await _notif.unsubscribe(Topics.match(id));
    await _notif.cancelReminder(id);
  }

  Future<void> remove(Favourite f) async {
    final sport = Sport.fromPath(f.sport);
    switch (FavType.values.byName(f.type)) {
      case FavType.match:
        await removeMatch(sport, f.entityId);
      case FavType.team:
        await _db.removeFavourite(f.type, f.sport, f.entityId);
        await _notif.unsubscribe(Topics.team(f.entityId));
      case FavType.league:
        await _db.removeFavourite(f.type, f.sport, f.entityId);
        await _notif.unsubscribe(Topics.league(f.entityId));
      case FavType.player:
        await _db.removeFavourite(f.type, f.sport, f.entityId);
    }
  }
}

final favouritesControllerProvider = Provider<FavouritesController>(FavouritesController.new);
