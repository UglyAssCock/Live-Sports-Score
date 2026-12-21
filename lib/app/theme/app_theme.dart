import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'accents.dart';

/// Sports-specific and "soft glass" colours that Material's ColorScheme does
/// not cover.
@immutable
class ScoreColors extends ThemeExtension<ScoreColors> {
  const ScoreColors({
    required this.accent,
    required this.onAccent,
    required this.gradient,
    required this.live,
    required this.win,
    required this.draw,
    required this.loss,
    required this.yellowCard,
    required this.redCard,
    required this.muted,
    required this.subtle,
    required this.surface,
    required this.surfaceHigh,
    required this.outline,
    required this.background,
    required this.glass,
    required this.glassBorder,
    required this.ink,
    required this.onInk,
    required this.blobs,
    required this.shadow,
  });

  final Color accent;
  final Color onAccent;

  /// Selected pills, primary buttons.
  final List<Color> gradient;
  final Color live;
  final Color win;
  final Color draw;
  final Color loss;
  final Color yellowCard;
  final Color redCard;
  final Color muted;
  final Color subtle;

  /// Opaque surface (sheets, dialogs).
  final Color surface;
  final Color surfaceHigh;
  final Color outline;
  final Color background;

  /// Translucent card fill and its bright hairline border.
  final Color glass;
  final Color glassBorder;

  /// High-contrast fill for the active navigation button.
  final Color ink;
  final Color onInk;

  /// Soft colour blobs painted behind every screen.
  final List<Color> blobs;
  final Color shadow;

  @override
  ScoreColors copyWith({Color? accent}) => ScoreColors(
    accent: accent ?? this.accent,
    onAccent: onAccent,
    gradient: gradient,
    live: live,
    win: win,
    draw: draw,
    loss: loss,
    yellowCard: yellowCard,
    redCard: redCard,
    muted: muted,
    subtle: subtle,
    surface: surface,
    surfaceHigh: surfaceHigh,
    outline: outline,
    background: background,
    glass: glass,
    glassBorder: glassBorder,
    ink: ink,
    onInk: onInk,
    blobs: blobs,
    shadow: shadow,
  );

  @override
  ScoreColors lerp(ScoreColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    List<Color> ll(List<Color> a, List<Color> b) =>
        a.length == b.length ? [for (var i = 0; i < a.length; i++) l(a[i], b[i])] : (t < 0.5 ? a : b);
    return ScoreColors(
      accent: l(accent, other.accent),
      onAccent: l(onAccent, other.onAccent),
      gradient: ll(gradient, other.gradient),
      live: l(live, other.live),
      win: l(win, other.win),
      draw: l(draw, other.draw),
      loss: l(loss, other.loss),
      yellowCard: l(yellowCard, other.yellowCard),
      redCard: l(redCard, other.redCard),
      muted: l(muted, other.muted),
      subtle: l(subtle, other.subtle),
      surface: l(surface, other.surface),
      surfaceHigh: l(surfaceHigh, other.surfaceHigh),
      outline: l(outline, other.outline),
      background: l(background, other.background),
      glass: l(glass, other.glass),
      glassBorder: l(glassBorder, other.glassBorder),
      ink: l(ink, other.ink),
      onInk: l(onInk, other.onInk),
      blobs: ll(blobs, other.blobs),
      shadow: l(shadow, other.shadow),
    );
  }
}

extension ThemeX on BuildContext {
  ScoreColors get sc => Theme.of(this).extension<ScoreColors>()!;
  TextTheme get tt => Theme.of(this).textTheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}

/// Wraps every page in the app backdrop so translucent screens never show the
/// previous page through them during transitions.
class _BackdropPageTransitions extends PageTransitionsBuilder {
  const _BackdropPageTransitions();
  static const _inner = FadeForwardsPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => _inner.buildTransitions(route, context, animation, secondaryAnimation, AppBackdrop(child: child));
}

/// Night-stadium backdrop: dark concrete with two floodlight beams falling
/// from the top corners and a faint halfway line.
class AppBackdrop extends StatelessWidget {
  const AppBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final sc = context.sc;
    return DecoratedBox(
      decoration: BoxDecoration(color: sc.background),
      child: CustomPaint(painter: _FloodlightPainter(sc.blobs, sc.outline), child: child),
    );
  }
}

class _FloodlightPainter extends CustomPainter {
  _FloodlightPainter(this.colors, this.line);
  final List<Color> colors;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // Beams: a soft cone from each top corner towards the centre.
    for (final (i, fromLeft) in [(0, true), (1, false)]) {
      final c = colors[i % colors.length];
      final origin = Offset(fromLeft ? -w * 0.05 : w * 1.05, -h * 0.02);
      final path = Path()
        ..moveTo(origin.dx, origin.dy)
        ..lineTo(fromLeft ? w * 0.35 : w * 1.25, h * 0.55)
        ..lineTo(fromLeft ? -w * 0.25 : w * 0.65, h * 0.55)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..shader = RadialGradient(
            center: Alignment(fromLeft ? -1.1 : 1.1, -1.05),
            radius: 1.1,
            colors: [c, c.withValues(alpha: 0)],
          ).createShader(Offset.zero & size),
      );
      // Lamp glow.
      canvas.drawCircle(
        origin,
        w * 0.42,
        Paint()
          ..shader = RadialGradient(colors: [c, c.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: origin, radius: w * 0.42)),
      );
    }
    // Pitch glow at the bottom.
    if (colors.length > 2) {
      final c = colors[2];
      final rect = Rect.fromLTWH(-w * 0.2, h * 0.72, w * 1.4, h * 0.6);
      canvas.drawOval(rect, Paint()..shader = RadialGradient(colors: [c, c.withValues(alpha: 0)]).createShader(rect));
    }
  }

  @override
  bool shouldRepaint(_FloodlightPainter old) => old.colors != colors || old.line != line;
}

abstract final class AppTheme {
  /// Condensed scoreboard numerals.
  static const scoreFont = 'Rajdhani';

  static ThemeData build(Brightness b, Accent accent, {required bool arabic}) {
    final dark = b == Brightness.dark;
    final bg = dark ? const Color(0xFF080C11) : const Color(0xFFEDF1F3);
    final surface = dark ? const Color(0xFF111820) : const Color(0xFFFFFFFF);
    final surfaceHigh = dark ? const Color(0xFF18212B) : const Color(0xFFE4EAEE);
    final outline = dark ? const Color(0xFF1F2A35) : const Color(0xFFD9E1E6);
    final text = dark ? const Color(0xFFEAF1F4) : const Color(0xFF0E161D);
    final muted = dark ? const Color(0xFF8B9AA6) : const Color(0xFF586874);
    final subtle = dark ? const Color(0xFF5A6875) : const Color(0xFF93A1AB);
    final glass = dark ? const Color(0xE6111820) : const Color(0xF2FFFFFF);
    final glassBorder = dark ? const Color(0xFF1F2A35) : const Color(0xFFDCE3E8);
    final ink = dark ? const Color(0xFF0D1319) : Colors.white;
    final onInk = text;
    final acc = accent.forBrightness(b);
    final grad = accent.gradient(b);
    final onAcc = ThemeData.estimateBrightnessForColor(acc) == Brightness.dark ? Colors.white : const Color(0xFF041513);
    final blobs = dark
        ? [acc.withValues(alpha: 0.16), const Color(0x14E8F4FF), acc.withValues(alpha: 0.06)]
        : [acc.withValues(alpha: 0.12), const Color(0x22BFD9E6), acc.withValues(alpha: 0.05)];

    final scheme = ColorScheme(
      brightness: b,
      primary: acc,
      onPrimary: onAcc,
      secondary: acc,
      onSecondary: onAcc,
      error: const Color(0xFFF0445A),
      onError: Colors.white,
      surface: surface,
      onSurface: text,
      surfaceContainerLowest: bg,
      surfaceContainerLow: surface,
      surfaceContainer: surface,
      surfaceContainerHigh: surfaceHigh,
      surfaceContainerHighest: surfaceHigh,
      onSurfaceVariant: muted,
      outline: outline,
      outlineVariant: outline,
    );

    final family = arabic ? 'Tajawal' : 'Titillium';
    final fallback = arabic ? const ['Titillium'] : const ['Tajawal'];
    final base = Typography.material2021(platform: TargetPlatform.android).englishLike
        .apply(fontFamily: family, bodyColor: text, displayColor: text);
    TextStyle s(TextStyle? t, double size, FontWeight w, {double? h, double ls = 0}) =>
        t!.copyWith(fontSize: size, fontWeight: w, height: h, letterSpacing: ls, fontFamilyFallback: fallback);
    final textTheme = base.copyWith(
      displaySmall: s(base.displaySmall, 36, FontWeight.w700, h: 1.1),
      headlineMedium: s(base.headlineMedium, 28, FontWeight.w700, h: 1.15),
      headlineSmall: s(base.headlineSmall, 23, FontWeight.w700, h: 1.2),
      titleLarge: s(base.titleLarge, 20, FontWeight.w700, h: 1.25),
      titleMedium: s(base.titleMedium, 16, FontWeight.w600, h: 1.3),
      titleSmall: s(base.titleSmall, 14.5, FontWeight.w600, h: 1.3),
      bodyLarge: s(base.bodyLarge, 15.5, FontWeight.w400, h: 1.45),
      bodyMedium: s(base.bodyMedium, 14.5, FontWeight.w400, h: 1.4),
      bodySmall: s(base.bodySmall?.copyWith(color: muted), 12.5, FontWeight.w400, h: 1.35),
      labelLarge: s(base.labelLarge, 14.5, FontWeight.w600),
      labelMedium: s(base.labelMedium, 13, FontWeight.w600),
      labelSmall: s(base.labelSmall?.copyWith(color: muted), 11, FontWeight.w600, ls: 0.6),
    );

    final pill = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));

    return ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: surface,
      fontFamily: family,
      fontFamilyFallback: fallback,
      textTheme: textTheme,
      splashFactory: InkSparkle.splashFactory,
      dividerTheme: DividerThemeData(color: outline, thickness: 1, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        foregroundColor: text,
        titleTextStyle: textTheme.titleLarge,
        systemOverlayStyle: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.transparent,
        ),
      ),
      cardTheme: CardThemeData(
        color: glass,
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: glassBorder),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: glass,
        selectedColor: acc,
        side: BorderSide(color: glassBorder),
        labelStyle: textTheme.labelLarge,
        secondaryLabelStyle: textTheme.labelLarge!.copyWith(color: onAcc),
        shape: pill,
        showCheckmark: false,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: text,
        unselectedLabelColor: muted,
        labelStyle: textTheme.titleSmall,
        unselectedLabelStyle: textTheme.titleSmall!.copyWith(fontWeight: FontWeight.w400),
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: acc, width: 3),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
        ),
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: outline,
        tabAlignment: TabAlignment.start,
        labelPadding: const EdgeInsets.symmetric(horizontal: 16),
        overlayColor: WidgetStateProperty.all(acc.withValues(alpha: 0.08)),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: muted,
        titleTextStyle: textTheme.titleSmall,
        subtitleTextStyle: textTheme.bodySmall,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18),
        minVerticalPadding: 12,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? onAcc : subtle),
        trackColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? acc : surfaceHigh),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStateProperty.all(pill),
          side: WidgetStateProperty.all(BorderSide(color: glassBorder)),
          backgroundColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? acc : glass),
          foregroundColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? onAcc : text),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: pill,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: pill,
          backgroundColor: glass,
          side: BorderSide(color: glassBorder),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        ),
      ),
      textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(shape: pill)),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: glass,
        hintStyle: textTheme.bodyMedium!.copyWith(color: muted),
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: glassBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: glassBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: acc, width: 1.4),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        titleTextStyle: textTheme.titleLarge,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ink,
        contentTextStyle: textTheme.bodyMedium!.copyWith(color: onInk),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: acc),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {TargetPlatform.android: _BackdropPageTransitions()}),
      extensions: [
        ScoreColors(
          accent: acc,
          onAccent: onAcc,
          gradient: grad,
          live: const Color(0xFFF0384F),
          win: const Color(0xFF22B573),
          draw: dark ? const Color(0xFF8E86A8) : const Color(0xFFA7A0BD),
          loss: const Color(0xFFEF4444),
          yellowCard: const Color(0xFFFACC15),
          redCard: const Color(0xFFE11D48),
          muted: muted,
          subtle: subtle,
          surface: surface,
          surfaceHigh: surfaceHigh,
          outline: outline,
          background: bg,
          glass: glass,
          glassBorder: glassBorder,
          ink: ink,
          onInk: onInk,
          blobs: blobs,
          shadow: dark ? const Color(0x40000000) : const Color(0x1A7C4DDB),
        ),
      ],
    );
  }
}
