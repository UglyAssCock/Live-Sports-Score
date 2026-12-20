import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../data/repositories/sports_repository.dart';
import '../../features/settings/app_settings.dart';
import '../l10n/strings.dart';
import '../network/api_exception.dart';
import '../utils/formatters.dart';

// ---------------------------------------------------------------------------
// Images
// ---------------------------------------------------------------------------

/// Network image with disk cache, fade-in and a neutral fallback. SVG flags
/// (API-Sports serves country flags as SVG) are rendered with flutter_svg.
class NetImage extends StatelessWidget {
  const NetImage(this.url, {super.key, this.size = 24, this.fallback, this.circle = false, this.fit = BoxFit.contain});

  final String? url;
  final double size;
  final IconData? fallback;
  final bool circle;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final u = url;
    final ph = _Placeholder(size: size, icon: fallback, circle: circle);
    if (u == null || u.isEmpty) return ph;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    Widget img;
    if (u.toLowerCase().endsWith('.svg')) {
      img = SvgPicture.network(u, width: size, height: size, fit: fit, placeholderBuilder: (_) => ph);
    } else {
      img = CachedNetworkImage(
        imageUrl: u,
        width: size,
        height: size,
        fit: fit,
        memCacheWidth: (size * dpr).round(),
        fadeInDuration: const Duration(milliseconds: 180),
        placeholder: (_, _) => ph,
        errorWidget: (_, _, _) => ph,
      );
    }
    if (circle) img = ClipOval(child: img);
    return SizedBox(width: size, height: size, child: img);
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.size, this.icon, this.circle = false});
  final double size;
  final IconData? icon;
  final bool circle;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: context.sc.surfaceHigh,
      shape: circle ? BoxShape.circle : BoxShape.rectangle,
      borderRadius: circle ? null : BorderRadius.circular(size * 0.25),
    ),
    child: icon == null ? null : Icon(icon, size: size * 0.6, color: context.sc.subtle),
  );
}

class TeamLogo extends StatelessWidget {
  const TeamLogo(this.url, {super.key, this.size = 24, this.heroTag});
  final String? url;
  final double size;
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final img = NetImage(url, size: size, fallback: Icons.shield_outlined);
    return heroTag == null ? img : Hero(tag: heroTag!, child: img);
  }
}

// ---------------------------------------------------------------------------
// Live indicator
// ---------------------------------------------------------------------------

/// Softly pulsing dot. Respects "reduce motion".
class LiveDot extends ConsumerWidget {
  const LiveDot({super.key, this.size = 7});
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reduce = ref.watch(settingsProvider.select((s) => s.reduceMotion)) || MediaQuery.disableAnimationsOf(context);
    final dot = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: context.sc.live, shape: BoxShape.circle),
    );
    if (reduce) return dot;
    return SizedBox(
      width: size * 2.2,
      height: size * 2.2,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
                width: size,
                height: size,
                decoration: BoxDecoration(color: context.sc.live.withValues(alpha: 0.35), shape: BoxShape.circle),
              )
              .animate(onPlay: (c) => c.repeat())
              .scaleXY(begin: 1, end: 2.2, duration: 1400.ms, curve: Curves.easeOut)
              .fadeOut(duration: 1400.ms, curve: Curves.easeOut),
          dot,
        ],
      ),
    );
  }
}

class LiveBadge extends StatelessWidget {
  const LiveBadge({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(color: context.sc.live, borderRadius: BorderRadius.circular(5)),
    child: Text(
      context.l('liveNow'),
      style: context.tt.labelSmall!.copyWith(color: Colors.white, fontWeight: FontWeight.w800, letterSpacing: 0.8),
    ),
  );
}

// ---------------------------------------------------------------------------
// Pressable: subtle scale + haptic, used for cards and rows
// ---------------------------------------------------------------------------

class Pressable extends ConsumerStatefulWidget {
  const Pressable({super.key, required this.child, this.onTap, this.onLongPress, this.scale = 0.975, this.radius = 12});

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final double radius;

  @override
  ConsumerState<Pressable> createState() => _PressableState();
}

class _PressableState extends ConsumerState<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final haptics = ref.watch(settingsProvider.select((s) => s.haptics));
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap == null
          ? null
          : () {
              if (haptics) HapticFeedback.selectionClick();
              widget.onTap!();
            },
      onLongPress: widget.onLongPress == null
          ? null
          : () {
              if (haptics) HapticFeedback.mediumImpact();
              widget.onLongPress!();
            },
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: AnimatedOpacity(
          opacity: _down ? 0.85 : 1,
          duration: const Duration(milliseconds: 120),
          child: widget.child,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Favourite star with a pop animation
// ---------------------------------------------------------------------------

class FavouriteStar extends ConsumerStatefulWidget {
  const FavouriteStar({super.key, required this.active, required this.onToggle, this.size = 24, this.tooltip});
  final bool active;
  final Future<bool> Function() onToggle;
  final double size;
  final String? tooltip;

  @override
  ConsumerState<FavouriteStar> createState() => _FavouriteStarState();
}

class _FavouriteStarState extends ConsumerState<FavouriteStar> {
  int _pops = 0;

  @override
  Widget build(BuildContext context) {
    final color = widget.active ? const Color(0xFFFFC53D) : context.sc.muted;
    return IconButton(
      tooltip: widget.tooltip ?? context.l(widget.active ? 'following' : 'follow'),
      onPressed: () async {
        if (ref.read(settingsProvider).haptics) HapticFeedback.lightImpact();
        final messenger = ScaffoldMessenger.of(context);
        final l = context.l;
        final on = await widget.onToggle();
        if (!mounted) return;
        setState(() => _pops++);
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(l(on ? 'addedToFav' : 'removedFromFav')),
              duration: const Duration(milliseconds: 1400),
            ),
          );
      },
      icon: Icon(widget.active ? Icons.star_rounded : Icons.star_outline_rounded, color: color, size: widget.size)
          .animate(key: ValueKey(_pops), target: _pops == 0 ? 0 : 1)
          .scaleXY(begin: 1, end: 1.35, duration: 140.ms, curve: Curves.easeOut)
          .then()
          .scaleXY(begin: 1.35, end: 1, duration: 220.ms, curve: Curves.elasticOut),
    );
  }
}

// ---------------------------------------------------------------------------
// Section header
// ---------------------------------------------------------------------------

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing, this.padding});
  final String title;
  final Widget? trailing;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding ?? const EdgeInsets.fromLTRB(16, 20, 16, 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title.toUpperCase(),
            style: context.tt.labelSmall!.copyWith(letterSpacing: 1.1, fontWeight: FontWeight.w700),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// Form chips (W D L)
// ---------------------------------------------------------------------------

class FormStrip extends StatelessWidget {
  const FormStrip(this.form, {super.key, this.size = 18, this.max = 5});
  final String? form;
  final double size;
  final int max;

  @override
  Widget build(BuildContext context) {
    final f = (form ?? '').toUpperCase().replaceAll(RegExp('[^WDL]'), '');
    if (f.isEmpty) return const SizedBox.shrink();
    final chars = f.length > max ? f.substring(f.length - max) : f;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, c) in chars.split('').indexed)
          Container(
            width: size,
            height: size,
            margin: const EdgeInsetsDirectional.only(end: 3),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: switch (c) {
                'W' => context.sc.win,
                'L' => context.sc.loss,
                _ => context.sc.draw,
              },
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              c,
              style: TextStyle(
                fontFamily: AppTheme.scoreFont,
                fontSize: size * 0.62,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ).animate(delay: (40 * i).ms).fadeIn(duration: 200.ms).scaleXY(begin: 0.6, curve: Curves.easeOutBack),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Loading skeletons
// ---------------------------------------------------------------------------

class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.width, this.height = 14, this.radius = 6});
  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(color: context.sc.surfaceHigh, borderRadius: BorderRadius.circular(radius)),
  );
}

/// Shimmering placeholder list shaped like competition sections with rows.
class MatchListSkeleton extends StatelessWidget {
  const MatchListSkeleton({super.key, this.sections = 3});
  final int sections;

  @override
  Widget build(BuildContext context) {
    Widget row() => const Padding(
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          SkeletonBox(width: 36, height: 12),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SkeletonBox(width: 18, height: 18, radius: 9),
                    SizedBox(width: 8),
                    SkeletonBox(width: 120),
                  ],
                ),
                SizedBox(height: 8),
                Row(
                  children: [SkeletonBox(width: 18, height: 18, radius: 9), SizedBox(width: 8), SkeletonBox(width: 96)],
                ),
              ],
            ),
          ),
          SkeletonBox(width: 16, height: 40),
        ],
      ),
    );
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      children: [
        for (var s = 0; s < sections; s++)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(
              child: Column(
                children: [
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Row(
                      children: [
                        SkeletonBox(width: 22, height: 22, radius: 4),
                        SizedBox(width: 10),
                        SkeletonBox(width: 140),
                      ],
                    ),
                  ),
                  row(),
                  row(),
                  if (s.isEven) row(),
                ],
              ),
            ),
          ),
      ],
    ).animate(onPlay: (c) => c.repeat()).shimmer(duration: 1300.ms, color: context.sc.outline.withValues(alpha: 0.6));
  }
}

class GenericSkeleton extends StatelessWidget {
  const GenericSkeleton({super.key, this.rows = 8});
  final int rows;

  @override
  Widget build(BuildContext context) => ListView.builder(
    physics: const NeverScrollableScrollPhysics(),
    padding: const EdgeInsets.all(16),
    itemCount: rows,
    itemBuilder: (_, i) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          const SkeletonBox(width: 32, height: 32, radius: 16),
          const SizedBox(width: 12),
          Expanded(child: SkeletonBox(height: 14, width: 80.0 + (i * 37) % 140)),
          const SizedBox(width: 12),
          const SkeletonBox(width: 40),
        ],
      ),
    ),
  ).animate(onPlay: (c) => c.repeat()).shimmer(duration: 1300.ms, color: context.sc.outline.withValues(alpha: 0.6));
}

// ---------------------------------------------------------------------------
// Empty / error states
// ---------------------------------------------------------------------------

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.body, this.action});
  final IconData icon;
  final String title;
  final String? body;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(color: context.sc.surfaceHigh, shape: BoxShape.circle),
            child: Icon(icon, size: 34, color: context.sc.muted),
          ).animate().scaleXY(begin: 0.7, duration: 380.ms, curve: Curves.easeOutBack).fadeIn(),
          const SizedBox(height: 16),
          Text(title, textAlign: TextAlign.center, style: context.tt.titleMedium),
          if (body != null) ...[
            const SizedBox(height: 6),
            Text(
              body!,
              textAlign: TextAlign.center,
              style: context.tt.bodyMedium!.copyWith(color: context.sc.muted),
            ),
          ],
          if (action != null) ...[const SizedBox(height: 18), action!],
        ],
      ).animate().fadeIn(duration: 250.ms).slideY(begin: 0.06, curve: Curves.easeOut),
    ),
  );
}

String errorMessage(L10n l, Object error) {
  if (error is AppException) {
    return switch (error.kind) {
      AppErrorKind.offline => l('error_offline'),
      AppErrorKind.timeout => l('error_timeout'),
      AppErrorKind.rateLimited => l('error_rate'),
      AppErrorKind.notConfigured => l('error_config_body'),
      AppErrorKind.unauthorized => l('error_unauthorized'),
      _ => error.message ?? l('error_generic'),
    };
  }
  return l('error_generic');
}

class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.error, this.onRetry});
  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final notConfigured = error is AppException && (error as AppException).kind == AppErrorKind.notConfigured;
    final offline = error is AppException && (error as AppException).kind == AppErrorKind.offline;
    return EmptyState(
      icon: notConfigured
          ? Icons.settings_ethernet_rounded
          : (offline ? Icons.wifi_off_rounded : Icons.error_outline_rounded),
      title: notConfigured ? l('error_config_title') : errorMessage(l, error),
      body: notConfigured ? l('error_config_body') : null,
      action: notConfigured
          ? FilledButton.icon(
              onPressed: () => GoRouter.of(context).push('/settings/api-key'),
              icon: const Icon(Icons.key_rounded),
              label: Text(l('apiKeyAdd')),
            )
          : onRetry == null
          ? null
          : FilledButton.tonalIcon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(l('retry')),
            ),
    );
  }
}

/// Generic async builder with skeleton / error / data states.
class AsyncBody<T> extends StatelessWidget {
  const AsyncBody({super.key, required this.value, required this.data, this.onRetry, this.loading});
  final AsyncValue<T> value;
  final Widget Function(T data) data;
  final VoidCallback? onRetry;
  final Widget? loading;

  @override
  Widget build(BuildContext context) {
    final v = value;
    if (v.hasValue) return data(v.requireValue);
    if (v.hasError) return ErrorState(error: v.error!, onRetry: onRetry);
    return loading ?? const GenericSkeleton();
  }
}

// ---------------------------------------------------------------------------
// "Updated hh:mm" / offline banner
// ---------------------------------------------------------------------------

class FreshnessBar extends ConsumerWidget {
  const FreshnessBar({super.key, required this.fetched, this.error});
  final Fetched<Object?> fetched;
  final Object? error;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = Fmt(context, ref.watch(settingsProvider));
    final l = context.l;
    final stale = fetched.stale || error != null;
    final text = stale
        ? l('offlineCached', {'t': fmt.time(fetched.fetchedAt.toUtc())})
        : l('updatedAt', {'t': fmt.time(fetched.fetchedAt.toUtc())});
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      color: stale ? const Color(0xFFF59E0B).withValues(alpha: 0.14) : Colors.transparent,
      child: Row(
        children: [
          Icon(
            stale ? Icons.cloud_off_rounded : Icons.schedule_rounded,
            size: 13,
            color: stale ? const Color(0xFFF59E0B) : context.sc.subtle,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: context.tt.labelSmall!.copyWith(color: stale ? const Color(0xFFF59E0B) : context.sc.subtle),
            ),
          ),
        ],
      ),
    );
  }
}

/// Small stat block "value / label".
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.value, required this.label, this.color});
  final String value;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        value,
        style: TextStyle(
          fontFamily: AppTheme.scoreFont,
          fontSize: 24,
          fontWeight: FontWeight.w700,
          color: color ?? context.tt.titleLarge!.color,
        ),
      ),
      const SizedBox(height: 2),
      Text(label, style: context.tt.labelSmall, textAlign: TextAlign.center, maxLines: 2),
    ],
  );
}

/// Wraps a list item with a staggered entrance (disabled with reduce-motion).
extension EntranceX on Widget {
  Widget entrance(int index, {bool enabled = true}) {
    if (!enabled) return this;
    final delay = (index.clamp(0, 12) * 35).ms;
    return animate(delay: delay)
        .fadeIn(duration: 260.ms)
        .slideY(begin: 0.08, duration: 320.ms, curve: Curves.easeOutCubic);
  }
}
