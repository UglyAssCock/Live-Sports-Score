import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/strings.dart';
import '../settings/app_settings.dart';

/// Bottom navigation: Home, Favourites, Competitions, Search, Settings.
class ShellScaffold extends ConsumerWidget {
  const ShellScaffold({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final items = [
      (Icons.sports_soccer_outlined, Icons.sports_soccer_rounded, l('home')),
      (Icons.star_outline_rounded, Icons.star_rounded, l('favourites')),
      (Icons.emoji_events_outlined, Icons.emoji_events_rounded, l('competitions')),
      (Icons.search_rounded, Icons.manage_search_rounded, l('search')),
      (Icons.settings_outlined, Icons.settings_rounded, l('settings')),
    ];
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        animationDuration: const Duration(milliseconds: 350),
        onDestinationSelected: (i) {
          if (ref.read(settingsProvider).haptics) HapticFeedback.selectionClick();
          shell.goBranch(i, initialLocation: i == shell.currentIndex);
        },
        destinations: [
          for (final (i, it) in items.indexed)
            NavigationDestination(
              icon: Icon(it.$1),
              selectedIcon: TweenAnimationBuilder<double>(
                key: ValueKey('sel$i${shell.currentIndex}'),
                tween: Tween(begin: 0.7, end: 1),
                duration: const Duration(milliseconds: 380),
                curve: Curves.elasticOut,
                builder: (_, v, child) => Transform.scale(scale: v, child: child),
                child: Icon(it.$2),
              ),
              label: it.$3,
            ),
        ],
      ),
    );
  }
}
