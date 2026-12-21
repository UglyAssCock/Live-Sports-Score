import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../core/l10n/strings.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/match_row.dart';
import '../../data/models/models.dart';
import '../../data/repositories/providers.dart';
import '../settings/app_settings.dart';

/// Scroll body for a tab inside the match centre's NestedScrollView.
class TabScroll extends StatelessWidget {
  const TabScroll({super.key, required this.child, this.onRefresh});
  final Widget child;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final view = Builder(
      builder: (context) => CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverOverlapInjector(handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context)),
          SliverToBoxAdapter(child: child),
          const SliverToBoxAdapter(child: SizedBox(height: 32)),
        ],
      ),
    );
    if (onRefresh == null) return view;
    return RefreshIndicator(onRefresh: onRefresh!, edgeOffset: 0, child: view);
  }
}

// ---------------------------------------------------------------------------
// Overview
// ---------------------------------------------------------------------------

class OverviewTab extends ConsumerWidget {
  const OverviewTab({super.key, required this.matchKey, required this.initial});
  final MatchKey matchKey;
  final MatchSummary initial;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(matchDetailProvider(matchKey));
    final notifier = ref.read(matchDetailProvider(matchKey).notifier);
    final detail = async.value?.data;
    final m = detail?.summary ?? initial;
    final l = context.l;
    final caps = m.sport.capabilities;
    final animate = !ref.watch(settingsProvider.select((s) => s.reduceMotion));

    return TabScroll(
      onRefresh: notifier.refresh,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (async.value != null) FreshnessBar(fetched: async.value!, error: notifier.lastError),
          if (async.hasError && detail == null)
            SizedBox(
              height: 320,
              child: ErrorState(error: async.error!, onRetry: notifier.refresh),
            ),
          if (caps.predictions && m.status.isScheduled)
            _PredictionCard(fixtureId: m.id, match: m).entrance(0, enabled: animate),
          if (m.periods.isNotEmpty) _PeriodsCard(match: m).entrance(1, enabled: animate),
          if (caps.events) ...[
            SectionHeader(l('timeline')),
            if (detail == null && async.isLoading)
              const SizedBox(height: 200, child: GenericSkeleton(rows: 4))
            else if (detail == null || detail.events.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(l('noEvents'), style: context.tt.bodyMedium!.copyWith(color: context.sc.muted)),
                ),
              )
            else
              _Timeline(detail: detail, animate: animate),
          ],
          SectionHeader(l('matchInfo')),
          _InfoCard(match: m).entrance(2, enabled: animate),
        ],
      ),
    );
  }
}

class _PredictionCard extends ConsumerWidget {
  const _PredictionCard({required this.fixtureId, required this.match});
  final int fixtureId;
  final MatchSummary match;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(predictionProvider(fixtureId)).value;
    if (p == null || (p.homePercent == null && p.advice == null)) return const SizedBox.shrink();
    final l = context.l;
    final sc = context.sc;
    final parts = [
      (l('homeWin'), p.homePercent ?? 0, sc.accent),
      (l('draw'), p.drawPercent ?? 0, sc.draw),
      (l('awayWin'), p.awayPercent ?? 0, const Color(0xFF60A5FA)),
    ];
    final total = parts.fold<int>(0, (a, b) => a + b.$2);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.insights_rounded, size: 18, color: sc.accent),
                  const SizedBox(width: 8),
                  Text(l('prediction'), style: context.tt.titleSmall),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      border: Border.all(color: sc.outline),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text('ESTIMATE', style: context.tt.labelSmall!.copyWith(fontSize: 9, letterSpacing: 1)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (total > 0)
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: SizedBox(
                    height: 8,
                    child: Row(
                      children: [
                        for (final (_, v, c) in parts)
                          if (v > 0)
                            Expanded(
                              flex: v,
                              child: Container(color: c).animate().scaleX(
                                begin: 0,
                                alignment: AlignmentDirectional.centerStart.resolve(Directionality.of(context)),
                                duration: 600.ms,
                                curve: Curves.easeOutCubic,
                              ),
                            ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final (label, v, c) in parts)
                    Expanded(
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text('$label $v%', style: context.tt.labelMedium, overflow: TextOverflow.ellipsis),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              if (p.advice != null) ...[const SizedBox(height: 10), Text(p.advice!, style: context.tt.bodyMedium)],
              const SizedBox(height: 6),
              Text(l('predictionNote'), style: context.tt.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

class _PeriodsCard extends StatelessWidget {
  const _PeriodsCard({required this.match});
  final MatchSummary match;

  @override
  Widget build(BuildContext context) {
    final m = match;
    final st = TextStyle(
      fontFamily: AppTheme.scoreFont,
      fontSize: 16,
      fontWeight: FontWeight.w600,
      color: context.tt.bodyMedium!.color,
    );
    Widget cell(String t, {bool head = false}) => SizedBox(
      width: 34,
      child: Text(t, textAlign: TextAlign.center, style: head ? context.tt.labelSmall : st),
    );
    Widget row(TeamRef team, int? total, int? Function(PeriodScore) pick) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          TeamLogo(team.logo, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(team.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.bodyMedium),
          ),
          for (final p in m.periods) cell(pick(p)?.toString() ?? '-'),
          SizedBox(
            width: 40,
            child: Text(
              '${total ?? '-'}',
              textAlign: TextAlign.center,
              style: st.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Card(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: MediaQuery.sizeOf(context).width - 24),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: IntrinsicWidth(
                child: Column(
                  children: [
                    Row(
                      children: [
                        const SizedBox(width: 26),
                        Expanded(child: Text(context.l('periods'), style: context.tt.labelSmall)),
                        for (final p in m.periods) cell(p.label, head: true),
                        SizedBox(
                          width: 40,
                          child: Text('T', textAlign: TextAlign.center, style: context.tt.labelSmall),
                        ),
                      ],
                    ),
                    row(m.home, m.homeScore, (p) => p.home),
                    row(m.away, m.awayScore, (p) => p.away),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoCard extends ConsumerWidget {
  const _InfoCard({required this.match});
  final MatchSummary match;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = match;
    final l = context.l;
    final fmt = Fmt(context, ref.watch(settingsProvider));
    final rows = <(IconData, String, String)>[
      (Icons.event_rounded, l('kickoff'), fmt.dateTime(m.kickoff)),
      (
        Icons.emoji_events_outlined,
        l('competition'),
        [m.league.name, if (m.league.country != null) m.league.country].join(' · '),
      ),
      if (m.league.round != null) (Icons.flag_outlined, l('round'), m.league.round!),
      if (m.venue != null)
        (Icons.stadium_outlined, l('stadium'), [m.venue, if (m.venueCity != null) m.venueCity].join(', ')),
      if (m.referee != null) (Icons.sports_rounded, l('referee'), m.referee!),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Card(
        child: Column(
          children: [
            for (final (i, r) in rows.indexed) ...[
              if (i > 0) Divider(height: 1, indent: 52, color: context.sc.outline.withValues(alpha: 0.6)),
              ListTile(
                dense: true,
                leading: Icon(r.$1, size: 20),
                title: Text(r.$2, style: context.tt.labelSmall),
                subtitle: Text(r.$3, style: context.tt.bodyMedium),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Timeline
// ---------------------------------------------------------------------------

class _Timeline extends StatelessWidget {
  const _Timeline({required this.detail, required this.animate});
  final MatchDetail detail;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final m = detail.summary;
    final l = context.l;
    final items = <Widget>[];
    var htInserted = false;
    var etInserted = false;
    var i = 0;
    for (final e in detail.events) {
      if (!htInserted && e.minute > 45 && m.halfTime != null) {
        items.add(_Marker(text: '${l('st_HT')}  ${m.halfTime!.home ?? 0} - ${m.halfTime!.away ?? 0}'));
        htInserted = true;
      }
      if (!etInserted && e.minute > 90 && (e.extra == null || e.extra == 0) && m.status.wentToExtraTime) {
        items.add(_Marker(text: l('extraTime')));
        etInserted = true;
      }
      items.add(_EventRow(event: e, home: e.teamId == m.home.id, sport: m.sport).entrance(i++, enabled: animate));
    }
    if (m.status.isFinished) {
      items.add(_Marker(text: '${statusLabel(l, m.status)}  ${m.homeScore ?? 0} - ${m.awayScore ?? 0}'));
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(children: items),
        ),
      ),
    );
  }
}

class _Marker extends StatelessWidget {
  const _Marker({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
    child: Row(
      children: [
        Expanded(child: Divider(color: context.sc.outline)),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 10),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(color: context.sc.surfaceHigh, borderRadius: BorderRadius.circular(12)),
          child: Text(text, style: context.tt.labelMedium),
        ),
        Expanded(child: Divider(color: context.sc.outline)),
      ],
    ),
  );
}

class EventIcon extends StatelessWidget {
  const EventIcon(this.kind, {super.key, this.size = 18});
  final EventKind kind;
  final double size;

  @override
  Widget build(BuildContext context) {
    final sc = context.sc;
    Widget card(Color c) => Container(
      width: size * 0.62,
      height: size * 0.85,
      decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2)),
    );
    return switch (kind) {
      EventKind.goal => Icon(Icons.sports_soccer, size: size, color: context.tt.bodyMedium!.color),
      EventKind.penaltyGoal => Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(Icons.sports_soccer, size: size, color: context.tt.bodyMedium!.color),
          PositionedDirectional(
            end: -4,
            bottom: -3,
            child: Text(
              'P',
              style: TextStyle(fontSize: size * 0.5, fontWeight: FontWeight.w900, color: sc.accent),
            ),
          ),
        ],
      ),
      EventKind.ownGoal => Icon(Icons.sports_soccer, size: size, color: sc.loss),
      EventKind.missedPenalty => Icon(Icons.cancel_outlined, size: size, color: sc.loss),
      EventKind.yellow => card(sc.yellowCard),
      EventKind.red => card(sc.redCard),
      EventKind.secondYellow => SizedBox(
        width: size,
        height: size,
        child: Stack(
          children: [
            Positioned(left: 0, top: 0, child: card(sc.yellowCard)),
            Positioned(right: 0, bottom: 0, child: card(sc.redCard)),
          ],
        ),
      ),
      EventKind.substitution => Icon(Icons.swap_vert_rounded, size: size, color: sc.win),
      EventKind.varDecision => Icon(Icons.tv_rounded, size: size, color: sc.muted),
      EventKind.other => Icon(Icons.circle, size: size * 0.5, color: sc.muted),
    };
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event, required this.home, required this.sport});
  final MatchEvent event;
  final bool home;
  final Sport sport;

  @override
  Widget build(BuildContext context) {
    final e = event;
    final l = context.l;
    final sc = context.sc;
    final isSub = e.kind == EventKind.substitution;
    final primary = e.playerName ?? l('ev_${e.kind.name}');
    final secondary = isSub
        ? (e.assistName == null ? null : '${l('out')}: ${e.assistName}')
        : e.kind == EventKind.varDecision
        ? e.detail
        : (e.assistName != null && e.isGoal ? l('assist', {'n': e.assistName}) : (e.isGoal ? null : e.detail));
    final textCol = Column(
      crossAxisAlignment: home ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(
          isSub ? '${l('in')}: $primary' : primary,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: home ? TextAlign.end : TextAlign.start,
          style: context.tt.bodyMedium!.copyWith(fontWeight: e.isGoal ? FontWeight.w700 : FontWeight.w500),
        ),
        if (secondary != null)
          Text(secondary, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.bodySmall),
      ],
    );
    final side = Row(
      mainAxisAlignment: home ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: home
          ? [Flexible(child: textCol), const SizedBox(width: 10), EventIcon(e.kind)]
          : [EventIcon(e.kind), const SizedBox(width: 10), Flexible(child: textCol)],
    );
    final tappable = sport.capabilities.playerProfiles && e.playerId != null;
    return InkWell(
      onTap: tappable ? () => context.push('/player/${e.playerId}') : null,
      child: Container(
        color: e.isGoal ? sc.accent.withValues(alpha: context.isDark ? 0.06 : 0.05) : null,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Expanded(child: home ? side : const SizedBox()),
            Container(
              width: 46,
              margin: const EdgeInsets.symmetric(horizontal: 8),
              padding: const EdgeInsets.symmetric(vertical: 3),
              decoration: BoxDecoration(
                color: e.isGoal ? sc.accent : sc.surfaceHigh,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                e.minuteLabel,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppTheme.scoreFont,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: e.isGoal ? sc.onAccent : context.tt.bodyMedium!.color,
                ),
              ),
            ),
            Expanded(child: home ? const SizedBox() : side),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Statistics
// ---------------------------------------------------------------------------

class StatisticsTab extends ConsumerWidget {
  const StatisticsTab({super.key, required this.matchKey});
  final MatchKey matchKey;

  /// Preferred order; provider types not listed keep their own order after.
  static const _order = [
    'Ball Possession',
    'expected_goals',
    'Total Shots',
    'Shots on Goal',
    'Shots off Goal',
    'Blocked Shots',
    'Shots insidebox',
    'Shots outsidebox',
    'Corner Kicks',
    'Offsides',
    'Fouls',
    'Yellow Cards',
    'Red Cards',
    'Goalkeeper Saves',
    'Total passes',
    'Passes accurate',
    'Passes %',
    'goals_prevented',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(matchDetailProvider(matchKey));
    final notifier = ref.read(matchDetailProvider(matchKey).notifier);
    final l = context.l;
    return TabScroll(
      onRefresh: notifier.refresh,
      child: AsyncBody(
        value: async,
        onRetry: notifier.refresh,
        data: (f) {
          final stats = [...f.data.statistics]
            ..sort((a, b) {
              int idx(String t) {
                final i = _order.indexOf(t);
                return i < 0 ? 999 : i;
              }

              return idx(a.type).compareTo(idx(b.type));
            });
          // Only show what the provider returned with at least one value.
          final shown = stats.where((s) => s.home != null || s.away != null).toList();
          if (shown.isEmpty) {
            return SizedBox(
              height: 320,
              child: EmptyState(icon: Icons.bar_chart_rounded, title: l('noStats')),
            );
          }
          final m = f.data.summary;
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                      child: Row(
                        children: [
                          TeamLogo(m.home.logo, size: 22),
                          const Spacer(),
                          Text(l('statistics'), style: context.tt.titleSmall),
                          const Spacer(),
                          TeamLogo(m.away.logo, size: 22),
                        ],
                      ),
                    ),
                    for (final (i, s) in shown.indexed) _StatRow(stat: s, index: i),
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

class _StatRow extends StatelessWidget {
  const _StatRow({required this.stat, required this.index});
  final StatLine stat;
  final int index;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final sc = context.sc;
    final h = StatLine.numeric(stat.home);
    final a = StatLine.numeric(stat.away);
    final total = h + a;
    final hf = total == 0 ? 0.0 : h / total;
    final af = total == 0 ? 0.0 : a / total;
    final key = 'stat_${stat.type}';
    final label = l(key) == key ? stat.type : l(key);
    const awayColor = Color(0xFF60A5FA);
    final valueStyle = TextStyle(
      fontFamily: AppTheme.scoreFont,
      fontSize: 16,
      fontWeight: FontWeight.w700,
      color: context.tt.bodyMedium!.color,
    );

    Widget bar(double frac, Color color, bool alignEnd) => Expanded(
      child: Container(
        height: 6,
        decoration: BoxDecoration(color: sc.surfaceHigh, borderRadius: BorderRadius.circular(3)),
        alignment: alignEnd ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: frac),
          duration: Duration(milliseconds: 650 + index * 40),
          curve: Curves.easeOutCubic,
          builder: (_, v, _) => FractionallySizedBox(
            widthFactor: v.clamp(0.0, 1.0),
            child: Container(
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
            ),
          ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Column(
        children: [
          Row(
            children: [
              Text(
                StatLine.display(stat.home),
                style: h >= a && total > 0 ? valueStyle : valueStyle.copyWith(color: sc.muted),
              ),
              Expanded(
                child: Text(label, textAlign: TextAlign.center, style: context.tt.labelMedium),
              ),
              Text(
                StatLine.display(stat.away),
                style: a >= h && total > 0 ? valueStyle : valueStyle.copyWith(color: sc.muted),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              bar(hf, h >= a ? sc.accent : sc.accent.withValues(alpha: 0.45), true),
              const SizedBox(width: 6),
              bar(af, a >= h ? awayColor : awayColor.withValues(alpha: 0.45), false),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Lineups
// ---------------------------------------------------------------------------

class LineupsTab extends ConsumerWidget {
  const LineupsTab({super.key, required this.matchKey});
  final MatchKey matchKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(matchDetailProvider(matchKey));
    final notifier = ref.read(matchDetailProvider(matchKey).notifier);
    final l = context.l;
    return TabScroll(
      onRefresh: notifier.refresh,
      child: AsyncBody(
        value: async,
        onRetry: notifier.refresh,
        data: (f) {
          final lineups = f.data.lineups;
          if (lineups.length < 2) {
            return SizedBox(
              height: 320,
              child: EmptyState(icon: Icons.groups_2_outlined, title: l('noLineups')),
            );
          }
          final home = lineups[0], away = lineups[1];
          final hasGrid = [...home.startXI, ...away.startXI].every((p) => p.grid != null && p.grid!.contains(':'));
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (hasGrid)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                  child: _Pitch(home: home, away: away),
                ),
              for (final lu in [home, away]) ...[
                SectionHeader(lu.team.name),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Card(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ListTile(
                          leading: NetImage(lu.coachPhoto, size: 36, circle: true, fallback: Icons.person_rounded),
                          title: Text(lu.coachName ?? '—'),
                          subtitle: Text(l('coach')),
                          trailing: lu.formation == null
                              ? null
                              : Text(
                                  lu.formation!,
                                  style: const TextStyle(
                                    fontFamily: AppTheme.scoreFont,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                        if (!hasGrid) ...[_ListLabel(l('startingXI')), for (final p in lu.startXI) _PlayerTile(p)],
                        _ListLabel(l('substitutes')),
                        for (final p in lu.substitutes) _PlayerTile(p),
                        const SizedBox(height: 6),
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

class _ListLabel extends StatelessWidget {
  const _ListLabel(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
    child: Text(text.toUpperCase(), style: context.tt.labelSmall!.copyWith(letterSpacing: 1)),
  );
}

Color ratingColor(double r) {
  if (r >= 8) return const Color(0xFF16A34A);
  if (r >= 7) return const Color(0xFF65A30D);
  if (r >= 6.5) return const Color(0xFFCA8A04);
  if (r >= 6) return const Color(0xFFEA580C);
  return const Color(0xFFDC2626);
}

class RatingBadge extends StatelessWidget {
  const RatingBadge(this.rating, {super.key, this.small = false});
  final double rating;
  final bool small;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: small ? 3 : 6, vertical: small ? 0 : 2),
    decoration: BoxDecoration(color: ratingColor(rating), borderRadius: BorderRadius.circular(small ? 4 : 5)),
    child: Text(
      rating.toStringAsFixed(1),
      style: TextStyle(
        fontFamily: AppTheme.scoreFont,
        fontSize: small ? 10 : 13,
        fontWeight: FontWeight.w800,
        color: Colors.white,
      ),
    ),
  );
}

class _PlayerTile extends StatelessWidget {
  const _PlayerTile(this.p);
  final LineupPlayer p;

  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    onTap: p.id == null ? null : () => context.push('/player/${p.id}'),
    leading: SizedBox(
      width: 28,
      child: Text(
        p.number?.toString() ?? '',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: AppTheme.scoreFont,
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: context.sc.muted,
        ),
      ),
    ),
    title: Text(p.name),
    subtitle: p.position == null ? null : Text(p.position!),
    trailing: p.rating == null ? null : RatingBadge(p.rating!),
  );
}

class _Pitch extends StatelessWidget {
  const _Pitch({required this.home, required this.away});
  final Lineup home;
  final Lineup away;

  @override
  Widget build(BuildContext context) {
    final sc = context.sc;
    return AspectRatio(
      aspectRatio: 0.66,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth, h = c.maxHeight;
            final children = <Widget>[];
            void place(Lineup lu, bool top) {
              final rows = <int, List<LineupPlayer>>{};
              for (final p in lu.startXI) {
                final r = int.tryParse(p.grid!.split(':')[0]) ?? 1;
                (rows[r] ??= []).add(p);
              }
              final rowCount = rows.keys.isEmpty ? 1 : rows.keys.reduce((a, b) => a > b ? a : b);
              for (final e in rows.entries) {
                final players = e.value
                  ..sort(
                    (a, b) =>
                        (int.tryParse(a.grid!.split(':')[1]) ?? 0).compareTo(int.tryParse(b.grid!.split(':')[1]) ?? 0),
                  );
                final half = h / 2;
                final frac = rowCount == 1 ? 0.1 : (e.key - 1) / (rowCount - 1);
                final yInHalf = 0.08 * half + frac * 0.8 * half;
                final y = top ? yInHalf : h - yInHalf;
                for (var i = 0; i < players.length; i++) {
                  // mirror columns for the bottom team so both face each other
                  final ci = top ? i : players.length - 1 - i;
                  final x = w * (ci + 1) / (players.length + 1);
                  children.add(
                    Positioned(
                      left: x - 38,
                      top: y - 26,
                      width: 76,
                      child: _PitchPlayer(player: players[i], home: top)
                          .animate(delay: (60 * (e.key + i)).ms)
                          .fadeIn(duration: 300.ms)
                          .scaleXY(begin: 0.6, curve: Curves.easeOutBack),
                    ),
                  );
                }
              }
            }

            place(home, true);
            place(away, false);
            return Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: context.isDark
                      ? const [Color(0xFF0F2A1E), Color(0xFF143826), Color(0xFF0F2A1E)]
                      : const [Color(0xFF2E7D4F), Color(0xFF379159), Color(0xFF2E7D4F)],
                ),
                borderRadius: BorderRadius.circular(14),
                boxShadow: [BoxShadow(color: sc.accent.withValues(alpha: 0.10), blurRadius: 24)],
              ),
              child: Stack(
                children: [
                  Positioned.fill(child: CustomPaint(painter: _PitchPainter(const Color(0x59FFFFFF)))),
                  Positioned(left: 10, top: 8, child: _FormationTag(lu: home)),
                  Positioned(left: 10, bottom: 8, child: _FormationTag(lu: away)),
                  ...children,
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _FormationTag extends StatelessWidget {
  const _FormationTag({required this.lu});
  final Lineup lu;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      TeamLogo(lu.team.logo, size: 16),
      const SizedBox(width: 6),
      Text(lu.formation ?? '', style: context.tt.labelMedium!.copyWith(fontWeight: FontWeight.w600)),
    ],
  );
}

class _PitchPlayer extends StatelessWidget {
  const _PitchPlayer({required this.player, required this.home});
  final LineupPlayer player;
  final bool home;

  @override
  Widget build(BuildContext context) {
    final p = player;
    final sc = context.sc;
    final shortName = p.name.contains(' ') ? p.name.split(' ').last : p.name;
    final ring = home ? sc.accent : const Color(0xFFFFB547);
    final number = Text(
      p.number?.toString() ?? '',
      style: const TextStyle(
        fontFamily: AppTheme.scoreFont,
        fontWeight: FontWeight.w600,
        fontSize: 13,
        color: Colors.white,
      ),
    );
    return GestureDetector(
      onTap: p.id == null ? null : () => context.push('/player/${p.id}'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 34,
                height: 34,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(colors: [ring.withValues(alpha: 0.55), ring]),
                  boxShadow: [
                    BoxShadow(color: ring.withValues(alpha: 0.35), blurRadius: 8, offset: const Offset(0, 3)),
                  ],
                ),
                child: ClipOval(
                  child: ColoredBox(
                    color: ring,
                    child: p.id == null
                        ? Center(child: number)
                        // Player photos are served by API-Sports' media CDN under the player id.
                        : Image.network(
                            'https://media.api-sports.io/football/players/${p.id}.png',
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Center(child: number),
                          ),
                  ),
                ),
              ),
              if (p.rating != null) Positioned(right: -16, top: -6, child: RatingBadge(p.rating!, small: true)),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            shortName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              shadows: [Shadow(blurRadius: 4)],
            ),
          ),
        ],
      ),
    );
  }
}

class _PitchPainter extends CustomPainter {
  _PitchPainter(this.lineColor);
  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    final stripe = Paint()..color = const Color(0x0DFFFFFF);
    for (var i = 0; i < 12; i += 2) {
      canvas.drawRect(Rect.fromLTWH(0, size.height * i / 12, size.width, size.height / 12), stripe);
    }
    final line = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final w = size.width, h = size.height;
    canvas.drawRect(Rect.fromLTWH(6, 6, w - 12, h - 12), line);
    canvas.drawLine(Offset(6, h / 2), Offset(w - 6, h / 2), line);
    canvas.drawCircle(Offset(w / 2, h / 2), w * 0.14, line);
    final boxW = w * 0.56, boxH = h * 0.13;
    canvas.drawRect(Rect.fromLTWH((w - boxW) / 2, 6, boxW, boxH), line);
    canvas.drawRect(Rect.fromLTWH((w - boxW) / 2, h - 6 - boxH, boxW, boxH), line);
    final smallW = w * 0.26, smallH = h * 0.05;
    canvas.drawRect(Rect.fromLTWH((w - smallW) / 2, 6, smallW, smallH), line);
    canvas.drawRect(Rect.fromLTWH((w - smallW) / 2, h - 6 - smallH, smallW, smallH), line);
  }

  @override
  bool shouldRepaint(_PitchPainter old) => old.lineColor != lineColor;
}

// ---------------------------------------------------------------------------
// Head to head
// ---------------------------------------------------------------------------

class H2HTab extends ConsumerWidget {
  const H2HTab({super.key, required this.match});
  final MatchSummary match;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = match;
    final key = (sport: m.sport, home: m.home.id, away: m.away.id);
    final async = ref.watch(h2hProvider(key));
    final l = context.l;
    return TabScroll(
      child: AsyncBody(
        value: async,
        onRetry: () => ref.invalidate(h2hProvider(key)),
        data: (f) {
          final past = f.data.where((x) => x.id != m.id && x.status.isFinished).toList();
          var hw = 0, aw = 0, d = 0, hg = 0, ag = 0;
          for (final x in past) {
            final hs = x.home.id == m.home.id ? (x.homeScore ?? 0) : (x.awayScore ?? 0);
            final as = x.home.id == m.home.id ? (x.awayScore ?? 0) : (x.homeScore ?? 0);
            hg += hs;
            ag += as;
            final homeWinner = x.home.id == m.home.id ? x.home.winner : x.away.winner;
            final awayWinner = x.home.id == m.home.id ? x.away.winner : x.home.winner;
            if (homeWinner == true) {
              hw++;
            } else if (awayWinner == true) {
              aw++;
            } else {
              d++;
            }
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            TeamLogo(m.home.logo, size: 30),
                            Expanded(
                              child: StatTile(value: '$hw', label: l('wins'), color: context.sc.accent),
                            ),
                            Expanded(
                              child: StatTile(value: '$d', label: l('draws')),
                            ),
                            Expanded(
                              child: StatTile(value: '$aw', label: l('wins'), color: const Color(0xFF60A5FA)),
                            ),
                            TeamLogo(m.away.logo, size: 30),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _SplitBar(a: hw, b: d, c: aw),
                        const SizedBox(height: 12),
                        Text('${l('goals')}  $hg - $ag', style: context.tt.labelLarge),
                      ],
                    ),
                  ),
                ),
              ).entrance(0),
              SectionHeader(l('recentForm')),
              _RecentForm(team: m.home),
              _RecentForm(team: m.away),
              SectionHeader(l('previousMeetings')),
              if (past.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(child: Text(l('noData'))),
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (final (i, x) in past.indexed) ...[
                          if (i > 0) Divider(height: 1, color: context.sc.outline.withValues(alpha: 0.6)),
                          MatchRow(match: x, showDate: true, showLeague: true),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _SplitBar extends StatelessWidget {
  const _SplitBar({required this.a, required this.b, required this.c});
  final int a, b, c;

  @override
  Widget build(BuildContext context) {
    if (a + b + c == 0) return const SizedBox.shrink();
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 8,
        child: Row(
          children: [
            if (a > 0)
              Expanded(
                flex: a,
                child: Container(color: context.sc.accent),
              ),
            if (b > 0)
              Expanded(
                flex: b,
                child: Container(color: context.sc.draw),
              ),
            if (c > 0)
              Expanded(
                flex: c,
                child: Container(color: const Color(0xFF60A5FA)),
              ),
          ],
        ),
      ),
    ).animate().fadeIn(duration: 300.ms).scaleX(begin: 0.2, curve: Curves.easeOutCubic);
  }
}

/// Last results of a team as W/D/L chips.
String formFromMatches(int teamId, List<MatchSummary> matches) {
  final buf = StringBuffer();
  for (final x in matches.where((m) => m.status.isFinished).take(5).toList().reversed) {
    final isHome = x.home.id == teamId;
    final me = isHome ? x.home : x.away;
    final other = isHome ? x.away : x.home;
    if (me.winner == true) {
      buf.write('W');
    } else if (other.winner == true) {
      buf.write('L');
    } else {
      buf.write('D');
    }
  }
  return buf.toString();
}

class _RecentForm extends ConsumerWidget {
  const _RecentForm({required this.team});
  final TeamRef team;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(teamMatchesProvider((team: team.id, upcoming: false)));
    final form = async.value == null ? null : formFromMatches(team.id, async.value!.data);
    return ListTile(
      onTap: () => context.push('/team/${team.id}', extra: team),
      leading: TeamLogo(team.logo, size: 26),
      title: Text(team.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: form == null
          ? const SizedBox(width: 90, child: LinearProgressIndicator(minHeight: 2))
          : FormStrip(form, size: 20),
    );
  }
}
