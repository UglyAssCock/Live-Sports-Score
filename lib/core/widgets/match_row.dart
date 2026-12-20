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

/// Card grouping matches of one competition, collapsible.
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
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 4, 10),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: widget.onHeaderTap,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        NetImage(lg.logo, size: 22, fallback: Icons.emoji_events_outlined),
                        const SizedBox(width: 10),
                      ],
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: widget.onHeaderTap,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(lg.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.titleSmall),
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
                    const SizedBox(width: 4),
                  ] else
                    Text('${widget.matches.length}', style: context.tt.labelMedium!.copyWith(color: sc.subtle)),
                  AnimatedRotation(
                    turns: _expanded ? 0 : -0.25,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(Icons.expand_more_rounded, color: sc.muted),
                  ),
                  const SizedBox(width: 6),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _expanded
                ? Column(
                    children: [
                      for (final m in widget.matches) ...[
                        Divider(height: 1, indent: 12, endIndent: 12, color: sc.outline.withValues(alpha: 0.6)),
                        MatchRow(key: ValueKey(m.id), match: m),
                      ],
                    ],
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}
