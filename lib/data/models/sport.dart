import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;

/// Sports known to the app. [proxyPath] is the segment used by the backend
/// proxy (`/v1/{proxyPath}/...`), which maps it to the matching API-Sports host.
/// Sports with [available] == false have no source in the current provider
/// set; they are listed so users know they are planned, and cannot be opened.
enum Sport {
  football('football', true, Icons.sports_soccer),
  basketball('basketball', true, Icons.sports_basketball),
  hockey('hockey', true, Icons.sports_hockey),
  baseball('baseball', true, Icons.sports_baseball),
  americanFootball('american-football', true, Icons.sports_football),
  rugby('rugby', true, Icons.sports_rugby),
  volleyball('volleyball', true, Icons.sports_volleyball),
  handball('handball', true, Icons.sports_handball),
  formula1('formula-1', true, Icons.sports_motorsports),
  mma('mma', true, Icons.sports_mma),
  tennis('tennis', false, Icons.sports_tennis),
  cricket('cricket', false, Icons.sports_cricket),
  boxing('boxing', false, Icons.sports_mma);

  const Sport(this.proxyPath, this.available, this.icon);

  final String proxyPath;
  final bool available;
  final IconData icon;

  /// Sports whose API returns a team-vs-team "games" list.
  bool get isTeamGame => this != formula1 && this != mma && this != football;

  /// What the match centre can show for this sport with API-Sports.
  SportCapabilities get capabilities => switch (this) {
    football => const SportCapabilities(
      events: true,
      statistics: true,
      lineups: true,
      standings: true,
      h2h: true,
      playerProfiles: true,
      topScorers: true,
      predictions: true,
      commentary: false,
      teamProfiles: true,
    ),
    basketball ||
    hockey ||
    baseball ||
    americanFootball ||
    rugby ||
    volleyball ||
    handball => const SportCapabilities(standings: true),
    _ => const SportCapabilities(),
  };

  static Sport fromPath(String? p) => Sport.values.firstWhere((s) => s.proxyPath == p, orElse: () => Sport.football);
}

@immutable
class SportCapabilities {
  const SportCapabilities({
    this.events = false,
    this.statistics = false,
    this.lineups = false,
    this.standings = false,
    this.h2h = false,
    this.playerProfiles = false,
    this.topScorers = false,
    this.predictions = false,
    this.commentary = false,
    this.teamProfiles = false,
  });

  /// Team and player profile pages.
  final bool teamProfiles;

  final bool events;
  final bool statistics;
  final bool lineups;
  final bool standings;
  final bool h2h;
  final bool playerProfiles;
  final bool topScorers;
  final bool predictions;

  /// API-Sports has no text commentary feed; kept for future providers.
  final bool commentary;
}
