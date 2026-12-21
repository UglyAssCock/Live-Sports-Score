import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../features/settings/app_settings.dart';
import 'common.dart';

/// Scorvia "stadium night" building blocks.
///
/// Panels are dark, slightly lifted slabs with a thin top highlight (like a
/// lit stand roof); selection is shown with a floodlight-teal glow rather than
/// filled pills.

/// A raised panel. [lit] adds a floodlight beam from the top edge.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 16,
    this.onTap,
    this.lit = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;
  final bool lit;

  @override
  Widget build(BuildContext context) {
    final sc = context.sc;
    final r = BorderRadius.circular(radius);
    final box = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        color: sc.glass,
        border: Border.all(color: lit ? sc.accent.withValues(alpha: 0.35) : sc.glassBorder),
        boxShadow: [
          BoxShadow(color: sc.shadow, blurRadius: 18, offset: const Offset(0, 8)),
          if (lit) BoxShadow(color: sc.accent.withValues(alpha: 0.10), blurRadius: 28, spreadRadius: -4),
        ],
      ),
      child: ClipRRect(
        borderRadius: r,
        child: CustomPaint(
          painter: _RoofPainter(highlight: sc.accent, lit: lit, dark: context.isDark),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
    if (onTap == null) return box;
    return Pressable(onTap: onTap, scale: 0.985, child: box);
  }
}

class _RoofPainter extends CustomPainter {
  _RoofPainter({required this.highlight, required this.lit, required this.dark});
  final Color highlight;
  final bool lit;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    // Thin highlight along the top edge.
    final top = Rect.fromLTWH(0, 0, size.width, 1.2);
    canvas.drawRect(
      top,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: dark ? 0.10 : 0.8),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(top),
    );
    if (!lit) return;
    final beam = Rect.fromLTWH(0, 0, size.width, size.height * 0.9);
    canvas.drawRect(
      beam,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -1.4),
          radius: 1.0,
          colors: [
            highlight.withValues(alpha: dark ? 0.22 : 0.14),
            highlight.withValues(alpha: 0),
          ],
        ).createShader(beam),
    );
  }

  @override
  bool shouldRepaint(_RoofPainter old) => old.highlight != highlight || old.lit != lit || old.dark != dark;
}

/// Compact icon button on a rounded-square tile.
class IconTile extends StatelessWidget {
  const IconTile({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = 42,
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
    Widget b = Pressable(
      onTap: onPressed,
      scale: 0.9,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: sc.glass,
          borderRadius: BorderRadius.circular(size * 0.3),
          border: Border.all(color: sc.glassBorder),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(icon, size: size * 0.5, color: color ?? context.tt.bodyMedium!.color),
            if (badge)
              Positioned(
                top: size * 0.2,
                right: size * 0.22,
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: sc.accent,
                    shape: BoxShape.circle,
                    boxShadow: [BoxShadow(color: sc.accent, blurRadius: 6)],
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

/// Selectable chip: outlined; when selected it gets an accent outline, tinted
/// fill and a glowing bar underneath.
class SegChip extends ConsumerWidget {
  const SegChip({super.key, required this.label, required this.selected, required this.onTap, this.leading});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sc = context.sc;
    final fg = selected ? sc.accent : context.tt.bodyMedium!.color!;
    return Semantics(
      selected: selected,
      button: true,
      child: Pressable(
        onTap: () {
          if (ref.read(settingsProvider).haptics) HapticFeedback.selectionClick();
          onTap();
        },
        scale: 0.95,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            color: selected ? sc.accent.withValues(alpha: context.isDark ? 0.12 : 0.10) : sc.glass,
            border: Border.all(color: selected ? sc.accent.withValues(alpha: 0.7) : sc.glassBorder),
            boxShadow: selected
                ? [BoxShadow(color: sc.accent.withValues(alpha: 0.25), blurRadius: 14, spreadRadius: -2)]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null) ...[
                IconTheme.merge(
                  data: IconThemeData(size: 17, color: selected ? sc.accent : sc.muted),
                  child: leading!,
                ),
                const SizedBox(width: 7),
              ],
              Text(
                label,
                style: context.tt.labelLarge!.copyWith(
                  color: fg,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Horizontal rail of [SegChip]s.
class ChipRail extends StatelessWidget {
  const ChipRail({super.key, required this.children, this.padding = const EdgeInsets.symmetric(horizontal: 16)});
  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 56,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: padding.add(const EdgeInsets.symmetric(vertical: 8)),
      clipBehavior: Clip.none,
      itemCount: children.length,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (_, i) => Center(child: children[i]),
    ),
  );
}

/// Small rectangular tag with an optional icon.
class Tag extends StatelessWidget {
  const Tag({super.key, required this.child, this.icon, this.color});
  final Widget child;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final sc = context.sc;
    final c = color ?? sc.muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 13, color: c), const SizedBox(width: 4)],
          DefaultTextStyle.merge(
            style: context.tt.labelMedium!.copyWith(color: c, letterSpacing: 0.4),
            child: child,
          ),
        ],
      ),
    );
  }
}

/// Glowing live tag: pulsing dot plus minute.
class LiveTag extends StatelessWidget {
  const LiveTag({super.key, required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final live = context.sc.live;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: live.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        boxShadow: [BoxShadow(color: live.withValues(alpha: 0.30), blurRadius: 10, spreadRadius: -2)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const LiveDot(size: 6),
          const SizedBox(width: 2),
          Text(
            label,
            style: TextStyle(
              fontFamily: AppTheme.scoreFont,
              fontWeight: FontWeight.w700,
              fontSize: 14,
              color: live,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }
}

/// Section title: small accent bar, uppercase label and optional action.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.action, this.onAction, this.trailing});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final sc = context.sc;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 8, 8),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 16,
            decoration: BoxDecoration(
              color: sc.accent,
              borderRadius: BorderRadius.circular(2),
              boxShadow: [BoxShadow(color: sc.accent.withValues(alpha: 0.6), blurRadius: 6)],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title.toUpperCase(),
              style: context.tt.labelLarge!.copyWith(letterSpacing: 1.2, fontWeight: FontWeight.w700),
            ),
          ),
          ?trailing,
          if (action != null)
            TextButton(
              onPressed: onAction,
              child: Text(action!, style: context.tt.labelMedium!.copyWith(color: sc.accent)),
            ),
        ],
      ),
    );
  }
}

/// Thin match-progress bar (0–90+ minutes) with a glowing head.
class MatchProgress extends StatelessWidget {
  const MatchProgress({super.key, required this.minute, this.total = 90});
  final int minute;
  final int total;

  @override
  Widget build(BuildContext context) {
    final sc = context.sc;
    final t = (minute / total).clamp(0.0, 1.0);
    return LayoutBuilder(
      builder: (context, c) => SizedBox(
        height: 6,
        child: Stack(
          alignment: Alignment.centerLeft,
          children: [
            Container(
              height: 2,
              decoration: BoxDecoration(color: sc.outline, borderRadius: BorderRadius.circular(1)),
            ),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: t),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => Container(
                width: c.maxWidth * v,
                height: 2,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [sc.live.withValues(alpha: 0.2), sc.live]),
                  borderRadius: BorderRadius.circular(1),
                  boxShadow: [BoxShadow(color: sc.live.withValues(alpha: 0.6), blurRadius: 6)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
