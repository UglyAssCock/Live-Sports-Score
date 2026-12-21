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
          const SliverToBoxAdapter(child: _WeekCalendar()),
          SliverPersistentHeader(pinned: true, delegate: _FilterHeader(async.value?.data ?? const [])),
          ..._live(context, ref, async),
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
        child: SectionTitle(
          '${l('live')} · ${live.length}',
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
        SliverToBoxAdapter(child: SectionTitle(l('favMatchesTop'))),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverList.builder(
            itemCount: pinned.length,
            itemBuilder: (context, i) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: MatchCard(key: ValueKey('pin${pinned[i].id}'), match: pinned[i]),
            ).entrance(i, enabled: animate),
          ),
        ),
      ],
      if (filtered.isNotEmpty) SliverToBoxAdapter(child: SectionTitle(l('matchesN', {'n': filtered.length}))),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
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
    final top = MediaQuery.paddingOf(context).top;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, top + 10, 16, 4),
      child: Row(
        children: [
          Image.asset(
            'assets/images/logo_mark.png',
            width: 30,
            height: 30,
            color: sc.accent,
          ).animate().rotate(begin: -0.2, duration: 700.ms, curve: Curves.easeOutBack).fadeIn(),
          const SizedBox(width: 8),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                'SCORVIA',
                style: TextStyle(
                  fontFamily: AppTheme.scoreFont,
                  fontWeight: FontWeight.w700,
                  fontSize: 26,
                  letterSpacing: 3,
                  color: context.tt.titleLarge!.color,
                  shadows: [Shadow(color: sc.accent.withValues(alpha: 0.35), blurRadius: 14)],
                ),
              ),
            ),
          ),
          IconTile(icon: Icons.search_rounded, tooltip: l('search'), onPressed: () => context.go('/search')),
          const SizedBox(width: 8),
          IconTile(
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

/// Sport tabs: icon above label, the active one lit by a glowing bar.
class _SportSelector extends ConsumerWidget {
  const _SportSelector();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedSportProvider);
    final l = context.l;
    final sc = context.sc;
    return SizedBox(
      height: 70,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        itemCount: Sport.values.length,
        itemBuilder: (context, i) {
          final s = Sport.values[i];
          final active = s == selected;
          final color = active ? sc.accent : (s.available ? sc.muted : sc.subtle);
          return Semantics(
            selected: active,
            button: true,
            label: l.sport(s),
            child: Pressable(
              onTap: () {
                if (!s.available) {
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(SnackBar(content: Text(l('unavailableSport', {'s': l.sport(s)}))));
                  return;
                }
                if (ref.read(settingsProvider).haptics) HapticFeedback.selectionClick();
                ref.read(selectedSportProvider.notifier).set(s);
                ref.read(matchFilterProvider.notifier).set(MatchFilter.all);
              },
              child: Container(
                constraints: const BoxConstraints(minWidth: 72),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(s.icon, size: 24, color: color),
                    const SizedBox(height: 4),
                    Text(
                      s.available ? l.sport(s) : l('comingSoon'),
                      style: context.tt.labelMedium!.copyWith(
                        color: active ? context.tt.bodyMedium!.color : color,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 5),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                      width: active ? 28 : 0,
                      height: 3,
                      decoration: BoxDecoration(
                        color: sc.accent,
                        borderRadius: BorderRadius.circular(2),
                        boxShadow: [BoxShadow(color: sc.accent.withValues(alpha: 0.8), blurRadius: 8)],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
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
  final _controller = PageController(viewportFraction: 0.9);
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
          height: 200,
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
                    padding: EdgeInsetsDirectional.only(start: i == 0 && n > 1 ? 16 : 5, end: 5, top: 4, bottom: 12),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: FeaturedMatchCard(match: widget.matches[i]),
                    ),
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

/// Scrollable strip of day tiles, styled like scoreboard cells.
class _WeekCalendar extends ConsumerStatefulWidget {
  const _WeekCalendar();

  @override
  ConsumerState<_WeekCalendar> createState() => _WeekCalendarState();
}

class _WeekCalendarState extends ConsumerState<_WeekCalendar> {
  static const _extent = 58.0;
  static const _range = 30;
  late DateTime _anchor;
  final _controller = ScrollController();

  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void initState() {
    super.initState();
    _anchor = _today;
    final sel = ref.read(selectedDayProvider);
    if (sel.difference(_anchor).inDays.abs() > _range) _anchor = sel;
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollTo(sel, animate: false));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _scrollTo(DateTime d, {bool animate = true}) {
    if (!_controller.hasClients) return;
    final index = d.difference(_anchor).inDays + _range;
    final viewport = _controller.position.viewportDimension;
    final target = (index * _extent + _extent / 2 - viewport / 2).clamp(0.0, _controller.position.maxScrollExtent);
    if (animate) {
      _controller.animateTo(target, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
    } else {
      _controller.jumpTo(target);
    }
  }

  void _select(DateTime d) {
    if (d.difference(_anchor).inDays.abs() > _range) setState(() => _anchor = d);
    if (ref.read(settingsProvider).haptics) HapticFeedback.selectionClick();
    ref.read(selectedDayProvider.notifier).set(d);
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollTo(d));
  }

  Future<void> _pick() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: ref.read(selectedDayProvider),
      firstDate: DateTime(2010),
      lastDate: DateTime(_today.year + 2),
      helpText: context.l('pickDate'),
    );
    if (picked == null) return;
    _select(DateTime(picked.year, picked.month, picked.day));
  }

  @override
  Widget build(BuildContext context) {
    final selected = ref.watch(selectedDayProvider);
    final fmt = Fmt(context, ref.watch(settingsProvider));
    final sc = context.sc;
    final l = context.l;
    final today = _today;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Expanded(
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (r) => const LinearGradient(
                colors: [Color(0x00FFFFFF), Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0x00FFFFFF)],
                stops: [0, 0.05, 0.9, 1],
              ).createShader(r),
              child: SizedBox(
                height: 66,
                child: ListView.builder(
                  controller: _controller,
                  scrollDirection: Axis.horizontal,
                  itemExtent: _extent,
                  itemCount: _range * 2 + 1,
                  padding: const EdgeInsetsDirectional.only(start: 10),
                  itemBuilder: (context, i) {
                    final d = _anchor.add(Duration(days: i - _range));
                    final isSel = d == selected;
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
                        onTap: () => _select(d),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 240),
                          margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
                          decoration: BoxDecoration(
                            color: isSel ? sc.accent : sc.glass,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isSel
                                  ? sc.accent
                                  : (diff == 0 ? sc.accent.withValues(alpha: 0.5) : sc.glassBorder),
                            ),
                            boxShadow: isSel
                                ? [
                                    BoxShadow(
                                      color: sc.accent.withValues(alpha: 0.45),
                                      blurRadius: 14,
                                      spreadRadius: -2,
                                    ),
                                  ]
                                : null,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                fmt.weekdayShort(d).toUpperCase(),
                                maxLines: 1,
                                style: context.tt.labelSmall!.copyWith(
                                  fontSize: 10,
                                  letterSpacing: 0.8,
                                  color: isSel ? sc.onAccent : sc.muted,
                                ),
                              ),
                              Text(
                                '${d.day}',
                                style: TextStyle(
                                  fontFamily: AppTheme.scoreFont,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 22,
                                  height: 1.1,
                                  color: isSel ? sc.onAccent : context.tt.bodyMedium!.color,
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
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 4, end: 12),
            child: IconTile(icon: Icons.calendar_month_rounded, tooltip: l('pickDate'), size: 44, onPressed: _pick),
          ),
        ],
      ),
    );
  }
}

class _FilterHeader extends SliverPersistentHeaderDelegate {
  _FilterHeader(this.matches);
  final List<MatchSummary> matches;

  @override
  double get minExtent => 56;
  @override
  double get maxExtent => 56;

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
        color: elevated ? sc.background.withValues(alpha: 0.96) : Colors.transparent,
        border: Border(bottom: BorderSide(color: elevated ? sc.outline : Colors.transparent)),
      ),
      child: ChipRail(
        children: [
          for (final f in MatchFilter.values)
            SegChip(
              selected: current == f,
              onTap: () => ref.read(matchFilterProvider.notifier).set(f),
              leading: f == MatchFilter.live
                  ? (liveCount > 0 ? const LiveDot(size: 6) : null)
                  : (f == MatchFilter.favourites ? const Icon(Icons.star_rounded, color: Color(0xFFFFB547)) : null),
              label: f == MatchFilter.live && liveCount > 0 ? '${labels[f]} $liveCount' : labels[f]!,
            ),
        ],
      ),
    );
  }
}
