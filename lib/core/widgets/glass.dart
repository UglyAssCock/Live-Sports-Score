import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../features/settings/app_settings.dart';
import 'common.dart';

/// Translucent rounded card with a bright hairline border and a soft shadow.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 24,
    this.onTap,
    this.highlight = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;

  /// Slightly tinted with the accent (e.g. the featured live match).
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final sc = context.sc;
    final box = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: highlight
              ? [sc.glass, Color.alphaBlend(sc.accent.withValues(alpha: 0.12), sc.glass)]
              : [sc.glass, sc.glass.withValues(alpha: sc.glass.a * 0.75)],
        ),
        border: Border.all(color: sc.glassBorder, width: 1.2),
        boxShadow: [BoxShadow(color: sc.shadow, blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: Padding(padding: padding, child: child),
    );
    if (onTap == null) return box;
    return Pressable(onTap: onTap, scale: 0.98, child: box);
  }
}

/// White circular icon button (search, bell, back, menu…).
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = 46,
    this.badge = false,
    this.color,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;
  final bool badge;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final sc = context.sc;
    final fill = context.isDark ? sc.glass : Colors.white;
    Widget b = Pressable(
      onTap: onPressed,
      scale: 0.9,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: fill,
          shape: BoxShape.circle,
          border: Border.all(color: sc.glassBorder),
          boxShadow: [BoxShadow(color: sc.shadow, blurRadius: 14, offset: const Offset(0, 4))],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(icon, size: size * 0.46, color: color ?? context.tt.bodyMedium!.color),
            if (badge)
              Positioned(
                top: size * 0.24,
                right: size * 0.26,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: sc.live,
                    shape: BoxShape.circle,
                    border: Border.all(color: fill, width: 1.5),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    if (tooltip != null) b = Tooltip(message: tooltip, child: b);
    return Semantics(button: true, label: tooltip, child: b);
  }
}

/// Pill chip; the selected one is filled with the accent gradient.
class PillChip extends ConsumerWidget {
  const PillChip({super.key, required this.label, required this.selected, required this.onTap, this.leading});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sc = context.sc;
    return Semantics(
      selected: selected,
      button: true,
      child: Pressable(
        onTap: () {
          if (ref.read(settingsProvider).haptics) HapticFeedback.selectionClick();
          onTap();
        },
        scale: 0.94,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(100),
            color: selected ? null : (context.isDark ? sc.glass : Colors.white.withValues(alpha: 0.85)),
            gradient: selected ? LinearGradient(colors: sc.gradient) : null,
            border: Border.all(color: selected ? Colors.transparent : sc.glassBorder),
            boxShadow: selected
                ? [BoxShadow(color: sc.accent.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6))]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null) ...[
                IconTheme.merge(
                  data: IconThemeData(size: 17, color: selected ? sc.onAccent : sc.muted),
                  child: leading!,
                ),
                const SizedBox(width: 7),
              ],
              Text(
                label,
                style: context.tt.labelLarge!.copyWith(
                  color: selected ? sc.onAccent : context.tt.bodyMedium!.color,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Horizontal list of [PillChip]s.
class PillBar extends StatelessWidget {
  const PillBar({super.key, required this.children, this.padding = const EdgeInsets.symmetric(horizontal: 20)});
  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 64,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: padding.add(const EdgeInsets.symmetric(vertical: 8)),
      clipBehavior: Clip.none,
      itemCount: children.length,
      separatorBuilder: (_, _) => const SizedBox(width: 10),
      itemBuilder: (_, i) => Center(child: children[i]),
    ),
  );
}

/// Small white tab ("● Live", "40'") that sits on the edge of a card.
class NotchTag extends StatelessWidget {
  const NotchTag({super.key, required this.child, this.icon, this.iconColor});
  final Widget child;
  final IconData? icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final sc = context.sc;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: context.isDark ? sc.surfaceHigh : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: sc.glassBorder),
        boxShadow: [BoxShadow(color: sc.shadow, blurRadius: 10, offset: const Offset(0, 3))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 14, color: iconColor ?? sc.muted), const SizedBox(width: 5)],
          DefaultTextStyle.merge(style: context.tt.labelMedium, child: child),
        ],
      ),
    );
  }
}

/// "● Live" tag with a pulsing red dot.
class LiveTag extends StatelessWidget {
  const LiveTag({super.key, required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => NotchTag(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const LiveDot(size: 7),
        const SizedBox(width: 2),
        Text(
          label,
          style: TextStyle(color: context.sc.live, fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );
}

/// Section title with an optional "See all" action, as in the reference design.
class GlassSectionTitle extends StatelessWidget {
  const GlassSectionTitle(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 18, 14, 8),
    child: Row(
      children: [
        Expanded(child: Text(title, style: context.tt.titleLarge)),
        if (action != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(foregroundColor: context.sc.muted),
            child: Text(action!, style: context.tt.labelMedium!.copyWith(color: context.sc.muted)),
          ),
      ],
    ),
  );
}
