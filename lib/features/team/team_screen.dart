import 'package:collection/collection.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../core/l10n/strings.dart';
import '../../core/widgets/banner_ad_slot.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/match_row.dart';
import '../../core/widgets/standings_table.dart';
import '../../data/models/models.dart';
import '../../data/repositories/providers.dart';
import '../../services/app_info.dart';
import '../favourites/favourites_controller.dart';
import '../match/match_tabs.dart' show TabScroll, formFromMatches;

class TeamScreen extends ConsumerWidget {
  const TeamScreen({super.key, required this.id, this.initial});
  final int id;
  final TeamRef? initial;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final async = ref.watch(teamProvider(id));
    final info = async.value?.data;
    final team = info?.team ?? initial;
    final league = ref.watch(teamLeagueProvider(id)).value;
    final fav = ref.watch(isFavouriteProvider((type: FavType.team, sport: Sport.football, id: id)));

    if (team == null) {
      return Scaffold(
        appBar: AppBar(),
        body: async.hasError
            ? ErrorState(error: async.error!, onRetry: () => ref.invalidate(teamProvider(id)))
            : const GenericSkeleton(),
      );
    }

    final season = league?.currentSeason;
    final tabs = <(String, Widget)>[
      (l('overview'), _Overview(id: id, info: info, league: league)),
      (l('fixtures'), _TeamMatches(id: id, upcoming: true)),
      (l('results'), _TeamMatches(id: id, upcoming: false)),
      (l('squad'), _Squad(id: id)),
      if (league != null && season != null)
        (l('teamStats'), _Stats(team: id, league: league.league.id, season: season.year)),
      if (league != null && season != null)
        (l('standings'), _Standings(league: league.league.id, season: season.param, team: id)),
    ];

    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        bottomNavigationBar: const BannerAdSlot(),
        body: NestedScrollView(
          headerSliverBuilder: (context, inner) => [
            SliverOverlapAbsorber(
              handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
              sliver: SliverAppBar(
                pinned: true,
                expandedHeight: 220,
                forceElevated: inner,
                title: Text(team.name),
                actions: [
                  FavouriteStar(
                    active: fav,
                    onToggle: () => ref.read(favouritesControllerProvider).toggleTeam(team, subtitle: info?.country),
                  ),
                  IconButton(
                    tooltip: l('share'),
                    icon: const Icon(Icons.ios_share_rounded),
                    onPressed: () => shareText(
                      [
                        l('shareTeam', {'t': team.name}),
                        if (info?.country != null) info!.country!,
                        if (league != null) league.league.name,
                      ].join(' · '),
                      ref.read(packageInfoProvider),
                    ),
                  ),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  collapseMode: CollapseMode.parallax,
                  background: _TeamHeader(team: team, info: info, league: league),
                ),
                bottom: TabBar(isScrollable: true, tabs: [for (final t in tabs) Tab(text: t.$1, height: 44)]),
              ),
            ),
          ],
          body: TabBarView(children: [for (final t in tabs) t.$2]),
        ),
      ),
    );
  }
}

class _TeamHeader extends StatelessWidget {
  const _TeamHeader({required this.team, required this.info, required this.league});
  final TeamRef team;
  final TeamInfo? info;
  final LeagueInfo? league;

  @override
  Widget build(BuildContext context) {
    final sc = context.sc;
    final top = MediaQuery.paddingOf(context).top + kToolbarHeight;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            sc.accent.withValues(alpha: context.isDark ? 0.10 : 0.08),
            sc.background,
          ],
        ),
      ),
      padding: EdgeInsets.fromLTRB(16, top - 4, 16, 52),
      child: Row(
        children: [
          TeamLogo(
            team.logo,
            size: 76,
          ).animate().scaleXY(begin: 0.7, duration: 450.ms, curve: Curves.easeOutBack).fadeIn(),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(team.name, style: context.tt.headlineSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                if (info?.country != null) Text(info!.country!, style: context.tt.bodySmall),
                if (league != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Pressable(
                      onTap: () => context.push('/competition/football/${league!.league.id}', extra: league!.league),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          NetImage(league!.league.logo, size: 16),
                          const SizedBox(width: 6),
                          Text(league!.league.name, style: context.tt.labelMedium),
                        ],
                      ),
                    ),
                  ),
              ],
            ).animate().fadeIn(duration: 300.ms).slideX(begin: 0.05),
          ),
        ],
      ),
    );
  }
}

class _Overview extends ConsumerWidget {
  const _Overview({required this.id, required this.info, required this.league});
  final int id;
  final TeamInfo? info;
  final LeagueInfo? league;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final coach = ref.watch(coachProvider(id)).value;
    final next = ref.watch(teamMatchesProvider((team: id, upcoming: true))).value?.data;
    final last = ref.watch(teamMatchesProvider((team: id, upcoming: false))).value?.data;
    final season = league?.currentSeason;
    StandingRow? position;
    if (league != null && season != null) {
      final st = ref
          .watch(standingsProvider((sport: Sport.football, league: league!.league.id, season: season.param)))
          .value
          ?.data;
      position = st?.expand((g) => g.rows).firstWhereOrNull((r) => r.team.id == id);
    }
    final i = info;
    final facts = <(IconData, String, String)>[
      if (i?.country != null) (Icons.flag_outlined, l('country'), i!.country!),
      if (i?.founded != null) (Icons.history_edu_rounded, l('founded'), '${i!.founded}'),
      if (i?.venueName != null)
        (Icons.stadium_outlined, l('stadium'), [i!.venueName, i.venueCity].whereType<String>().join(', ')),
      if (i?.venueCapacity != null) (Icons.groups_rounded, l('capacity'), '${i!.venueCapacity}'),
      if (coach != null) (Icons.person_rounded, l('coach'), coach.name),
      if (league != null) (Icons.emoji_events_outlined, l('competition'), league!.league.name),
      if (position != null)
        (Icons.leaderboard_rounded, l('leaguePosition'), '#${position.rank} · ${position.points} ${l('col_pts')}'),
    ];
    return TabScroll(
      onRefresh: () async {
        ref.invalidate(teamMatchesProvider((team: id, upcoming: true)));
        ref.invalidate(teamMatchesProvider((team: id, upcoming: false)));
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (next != null && next.isNotEmpty) ...[
            SectionHeader(l('nextMatch')),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: MatchRow(match: next.first, showDate: true, showLeague: true),
              ),
            ).entrance(0),
          ],
          if (last != null && last.isNotEmpty) ...[
            SectionHeader(l('recentForm'), trailing: FormStrip(formFromMatches(id, last), size: 20)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (final (k, m) in last.take(5).indexed) ...[
                      if (k > 0) Divider(height: 1, color: context.sc.outline.withValues(alpha: 0.6)),
                      MatchRow(match: m, showDate: true),
                    ],
                  ],
                ),
              ),
            ).entrance(1),
          ],
          if (facts.isNotEmpty) ...[
            SectionHeader(l('matchInfo')),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Card(
                child: Column(
                  children: [
                    if (i?.venueImage != null)
                      ClipRRect(
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                        child: AspectRatio(
                          aspectRatio: 16 / 7,
                          child: NetImage(i!.venueImage, size: double.infinity, fit: BoxFit.cover),
                        ),
                      ),
                    for (final f in facts)
                      ListTile(
                        dense: true,
                        leading: Icon(f.$1, size: 20),
                        title: Text(f.$2, style: context.tt.labelSmall),
                        subtitle: Text(f.$3, style: context.tt.bodyMedium),
                      ),
                  ],
                ),
              ),
            ).entrance(2),
          ],
        ],
      ),
    );
  }
}

class _TeamMatches extends ConsumerWidget {
  const _TeamMatches({required this.id, required this.upcoming});
  final int id;
  final bool upcoming;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (team: id, upcoming: upcoming);
    final async = ref.watch(teamMatchesProvider(key));
    return TabScroll(
      onRefresh: () async => ref.invalidate(teamMatchesProvider(key)),
      child: AsyncBody(
        value: async,
        onRetry: () => ref.invalidate(teamMatchesProvider(key)),
        data: (f) {
          if (f.data.isEmpty) {
            return SizedBox(
              height: 300,
              child: EmptyState(icon: Icons.event_busy_rounded, title: context.l('noData')),
            );
          }
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final (i, m) in f.data.indexed) ...[
                    if (i > 0) Divider(height: 1, color: context.sc.outline.withValues(alpha: 0.6)),
                    MatchRow(match: m, showDate: true, showLeague: true).entrance(i),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Squad extends ConsumerWidget {
  const _Squad({required this.id});
  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(squadProvider(id));
    final l = context.l;
    const order = ['Goalkeeper', 'Defender', 'Midfielder', 'Attacker'];
    const labels = {
      'Goalkeeper': 'goalkeepers',
      'Defender': 'defenders',
      'Midfielder': 'midfielders',
      'Attacker': 'attackers',
    };
    return TabScroll(
      child: AsyncBody(
        value: async,
        onRetry: () => ref.invalidate(squadProvider(id)),
        data: (f) {
          if (f.data.isEmpty) {
            return SizedBox(
              height: 300,
              child: EmptyState(icon: Icons.groups_2_outlined, title: l('noData')),
            );
          }
          final groups = groupBy(f.data, (SquadPlayer p) => p.position ?? '');
          final keys = groups.keys.toList()
            ..sort(
              (a, b) =>
                  (!order.contains(a) ? 9 : order.indexOf(a)).compareTo(!order.contains(b) ? 9 : order.indexOf(b)),
            );
          return Column(
            children: [
              for (final k in keys) ...[
                SectionHeader(labels[k] != null ? l(labels[k]!) : k),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Card(
                    child: Column(
                      children: [
                        for (final (i, p) in groups[k]!.indexed)
                          ListTile(
                            onTap: () => context.push('/player/${p.id}'),
                            leading: NetImage(p.photo, size: 38, circle: true, fallback: Icons.person_rounded),
                            title: Text(p.name),
                            subtitle: p.age == null ? null : Text(l('years', {'n': p.age})),
                            trailing: p.number == null
                                ? null
                                : Text(
                                    '${p.number}',
                                    style: TextStyle(
                                      fontFamily: AppTheme.scoreFont,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                      color: context.sc.muted,
                                    ),
                                  ),
                          ).entrance(i),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Stats extends ConsumerWidget {
  const _Stats({required this.team, required this.league, required this.season});
  final int team;
  final int league;
  final int season;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (team: team, league: league, season: season);
    final async = ref.watch(teamStatsProvider(key));
    final l = context.l;
    return TabScroll(
      child: AsyncBody(
        value: async,
        onRetry: () => ref.invalidate(teamStatsProvider(key)),
        data: (f) {
          final s = f.data;
          if (s == null) {
            return SizedBox(
              height: 300,
              child: EmptyState(icon: Icons.bar_chart_rounded, title: l('noData')),
            );
          }
          final tiles = [
            ('${s.played}', l('played'), null),
            ('${s.wins}', l('wins'), context.sc.win),
            ('${s.draws}', l('draws'), null),
            ('${s.losses}', l('losses'), context.sc.loss),
            ('${s.goalsFor}', l('goalsScored'), context.sc.accent),
            ('${s.goalsAgainst}', l('goalsConceded'), null),
            ('${s.cleanSheets}', l('cleanSheets'), null),
            ('${s.failedToScore}', l('failedToScore'), null),
          ];
          final winRate = s.played == 0 ? 0.0 : s.wins / s.played;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 92,
                          height: 92,
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: winRate),
                            duration: const Duration(milliseconds: 900),
                            curve: Curves.easeOutCubic,
                            builder: (_, v, _) => Stack(
                              alignment: Alignment.center,
                              children: [
                                SizedBox.expand(
                                  child: CircularProgressIndicator(
                                    value: v,
                                    strokeWidth: 8,
                                    backgroundColor: context.sc.surfaceHigh,
                                    strokeCap: StrokeCap.round,
                                  ),
                                ),
                                Text(
                                  '${(v * 100).round()}%',
                                  style: const TextStyle(
                                    fontFamily: AppTheme.scoreFont,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(l('wins'), style: context.tt.titleSmall),
                              const SizedBox(height: 8),
                              FormStrip(s.form, size: 18, max: 10),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: GridView.count(
                  crossAxisCount: 4,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 0.85,
                  children: [
                    for (final (i, t) in tiles.indexed)
                      Card(
                        child: Center(
                          child: StatTile(value: t.$1, label: t.$2, color: t.$3),
                        ),
                      ).entrance(i),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Standings extends ConsumerWidget {
  const _Standings({required this.league, required this.season, required this.team});
  final int league;
  final String season;
  final int team;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (sport: Sport.football, league: league, season: season);
    final async = ref.watch(standingsProvider(key));
    return TabScroll(
      child: AsyncBody(
        value: async,
        onRetry: () => ref.invalidate(standingsProvider(key)),
        data: (f) => StandingsTable(groups: f.data, highlightTeamIds: {team}, shrinkWrap: true),
      ),
    );
  }
}
