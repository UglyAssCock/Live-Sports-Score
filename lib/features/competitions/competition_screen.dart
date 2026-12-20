import 'package:collection/collection.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../core/l10n/strings.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/banner_ad_slot.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/match_row.dart';
import '../../core/widgets/standings_table.dart';
import '../../data/models/models.dart';
import '../../data/repositories/providers.dart';
import '../../services/app_info.dart';
import '../favourites/favourites_controller.dart';
import '../match/match_tabs.dart' show TabScroll;
import '../settings/app_settings.dart';

final _knockoutRe = RegExp(
  r'final|semi|quarter|round of|play-?offs?|knockout|1/8|1/16|1/32|8th|16th|last 16|last 32',
  caseSensitive: false,
);
final _nonKnockoutRe = RegExp(
  r'regular season|group|league stage|league phase|matchday|qualifying',
  caseSensitive: false,
);

bool isKnockoutRound(String? round) => round != null && _knockoutRe.hasMatch(round) && !_nonKnockoutRe.hasMatch(round);

class CompetitionScreen extends ConsumerStatefulWidget {
  const CompetitionScreen({super.key, required this.sport, required this.id, this.initial});
  final Sport sport;
  final int id;
  final LeagueRef? initial;

  @override
  ConsumerState<CompetitionScreen> createState() => _CompetitionScreenState();
}

class _CompetitionScreenState extends ConsumerState<CompetitionScreen> {
  Season? _season;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final async = ref.watch(leagueProvider((sport: widget.sport, id: widget.id)));
    final info = async.value?.data;
    final league = info?.league ?? widget.initial;
    final season = _season ?? info?.currentSeason;

    if (league == null || season == null) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.initial?.name ?? '')),
        body: async.hasError
            ? ErrorState(
                error: async.error!,
                onRetry: () => ref.invalidate(leagueProvider((sport: widget.sport, id: widget.id))),
              )
            : (async.isLoading
                  ? const GenericSkeleton()
                  : EmptyState(icon: Icons.emoji_events_outlined, title: l('noData'))),
      );
    }

    final key = (sport: widget.sport, league: league.id, season: season.param);
    final matchesAsync = ref.watch(leagueMatchesProvider(key));
    final matches = matchesAsync.value?.data ?? const <MatchSummary>[];
    final hasKnockout = matches.any((m) => isKnockoutRound(m.league.round));
    final isFootball = widget.sport == Sport.football;
    final cov = season.coverage;

    final tabs = <(String, Widget)>[
      (l('table'), _TableTab(seasonKey: key, sport: widget.sport, leagueName: league.name)),
      (l('fixtures'), _MatchesTab(seasonKey: key, upcoming: true)),
      (l('results'), _MatchesTab(seasonKey: key, upcoming: false)),
      if (hasKnockout) (l('knockout'), _KnockoutTab(matches: matches)),
      if (isFootball && (cov.topScorers || cov.players))
        (l('topScorers'), _TopPlayersTab(league: league.id, season: season.year, assists: false)),
      if (isFootball && (cov.topAssists || cov.players))
        (l('topAssists'), _TopPlayersTab(league: league.id, season: season.year, assists: true)),
      (l('teamStats'), _CompetitionStatsTab(seasonKey: key)),
      (l('about'), _InfoTab(league: league, season: season, sport: widget.sport)),
    ];

    final fav = ref.watch(isFavouriteProvider((type: FavType.league, sport: widget.sport, id: league.id)));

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
                expandedHeight: 200,
                forceElevated: inner,
                title: Text(league.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                actions: [
                  FavouriteStar(
                    active: fav,
                    onToggle: () => ref
                        .read(favouritesControllerProvider)
                        .toggleLeague(league, sport: widget.sport, season: season.year),
                  ),
                  IconButton(
                    tooltip: l('share'),
                    icon: const Icon(Icons.ios_share_rounded),
                    onPressed: () => _shareStandings(league, season),
                  ),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  collapseMode: CollapseMode.parallax,
                  background: _Header(
                    league: league,
                    season: season,
                    seasons: info?.seasons ?? [season],
                    onSeason: (s) => setState(() => _season = s),
                  ),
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

  Future<void> _shareStandings(LeagueRef league, Season season) async {
    final l = context.l;
    final info = ref.read(packageInfoProvider);
    final key = (sport: widget.sport, league: league.id, season: season.param);
    String text = '${l('shareStandings', {'c': league.name})} ${season.label}';
    try {
      final groups = (await ref.read(standingsProvider(key).future)).data;
      if (groups.isNotEmpty) {
        final rows = groups.first.rows.take(10).map((r) => '${r.rank}. ${r.team.name} — ${r.points}').join('\n');
        text = '$text\n$rows';
      }
    } catch (_) {}
    await shareText(text, info);
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.league, required this.season, required this.seasons, required this.onSeason});
  final LeagueRef league;
  final Season season;
  final List<Season> seasons;
  final ValueChanged<Season> onSeason;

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
      padding: EdgeInsets.fromLTRB(16, top - 6, 16, 52),
      child: Row(
        children: [
          Hero(
            tag: 'league-${league.id}',
            child: NetImage(league.logo, size: 64, fallback: Icons.emoji_events_outlined),
          ).animate().scaleXY(begin: 0.8, duration: 400.ms, curve: Curves.easeOutBack),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(league.name, style: context.tt.titleLarge, maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (league.flag != null) ...[NetImage(league.flag, size: 14), const SizedBox(width: 6)],
                    Flexible(child: Text((league.country ?? '').replaceAll('-', ' '), style: context.tt.bodySmall)),
                  ],
                ),
                const SizedBox(height: 6),
                PopupMenuButton<Season>(
                  initialValue: season,
                  onSelected: onSeason,
                  itemBuilder: (_) => [for (final s in seasons.take(12)) PopupMenuItem(value: s, child: Text(s.label))],
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: sc.surfaceHigh, borderRadius: BorderRadius.circular(8)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('${context.l('season')} ${season.label}', style: context.tt.labelMedium),
                        const Icon(Icons.arrow_drop_down_rounded, size: 18),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TableTab extends ConsumerWidget {
  const _TableTab({required this.seasonKey, required this.sport, required this.leagueName});
  final SeasonKey seasonKey;
  final Sport sport;
  final String leagueName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(standingsProvider(seasonKey));
    final favTeams = <int>{
      for (final f in ref.watch(favouritesProvider).value ?? const [])
        if (f.type == 'team') f.entityId,
    };
    return TabScroll(
      onRefresh: () async => ref.invalidate(standingsProvider(seasonKey)),
      child: AsyncBody(
        value: async,
        onRetry: () => ref.invalidate(standingsProvider(seasonKey)),
        data: (f) => Column(
          children: [
            FreshnessBar(fetched: f),
            StandingsTable(groups: f.data, sport: sport, shrinkWrap: true, highlightTeamIds: favTeams),
          ],
        ),
      ),
    );
  }
}

class _MatchesTab extends ConsumerWidget {
  const _MatchesTab({required this.seasonKey, required this.upcoming});
  final SeasonKey seasonKey;
  final bool upcoming;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(leagueMatchesProvider(seasonKey));
    final notifier = ref.read(leagueMatchesProvider(seasonKey).notifier);
    final l = context.l;
    return TabScroll(
      onRefresh: notifier.refresh,
      child: AsyncBody(
        value: async,
        onRetry: notifier.refresh,
        loading: const SizedBox(height: 500, child: MatchListSkeleton()),
        data: (f) {
          var list = f.data.where((m) => upcoming ? !m.status.isFinished : m.status.isFinished).toList();
          if (!upcoming) list = list.reversed.toList();
          if (upcoming) {
            // live first, then soonest
            list.sort((a, b) {
              if (a.status.isLive != b.status.isLive) return a.status.isLive ? -1 : 1;
              return a.kickoff.compareTo(b.kickoff);
            });
          }
          list = list.take(120).toList();
          if (list.isEmpty) {
            return SizedBox(
              height: 300,
              child: EmptyState(icon: Icons.event_busy_rounded, title: l('noData')),
            );
          }
          final groups = groupBy(list, (MatchSummary m) => m.league.round ?? '');
          return Column(
            children: [
              FreshnessBar(fetched: f, error: notifier.lastError),
              for (final (gi, e) in groups.entries.indexed) ...[
                SectionHeader(e.key.isEmpty ? l('matches') : e.key),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (final (i, m) in e.value.indexed) ...[
                          if (i > 0) Divider(height: 1, color: context.sc.outline.withValues(alpha: 0.6)),
                          MatchRow(match: m, showDate: true),
                        ],
                      ],
                    ),
                  ),
                ).entrance(gi),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// A two-legged (or single) knockout tie.
class _Tie {
  _Tie(this.a, this.b);
  final TeamRef a;
  final TeamRef b;
  final List<MatchSummary> legs = [];

  (int, int) get aggregate {
    var x = 0, y = 0;
    for (final m in legs) {
      if (!m.status.hasScore) continue;
      if (m.home.id == a.id) {
        x += m.homeScore ?? 0;
        y += m.awayScore ?? 0;
      } else {
        x += m.awayScore ?? 0;
        y += m.homeScore ?? 0;
      }
    }
    return (x, y);
  }

  int? get winnerId {
    if (legs.isEmpty || !legs.every((m) => m.status.isFinished)) return null;
    final last = legs.last;
    if (last.home.winner == true && legs.length == 1) return last.home.id;
    if (last.away.winner == true && legs.length == 1) return last.away.id;
    final (x, y) = aggregate;
    if (x != y) return x > y ? a.id : b.id;
    if (last.home.winner == true) return last.home.id;
    if (last.away.winner == true) return last.away.id;
    return null;
  }
}

class _KnockoutTab extends StatelessWidget {
  const _KnockoutTab({required this.matches});
  final List<MatchSummary> matches;

  @override
  Widget build(BuildContext context) {
    final ko = matches.where((m) => isKnockoutRound(m.league.round)).toList()
      ..sort((a, b) => a.kickoff.compareTo(b.kickoff));
    // round name without leg suffix -> ties
    final rounds = <String, Map<String, _Tie>>{};
    for (final m in ko) {
      final name = m.league.round!.replaceAll(RegExp(r'\s*-\s*(1st|2nd)\s*Leg', caseSensitive: false), '').trim();
      final ids = [m.home.id, m.away.id]..sort();
      final tieKey = ids.join('-');
      final ties = rounds[name] ??= {};
      (ties[tieKey] ??= _Tie(m.home, m.away)).legs.add(m);
    }
    final names = rounds.keys.toList();
    return TabScroll(
      child: SizedBox(
        height: 560,
        child: PageView.builder(
          controller: PageController(viewportFraction: 0.86),
          itemCount: names.length,
          itemBuilder: (context, i) {
            final ties = rounds[names[i]]!.values.toList();
            return Padding(
              padding: const EdgeInsets.fromLTRB(6, 12, 6, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(names[i], style: context.tt.titleSmall, textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.separated(
                      itemCount: ties.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, j) => _TieCard(tie: ties[j]).entrance(j),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _TieCard extends StatelessWidget {
  const _TieCard({required this.tie});
  final _Tie tie;

  @override
  Widget build(BuildContext context) {
    final (x, y) = tie.aggregate;
    final winner = tie.winnerId;
    final started = tie.legs.any((m) => m.status.hasScore);
    Widget line(TeamRef t, int score) {
      final won = winner == t.id;
      return Row(
        children: [
          TeamLogo(t.logo, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              t.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.tt.bodyMedium!.copyWith(
                fontWeight: won ? FontWeight.w700 : FontWeight.w500,
                color: winner != null && !won ? context.sc.muted : null,
              ),
            ),
          ),
          if (started)
            Text(
              '$score',
              style: TextStyle(
                fontFamily: AppTheme.scoreFont,
                fontSize: 18,
                fontWeight: won ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          if (won) ...[const SizedBox(width: 4), Icon(Icons.emoji_events_rounded, size: 16, color: context.sc.accent)],
        ],
      );
    }

    return Pressable(
      onTap: () => context.push(matchRoute(tie.legs.last), extra: tie.legs.last),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              line(tie.a, x),
              const SizedBox(height: 8),
              line(tie.b, y),
              if (tie.legs.length > 1) ...[
                const SizedBox(height: 8),
                Text(
                  tie.legs
                      .where((m) => m.status.hasScore)
                      .map(
                        (m) =>
                            '${m.homeScore}-${m.awayScore}${m.penalties?.home != null ? ' (${m.penalties!.home}-${m.penalties!.away} p)' : ''}',
                      )
                      .join('  ·  '),
                  style: context.tt.labelSmall,
                ),
              ] else if (tie.legs.first.penalties?.home != null) ...[
                const SizedBox(height: 6),
                Text(
                  '${context.l('penalties')} ${tie.legs.first.penalties!.home}-${tie.legs.first.penalties!.away}',
                  style: context.tt.labelSmall,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TopPlayersTab extends ConsumerWidget {
  const _TopPlayersTab({required this.league, required this.season, required this.assists});
  final int league;
  final int season;
  final bool assists;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (league: league, season: season);
    final async = ref.watch(assists ? topAssistsProvider(key) : topScorersProvider(key));
    final l = context.l;
    return TabScroll(
      child: AsyncBody(
        value: async,
        onRetry: () => ref.invalidate(assists ? topAssistsProvider(key) : topScorersProvider(key)),
        data: (f) {
          if (f.data.isEmpty) {
            return SizedBox(
              height: 300,
              child: EmptyState(icon: Icons.person_search_rounded, title: l('noData')),
            );
          }
          final max = f.data.map((p) => (assists ? p.assists : p.goals) ?? 0).fold<int>(1, (a, b) => a > b ? a : b);
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final (i, p) in f.data.indexed)
                    InkWell(
                      onTap: () => context.push('/player/${p.id}'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 24,
                              child: Text(
                                '${i + 1}',
                                style: TextStyle(
                                  fontFamily: AppTheme.scoreFont,
                                  fontSize: 16,
                                  color: context.sc.muted,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            NetImage(p.photo, size: 38, circle: true, fallback: Icons.person_rounded),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    p.name,
                                    style: context.tt.titleSmall,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Row(
                                    children: [
                                      if (p.team != null) ...[
                                        TeamLogo(p.team!.logo, size: 14),
                                        const SizedBox(width: 4),
                                      ],
                                      Flexible(
                                        child: Text(
                                          [
                                            p.team?.name,
                                            if (p.appearances != null) '${p.appearances} ${l('appearances')}',
                                          ].whereType<String>().join(' · '),
                                          style: context.tt.bodySmall,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  TweenAnimationBuilder<double>(
                                    tween: Tween(begin: 0, end: ((assists ? p.assists : p.goals) ?? 0) / max),
                                    duration: Duration(milliseconds: 500 + i * 30),
                                    curve: Curves.easeOutCubic,
                                    builder: (_, v, _) => ClipRRect(
                                      borderRadius: BorderRadius.circular(2),
                                      child: LinearProgressIndicator(
                                        value: v,
                                        minHeight: 3,
                                        backgroundColor: context.sc.surfaceHigh,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              '${(assists ? p.assists : p.goals) ?? 0}',
                              style: TextStyle(
                                fontFamily: AppTheme.scoreFont,
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                color: context.sc.accent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ).entrance(i),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Leaders derived from the standings: best attack, best defence, most wins…
class _CompetitionStatsTab extends ConsumerWidget {
  const _CompetitionStatsTab({required this.seasonKey});
  final SeasonKey seasonKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(standingsProvider(seasonKey));
    final l = context.l;
    return TabScroll(
      child: AsyncBody(
        value: async,
        onRetry: () => ref.invalidate(standingsProvider(seasonKey)),
        data: (f) {
          final rows = f.data.expand((g) => g.rows).toList();
          if (rows.isEmpty) {
            return SizedBox(
              height: 300,
              child: EmptyState(icon: Icons.bar_chart_rounded, title: l('noData')),
            );
          }
          List<StandingRow> top(int Function(StandingRow) by, {bool asc = false}) {
            final s = [...rows]..sort((a, b) => asc ? by(a).compareTo(by(b)) : by(b).compareTo(by(a)));
            return s.take(5).toList();
          }

          final sections = [
            (l('goalsScored'), top((r) => r.goalsFor), (StandingRow r) => r.goalsFor),
            (l('goalsConceded'), top((r) => r.goalsAgainst, asc: true), (StandingRow r) => r.goalsAgainst),
            (l('wins'), top((r) => r.win), (StandingRow r) => r.win),
            (l('draws'), top((r) => r.draw), (StandingRow r) => r.draw),
            (l('losses'), top((r) => r.lose), (StandingRow r) => r.lose),
          ];
          return Column(
            children: [
              for (final (i, s) in sections.indexed) ...[
                SectionHeader(s.$1),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Card(
                    child: Column(
                      children: [
                        for (final r in s.$2)
                          ListTile(
                            dense: true,
                            onTap: seasonKey.sport == Sport.football
                                ? () => context.push('/team/${r.team.id}', extra: r.team)
                                : null,
                            leading: TeamLogo(r.team.logo, size: 24),
                            title: Text(r.team.name),
                            trailing: Text(
                              '${s.$3(r)}',
                              style: const TextStyle(
                                fontFamily: AppTheme.scoreFont,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ).entrance(i),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _InfoTab extends ConsumerWidget {
  const _InfoTab({required this.league, required this.season, required this.sport});
  final LeagueRef league;
  final Season season;
  final Sport sport;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final fmt = Fmt(context, ref.watch(settingsProvider));
    final cup = (league.type ?? '').toLowerCase() == 'cup';
    final c = season.coverage;
    final coverage = <(String, bool)>[
      (l('standings'), c.standings),
      (l('timeline'), c.events),
      (l('lineups'), c.lineups),
      (l('statistics'), c.statistics),
      (l('players'), c.players),
      (l('topScorers'), c.topScorers),
      (l('prediction'), c.predictions),
    ];
    return TabScroll(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(l('format')),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Card(
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(cup ? Icons.account_tree_outlined : Icons.format_list_numbered_rounded),
                    title: Text(league.type ?? l('competition')),
                    subtitle: Text(cup ? l('formatCup') : l('formatLeague')),
                  ),
                  if (season.start != null && season.end != null)
                    ListTile(
                      leading: const Icon(Icons.date_range_rounded),
                      title: Text('${l('season')} ${season.label}'),
                      subtitle: Text('${fmt.shortDate(season.start!)} – ${fmt.shortDate(season.end!)}'),
                    ),
                  if (league.country != null)
                    ListTile(
                      leading: NetImage(league.flag, size: 22, fallback: Icons.flag_outlined),
                      title: Text(league.country!.replaceAll('-', ' ')),
                      subtitle: Text(l('country')),
                    ),
                ],
              ),
            ),
          ),
          if (sport == Sport.football) ...[
            SectionHeader(l('coverage')),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (name, ok) in coverage)
                        Chip(
                          avatar: Icon(
                            ok ? Icons.check_circle_rounded : Icons.remove_circle_outline_rounded,
                            size: 16,
                            color: ok ? context.sc.win : context.sc.subtle,
                          ),
                          label: Text(name),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
