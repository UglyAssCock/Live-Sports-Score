import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../core/l10n/strings.dart';
import '../../core/widgets/common.dart';
import '../settings/app_settings.dart';

/// Height reserved at the bottom of tab screens for the floating nav.
const kFloatingNavHeight = 84.0;

/// Floating round-button navigation: Home, Favourites, Competitions, Search,
/// Settings. The active button is a solid dark circle.
class ShellScaffold extends ConsumerWidget {
  const ShellScaffold({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final items = [
      (Icons.home_outlined, Icons.home_rounded, l('home')),
      (Icons.star_outline_rounded, Icons.star_rounded, l('favourites')),
      (Icons.emoji_events_outlined, Icons.emoji_events_rounded, l('competitions')),
      (Icons.search_rounded, Icons.search_rounded, l('search')),
      (Icons.person_outline_rounded, Icons.person_rounded, l('settings')),
    ];
    return Scaffold(
      extendBody: true,
      body: shell,
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 10),
        child: SizedBox(
          height: kFloatingNavHeight - 10,
          child: Center(
            child: _NavPill(
              children: [
                for (final (i, it) in items.indexed)
                  _NavButton(
                    icon: it.$1,
                    selectedIcon: it.$2,
                    label: it.$3,
                    selected: shell.currentIndex == i,
                    onTap: () {
                      if (ref.read(settingsProvider).haptics) HapticFeedback.selectionClick();
                      shell.goBranch(i, initialLocation: i == shell.currentIndex);
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavPill extends StatelessWidget {
  const _NavPill({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final sc = context.sc;
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: context.isDark ? sc.surface.withValues(alpha: 0.92) : Colors.white.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: sc.glassBorder),
        boxShadow: [BoxShadow(color: sc.shadow, blurRadius: 30, offset: const Offset(0, 12))],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: children),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final sc = context.sc;
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: Pressable(
          onTap: onTap,
          scale: 0.88,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected ? sc.ink : (context.isDark ? sc.glass : Colors.white),
              border: Border.all(color: selected ? sc.ink : sc.glassBorder),
              boxShadow: selected
                  ? [BoxShadow(color: sc.ink.withValues(alpha: 0.25), blurRadius: 14, offset: const Offset(0, 6))]
                  : null,
            ),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: Icon(
                selected ? selectedIcon : icon,
                key: ValueKey(selected),
                size: 23,
                color: selected ? sc.onInk : context.tt.bodyMedium!.color,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
