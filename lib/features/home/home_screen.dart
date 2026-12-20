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
import '../../core/widgets/match_row.dart';
import '../../data/models/models.dart';
import '../../data/repositories/providers.dart';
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
      child: const Scaffold(body: _HomeBody(), bottomNavigationBar: BannerAdSlot()),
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
      edgeOffset: 200,
      onRefresh: () => notifier.refresh(),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          const _TopBar(),
          const SliverToBoxAdapter(child: _SportSelector()),
          const SliverToBoxAdapter(child: _DateStrip()),
          SliverPersistentHeader(pinned: true, delegate: _FilterHeader(async.value?.data ?? const [])),
          ..._content(context, ref, async, notifier),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }

  List<Widget> _content(BuildContext context, WidgetRef ref, AsyncValue<dynamic> async, DayMatchesNotifier notifier) {
    if (!async.hasValue) {
      if (async.hasError) {
        return [
          SliverFillRemaining(
            hasScrollBody: false,
            child: ErrorState(error: async.error!, onRetry: notifier.refresh),
          ),
        ];
      }
      return const [SliverFillRemaining(child: MatchListSkeleton())];
    }
    final fetched = async.value!;
    final all = (fetched.data as List<MatchSummary>);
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
        child: FreshnessBar(fetched: fetched, error: notifier.lastError),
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
      if (pinned.isNotEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: context.sc.accent.withValues(alpha: 0.5)),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                    child: Row(
                      children: [
                        const Icon(Icons.star_rounded, size: 16, color: Color(0xFFFFC53D)),
                        const SizedBox(width: 6),
                        Text(l('favMatchesTop'), style: context.tt.titleSmall),
                      ],
                    ),
                  ),
                  for (final m in pinned) ...[
                    Divider(height: 1, color: context.sc.outline.withValues(alpha: 0.6)),
                    MatchRow(key: ValueKey('pin${m.id}'), match: m, showLeague: true),
                  ],
                ],
              ),
            ),
          ).entrance(0, enabled: animate),
        ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        sliver: SliverList.builder(
          itemCount: groups.length,
          itemBuilder: (context, i) {
            final (league, matches) = groups[i];
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: CompetitionMatchesCard(
                key: ValueKey('lg${league.id}${league.name}'),
                league: league,
                matches: matches,
                initiallyExpanded: i < 25 || matches.any((m) => m.status.isLive),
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

class _TopBar extends ConsumerWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    return SliverAppBar(
      floating: true,
      snap: true,
      titleSpacing: 16,
      title: Row(
        children: [
          Image.asset(
            'assets/images/logo_mark.png',
            width: 30,
            height: 30,
            color: context.sc.accent,
          ).animate().rotate(begin: -0.15, duration: 600.ms, curve: Curves.easeOutBack).fadeIn(),
          const SizedBox(width: 8),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                'SCORVIA',
                style: TextStyle(
                  fontFamily: AppTheme.scoreFont,
                  fontWeight: FontWeight.w800,
                  fontSize: 24,
                  letterSpacing: 1.6,
                  color: context.tt.titleLarge!.color,
                ),
              ),
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: l('search'),
          onPressed: () => context.go('/search'),
          icon: const Icon(Icons.search_rounded),
        ),
        IconButton(
          tooltip: l('notifications'),
          onPressed: () => context.push('/notifications'),
          icon: const Icon(Icons.notifications_none_rounded),
        ),
        IconButton(
          tooltip: l('settings'),
          onPressed: () => context.go('/settings'),
          icon: const Icon(Icons.tune_rounded),
        ),
        const SizedBox(width: 4),
      ],
    );
  }
}

class _SportSelector extends ConsumerWidget {
  const _SportSelector();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedSportProvider);
    final l = context.l;
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: Sport.values.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final s = Sport.values[i];
          final active = s == selected;
          final sc = context.sc;
          return Pressable(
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
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: active ? sc.accent : sc.surface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: active ? sc.accent : sc.outline),
              ),
              child: Row(
                children: [
                  Icon(s.icon, size: 18, color: active ? sc.onAccent : (s.available ? sc.muted : sc.subtle)),
                  const SizedBox(width: 6),
                  Text(
                    l.sport(s),
                    style: context.tt.labelLarge!.copyWith(
                      color: active ? sc.onAccent : (s.available ? null : sc.subtle),
                    ),
                  ),
                  if (!s.available) ...[
                    const SizedBox(width: 6),
                    Text(l('comingSoon'), style: context.tt.labelSmall!.copyWith(fontSize: 10, color: sc.subtle)),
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

class _DateStrip extends ConsumerStatefulWidget {
  const _DateStrip();

  @override
  ConsumerState<_DateStrip> createState() => _DateStripState();
}

class _DateStripState extends ConsumerState<_DateStrip> {
  static const _extent = 56.0;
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
    ref.read(selectedDayProvider.notifier).set(d);
    _scrollTo(d);
  }

  Future<void> _pick() async {
    final settings = ref.read(settingsProvider);
    final picked = await showDatePicker(
      context: context,
      initialDate: ref.read(selectedDayProvider),
      firstDate: DateTime(2010),
      lastDate: DateTime(_today.year + 2),
      helpText: context.l('pickDate'),
    );
    if (picked == null) return;
    final d = DateTime(picked.year, picked.month, picked.day);
    if (d.difference(_anchor).inDays.abs() > _range) setState(() => _anchor = d);
    ref.read(selectedDayProvider.notifier).set(d);
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollTo(d));
    if (settings.haptics) HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    final selected = ref.watch(selectedDayProvider);
    final fmt = Fmt(context, ref.watch(settingsProvider));
    final sc = context.sc;
    final l = context.l;
    final today = _today;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 58,
              child: ListView.builder(
                controller: _controller,
                scrollDirection: Axis.horizontal,
                itemExtent: _extent,
                itemCount: _range * 2 + 1,
                padding: const EdgeInsetsDirectional.only(start: 8),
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
                  return Pressable(
                    onTap: () => _select(d),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        color: isSel ? sc.accent.withValues(alpha: context.isDark ? 0.16 : 0.13) : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: isSel ? sc.accent : Colors.transparent, width: 1.2),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.fade,
                            softWrap: false,
                            style: context.tt.labelSmall!.copyWith(
                              fontSize: 10.5,
                              color: isSel ? sc.accent : (diff == 0 ? context.tt.bodyMedium!.color : sc.muted),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${d.day}',
                            style: TextStyle(
                              fontFamily: AppTheme.scoreFont,
                              fontWeight: FontWeight.w700,
                              fontSize: 19,
                              color: isSel ? sc.accent : context.tt.bodyMedium!.color,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          IconButton(
            tooltip: l('pickDate'),
            onPressed: _pick,
            icon: Icon(Icons.calendar_month_rounded, color: sc.muted),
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
  double get minExtent => 52;
  @override
  double get maxExtent => 52;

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
    return Container(
      color: sc.background,
      child: Column(
        children: [
          Expanded(
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              children: [
                for (final f in MatchFilter.values)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      selected: current == f,
                      onSelected: (_) => ref.read(matchFilterProvider.notifier).set(f),
                      avatar: f == MatchFilter.live
                          ? (liveCount > 0 ? const LiveDot(size: 6) : null)
                          : (f == MatchFilter.favourites
                                ? Icon(
                                    Icons.star_rounded,
                                    size: 16,
                                    color: current == f ? sc.onAccent : const Color(0xFFFFC53D),
                                  )
                                : null),
                      label: Text(
                        f == MatchFilter.live && liveCount > 0 ? '${labels[f]} $liveCount' : labels[f]!,
                        style: TextStyle(color: current == f ? sc.onAccent : null),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          AnimatedOpacity(
            opacity: elevated ? 1 : 0,
            duration: const Duration(milliseconds: 150),
            child: Divider(height: 1, color: sc.outline),
          ),
        ],
      ),
    );
  }
}
