import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../core/l10n/strings.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/match_row.dart';
import '../../data/models/models.dart';
import '../../data/repositories/api_sports_repository.dart';
import '../../data/repositories/providers.dart';
import '../home/home_state.dart';

final searchQueryProvider = NotifierProvider<_Query, String>(_Query.new);

class _Query extends Notifier<String> {
  @override
  String build() => '';
  void set(String v) => state = v;
}

final searchResultsProvider = FutureProvider.autoDispose<SearchResults>((ref) async {
  final q = ref.watch(searchQueryProvider);
  if (ApiSportsRepository.sanitizeQuery(q) == null) return const SearchResults();
  return ref.watch(repositoryProvider).search(q);
});

enum _Cat { all, teams, competitions, players, countries, matches }

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;
  _Cat _cat = _Cat.all;

  @override
  void initState() {
    super.initState();
    _controller.text = ref.read(searchQueryProvider);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () => ref.read(searchQueryProvider.notifier).set(v.trim()));
  }

  void _search(String q) {
    _controller.text = q;
    _controller.selection = TextSelection.collapsed(offset: q.length);
    ref.read(searchQueryProvider.notifier).set(q);
    _remember(q);
    setState(() {});
  }

  void _remember([String? q]) {
    final v = (q ?? _controller.text).trim();
    if (v.length >= 3) ref.read(databaseProvider).addRecentSearch(v);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final q = ref.watch(searchQueryProvider);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go('/');
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(l('search')),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(64),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: TextField(
                controller: _controller,
                focusNode: _focus,
                onChanged: _onChanged,
                onSubmitted: (v) {
                  ref.read(searchQueryProvider.notifier).set(v.trim());
                  _remember(v);
                },
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: l('searchHint'),
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _controller.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () {
                            _controller.clear();
                            ref.read(searchQueryProvider.notifier).set('');
                            setState(() {});
                          },
                        ),
                ),
              ),
            ),
          ),
        ),
        body: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: q.isEmpty ? _Idle(onPick: _search) : _results(q),
        ),
      ),
    );
  }

  Widget _results(String q) {
    final l = context.l;
    final async = ref.watch(searchResultsProvider);
    final day =
        ref
            .watch(dayMatchesProvider((sport: ref.watch(selectedSportProvider), day: ref.watch(selectedDayProvider))))
            .value
            ?.data ??
        const [];
    final lower = q.toLowerCase();
    final matches = day
        .where(
          (m) =>
              m.home.name.toLowerCase().contains(lower) ||
              m.away.name.toLowerCase().contains(lower) ||
              m.league.name.toLowerCase().contains(lower),
        )
        .take(30)
        .toList();
    final tooShort = ApiSportsRepository.sanitizeQuery(q) == null;
    final r = async.value ?? const SearchResults();

    final counts = {
      _Cat.teams: r.teams.length,
      _Cat.competitions: r.leagues.length,
      _Cat.players: r.players.length,
      _Cat.countries: r.countries.length,
      _Cat.matches: matches.length,
    };
    final labels = {
      _Cat.all: l('all'),
      _Cat.teams: l('teams'),
      _Cat.competitions: l('competitions'),
      _Cat.players: l('players'),
      _Cat.countries: l('countries'),
      _Cat.matches: l('matches'),
    };
    bool show(_Cat c) => (_cat == _Cat.all || _cat == c) && (counts[c] ?? 0) > 0;

    final children = <Widget>[
      SizedBox(
        height: 48,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          children: [
            for (final c in _Cat.values)
              if (c == _Cat.all || (counts[c] ?? 0) > 0)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    selected: _cat == c,
                    label: Text(
                      c == _Cat.all ? labels[c]! : '${labels[c]} ${counts[c]}',
                      style: TextStyle(color: _cat == c ? context.sc.onAccent : null),
                    ),
                    onSelected: (_) => setState(() => _cat = c),
                  ),
                ),
          ],
        ),
      ),
      if (tooShort)
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(l('typeMore'), style: context.tt.bodySmall),
        )
      else if (async.isLoading)
        const LinearProgressIndicator(minHeight: 2),
      if (async.hasError)
        SizedBox(
          height: 300,
          child: ErrorState(error: async.error!, onRetry: () => ref.invalidate(searchResultsProvider)),
        ),
      if (show(_Cat.matches)) ...[
        SectionHeader(l('matches')),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: Column(children: [for (final m in matches) MatchRow(match: m, showLeague: true)]),
          ),
        ),
      ],
      if (show(_Cat.teams)) ...[
        SectionHeader(l('teams')),
        for (final (i, t) in r.teams.indexed)
          ListTile(
            onTap: () {
              _remember();
              context.push('/team/${t.team.id}', extra: t.team);
            },
            leading: TeamLogo(t.team.logo, size: 32),
            title: Text(t.team.name),
            subtitle: Text([t.country, if (t.national) l('nationalTeam')].whereType<String>().join(' · ')),
          ).entrance(i),
      ],
      if (show(_Cat.competitions)) ...[
        SectionHeader(l('competitions')),
        for (final (i, x) in r.leagues.indexed)
          ListTile(
            onTap: () {
              _remember();
              context.push('/competition/football/${x.league.id}', extra: x.league);
            },
            leading: NetImage(x.league.logo, size: 32, fallback: Icons.emoji_events_outlined),
            title: Text(x.league.name),
            subtitle: Text(x.league.country ?? ''),
          ).entrance(i),
      ],
      if (show(_Cat.players)) ...[
        SectionHeader(l('players')),
        for (final (i, p) in r.players.indexed)
          ListTile(
            onTap: () {
              _remember();
              context.push('/player/${p.id}');
            },
            leading: NetImage(p.photo, size: 36, circle: true, fallback: Icons.person_rounded),
            title: Text(p.name),
            subtitle: Text([p.position, p.nationality].whereType<String>().join(' · ')),
          ).entrance(i),
      ],
      if (show(_Cat.countries)) ...[
        SectionHeader(l('countries')),
        for (final (i, c) in r.countries.indexed)
          ListTile(
            onTap: () {
              _remember();
              _showCountry(c);
            },
            leading: NetImage(c.flag, size: 28, fallback: Icons.flag_outlined),
            title: Text(c.name),
            trailing: const Icon(Icons.chevron_right_rounded),
          ).entrance(i),
      ],
      if (!tooShort && !async.isLoading && !async.hasError && r.isEmpty && matches.isEmpty)
        SizedBox(
          height: 320,
          child: EmptyState(icon: Icons.search_off_rounded, title: l('empty_search', {'q': q})),
        ),
      const SizedBox(height: 24),
    ];
    return ListView(key: const ValueKey('results'), children: children);
  }

  void _showCountry(CountryRef c) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Consumer(
        builder: (ctx, ref, _) {
          final async = ref.watch(leaguesProvider(Sport.football));
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.6,
            builder: (ctx, scroll) => AsyncBody(
              value: async,
              data: (f) {
                final list = f.data.where((x) => x.league.country == c.name).toList();
                return ListView(
                  controller: scroll,
                  children: [
                    ListTile(
                      leading: NetImage(c.flag, size: 28),
                      title: Text(c.name, style: ctx.tt.titleMedium),
                    ),
                    if (list.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Center(child: Text(ctx.l('noData'))),
                      ),
                    for (final x in list)
                      ListTile(
                        onTap: () {
                          Navigator.pop(ctx);
                          context.push('/competition/football/${x.league.id}', extra: x.league);
                        },
                        leading: NetImage(x.league.logo, size: 30),
                        title: Text(x.league.name),
                        subtitle: Text(x.league.type ?? ''),
                      ),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _Idle extends ConsumerWidget {
  const _Idle({required this.onPick});
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final recent = ref.watch(_recentProvider).value ?? const [];
    final leagues = ref.watch(leaguesProvider(Sport.football)).value?.data ?? const [];
    final popular = [
      for (final id in popularLeagueIds[Sport.football]!.take(10)) ...leagues.where((x) => x.league.id == id),
    ];
    return ListView(
      key: const ValueKey('idle'),
      children: [
        if (recent.isNotEmpty) ...[
          SectionHeader(
            l('recentSearches'),
            trailing: TextButton(
              onPressed: () => ref.read(databaseProvider).clearRecentSearches(),
              child: Text(l('clearAll')),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final r in recent)
                  InputChip(
                    label: Text(r.query),
                    avatar: const Icon(Icons.history_rounded, size: 16),
                    onPressed: () => onPick(r.query),
                    onDeleted: () => ref.read(databaseProvider).removeRecentSearch(r.query),
                  ),
              ],
            ),
          ),
        ],
        if (popular.isNotEmpty) ...[
          SectionHeader(l('suggestions')),
          for (final (i, x) in popular.indexed)
            ListTile(
              onTap: () => context.push('/competition/football/${x.league.id}', extra: x.league),
              leading: NetImage(x.league.logo, size: 30),
              title: Text(x.league.name),
              subtitle: Text(x.league.country ?? ''),
              trailing: const Icon(Icons.north_west_rounded, size: 18),
            ).entrance(i),
        ],
        if (recent.isEmpty && popular.isEmpty)
          SizedBox(
            height: 360,
            child: EmptyState(icon: Icons.manage_search_rounded, title: l('searchHint'), body: l('typeMore')),
          ),
      ],
    );
  }
}

final _recentProvider = StreamProvider.autoDispose((ref) => ref.watch(databaseProvider).watchRecentSearches());
