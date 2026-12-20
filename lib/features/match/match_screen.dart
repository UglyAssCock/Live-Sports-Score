import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../core/l10n/strings.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/banner_ad_slot.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/standings_table.dart';
import '../../data/models/models.dart';
import '../../data/repositories/providers.dart';
import '../../services/app_info.dart';
import '../../services/notification_service.dart';
import '../favourites/favourites_controller.dart';
import '../settings/app_settings.dart';
import 'match_tabs.dart';

/// Currently open live match (used to keep full-screen ads away from it).
final viewingLiveMatchProvider = NotifierProvider<_LiveFlag, bool>(_LiveFlag.new);

class _LiveFlag extends Notifier<bool> {
  @override
  bool build() => false;
  void set(bool v) => state = v;
}

class MatchScreen extends ConsumerWidget {
  const MatchScreen({super.key, required this.sport, required this.id, this.initial});

  final Sport sport;
  final int id;
  final MatchSummary? initial;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (sport: sport, id: id);
    final async = ref.watch(matchDetailProvider(key));
    final detail = async.value?.data;
    final summary = detail?.summary ?? initial;
    final caps = sport.capabilities;
    final l = context.l;

    // Tell the ads manager whether a live match is on screen.
    final live = summary?.status.isLive ?? false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (ref.context.mounted) ref.read(viewingLiveMatchProvider.notifier).set(live);
    });

    if (summary == null) {
      return Scaffold(
        appBar: AppBar(),
        body: async.hasError
            ? ErrorState(error: async.error!, onRetry: () => ref.invalidate(matchDetailProvider(key)))
            : const GenericSkeleton(),
      );
    }

    final hasStandings = caps.standings && summary.league.id != 0 && summary.league.seasonParam != null;
    final tabs = <(String, Widget)>[
      (l('overview'), OverviewTab(matchKey: key, initial: summary)),
      if (caps.commentary) (l('commentary'), const SizedBox()),
      if (caps.statistics) (l('statistics'), StatisticsTab(matchKey: key)),
      if (caps.lineups) (l('lineups'), LineupsTab(matchKey: key)),
      if (hasStandings)
        (
          l('standings'),
          _StandingsTab(
            sport: sport,
            league: summary.league.id,
            season: summary.league.seasonParam!,
            highlight: {summary.home.id, summary.away.id},
          ),
        ),
      if (caps.h2h && summary.home.id != 0 && summary.away.id != 0) (l('h2h'), H2HTab(match: summary)),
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
                expandedHeight: 258,
                forceElevated: inner,
                title: _CollapsedTitle(summary: summary),
                actions: [_MatchActions(summary: summary)],
                flexibleSpace: FlexibleSpaceBar(
                  collapseMode: CollapseMode.parallax,
                  background: _Scoreboard(summary: summary, refreshing: async.isLoading && async.hasValue),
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

class _CollapsedTitle extends StatelessWidget {
  const _CollapsedTitle({required this.summary});
  final MatchSummary summary;

  @override
  Widget build(BuildContext context) {
    final settings = context.dependOnInheritedWidgetOfExactType<FlexibleSpaceBarSettings>();
    var t = 1.0;
    if (settings != null) {
      final range = settings.maxExtent - settings.minExtent;
      t = range <= 0 ? 1 : 1 - ((settings.currentExtent - settings.minExtent) / range).clamp(0.0, 1.0);
    }
    return Opacity(
      opacity: Curves.easeIn.transform(((t - 0.6) / 0.4).clamp(0.0, 1.0)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TeamLogo(summary.home.logo, size: 22),
          const SizedBox(width: 8),
          Text(
            summary.status.hasScore ? '${summary.homeScore ?? 0} - ${summary.awayScore ?? 0}' : 'vs',
            style: const TextStyle(fontFamily: AppTheme.scoreFont, fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(width: 8),
          TeamLogo(summary.away.logo, size: 22),
        ],
      ),
    );
  }
}

class _MatchActions extends ConsumerWidget {
  const _MatchActions({required this.summary});
  final MatchSummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = summary;
    final l = context.l;
    final fav = ref.watch(isFavouriteProvider((type: FavType.match, sport: m.sport, id: m.id)));
    final notif = ref.read(notificationServiceProvider);
    final settings = ref.watch(settingsProvider);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (m.status.isScheduled) _ReminderButton(match: m, notif: notif, minutes: settings.reminderMinutes),
        FavouriteStar(
          active: fav,
          tooltip: l(fav ? 'matchAlertsOn' : 'notifyMe'),
          onToggle: () async {
            final on = await ref.read(favouritesControllerProvider).toggleMatch(m);
            if (on) await notif.requestPermission();
            return on;
          },
        ),
        IconButton(
          tooltip: l('share'),
          icon: const Icon(Icons.ios_share_rounded),
          onPressed: () {
            final fmt = Fmt(context, settings);
            final text = m.status.hasScore
                ? l('shareMatch', {
                    'h': m.home.name,
                    'hs': m.homeScore ?? 0,
                    'as': m.awayScore ?? 0,
                    'a': m.away.name,
                    'c': m.league.name,
                  })
                : '${m.home.name} – ${m.away.name} · ${m.league.name} · ${fmt.dateTime(m.kickoff)}';
            shareText(text, ref.read(packageInfoProvider));
          },
        ),
      ],
    );
  }
}

class _ReminderButton extends ConsumerStatefulWidget {
  const _ReminderButton({required this.match, required this.notif, required this.minutes});
  final MatchSummary match;
  final NotificationService notif;
  final int minutes;

  @override
  ConsumerState<_ReminderButton> createState() => _ReminderButtonState();
}

class _ReminderButtonState extends ConsumerState<_ReminderButton> {
  late bool _on = widget.notif.hasReminder(widget.match.id);

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return IconButton(
      tooltip: l('notif_reminder'),
      icon: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        transitionBuilder: (c, a) => RotationTransition(
          turns: Tween(begin: -0.1, end: 0.0).animate(a),
          child: FadeTransition(opacity: a, child: c),
        ),
        child: Icon(
          _on ? Icons.alarm_on_rounded : Icons.alarm_add_rounded,
          key: ValueKey(_on),
          color: _on ? context.sc.accent : null,
        ),
      ),
      onPressed: () async {
        final m = widget.match;
        final messenger = ScaffoldMessenger.of(context);
        if (_on) {
          await widget.notif.cancelReminder(m.id);
          setState(() => _on = false);
          messenger.showSnackBar(SnackBar(content: Text(l('reminderRemoved'))));
          return;
        }
        await widget.notif.requestPermission();
        final ok = await widget.notif.scheduleReminder(
          matchId: m.id,
          kickoffUtc: m.kickoff,
          minutesBefore: widget.minutes,
          title: '${m.home.name} – ${m.away.name}',
          body: '${m.league.name} · ${l('minutesShort', {'n': widget.minutes})}',
          route: '/match/${m.sport.proxyPath}/${m.id}',
        );
        if (!mounted) return;
        setState(() => _on = ok);
        messenger.showSnackBar(
          SnackBar(content: Text(ok ? l('reminderSet', {'m': widget.minutes}) : l('notifPermissionDenied'))),
        );
      },
    );
  }
}

class _Scoreboard extends ConsumerWidget {
  const _Scoreboard({required this.summary, required this.refreshing});
  final MatchSummary summary;
  final bool refreshing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = summary;
    final l = context.l;
    final sc = context.sc;
    final fmt = Fmt(context, ref.watch(settingsProvider));
    final top = MediaQuery.paddingOf(context).top + kToolbarHeight - 8;
    final agg = ref.watch(aggregateProvider(m)).value;
    final teamPages = m.sport.capabilities.teamProfiles;

    Widget team(TeamRef t, String hero) => Expanded(
      child: Pressable(
        onTap: teamPages && t.id != 0 ? () => context.push('/team/${t.id}', extra: t) : null,
        child: Column(
          children: [
            TeamLogo(
              t.logo,
              size: 58,
              heroTag: hero,
            ).animate().scaleXY(begin: 0.8, duration: 450.ms, curve: Curves.easeOutBack),
            const SizedBox(height: 8),
            Text(
              t.name,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: context.tt.titleSmall,
            ),
          ],
        ),
      ),
    );

    final scoreStyle = TextStyle(
      fontFamily: AppTheme.scoreFont,
      fontSize: 46,
      height: 1,
      fontWeight: FontWeight.w800,
      color: m.status.isLive ? sc.live : context.tt.titleLarge!.color,
    );

    final single = m.away.name.isEmpty;

    return Container(
      decoration: BoxDecoration(
        color: sc.background,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            sc.accent.withValues(alpha: context.isDark ? 0.10 : 0.08),
            sc.background,
          ],
        ),
      ),
      padding: EdgeInsets.fromLTRB(12, top, 12, 52),
      child: Column(
        children: [
          Pressable(
            onTap: m.league.id == 0
                ? null
                : () => context.push('/competition/${m.sport.proxyPath}/${m.league.id}', extra: m.league),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                NetImage(m.league.logo, size: 18, fallback: Icons.emoji_events_outlined),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    [m.league.name, if (m.league.round != null) m.league.round].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.tt.labelMedium!.copyWith(color: sc.muted),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: single
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(m.title ?? m.league.name, style: context.tt.headlineSmall, textAlign: TextAlign.center),
                      const SizedBox(height: 6),
                      Text(m.home.name, style: context.tt.bodyMedium),
                      const SizedBox(height: 10),
                      _StatusPill(summary: m),
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      team(m.home, 'logo-${m.id}-h'),
                      SizedBox(
                        width: 132,
                        child: Column(
                          children: [
                            const SizedBox(height: 6),
                            if (m.status.hasScore)
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _AnimatedScore(value: m.homeScore ?? 0, style: scoreStyle),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 8),
                                      child: Text('-', style: scoreStyle.copyWith(color: sc.subtle)),
                                    ),
                                    _AnimatedScore(value: m.awayScore ?? 0, style: scoreStyle),
                                  ],
                                ),
                              )
                            else
                              Text(
                                fmt.time(m.kickoff),
                                style: scoreStyle.copyWith(fontSize: 36, color: context.tt.titleLarge!.color),
                              ),
                            const SizedBox(height: 8),
                            _StatusPill(summary: m),
                            const SizedBox(height: 6),
                            if (m.penalties != null && m.status.wentToPenalties)
                              Text(
                                '${l('penalties')} ${m.penalties!.home}-${m.penalties!.away}',
                                style: context.tt.labelMedium,
                              ),
                            if (agg != null)
                              Text(l('aggregate', {'h': agg.$1, 'a': agg.$2}), style: context.tt.labelMedium),
                            if (m.halfTime != null &&
                                (m.status.isFinished || m.status.phase == MatchPhase.live) &&
                                m.status.short != '1H')
                              Text(
                                '${l('st_HT')} ${m.halfTime!.home ?? 0}-${m.halfTime!.away ?? 0}',
                                style: context.tt.labelSmall,
                              ),
                            if (!m.status.hasScore)
                              Text(fmt.relativeDay(m.kickoff.toLocal()), style: context.tt.labelMedium),
                          ],
                        ),
                      ),
                      team(m.away, 'logo-${m.id}-a'),
                    ],
                  ),
          ),
          AnimatedOpacity(
            opacity: refreshing ? 1 : 0,
            duration: const Duration(milliseconds: 200),
            child: const LinearProgressIndicator(minHeight: 2),
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.summary});
  final MatchSummary summary;

  @override
  Widget build(BuildContext context) {
    final s = summary.status;
    final sc = context.sc;
    final l = context.l;
    if (s.isLive) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const LiveDot(),
          const SizedBox(width: 4),
          Text(
            statusLabel(l, s),
            style: context.tt.titleSmall!.copyWith(color: sc.live, fontWeight: FontWeight.w800),
          ),
        ],
      );
    }
    if (s.isScheduled) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: sc.surfaceHigh, borderRadius: BorderRadius.circular(6)),
      child: Text(statusLabel(l, s), style: context.tt.labelMedium),
    );
  }
}

class _AnimatedScore extends StatelessWidget {
  const _AnimatedScore({required this.value, required this.style});
  final int value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 500),
    transitionBuilder: (child, a) => ScaleTransition(
      scale: Tween(begin: 1.6, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.elasticOut)),
      child: FadeTransition(opacity: a, child: child),
    ),
    child: Text('$value', key: ValueKey(value), style: style),
  );
}

class _StandingsTab extends ConsumerWidget {
  const _StandingsTab({required this.sport, required this.league, required this.season, required this.highlight});
  final Sport sport;
  final int league;
  final String season;
  final Set<int> highlight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (sport: sport, league: league, season: season);
    final async = ref.watch(standingsProvider(key));
    return TabScroll(
      child: AsyncBody(
        value: async,
        onRetry: () => ref.invalidate(standingsProvider(key)),
        data: (f) => StandingsTable(groups: f.data, highlightTeamIds: highlight, sport: sport, shrinkWrap: true),
      ),
    );
  }
}
