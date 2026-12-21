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

/// Ticket-shaped match card: teams and scores on the left, a perforated
/// tear line, and a stub on the right with the time or live minute.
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
    final l = context.l;
    final settings = ref.watch(settingsProvider);
    final fmt = Fmt(context, settings);
    final fav = ref.watch(isFavouriteProvider((type: FavType.match, sport: m.sport, id: m.id)));
    final live = m.status.isLive;

    if (m.away.name.isEmpty) {
      return Panel(
        padding: EdgeInsets.zero,
        child: MatchRow(match: m, showLeague: widget.showLeague),
      );
    }

    final homeWin = m.home.winner == true || (m.status.isFinished && (m.homeScore ?? 0) > (m.awayScore ?? 0));
    final awayWin = m.away.winner == true || (m.status.isFinished && (m.awayScore ?? 0) > (m.homeScore ?? 0));

    Widget line(TeamRef t, int? score, int red, bool win, int? pen) {
      final dim = m.status.isFinished && !win;
      return Row(
        children: [
          TeamLogo(t.logo, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              t.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.tt.bodyMedium!.copyWith(
                fontWeight: win ? FontWeight.w700 : FontWeight.w600,
                color: dim ? sc.muted : null,
              ),
            ),
          ),
          if (settings.showCards && red > 0) ...[
            Container(
              width: 8,
              height: 11,
              margin: const EdgeInsetsDirectional.only(start: 6, end: 2),
              decoration: BoxDecoration(color: sc.redCard, borderRadius: BorderRadius.circular(1.5)),
            ),
            if (red > 1) Text('$red', style: context.tt.labelSmall),
          ],
          if (pen != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 6),
              child: Text('($pen)', style: context.tt.labelSmall),
            ),
          const SizedBox(width: 8),
          SizedBox(
            width: 26,
            child: m.status.hasScore
                ? AnimatedSwitcher(
                    duration: const Duration(milliseconds: 400),
                    transitionBuilder: (c, a) => SlideTransition(
                      position: Tween(
                        begin: const Offset(0, -0.6),
                        end: Offset.zero,
                      ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)),
                      child: FadeTransition(opacity: a, child: c),
                    ),
                    child: Text(
                      '${score ?? 0}',
                      key: ValueKey(score),
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontFamily: AppTheme.scoreFont,
                        fontSize: 22,
                        height: 1,
                        fontWeight: FontWeight.w700,
                        color: live ? sc.accent : (dim ? sc.muted : context.tt.bodyMedium!.color),
                      ),
                    ),
                  )
                : null,
          ),
        ],
      );
    }

    final stub = SizedBox(
      width: 74,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (live) ...[
            LiveTag(label: statusLabel(l, m.status)),
          ] else if (m.status.isScheduled) ...[
            Text(
              fmt.time(m.kickoff),
              style: TextStyle(
                fontFamily: AppTheme.scoreFont,
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: context.tt.bodyMedium!.color,
              ),
            ),
            Text(fmt.dayMonth(m.kickoff), style: context.tt.labelSmall),
          ] else ...[
            Text(statusLabel(l, m.status), style: context.tt.labelLarge!.copyWith(color: sc.muted)),
            if (m.status.wentToPenalties) Text(l('penalties'), style: context.tt.labelSmall),
          ],
          if (fav) ...[const SizedBox(height: 4), const Icon(Icons.star_rounded, size: 14, color: Color(0xFFFFB547))],
        ],
      ),
    );

    Widget card = Pressable(
      onTap: () => context.push(matchRoute(m), extra: m),
      onLongPress: () => ref.read(favouritesControllerProvider).toggleMatch(m),
      scale: 0.985,
      child: CustomPaint(
        painter: _TicketPainter(
          fill: sc.glass,
          border: live ? sc.accent.withValues(alpha: 0.45) : sc.glassBorder,
          shadow: sc.shadow,
          glow: live ? sc.accent.withValues(alpha: 0.12) : null,
          perforation: sc.subtle.withValues(alpha: 0.6),
          stubWidth: 74,
          rtl: Directionality.of(context) == TextDirection.rtl,
        ),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 0, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.showLeague) ...[
                      Text(
                        m.league.name.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.tt.labelSmall!.copyWith(letterSpacing: 0.8),
                      ),
                      const SizedBox(height: 6),
                    ],
                    line(m.home, m.homeScore, m.homeRed, homeWin, m.penalties?.home),
                    const SizedBox(height: 8),
                    line(m.away, m.awayScore, m.awayRed, awayWin, m.penalties?.away),
                    if (live && m.status.elapsed != null) ...[
                      const SizedBox(height: 10),
                      MatchProgress(minute: m.status.elapsed!),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              stub,
            ],
          ),
        ),
      ),
    );
    if (_flash == 0) return card;
    return card
        .animate(key: ValueKey(_flash))
        .shake(hz: 3, rotation: 0.008, duration: 500.ms)
        .tint(color: sc.accent.withValues(alpha: 0.25), duration: 300.ms)
        .then(delay: 900.ms)
        .tint(begin: 1, end: 0, color: sc.accent.withValues(alpha: 0.25), duration: 600.ms);
  }
}

/// Draws the ticket: rounded body, half-circle notches top and bottom at the
/// tear line, and a dashed perforation.
class _TicketPainter extends CustomPainter {
  _TicketPainter({
    required this.fill,
    required this.border,
    required this.shadow,
    required this.perforation,
    required this.stubWidth,
    required this.rtl,
    this.glow,
  });

  final Color fill;
  final Color border;
  final Color shadow;
  final Color perforation;
  final Color? glow;
  final double stubWidth;
  final bool rtl;

  Path _shape(Size size) {
    const r = 14.0, notch = 7.0;
    final x = rtl ? stubWidth : size.width - stubWidth;
    final body = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(r)));
    final holes = Path()
      ..addOval(Rect.fromCircle(center: Offset(x, 0), radius: notch))
      ..addOval(Rect.fromCircle(center: Offset(x, size.height), radius: notch));
    return Path.combine(PathOperation.difference, body, holes);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = _shape(size);
    canvas.drawShadow(path, shadow, 6, false);
    canvas.drawPath(path, Paint()..color = fill);
    if (glow != null) {
      final rect = Offset.zero & size;
      canvas.drawPath(
        path,
        Paint()
          ..shader = RadialGradient(
            center: Alignment(rtl ? -0.9 : 0.9, 0),
            radius: 1.2,
            colors: [glow!, glow!.withValues(alpha: 0)],
          ).createShader(rect),
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    final x = rtl ? stubWidth : size.width - stubWidth;
    final dash = Paint()
      ..color = perforation
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    for (var y = 12.0; y < size.height - 10; y += 7) {
      canvas.drawLine(Offset(x, y), Offset(x, y + 3), dash);
    }
  }

  @override
  bool shouldRepaint(_TicketPainter old) =>
      old.fill != fill || old.border != border || old.glow != glow || old.rtl != rtl || old.perforation != perforation;
}

/// Hero card for live matches: floodlit panel, big scoreboard digits and a
/// glowing progress line.
class FeaturedMatchCard extends ConsumerWidget {
  const FeaturedMatchCard({super.key, required this.match});
  final MatchSummary match;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = match;
    final l = context.l;
    final sc = context.sc;
    final showCards = ref.watch(settingsProvider.select((s) => s.showCards));

    Widget team(TeamRef t, int red) => Expanded(
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: sc.surfaceHigh,
              border: Border.all(color: sc.glassBorder),
              boxShadow: [BoxShadow(color: sc.accent.withValues(alpha: 0.12), blurRadius: 18)],
            ),
            child: TeamLogo(t.logo, size: 44),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.titleSmall),
              ),
              if (showCards && red > 0)
                Container(
                  width: 8,
                  height: 11,
                  margin: const EdgeInsetsDirectional.only(start: 5),
                  decoration: BoxDecoration(color: sc.redCard, borderRadius: BorderRadius.circular(1.5)),
                ),
            ],
          ),
        ],
      ),
    );

    final digits = TextStyle(
      fontFamily: AppTheme.scoreFont,
      fontSize: 50,
      height: 1,
      fontWeight: FontWeight.w700,
      color: context.tt.bodyMedium!.color,
      shadows: [Shadow(color: sc.accent.withValues(alpha: 0.45), blurRadius: 18)],
    );

    return Panel(
      lit: true,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      onTap: () => context.push(matchRoute(m), extra: m),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              NetImage(m.league.logo, size: 16, fallback: Icons.emoji_events_outlined),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  m.league.name.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.tt.labelSmall!.copyWith(letterSpacing: 0.8),
                ),
              ),
              if (m.status.isLive) LiveTag(label: statusLabel(l, m.status)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              team(m.home, m.homeRed),
              SizedBox(
                width: 112,
                height: 64,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('${m.homeScore ?? 0}', style: digits),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            '–',
                            style: digits.copyWith(color: sc.subtle, shadows: const []),
                          ),
                        ),
                        Text('${m.awayScore ?? 0}', style: digits),
                      ],
                    ),
                  ),
                ),
              ),
              team(m.away, m.awayRed),
            ],
          ),
          if (m.status.isLive && m.status.elapsed != null) ...[
            const SizedBox(height: 14),
            MatchProgress(minute: m.status.elapsed!),
          ],
        ],
      ),
    );
  }
}

/// Matches of one competition: a header row followed by ticket cards (or a
/// compact list when "compact cards" is on).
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
            padding: const EdgeInsetsDirectional.fromSTEB(2, 12, 0, 8),
            child: Row(
              children: [
                GestureDetector(
                  onTap: widget.onHeaderTap,
                  child: NetImage(lg.logo, size: 24, fallback: Icons.emoji_events_outlined),
                ),
                const SizedBox(width: 10),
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
                if (liveCount > 0)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: LiveTag(label: '$liveCount'),
                  )
                else
                  Text('${widget.matches.length}', style: context.tt.labelMedium!.copyWith(color: sc.subtle)),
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
              ? Panel(
                  padding: const EdgeInsets.symmetric(vertical: 4),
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
                        padding: const EdgeInsets.only(bottom: 10),
                        child: MatchCard(key: ValueKey(m.id), match: m, showLeague: false),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}
