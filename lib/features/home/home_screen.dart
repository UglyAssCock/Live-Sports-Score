import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../core/l10n/strings.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/banner_ad_slot.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/glass.dart';
import '../../core/widgets/match_row.dart';
import '../../data/models/models.dart';
import '../../data/repositories/providers.dart';
import '../../data/repositories/sports_repository.dart';
import '../settings/app_settings.dart';
import 'home_state.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<bool> _confirmExit(BuildContext context) async {
    final l = context.l;
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l('exitConfirm')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l('exit'))),
        ],
      ),
    );
    return res ?? false;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final confirm = ref.watch(settingsProvider.select((s) => s.exitConfirm));
    return PopScope(
      canPop: !confirm,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmExit(context)) {
          await SystemNavigator.pop();
        }
      },
      child: const Scaffold(
        body: _HomeBody(),
        bottomNavigationBar: SafeArea(top: false, child: BannerAdSlot()),
      ),
    );
  }
}

class _HomeBody extends ConsumerWidget {
  const _HomeBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sport = ref.watch(selectedSportProvider);
    final day = ref.watch(selectedDayProvider);
    final key = (sport: sport, day: day);
    final async = ref.watch(dayMatchesProvider(key));
    final notifier = ref.read(dayMatchesProvider(key).notifier);

    return RefreshIndicator(
      edgeOffset: 120,
      onRefresh: () => notifier.refresh(),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          const SliverToBoxAdapter(child: _Header()),
          const SliverToBoxAdapter(child: _SportSelector()),
          ..._live(context, ref, async),
          const SliverToBoxAdapter(child: _WeekCalendar()),
          SliverPersistentHeader(pinned: true, delegate: _FilterHeader(async.value?.data ?? const [])),
          ..._content(context, ref, async, notifier),
          const SliverToBoxAdapter(child: SizedBox(height: 110)),
        ],
      ),
    );
  }

  /// Carousel of live matches (popular competitions first).
  List<Widget> _live(BuildContext context, WidgetRef ref, AsyncValue<Fetched<List<MatchSummary>>> async) {
    final list = async.value?.data ?? const <MatchSummary>[];
    final sport = ref.watch(selectedSportProvider);
    final popular = popularLeagueIds[sport] ?? const <int>[];
    int rank(MatchSummary m) {
      final i = popular.indexOf(m.league.id);
      return i < 0 ? 999 : i;
    }

    final live = list.where((m) => m.status.isLive && m.away.name.isNotEmpty).toList()
      ..sort((a, b) => rank(a).compareTo(rank(b)));
    if (live.isEmpty) return const [];
    final l = context.l;
    return [
      SliverToBoxAdapter(
        child: GlassSectionTitle(
          l('liveMatchesN', {'n': live.length}),
          action: l('seeAll'),
          onAction: () => ref.read(matchFilterProvider.notifier).set(MatchFilter.live),
        ),
      ),
      SliverToBoxAdapter(child: _LiveCarousel(matches: live.take(10).toList())),
    ];
  }

  List<Widget> _content(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<Fetched<List<MatchSummary>>> async,
    DayMatchesNotifier notifier,
  ) {
    if (!async.hasValue) {
      if (async.hasError) {
        return [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 90),
              child: ErrorState(error: async.error!, onRetry: notifier.refresh),
            ),
          ),
        ];
      }
      return const [SliverFillRemaining(child: MatchListSkeleton())];
    }
    final fetched = async.value!;
    final all = fetched.data;
    final sport = ref.watch(selectedSportProvider);
    final filter = ref.watch(matchFilterProvider);
    final settings = ref.watch(settingsProvider);
    final favs = ref.watch(favouritesProvider).value ?? const [];
    final favMatchIds = {
      for (final f in favs)
        if (f.type == 'match') f.entityId,
    };
    final favTeamIds = {
      for (final f in favs)
        if (f.type == 'team' && f.sport == sport.proxyPath) f.entityId,
    };
    final favLeagueIds = {
      for (final f in favs)
        if (f.type == 'league' && f.sport == sport.proxyPath) f.entityId,
    };

    final filtered = applyFilter(all, filter, favMatchIds, favTeamIds, favLeagueIds);
    final pinned = settings.favouritesFirst && filter != MatchFilter.favourites
        ? filtered
              .where(
                (m) => favMatchIds.contains(m.id) || favTeamIds.contains(m.home.id) || favTeamIds.contains(m.away.id),
              )
              .toList()
        : const <MatchSummary>[];
    final groups = groupByLeague(sport, filtered, favouriteLeagues: favLeagueIds);
    final animate = !settings.reduceMotion;
    final l = context.l;

    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: FreshnessBar(fetched: fetched, error: notifier.lastError),
        ),
      ),
      if (filtered.isEmpty)
        SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyState(
            icon: filter == MatchFilter.live ? Icons.sensors_off_rounded : Icons.event_busy_rounded,
            title: all.isEmpty
                ? l('empty_matches')
                : (filter == MatchFilter.live ? l('empty_live') : l('empty_filter')),
            body: all.isEmpty ? l('empty_matches_body') : null,
          ),
        ),
      if (pinned.isNotEmpty) ...[
        SliverToBoxAdapter(child: GlassSectionTitle(l('favMatchesTop'))),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverList.builder(
            itemCount: pinned.length,
            itemBuilder: (context, i) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: MatchCard(key: ValueKey('pin${pinned[i].id}'), match: pinned[i]),
            ).entrance(i, enabled: animate),
          ),
        ),
      ],
      if (filtered.isNotEmpty) SliverToBoxAdapter(child: GlassSectionTitle(l('matchesN', {'n': filtered.length}))),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        sliver: SliverList.builder(
          itemCount: groups.length,
          itemBuilder: (context, i) {
            final (league, matches) = groups[i];
            return Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: CompetitionMatchesCard(
                key: ValueKey('lg${league.id}${league.name}'),
                league: league,
                matches: matches,
                initiallyExpanded: i < 6 || matches.any((m) => m.status.isLive) || favLeagueIds.contains(league.id),
                onHeaderTap: league.id == 0 || !sport.available
                    ? null
                    : () => context.push('/competition/${sport.proxyPath}/${league.id}', extra: league),
              ),
            ).entrance(i, enabled: animate);
          },
        ),
      ),
    ];
  }
}

// ---------------------------------------------------------------------------

class _Header extends ConsumerWidget {
  const _Header();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final sc = context.sc;
    final h = DateTime.now().hour;
    final greeting = h < 12 ? l('goodMorning') : (h < 18 ? l('goodAfternoon') : l('goodEvening'));
    final top = MediaQuery.paddingOf(context).top;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, top + 14, 20, 6),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: sc.gradient, begin: Alignment.topLeft, end: Alignment.bottomRight),
              boxShadow: [
                BoxShadow(color: sc.accent.withValues(alpha: 0.35), blurRadius: 14, offset: const Offset(0, 6)),
              ],
            ),
            child: Image.asset('assets/images/logo_mark.png', color: Colors.white),
          ).animate().rotate(begin: -0.2, duration: 700.ms, curve: Curves.easeOutBack).fadeIn(),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l('hey'), style: context.tt.titleMedium!.copyWith(fontWeight: FontWeight.w600)),
                Text(greeting, style: context.tt.bodySmall),
              ],
            ),
          ),
          RoundIconButton(icon: Icons.search_rounded, tooltip: l('search'), onPressed: () => context.go('/search')),
          const SizedBox(width: 10),
          RoundIconButton(
            icon: Icons.notifications_none_rounded,
            tooltip: l('notifications'),
            badge: (ref.watch(favouritesProvider).value ?? const []).isNotEmpty,
            onPressed: () => context.push('/notifications'),
          ),
        ],
      ),
    );
  }
}

class _SportSelector extends ConsumerWidget {
  const _SportSelector();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedSportProvider);
    final l = context.l;
    return PillBar(
      children: [
        for (final s in Sport.values)
          Opacity(
            opacity: s.available ? 1 : 0.5,
            child: PillChip(
              label: s.available ? l.sport(s) : '${l.sport(s)} · ${l('comingSoon')}',
              leading: Icon(s.icon),
              selected: s == selected,
              onTap: () {
                if (!s.available) {
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(SnackBar(content: Text(l('unavailableSport', {'s': l.sport(s)}))));
                  return;
                }
                ref.read(selectedSportProvider.notifier).set(s);
                ref.read(matchFilterProvider.notifier).set(MatchFilter.all);
              },
            ),
          ),
      ],
    );
  }
}

class _LiveCarousel extends StatefulWidget {
  const _LiveCarousel({required this.matches});
  final List<MatchSummary> matches;

  @override
  State<_LiveCarousel> createState() => _LiveCarouselState();
}

class _LiveCarouselState extends State<_LiveCarousel> {
  final _controller = PageController(viewportFraction: 0.88);
  double _page = 0;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() => _page = _controller.page ?? 0));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.matches.length;
    return Column(
      children: [
        SizedBox(
          height: 222,
          child: PageView.builder(
            controller: _controller,
            itemCount: n,
            padEnds: n == 1,
            clipBehavior: Clip.none,
            itemBuilder: (context, i) {
              final d = (i - _page).clamp(-1.0, 1.0);
              return Transform.scale(
                scale: 1 - d.abs() * 0.06,
                child: Opacity(
                  opacity: 1 - d.abs() * 0.35,
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(start: i == 0 && n > 1 ? 20 : 6, end: 6),
                    child: FeaturedMatchCard(match: widget.matches[i]),
                  ),
                ),
              );
            },
          ),
        ),
        if (n > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < n; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: (_page.round() == i) ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(3),
                    color: _page.round() == i ? context.sc.accent : context.sc.subtle.withValues(alpha: 0.4),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// Week calendar card: month with arrows and seven day pills.
class _WeekCalendar extends ConsumerWidget {
  const _WeekCalendar();

  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  Future<void> _pick(BuildContext context, WidgetRef ref) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: ref.read(selectedDayProvider),
      firstDate: DateTime(2010),
      lastDate: DateTime(_today.year + 2),
      helpText: context.l('pickDate'),
    );
    if (picked == null) return;
    ref.read(selectedDayProvider.notifier).set(DateTime(picked.year, picked.month, picked.day));
    if (ref.read(settingsProvider).haptics) HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedDayProvider);
    final settings = ref.watch(settingsProvider);
    final fmt = Fmt(context, settings);
    final l = context.l;
    final sc = context.sc;
    final today = _today;
    final offset = (selected.weekday - fmt.firstWeekday + 7) % 7;
    final weekStart = DateTime(selected.year, selected.month, selected.day - offset);
    void go(DateTime d) {
      if (settings.haptics) HapticFeedback.selectionClick();
      ref.read(selectedDayProvider.notifier).set(d);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 2),
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 14),
        child: Column(
          children: [
            Row(
              children: [
                RoundIconButton(
                  icon: Icons.chevron_left_rounded,
                  size: 34,
                  tooltip: l('prevWeek'),
                  onPressed: () => go(DateTime(selected.year, selected.month, selected.day - 7)),
                ),
                Expanded(
                  child: Pressable(
                    onTap: () => _pick(context, ref),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            fmt.monthYear(selected),
                            style: context.tt.titleMedium,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(Icons.calendar_month_rounded, size: 17, color: sc.muted),
                      ],
                    ),
                  ),
                ),
                RoundIconButton(
                  icon: Icons.chevron_right_rounded,
                  size: 34,
                  tooltip: l('nextWeek'),
                  onPressed: () => go(DateTime(selected.year, selected.month, selected.day + 7)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Builder(
                      builder: (context) {
                        final d = DateTime(weekStart.year, weekStart.month, weekStart.day + i);
                        final isSel = d == selected;
                        final isToday = d == today;
                        final diff = d.difference(today).inDays;
                        final label = switch (diff) {
                          0 => l('today'),
                          -1 => l('yesterday'),
                          1 => l('tomorrow'),
                          _ => fmt.weekdayShort(d),
                        };
                        return Semantics(
                          selected: isSel,
                          button: true,
                          label: '$label ${d.day}',
                          child: Pressable(
                            onTap: () => go(d),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 280),
                              curve: Curves.easeOutCubic,
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(100),
                                gradient: isSel
                                    ? LinearGradient(
                                        colors: sc.gradient,
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                      )
                                    : null,
                                color: isSel ? null : (context.isDark ? sc.glass : Colors.white.withValues(alpha: 0.9)),
                                border: Border.all(color: isSel ? Colors.transparent : sc.glassBorder),
                                boxShadow: isSel
                                    ? [
                                        BoxShadow(
                                          color: sc.accent.withValues(alpha: 0.35),
                                          blurRadius: 12,
                                          offset: const Offset(0, 5),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Column(
                                children: [
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 2),
                                      child: Text(
                                        fmt.weekdayShort(d),
                                        maxLines: 1,
                                        style: context.tt.labelSmall!.copyWith(color: isSel ? Colors.white : sc.muted),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Container(
                                    width: 26,
                                    height: 26,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: isSel
                                          ? Colors.white.withValues(alpha: 0.28)
                                          : (isToday ? sc.accent.withValues(alpha: 0.12) : Colors.transparent),
                                    ),
                                    child: Text(
                                      '${d.day}',
                                      style: context.tt.labelLarge!.copyWith(
                                        color: isSel ? Colors.white : null,
                                        fontWeight: isSel || isToday ? FontWeight.w600 : FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterHeader extends SliverPersistentHeaderDelegate {
  _FilterHeader(this.matches);
  final List<MatchSummary> matches;

  @override
  double get minExtent => 64;
  @override
  double get maxExtent => 64;

  @override
  bool shouldRebuild(_FilterHeader old) => old.matches != matches;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) =>
      _FilterBar(matches: matches, elevated: overlapsContent || shrinkOffset > 0);
}

class _FilterBar extends ConsumerWidget {
  const _FilterBar({required this.matches, required this.elevated});
  final List<MatchSummary> matches;
  final bool elevated;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(matchFilterProvider);
    final l = context.l;
    final sc = context.sc;
    final liveCount = matches.where((m) => m.status.isLive).length;
    final labels = {
      MatchFilter.all: l('all'),
      MatchFilter.live: l('live'),
      MatchFilter.upcoming: l('upcoming'),
      MatchFilter.finished: l('finished'),
      MatchFilter.favourites: l('favourites'),
    };
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: elevated ? sc.background.withValues(alpha: 0.94) : Colors.transparent,
        boxShadow: elevated ? [BoxShadow(color: sc.shadow, blurRadius: 12, offset: const Offset(0, 4))] : null,
      ),
      child: PillBar(
        children: [
          for (final f in MatchFilter.values)
            PillChip(
              selected: current == f,
              onTap: () => ref.read(matchFilterProvider.notifier).set(f),
              leading: f == MatchFilter.live
                  ? (liveCount > 0 ? const LiveDot(size: 6) : null)
                  : (f == MatchFilter.favourites ? const Icon(Icons.star_rounded, color: Color(0xFFFFC53D)) : null),
              label: f == MatchFilter.live && liveCount > 0 ? '${labels[f]} $liveCount' : labels[f]!,
            ),
        ],
      ),
    );
  }
}
