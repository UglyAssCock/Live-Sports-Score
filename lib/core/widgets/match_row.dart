import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../data/models/models.dart';
import '../../data/repositories/providers.dart';
import '../../features/favourites/favourites_controller.dart';
import '../../features/settings/app_settings.dart';
import '../l10n/strings.dart';
import '../utils/formatters.dart';
import 'common.dart';
import 'glass.dart';

String matchRoute(MatchSummary m) => '/match/${m.sport.proxyPath}/${m.id}';

/// One match inside a competition card. Live matches get a red edge, the
/// running minute and a flash when the score changes.
class MatchRow extends ConsumerStatefulWidget {
  const MatchRow({super.key, required this.match, this.showLeague = false, this.showDate = false});

  final MatchSummary match;
  final bool showLeague;
  final bool showDate;

  @override
  ConsumerState<MatchRow> createState() => _MatchRowState();
}

class _MatchRowState extends ConsumerState<MatchRow> {
  int _flash = 0;

  @override
  void didUpdateWidget(MatchRow old) {
    super.didUpdateWidget(old);
    final o = old.match, n = widget.match;
    if (o.id == n.id && (o.homeScore != n.homeScore || o.awayScore != n.awayScore) && n.status.isLive) {
      _flash++;
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.match;
    final settings = ref.watch(settingsProvider);
    final fmt = Fmt(context, settings);
    final l = context.l;
    final sc = context.sc;
    final live = m.status.isLive;
    final fav = ref.watch(isFavouriteProvider((type: FavType.match, sport: m.sport, id: m.id)));
    final compact = settings.compactCards;
    final vPad = compact ? 7.0 : 10.0;

    final statusText = m.status.isScheduled ? fmt.time(m.kickoff) : statusLabel(l, m.status);
    final statusColor = live ? sc.live : (m.status.isScheduled ? context.tt.bodyMedium!.color : sc.muted);

    Widget teamLine(TeamRef t, int? score, int red, int yellow, bool winner, int? pen) {
      final dim = m.status.isFinished && !winner && t.winner == false;
      return Row(
        children: [
          TeamLogo(t.logo, size: compact ? 16 : 20),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              t.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.tt.bodyMedium!.copyWith(
                fontWeight: winner ? FontWeight.w700 : FontWeight.w500,
                color: dim ? sc.muted : null,
              ),
            ),
          ),
          if (settings.showCards && red > 0) ...[const SizedBox(width: 6), _CardIcon(color: sc.redCard, count: red)],
          if (settings.showCards && yellow > 0 && !compact) ...[
            const SizedBox(width: 4),
            _CardIcon(color: sc.yellowCard, count: yellow),
          ],
        ],
      );
    }

    final homeWin = m.home.winner == true || (m.status.isFinished && (m.homeScore ?? 0) > (m.awayScore ?? 0));
    final awayWin = m.away.winner == true || (m.status.isFinished && (m.awayScore ?? 0) > (m.homeScore ?? 0));

    final singleEvent = m.away.name.isEmpty; // F1 sessions

    final row = Pressable(
      onTap: () => context.push(matchRoute(m), extra: m),
      onLongPress: () => ref.read(favouritesControllerProvider).toggleMatch(m),
      scale: 0.985,
      child: Container(
        decoration: BoxDecoration(
          border: BorderDirectional(start: BorderSide(color: live ? sc.live : Colors.transparent, width: 3)),
        ),
        padding: EdgeInsetsDirectional.fromSTEB(11, vPad, 6, vPad),
        child: Row(
          children: [
            SizedBox(
              width: 50,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.showDate) Text(fmt.dayMonth(m.kickoff), style: context.tt.labelSmall),
                  Text(
                    statusText,
                    maxLines: 1,
                    style: context.tt.labelMedium!.copyWith(
                      color: statusColor,
                      fontWeight: live ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                  if (m.status.wentToExtraTime && !m.status.wentToPenalties && m.status.isFinished)
                    Text(l('st_AET'), style: context.tt.labelSmall),
                ],
              ),
            ),
            Expanded(
              child: singleEvent
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          m.title ?? m.league.name,
                          style: context.tt.bodyMedium!.copyWith(fontWeight: FontWeight.w700),
                        ),
                        Text(m.home.name, style: context.tt.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (widget.showLeague)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              m.league.name,
                              style: context.tt.labelSmall,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        teamLine(m.home, m.homeScore, m.homeRed, m.homeYellow, homeWin, m.penalties?.home),
                        SizedBox(height: compact ? 4 : 7),
                        teamLine(m.away, m.awayScore, m.awayRed, m.awayYellow, awayWin, m.penalties?.away),
                      ],
                    ),
            ),
            if (!singleEvent)
              SizedBox(
                width: 44,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _Score(
                      value: m.status.hasScore ? m.homeScore : null,
                      pen: m.penalties?.home,
                      bold: homeWin || live,
                      live: live,
                    ),
                    SizedBox(height: compact ? 4 : 7),
                    _Score(
                      value: m.status.hasScore ? m.awayScore : null,
                      pen: m.penalties?.away,
                      bold: awayWin || live,
                      live: live,
                    ),
                  ],
                ),
              ),
            if (fav)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 4),
                child: Icon(Icons.star_rounded, size: 14, color: const Color(0xFFFFC53D).withValues(alpha: 0.9)),
              )
            else
              const SizedBox(width: 18),
          ],
        ),
      ),
    );

    if (_flash == 0) return row;
    return row
        .animate(key: ValueKey(_flash))
        .tint(color: sc.accent.withValues(alpha: 0.22), duration: 300.ms)
        .then(delay: 900.ms)
        .tint(begin: 1, end: 0, color: sc.accent.withValues(alpha: 0.22), duration: 600.ms);
  }
}

class _Score extends StatelessWidget {
  const _Score({required this.value, required this.bold, required this.live, this.pen});
  final int? value;
  final int? pen;
  final bool bold;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontFamily: AppTheme.scoreFont,
      fontSize: 17,
      height: 1.15,
      fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
      color: live ? context.sc.live : (bold ? context.tt.bodyMedium!.color : context.sc.muted),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (pen != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 3),
            child: Text(
              '($pen)',
              style: style.copyWith(fontSize: 12, fontWeight: FontWeight.w600, color: context.sc.muted),
            ),
          ),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 350),
          transitionBuilder: (child, anim) => SlideTransition(
            position: Tween(
              begin: const Offset(0, -0.6),
              end: Offset.zero,
            ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutBack)),
            child: FadeTransition(opacity: anim, child: child),
          ),
          child: Text(value?.toString() ?? '', key: ValueKey(value), style: style),
        ),
      ],
    );
  }
}

class _CardIcon extends StatelessWidget {
  const _CardIcon({required this.color, required this.count});
  final Color color;
  final int count;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 11,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(1.5)),
      ),
      if (count > 1)
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 2),
          child: Text('$count', style: context.tt.labelSmall!.copyWith(fontSize: 10)),
        ),
    ],
  );
}

/// Score or kick-off time in the centre of a match card ("0:4", "8:40 PM").
class _CenterScore extends StatelessWidget {
  const _CenterScore({required this.match, required this.size});
  final MatchSummary match;
  final double size;

  @override
  Widget build(BuildContext context) {
    final m = match;
    final color = context.tt.bodyMedium!.color;
    if (!m.status.hasScore) {
      return Consumer(
        builder: (context, ref, _) => FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            Fmt(context, ref.watch(settingsProvider)).time(m.kickoff),
            style: TextStyle(
              fontFamily: AppTheme.scoreFont,
              fontSize: size * 0.62,
              fontWeight: FontWeight.w500,
              color: color,
            ),
          ),
        ),
      );
    }
    final style = TextStyle(
      fontFamily: AppTheme.scoreFont,
      fontSize: size,
      height: 1.1,
      fontWeight: FontWeight.w300,
      color: color,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    Widget n(int? v) => AnimatedSwitcher(
      duration: const Duration(milliseconds: 420),
      transitionBuilder: (child, anim) => SlideTransition(
        position: Tween(
          begin: const Offset(0, -0.5),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutBack)),
        child: FadeTransition(opacity: anim, child: child),
      ),
      child: Text('${v ?? 0}', key: ValueKey(v), style: style),
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          n(m.homeScore),
          Text(':', style: style),
          n(m.awayScore),
        ],
      ),
    );
  }
}

class _TeamColumn extends ConsumerWidget {
  const _TeamColumn({required this.team, required this.logo, this.caption, this.red = 0});
  final TeamRef team;
  final double logo;
  final String? caption;
  final int red;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showCards = ref.watch(settingsProvider.select((s) => s.showCards));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            TeamLogo(team.logo, size: logo),
            if (showCards && red > 0)
              PositionedDirectional(
                end: -6,
                top: -2,
                child: Container(
                  width: 11,
                  height: 15,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: context.sc.redCard, borderRadius: BorderRadius.circular(2.5)),
                  child: red > 1
                      ? Text(
                          '$red',
                          style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w700),
                        )
                      : null,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          team.name,
          maxLines: 2,
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
          style: context.tt.labelLarge!.copyWith(fontWeight: FontWeight.w500, height: 1.2),
        ),
        if (caption != null) ...[
          const SizedBox(height: 2),
          Text(caption!, style: context.tt.labelSmall!.copyWith(color: context.sc.subtle)),
        ],
      ],
    );
  }
}

/// Status line under the score: live tag, minute, FT/AET/pens or the date.
Widget _statusUnder(BuildContext context, WidgetRef ref, MatchSummary m, {bool showDate = true}) {
  final l = context.l;
  final sc = context.sc;
  final fmt = Fmt(context, ref.watch(settingsProvider));
  if (m.status.isLive) return LiveTag(label: statusLabel(l, m.status));
  final parts = <String>[
    if (m.status.isScheduled && showDate) '${fmt.weekdayShort(m.kickoff.toLocal())} ${fmt.dayMonth(m.kickoff)}',
    if (!m.status.isScheduled) statusLabel(l, m.status),
    if (m.penalties != null && m.status.wentToPenalties) '${l('penalties')} ${m.penalties!.home}-${m.penalties!.away}',
  ];
  return Text(
    parts.join(' · '),
    textAlign: TextAlign.center,
    style: context.tt.labelSmall!.copyWith(color: sc.subtle),
  );
}

/// Template-style match card: competition on top, teams left/right, big
/// score or kick-off time in the middle.
class MatchCard extends ConsumerStatefulWidget {
  const MatchCard({super.key, required this.match, this.showLeague = true});
  final MatchSummary match;
  final bool showLeague;

  @override
  ConsumerState<MatchCard> createState() => _MatchCardState();
}

class _MatchCardState extends ConsumerState<MatchCard> {
  int _flash = 0;

  @override
  void didUpdateWidget(MatchCard old) {
    super.didUpdateWidget(old);
    final o = old.match, n = widget.match;
    if (o.id == n.id && (o.homeScore != n.homeScore || o.awayScore != n.awayScore) && n.status.isLive) _flash++;
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.match;
    final sc = context.sc;
    final fav = ref.watch(isFavouriteProvider((type: FavType.match, sport: m.sport, id: m.id)));

    if (m.away.name.isEmpty) {
      // Single-entrant events (F1 sessions, …) use the compact row.
      return GlassCard(
        padding: EdgeInsets.zero,
        child: MatchRow(match: m, showLeague: widget.showLeague),
      );
    }

    Widget card = GlassCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      highlight: m.status.isLive,
      onTap: () => context.push(matchRoute(m), extra: m),
      child: Column(
        children: [
          Row(
            children: [
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  widget.showLeague ? [m.league.name, ?m.league.round].join(' · ') : (m.league.round ?? ''),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.tt.labelSmall!.copyWith(color: sc.muted),
                ),
              ),
              SizedBox(
                width: 16,
                child: fav ? const Icon(Icons.star_rounded, size: 15, color: Color(0xFFFFC53D)) : null,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _TeamColumn(team: m.home, logo: 42, red: m.homeRed),
              ),
              SizedBox(
                width: 112,
                child: Column(
                  children: [
                    const SizedBox(height: 4),
                    SizedBox(
                      height: 40,
                      child: Center(child: _CenterScore(match: m, size: 32)),
                    ),
                    const SizedBox(height: 6),
                    _statusUnder(context, ref, m),
                  ],
                ),
              ),
              Expanded(
                child: _TeamColumn(team: m.away, logo: 42, red: m.awayRed),
              ),
            ],
          ),
        ],
      ),
    );
    card = GestureDetector(onLongPress: () => ref.read(favouritesControllerProvider).toggleMatch(m), child: card);
    if (_flash == 0) return card;
    return card
        .animate(key: ValueKey(_flash))
        .shake(hz: 3, rotation: 0.01, duration: 500.ms)
        .tint(color: sc.accent.withValues(alpha: 0.25), duration: 300.ms)
        .then(delay: 900.ms)
        .tint(begin: 1, end: 0, color: sc.accent.withValues(alpha: 0.25), duration: 600.ms);
  }
}

/// Large featured card for the "Live now" carousel on Home.
class FeaturedMatchCard extends ConsumerWidget {
  const FeaturedMatchCard({super.key, required this.match});
  final MatchSummary match;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = match;
    final l = context.l;
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 14),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          GlassCard(
            highlight: true,
            padding: const EdgeInsets.fromLTRB(16, 26, 16, 26),
            onTap: () => context.push(matchRoute(m), extra: m),
            child: Row(
              children: [
                Expanded(
                  child: _TeamColumn(team: m.home, logo: 58, caption: l('atHome'), red: m.homeRed),
                ),
                SizedBox(
                  width: 120,
                  child: Column(
                    children: [
                      Text(
                        m.league.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.tt.labelSmall!.copyWith(color: context.sc.muted),
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        height: 56,
                        child: Center(child: _CenterScore(match: m, size: 48)),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _TeamColumn(team: m.away, logo: 58, caption: l('away'), red: m.awayRed),
                ),
              ],
            ),
          ),
          Positioned(
            top: -13,
            child: m.status.isLive ? LiveTag(label: l('live')) : NotchTag(child: Text(l('upNext'))),
          ),
          Positioned(
            bottom: -13,
            child: NotchTag(
              icon: Icons.schedule_rounded,
              child: Text(
                m.status.isLive || !m.status.isScheduled
                    ? statusLabel(l, m.status)
                    : Fmt(context, ref.watch(settingsProvider)).time(m.kickoff),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Matches of one competition: a collapsible header followed by the cards.
class CompetitionMatchesCard extends ConsumerStatefulWidget {
  const CompetitionMatchesCard({
    super.key,
    required this.league,
    required this.matches,
    this.initiallyExpanded = true,
    this.onHeaderTap,
  });

  final LeagueRef league;
  final List<MatchSummary> matches;
  final bool initiallyExpanded;
  final VoidCallback? onHeaderTap;

  @override
  ConsumerState<CompetitionMatchesCard> createState() => _CompetitionMatchesCardState();
}

class _CompetitionMatchesCardState extends ConsumerState<CompetitionMatchesCard> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final lg = widget.league;
    final liveCount = widget.matches.where((m) => m.status.isLive).length;
    final sc = context.sc;
    final compact = ref.watch(settingsProvider.select((s) => s.compactCards));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Pressable(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(6, 10, 0, 10),
            child: Row(
              children: [
                GestureDetector(
                  onTap: widget.onHeaderTap,
                  child: Container(
                    width: 34,
                    height: 34,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: context.isDark ? sc.glass : Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(color: sc.glassBorder),
                    ),
                    child: NetImage(lg.logo, size: 22, fallback: Icons.emoji_events_outlined),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GestureDetector(
                    onTap: widget.onHeaderTap,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${lg.name} (${widget.matches.length})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.tt.titleSmall,
                        ),
                        if (lg.country != null)
                          Row(
                            children: [
                              if (lg.flag != null) ...[NetImage(lg.flag, size: 11), const SizedBox(width: 5)],
                              Flexible(child: Text(lg.country!, style: context.tt.labelSmall, maxLines: 1)),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
                if (liveCount > 0) ...[
                  const LiveDot(size: 6),
                  Text('$liveCount', style: context.tt.labelMedium!.copyWith(color: sc.live)),
                  const SizedBox(width: 6),
                ],
                AnimatedRotation(
                  turns: _expanded ? 0 : -0.25,
                  duration: const Duration(milliseconds: 200),
                  child: Icon(Icons.expand_more_rounded, color: sc.muted),
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: !_expanded
              ? const SizedBox(width: double.infinity)
              : compact
              ? GlassCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  radius: 20,
                  child: Column(
                    children: [
                      for (final (i, m) in widget.matches.indexed) ...[
                        if (i > 0) Divider(height: 1, indent: 14, endIndent: 14, color: sc.outline),
                        MatchRow(key: ValueKey(m.id), match: m),
                      ],
                    ],
                  ),
                )
              : Column(
                  children: [
                    for (final m in widget.matches)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: MatchCard(key: ValueKey(m.id), match: m, showLeague: false),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}
