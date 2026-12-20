import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart' show ThemeX;
import '../../core/l10n/strings.dart';
import '../../core/utils/continents.dart';
import '../../core/widgets/common.dart';
import '../../data/models/models.dart';
import '../../data/repositories/providers.dart';
import '../favourites/favourites_controller.dart';
import '../home/home_state.dart';
import '../settings/app_settings.dart';

class CompetitionsScreen extends ConsumerStatefulWidget {
  const CompetitionsScreen({super.key});

  @override
  ConsumerState<CompetitionsScreen> createState() => _CompetitionsScreenState();
}

class _CompetitionsScreenState extends ConsumerState<CompetitionsScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    var sport = ref.watch(selectedSportProvider);
    if (!sport.available || !(sport == Sport.football || sport.isTeamGame)) sport = Sport.football;
    final async = ref.watch(leaguesProvider(sport));
    final animate = !ref.watch(settingsProvider.select((s) => s.reduceMotion));

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go('/');
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(l('competitions')),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(108),
            child: Column(
              children: [
                _SportChips(selected: sport),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                  child: TextField(
                    onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                    decoration: InputDecoration(
                      hintText: l('filterCompetitions'),
                      prefixIcon: const Icon(Icons.search_rounded),
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        body: RefreshIndicator(
          onRefresh: () async => ref.invalidate(leaguesProvider(sport)),
          child: AsyncBody(
            value: async,
            onRetry: () => ref.invalidate(leaguesProvider(sport)),
            data: (f) {
              final leagues = f.data;
              final filtered = _query.isEmpty
                  ? leagues
                  : leagues
                        .where(
                          (x) =>
                              x.league.name.toLowerCase().contains(_query) ||
                              (x.league.country ?? '').toLowerCase().contains(_query),
                        )
                        .toList();
              final popularIds = popularLeagueIds[sport] ?? const [];
              final popular = [for (final id in popularIds) ...leagues.where((x) => x.league.id == id)];
              // continent -> country -> leagues
              final byContinent = <Continent, Map<String, List<LeagueInfo>>>{};
              for (final x in filtered) {
                final country = x.league.country ?? 'World';
                ((byContinent[continentOf(country)] ??= {})[country] ??= []).add(x);
              }
              final favs = ref.watch(favouritesProvider).value ?? const [];
              final favLeagues = leagues
                  .where(
                    (x) =>
                        favs.any((f) => f.type == 'league' && f.entityId == x.league.id && f.sport == sport.proxyPath),
                  )
                  .toList();

              return ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  if (_query.isEmpty && favLeagues.isNotEmpty) ...[
                    SectionHeader(l('favourites')),
                    for (final (i, x) in favLeagues.indexed)
                      _LeagueTile(info: x, sport: sport).entrance(i, enabled: animate),
                  ],
                  if (_query.isEmpty && popular.isNotEmpty) ...[
                    SectionHeader(l('popular')),
                    _PopularCarousel(items: popular, sport: sport),
                  ],
                  SectionHeader(_query.isEmpty ? l('allCompetitions') : '${filtered.length}'),
                  if (filtered.isEmpty)
                    EmptyState(icon: Icons.search_off_rounded, title: l('empty_search', {'q': _query})),
                  for (final c in Continent.values)
                    if (byContinent[c] != null)
                      _ContinentSection(
                        continent: c,
                        countries: byContinent[c]!,
                        sport: sport,
                        expanded: _query.isNotEmpty,
                      ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SportChips extends ConsumerWidget {
  const _SportChips({required this.selected});
  final Sport selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final sports = Sport.values.where((s) => s.available && (s == Sport.football || s.isTeamGame)).toList();
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          for (final s in sports)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                selected: s == selected,
                avatar: Icon(s.icon, size: 16, color: s == selected ? context.sc.onAccent : context.sc.muted),
                label: Text(l.sport(s), style: TextStyle(color: s == selected ? context.sc.onAccent : null)),
                onSelected: (_) => ref.read(selectedSportProvider.notifier).set(s),
              ),
            ),
        ],
      ),
    );
  }
}

/// Horizontally scrolling competition cards that tilt and scale with scroll.
class _PopularCarousel extends StatefulWidget {
  const _PopularCarousel({required this.items, required this.sport});
  final List<LeagueInfo> items;
  final Sport sport;

  @override
  State<_PopularCarousel> createState() => _PopularCarouselState();
}

class _PopularCarouselState extends State<_PopularCarousel> {
  final _controller = PageController(viewportFraction: 0.38);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 150,
    child: PageView.builder(
      controller: _controller,
      padEnds: false,
      itemCount: widget.items.length,
      itemBuilder: (context, i) {
        final x = widget.items[i];
        return AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            var page = i.toDouble();
            if (_controller.hasClients && _controller.position.haveDimensions) page = _controller.page ?? 0;
            final delta = (i - page - 0.8).clamp(-1.5, 1.5);
            final scale = 1 - (delta.abs() * 0.07);
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0012)
                ..rotateY(delta * -0.18)
                ..scaleByDouble(scale, scale, 1, 1),
              child: child,
            );
          },
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 12),
            child: Pressable(
              onTap: () => context.push('/competition/${widget.sport.proxyPath}/${x.league.id}', extra: x.league),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Hero(
                        tag: 'league-${x.league.id}',
                        child: NetImage(x.league.logo, size: 56, fallback: Icons.emoji_events_outlined),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        x.league.name,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: context.tt.labelLarge,
                      ),
                      if (x.league.country != null) Text(x.league.country!, style: context.tt.labelSmall, maxLines: 1),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  ).animate().fadeIn(duration: 300.ms).slideX(begin: 0.1, curve: Curves.easeOutCubic);
}

class _ContinentSection extends StatelessWidget {
  const _ContinentSection({
    required this.continent,
    required this.countries,
    required this.sport,
    required this.expanded,
  });
  final Continent continent;
  final Map<String, List<LeagueInfo>> countries;
  final Sport sport;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final names = countries.keys.toList()..sort();
    final l = context.l;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          initiallyExpanded: expanded || continent == Continent.world,
          shape: const Border(),
          collapsedShape: const Border(),
          leading: Icon(
            continent == Continent.world ? Icons.public_rounded : Icons.travel_explore_rounded,
            color: context.sc.accent,
          ),
          title: Text(l('continent_${continent.name}'), style: context.tt.titleSmall),
          subtitle: Text(
            '${names.length} · ${countries.values.fold<int>(0, (a, b) => a + b.length)}',
            style: context.tt.labelSmall,
          ),
          children: [
            for (final n in names)
              if (continent == Continent.world || countries[n]!.length == 1)
                for (final x in countries[n]!) _LeagueTile(info: x, sport: sport)
              else
                ExpansionTile(
                  initiallyExpanded: expanded,
                  shape: const Border(),
                  collapsedShape: const Border(),
                  tilePadding: const EdgeInsetsDirectional.only(start: 24, end: 16),
                  leading: NetImage(countries[n]!.first.league.flag, size: 22, fallback: Icons.flag_outlined),
                  title: Text(
                    n.replaceAll('-', ' '),
                    style: context.tt.bodyMedium!.copyWith(fontWeight: FontWeight.w600),
                  ),
                  trailing: Text('${countries[n]!.length}', style: context.tt.labelSmall),
                  children: [for (final x in countries[n]!) _LeagueTile(info: x, sport: sport, indent: true)],
                ),
          ],
        ),
      ),
    );
  }
}

class _LeagueTile extends ConsumerWidget {
  const _LeagueTile({required this.info, required this.sport, this.indent = false});
  final LeagueInfo info;
  final Sport sport;
  final bool indent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lg = info.league;
    final fav = ref.watch(isFavouriteProvider((type: FavType.league, sport: sport, id: lg.id)));
    return ListTile(
      contentPadding: EdgeInsetsDirectional.only(start: indent ? 40 : 16, end: 4),
      onTap: () => context.push('/competition/${sport.proxyPath}/${lg.id}', extra: lg),
      leading: NetImage(lg.logo, size: 30, fallback: Icons.emoji_events_outlined),
      title: Text(lg.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [lg.country?.replaceAll('-', ' '), info.currentSeason?.label].whereType<String>().join(' · '),
        style: context.tt.bodySmall,
      ),
      trailing: FavouriteStar(
        active: fav,
        size: 22,
        onToggle: () =>
            ref.read(favouritesControllerProvider).toggleLeague(lg, sport: sport, season: info.currentSeason?.year),
      ),
    );
  }
}
