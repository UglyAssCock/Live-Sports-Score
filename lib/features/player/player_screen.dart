import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../core/l10n/strings.dart';
import '../../core/widgets/banner_ad_slot.dart';
import '../../core/widgets/common.dart';
import '../../data/models/models.dart';
import '../../data/repositories/providers.dart';
import '../../services/app_info.dart';
import '../favourites/favourites_controller.dart';
import '../match/match_tabs.dart' show RatingBadge;

class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({super.key, required this.id});
  final int id;

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  int? _season;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final seasonsAsync = ref.watch(playerSeasonsProvider(widget.id));
    final seasons = seasonsAsync.value ?? const <int>[];
    final season = _season ?? (seasons.isEmpty ? null : seasons.first);

    if (season == null) {
      return Scaffold(
        appBar: AppBar(),
        body: seasonsAsync.hasError
            ? ErrorState(error: seasonsAsync.error!, onRetry: () => ref.invalidate(playerSeasonsProvider(widget.id)))
            : seasonsAsync.isLoading
            ? const GenericSkeleton()
            : EmptyState(icon: Icons.person_off_outlined, title: l('noData')),
      );
    }

    final key = (id: widget.id, season: season);
    final async = ref.watch(playerProvider(key));
    final p = async.value?.data;
    final fav = ref.watch(isFavouriteProvider((type: FavType.player, sport: Sport.football, id: widget.id)));
    final mainTeam = p == null || p.stats.isEmpty
        ? null
        : p.stats.reduce((a, b) => (a.appearances ?? 0) >= (b.appearances ?? 0) ? a : b).team;

    return Scaffold(
      bottomNavigationBar: const BannerAdSlot(),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(playerProvider(key)),
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              pinned: true,
              expandedHeight: 230,
              title: Text(p?.name ?? ''),
              actions: [
                if (p != null)
                  FavouriteStar(
                    active: fav,
                    onToggle: () => ref
                        .read(favouritesControllerProvider)
                        .togglePlayer(id: p.id, name: p.name, photo: p.photo, team: mainTeam?.name),
                  ),
                if (p != null)
                  IconButton(
                    tooltip: l('share'),
                    icon: const Icon(Icons.ios_share_rounded),
                    onPressed: () => shareText(
                      [p.fullName, mainTeam?.name, p.position].whereType<String>().join(' · '),
                      ref.read(packageInfoProvider),
                    ),
                  ),
              ],
              flexibleSpace: FlexibleSpaceBar(
                collapseMode: CollapseMode.parallax,
                background: p == null ? null : _Header(player: p, team: mainTeam),
              ),
            ),
            if (p == null)
              SliverFillRemaining(
                child: async.hasError
                    ? ErrorState(error: async.error!, onRetry: () => ref.invalidate(playerProvider(key)))
                    : const GenericSkeleton(),
              )
            else ...[
              SliverToBoxAdapter(child: _Facts(player: p)),
              SliverToBoxAdapter(
                child: SectionHeader(
                  l('seasonStats'),
                  trailing: PopupMenuButton<int>(
                    initialValue: season,
                    onSelected: (s) => setState(() => _season = s),
                    itemBuilder: (_) => [for (final s in seasons) PopupMenuItem(value: s, child: Text('$s'))],
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('$season', style: context.tt.labelLarge!.copyWith(color: context.sc.accent)),
                        Icon(Icons.arrow_drop_down_rounded, color: context.sc.accent),
                      ],
                    ),
                  ),
                ),
              ),
              if (p.stats.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(child: Text(l('noData'))),
                  ),
                )
              else
                SliverList.builder(
                  itemCount: p.stats.length,
                  itemBuilder: (_, i) =>
                      _SeasonCard(stat: p.stats[i], goalkeeper: p.position == 'Goalkeeper').entrance(i),
                ),
              SliverToBoxAdapter(child: _Career(id: widget.id)),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.player, required this.team});
  final PlayerProfile player;
  final TeamRef? team;

  @override
  Widget build(BuildContext context) {
    final p = player;
    final l = context.l;
    final sc = context.sc;
    final top = MediaQuery.paddingOf(context).top + kToolbarHeight;
    final posKey = 'pos_${p.position}';
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            sc.accent.withValues(alpha: context.isDark ? 0.12 : 0.09),
            sc.background,
          ],
        ),
      ),
      padding: EdgeInsets.fromLTRB(16, top - 4, 16, 16),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: sc.accent, width: 2),
                ),
                child: NetImage(p.photo, size: 92, circle: true, fit: BoxFit.cover, fallback: Icons.person_rounded),
              ).animate().scaleXY(begin: 0.8, duration: 450.ms, curve: Curves.easeOutBack).fadeIn(),
              if (p.number != null)
                PositionedDirectional(
                  end: -4,
                  bottom: -2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: sc.accent, borderRadius: BorderRadius.circular(8)),
                    child: Text(
                      '${p.number}',
                      style: TextStyle(
                        fontFamily: AppTheme.scoreFont,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: sc.onAccent,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.fullName, style: context.tt.titleLarge, maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 6),
                if (team != null)
                  Pressable(
                    onTap: () => context.push('/team/${team!.id}', extra: team),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TeamLogo(team!.logo, size: 18),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(team!.name, style: context.tt.labelLarge, overflow: TextOverflow.ellipsis),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 4),
                Text(
                  [
                    if (p.position != null) (l(posKey) == posKey ? p.position! : l(posKey)),
                    p.nationality,
                  ].whereType<String>().join(' · '),
                  style: context.tt.bodySmall,
                ),
                if (p.injured)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        Icon(Icons.healing_rounded, size: 14, color: sc.loss),
                        const SizedBox(width: 4),
                        Text(l('injured'), style: context.tt.labelSmall!.copyWith(color: sc.loss)),
                      ],
                    ),
                  ),
              ],
            ).animate().fadeIn(duration: 300.ms).slideX(begin: 0.05),
          ),
        ],
      ),
    );
  }
}

class _Facts extends StatelessWidget {
  const _Facts({required this.player});
  final PlayerProfile player;

  @override
  Widget build(BuildContext context) {
    final p = player;
    final l = context.l;
    final facts = <(String, String)>[
      if (p.age != null) (l('age'), l('years', {'n': p.age})),
      if (p.nationality != null) (l('nationality'), p.nationality!),
      if (p.height != null) (l('height'), p.height!),
      if (p.weight != null) (l('weight'), p.weight!),
      if (p.birthDate != null) (l('born'), [p.birthDate, p.birthPlace].whereType<String>().join(', ')),
      if (p.number != null) (l('shirtNumber'), '${p.number}'),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            runSpacing: 12,
            children: [
              for (final (i, f) in facts.indexed)
                FractionallySizedBox(
                  widthFactor: f.$1 == l('born') ? 1 : 0.5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(f.$1, style: context.tt.labelSmall),
                      const SizedBox(height: 2),
                      Text(f.$2, style: context.tt.titleSmall),
                    ],
                  ).entrance(i),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SeasonCard extends StatelessWidget {
  const _SeasonCard({required this.stat, required this.goalkeeper});
  final PlayerSeasonStat stat;
  final bool goalkeeper;

  @override
  Widget build(BuildContext context) {
    final s = stat;
    final l = context.l;
    final tiles = <(String, String)>[
      (l('appearances'), '${s.appearances ?? 0}'),
      if (!goalkeeper) (l('goals'), '${s.goals ?? 0}'),
      if (!goalkeeper) (l('assists'), '${s.assists ?? 0}'),
      if (goalkeeper) (l('saves'), '${s.saves ?? 0}'),
      if (goalkeeper) (l('goalsConceded'), '${s.conceded ?? 0}'),
      (l('minutes'), '${s.minutes ?? 0}'),
      if (s.shots != null) (l('shots'), '${s.shots} (${s.shotsOn ?? 0})'),
      if (s.passAccuracy != null) (l('passAccuracy'), '${s.passAccuracy}%'),
      if (s.keyPasses != null) (l('keyPasses'), '${s.keyPasses}'),
      (l('yellowCards'), '${s.yellow ?? 0}'),
      (l('redCards'), '${s.red ?? 0}'),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  NetImage(s.league?.logo, size: 22, fallback: Icons.emoji_events_outlined),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.league?.name ?? '',
                          style: context.tt.titleSmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (s.team != null) Text(s.team!.name, style: context.tt.bodySmall),
                      ],
                    ),
                  ),
                  if (s.rating != null) RatingBadge(s.rating!),
                ],
              ),
              const SizedBox(height: 12),
              GridView.count(
                crossAxisCount: 4,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                childAspectRatio: 1.1,
                children: [for (final t in tiles) StatTile(value: t.$2, label: t.$1)],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Career extends ConsumerWidget {
  const _Career({required this.id});
  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(playerCareerProvider(id));
    final career = async.value?.data;
    if (career == null || career.isEmpty) return const SizedBox.shrink();
    final l = context.l;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(l('career')),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Card(
            child: Column(
              children: [
                for (final (i, c) in career.indexed)
                  ListTile(
                    onTap: () => context.push('/team/${c.team.id}', extra: c.team),
                    leading: TeamLogo(c.team.logo, size: 30),
                    title: Text(c.team.name),
                    subtitle: Text(
                      c.seasons.isEmpty
                          ? ''
                          : (c.seasons.length == 1 ? '${c.seasons.first}' : '${c.seasons.last} – ${c.seasons.first}'),
                    ),
                    trailing: Text('${c.seasons.length}', style: context.tt.labelMedium),
                  ).entrance(i),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
