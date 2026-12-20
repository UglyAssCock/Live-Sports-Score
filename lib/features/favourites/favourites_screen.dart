import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../core/l10n/strings.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/db/app_database.dart';
import '../../data/models/models.dart';
import '../../data/repositories/providers.dart';
import '../settings/app_settings.dart';
import 'favourites_controller.dart';

class FavouritesScreen extends ConsumerWidget {
  const FavouritesScreen({super.key, this.manage = false});

  /// Opened from Settings → Manage favourites (has a back button).
  final bool manage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final favs = ref.watch(favouritesProvider);
    final tabs = [
      (FavType.match, l('favMatches'), Icons.sports_soccer_rounded),
      (FavType.team, l('favTeams'), Icons.shield_outlined),
      (FavType.league, l('favCompetitions'), Icons.emoji_events_outlined),
      (FavType.player, l('favPlayers'), Icons.person_outline_rounded),
    ];
    final scaffold = DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(manage ? l('manageFavourites') : l('favourites')),
          bottom: TabBar(
            isScrollable: true,
            tabs: [
              for (final t in tabs)
                Tab(
                  height: 44,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(t.$3, size: 18),
                      const SizedBox(width: 6),
                      Text(t.$2),
                      if ((favs.value ?? const []).where((f) => f.type == t.$1.name).isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Text('${favs.value!.where((f) => f.type == t.$1.name).length}', style: context.tt.labelSmall),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
        body: AsyncBody(
          value: favs,
          data: (list) => TabBarView(
            children: [
              for (final t in tabs) _FavList(items: list.where((f) => f.type == t.$1.name).toList(), type: t.$1),
            ],
          ),
        ),
      ),
    );
    if (manage) return scaffold;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go('/');
      },
      child: scaffold,
    );
  }
}

class _FavList extends ConsumerWidget {
  const _FavList({required this.items, required this.type});
  final List<Favourite> items;
  final FavType type;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    if (items.isEmpty) {
      return EmptyState(icon: Icons.star_outline_rounded, title: l('empty_favs'), body: l('empty_favs_body'));
    }
    final sorted = [...items];
    if (type == FavType.match) {
      int ko(Favourite f) => (_extra(f)['kickoff'] as int?) ?? 0;
      sorted.sort((a, b) => ko(a).compareTo(ko(b)));
    }
    final animate = !ref.watch(settingsProvider.select((s) => s.reduceMotion));
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: sorted.length,
      separatorBuilder: (_, _) => const SizedBox(height: 0),
      itemBuilder: (context, i) {
        final f = sorted[i];
        return Dismissible(
          key: ValueKey('${f.type}-${f.sport}-${f.entityId}'),
          direction: DismissDirection.endToStart,
          background: Container(
            alignment: AlignmentDirectional.centerEnd,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            color: context.sc.loss.withValues(alpha: 0.15),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l('remove'),
                  style: TextStyle(color: context.sc.loss, fontWeight: FontWeight.w700),
                ),
                const SizedBox(width: 8),
                Icon(Icons.delete_outline_rounded, color: context.sc.loss),
              ],
            ),
          ),
          onDismissed: (_) {
            ref.read(favouritesControllerProvider).remove(f);
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(content: Text(l('removedFromFav'))));
          },
          child: _FavTile(fav: f).entrance(i, enabled: animate),
        );
      },
    );
  }
}

Map<String, dynamic> _extra(Favourite f) {
  try {
    final e = f.extra;
    return e == null || !e.startsWith('{') ? const {} : (jsonDecode(e) as Map).cast<String, dynamic>();
  } catch (_) {
    return const {};
  }
}

class _FavTile extends ConsumerWidget {
  const _FavTile({required this.fav});
  final Favourite fav;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = fav;
    final sport = Sport.fromPath(f.sport);
    final type = FavType.values.byName(f.type);
    final fmt = Fmt(context, ref.watch(settingsProvider));
    final remove = IconButton(
      tooltip: context.l('remove'),
      icon: const Icon(Icons.star_rounded, color: Color(0xFFFFC53D)),
      onPressed: () => ref.read(favouritesControllerProvider).remove(f),
    );
    switch (type) {
      case FavType.match:
        final e = _extra(f);
        final ko = e['kickoff'] is int ? DateTime.fromMillisecondsSinceEpoch(e['kickoff'] as int, isUtc: true) : null;
        return ListTile(
          onTap: () => context.push('/match/${f.sport}/${f.entityId}'),
          leading: SizedBox(
            width: 52,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (ko != null) Text(fmt.dayMonth(ko), style: context.tt.labelSmall),
                if (ko != null) Text(fmt.time(ko), style: context.tt.labelMedium),
              ],
            ),
          ),
          title: Row(
            children: [
              TeamLogo(e['homeLogo'] as String?, size: 18),
              const SizedBox(width: 6),
              Flexible(child: Text((e['homeName'] as String?) ?? f.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
            ],
          ),
          subtitle: Row(
            children: [
              TeamLogo(e['awayLogo'] as String?, size: 18),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  (e['awayName'] as String?) ?? (f.subtitle ?? ''),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.tt.bodyMedium,
                ),
              ),
            ],
          ),
          trailing: remove,
        );
      case FavType.team:
        return ListTile(
          onTap: sport == Sport.football
              ? () => context.push(
                  '/team/${f.entityId}',
                  extra: TeamRef(id: f.entityId, name: f.name, logo: f.imageUrl),
                )
              : null,
          leading: TeamLogo(f.imageUrl, size: 34),
          title: Text(f.name),
          subtitle: Text(
            [f.subtitle, if (sport != Sport.football) context.l.sport(sport)].whereType<String>().join(' · '),
          ),
          trailing: remove,
        );
      case FavType.league:
        return ListTile(
          onTap: () => context.push(
            '/competition/${f.sport}/${f.entityId}',
            extra: LeagueRef(id: f.entityId, name: f.name, logo: f.imageUrl, country: f.subtitle),
          ),
          leading: NetImage(f.imageUrl, size: 34, fallback: Icons.emoji_events_outlined),
          title: Text(f.name),
          subtitle: Text([f.subtitle, context.l.sport(sport)].whereType<String>().join(' · ')),
          trailing: remove,
        );
      case FavType.player:
        return ListTile(
          onTap: () => context.push('/player/${f.entityId}'),
          leading: NetImage(f.imageUrl, size: 38, circle: true, fallback: Icons.person_rounded),
          title: Text(f.name),
          subtitle: f.subtitle == null ? null : Text(f.subtitle!),
          trailing: remove,
        );
    }
  }
}
