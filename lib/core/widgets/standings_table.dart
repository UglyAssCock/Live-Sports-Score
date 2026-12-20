import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../data/models/models.dart';
import '../l10n/strings.dart';
import 'common.dart';

/// Colour for a standings description ("Promotion - Champions League ...").
/// Same description -> same colour; the legend explains each one.
Color zoneColor(String description) {
  final d = description.toLowerCase();
  if (d.contains('relegation') && (d.contains('play') || d.contains('round'))) return const Color(0xFFF97316);
  if (d.contains('relegation')) return const Color(0xFFEF4444);
  if (d.contains('champions league') ||
      d.contains('libertadores') ||
      d.contains('caf champions') ||
      d.contains('afc champions')) {
    return const Color(0xFF3B82F6);
  }
  if (d.contains('europa league') || d.contains('sudamericana') || d.contains('confederation')) {
    return const Color(0xFFF59E0B);
  }
  if (d.contains('conference league')) return const Color(0xFF14B8A6);
  if (d.contains('play') || d.contains('final series') || d.contains('championship round')) {
    return const Color(0xFFA855F7);
  }
  if (d.contains('promotion') ||
      d.contains('next round') ||
      d.contains('qualif') ||
      d.contains('knockout') ||
      d.contains('round of')) {
    return const Color(0xFF22C55E);
  }
  return const Color(0xFF64748B);
}

class StandingsTable extends StatelessWidget {
  const StandingsTable({
    super.key,
    required this.groups,
    this.highlightTeamIds = const {},
    this.sport = Sport.football,
    this.shrinkWrap = false,
    this.header,
  });

  final List<StandingGroup> groups;
  final Set<int> highlightTeamIds;
  final Sport sport;
  final bool shrinkWrap;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    if (groups.isEmpty || groups.every((g) => g.rows.isEmpty)) {
      return EmptyState(icon: Icons.table_rows_outlined, title: l('noStandings'));
    }
    final descriptions = <String>{
      for (final g in groups)
        for (final r in g.rows)
          if (r.description != null && r.description!.trim().isNotEmpty) r.description!.trim(),
    };
    final showDraws = sport == Sport.football || sport == Sport.handball || sport == Sport.rugby;
    final children = <Widget>[
      ?header,
      for (final g in groups) ...[
        if (groups.length > 1 || g.name.isNotEmpty) SectionHeader(g.name.isEmpty ? l('table') : g.name),
        _HeaderRow(showDraws: showDraws, football: sport == Sport.football),
        for (final (i, r) in g.rows.indexed)
          _Row(
                row: r,
                highlight: highlightTeamIds.contains(r.team.id),
                showDraws: showDraws,
                football: sport == Sport.football,
              )
              .animate(delay: (math(i) * 18).ms)
              .fadeIn(duration: 220.ms)
              .slideX(begin: 0.03, duration: 260.ms, curve: Curves.easeOut),
      ],
      if (descriptions.isNotEmpty) _Legend(descriptions: descriptions.toList()),
      const SizedBox(height: 24),
    ];
    return ListView(
      shrinkWrap: shrinkWrap,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      padding: EdgeInsets.zero,
      children: children,
    );
  }

  static int math(int i) => i > 20 ? 20 : i;
}

TextStyle _num(BuildContext c, {bool bold = false, Color? color}) => TextStyle(
  fontFamily: AppTheme.scoreFont,
  fontSize: 15,
  fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
  color: color ?? c.tt.bodyMedium!.color,
);

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({required this.showDraws, required this.football});
  final bool showDraws;
  final bool football;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final st = context.tt.labelSmall;
    Widget c(String t, double w) => SizedBox(
      width: w,
      child: Text(t, textAlign: TextAlign.center, style: st),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
      child: Row(
        children: [
          SizedBox(
            width: 30,
            child: Text('#', style: st, textAlign: TextAlign.center),
          ),
          Expanded(child: Text(l('team'), style: st)),
          c(l('col_p'), 28),
          c(l('col_w'), 26),
          if (showDraws) c(l('col_d'), 26),
          c(l('col_l'), 26),
          c(football ? l('col_gd') : '+/-', 36),
          c(l('col_pts'), 34),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.row, required this.highlight, required this.showDraws, required this.football});
  final StandingRow row;
  final bool highlight;
  final bool showDraws;
  final bool football;

  @override
  Widget build(BuildContext context) {
    final sc = context.sc;
    final zone = row.description == null || row.description!.trim().isEmpty ? null : zoneColor(row.description!);
    Widget c(String t, double w, {bool bold = false, Color? color}) => SizedBox(
      width: w,
      child: Text(
        t,
        textAlign: TextAlign.center,
        style: _num(context, bold: bold, color: color),
      ),
    );
    return InkWell(
      onTap: football && row.team.id != 0 ? () => context.push('/team/${row.team.id}', extra: row.team) : null,
      child: Container(
        color: highlight ? sc.accent.withValues(alpha: context.isDark ? 0.12 : 0.10) : null,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Row(
          children: [
            SizedBox(
              width: 30,
              child: Row(
                children: [
                  Container(
                    width: 3,
                    height: 22,
                    decoration: BoxDecoration(
                      color: zone ?? Colors.transparent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '${row.rank}',
                      textAlign: TextAlign.center,
                      style: _num(context, color: sc.muted),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            TeamLogo(row.team.logo, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    row.team.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.tt.bodyMedium!.copyWith(fontWeight: highlight ? FontWeight.w700 : FontWeight.w500),
                  ),
                  if (row.form != null && row.form!.isNotEmpty)
                    Padding(padding: const EdgeInsets.only(top: 3), child: FormStrip(row.form, size: 12)),
                ],
              ),
            ),
            c('${row.played}', 28),
            c('${row.win}', 26),
            if (showDraws) c('${row.draw}', 26),
            c('${row.lose}', 26),
            c(row.goalDiff > 0 ? '+${row.goalDiff}' : '${row.goalDiff}', 36, color: sc.muted),
            c('${row.points}', 34, bold: true),
          ],
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.descriptions});
  final List<String> descriptions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.l('legend').toUpperCase(), style: context.tt.labelSmall!.copyWith(letterSpacing: 1.1)),
        const SizedBox(height: 8),
        for (final d in descriptions)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 3),
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(color: zoneColor(d), borderRadius: BorderRadius.circular(3)),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(d, style: context.tt.bodySmall)),
              ],
            ),
          ),
      ],
    ),
  );
}
