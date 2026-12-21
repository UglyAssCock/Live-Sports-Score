import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../core/l10n/strings.dart';
import '../settings/app_settings.dart';

/// Height reserved at the bottom of tab screens for the floating nav.
const kFloatingNavHeight = 72.0;

/// Floating round-button navigation: Home, Favourites, Competitions, Search,
/// Settings. The active button is a solid dark circle.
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
      (Icons.search_rounded, Icons.search_rounded, l('search')),
      (Icons.settings_outlined, Icons.settings_rounded, l('settings')),
    ];
    final sc = context.sc;
    return Scaffold(
      extendBody: true,
      body: shell,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: sc.background.withValues(alpha: 0.97),
          border: Border(top: BorderSide(color: sc.outline)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 64,
            child: Row(
              children: [
                for (final (i, it) in items.indexed)
                  Expanded(
                    child: _NavItem(
                      icon: it.$1,
                      selectedIcon: it.$2,
                      label: it.$3,
                      selected: shell.currentIndex == i,
                      onTap: () {
                        if (ref.read(settingsProvider).haptics) HapticFeedback.selectionClick();
                        shell.goBranch(i, initialLocation: i == shell.currentIndex);
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Nav item: when active, a short lamp bar sits on the top edge and casts a
/// soft beam down onto the icon.
class _NavItem extends StatelessWidget {
  const _NavItem({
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
        child: InkResponse(
          onTap: onTap,
          radius: 36,
          child: Stack(
            alignment: Alignment.topCenter,
            children: [
              AnimatedOpacity(
                opacity: selected ? 1 : 0,
                duration: const Duration(milliseconds: 250),
                child: CustomPaint(size: const Size(64, 46), painter: _BeamPainter(sc.accent)),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutCubic,
                width: selected ? 26 : 0,
                height: 3,
                decoration: BoxDecoration(
                  color: sc.accent,
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(3)),
                  boxShadow: [BoxShadow(color: sc.accent, blurRadius: 8)],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedScale(
                      scale: selected ? 1.1 : 1,
                      duration: const Duration(milliseconds: 250),
                      child: Icon(selected ? selectedIcon : icon, size: 24, color: selected ? sc.accent : sc.muted),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      softWrap: false,
                      style: context.tt.labelSmall!.copyWith(
                        letterSpacing: 0.2,
                        color: selected ? context.tt.bodyMedium!.color : sc.muted,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BeamPainter extends CustomPainter {
  _BeamPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final path = Path()
      ..moveTo(w * 0.38, 0)
      ..lineTo(w * 0.62, 0)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.28), color.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_BeamPainter old) => old.color != color;
}
