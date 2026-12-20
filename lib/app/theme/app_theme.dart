import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'accents.dart';

/// Sports-specific colours that Material's ColorScheme does not cover.
@immutable
class ScoreColors extends ThemeExtension<ScoreColors> {
  const ScoreColors({
    required this.accent,
    required this.onAccent,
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
  });

  final Color accent;
  final Color onAccent;
  final Color live;
  final Color win;
  final Color draw;
  final Color loss;
  final Color yellowCard;
  final Color redCard;
  final Color muted;
  final Color subtle;
  final Color surface;
  final Color surfaceHigh;
  final Color outline;
  final Color background;

  @override
  ScoreColors copyWith({Color? accent}) => ScoreColors(
    accent: accent ?? this.accent,
    onAccent: onAccent,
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
  );

  @override
  ScoreColors lerp(ScoreColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return ScoreColors(
      accent: l(accent, other.accent),
      onAccent: l(onAccent, other.onAccent),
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
    );
  }
}

extension ThemeX on BuildContext {
  ScoreColors get sc => Theme.of(this).extension<ScoreColors>()!;
  TextTheme get tt => Theme.of(this).textTheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}

abstract final class AppTheme {
  static const scoreFont = 'BarlowCondensed';

  static ThemeData build(Brightness b, Accent accent, {required bool arabic}) {
    final dark = b == Brightness.dark;
    final bg = dark ? const Color(0xFF0A0F1A) : const Color(0xFFF3F5F9);
    final surface = dark ? const Color(0xFF111827) : const Color(0xFFFFFFFF);
    final surfaceHigh = dark ? const Color(0xFF1A2333) : const Color(0xFFEDF0F5);
    final outline = dark ? const Color(0xFF232E42) : const Color(0xFFE2E7EF);
    final text = dark ? const Color(0xFFE9EEF6) : const Color(0xFF0E1420);
    final muted = dark ? const Color(0xFF8B98AE) : const Color(0xFF5F6B7F);
    final subtle = dark ? const Color(0xFF5A6780) : const Color(0xFF98A2B3);
    final acc = accent.forBrightness(b);
    final onAcc = ThemeData.estimateBrightnessForColor(acc) == Brightness.dark ? Colors.white : const Color(0xFF0A0F1A);

    final scheme = ColorScheme(
      brightness: b,
      primary: acc,
      onPrimary: onAcc,
      secondary: acc,
      onSecondary: onAcc,
      error: const Color(0xFFFF4D5E),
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

    final family = arabic ? 'Tajawal' : 'Barlow';
    final fallback = arabic ? const ['Barlow'] : const ['Tajawal'];
    final base = Typography.material2021(platform: TargetPlatform.android).englishLike
        .apply(fontFamily: family, bodyColor: text, displayColor: text);
    TextStyle s(TextStyle? t, double size, FontWeight w, {double? h, double ls = 0}) =>
        t!.copyWith(fontSize: size, fontWeight: w, height: h, letterSpacing: ls, fontFamilyFallback: fallback);
    final textTheme = base.copyWith(
      displaySmall: s(base.displaySmall, 34, FontWeight.w700, h: 1.1),
      headlineMedium: s(base.headlineMedium, 26, FontWeight.w700, h: 1.15),
      headlineSmall: s(base.headlineSmall, 22, FontWeight.w700, h: 1.2),
      titleLarge: s(base.titleLarge, 19, FontWeight.w700, h: 1.2),
      titleMedium: s(base.titleMedium, 16, FontWeight.w600, h: 1.25),
      titleSmall: s(base.titleSmall, 14, FontWeight.w600, h: 1.25),
      bodyLarge: s(base.bodyLarge, 15, FontWeight.w400, h: 1.4),
      bodyMedium: s(base.bodyMedium, 14, FontWeight.w400, h: 1.35),
      bodySmall: s(base.bodySmall?.copyWith(color: muted), 12, FontWeight.w500, h: 1.3),
      labelLarge: s(base.labelLarge, 14, FontWeight.w600),
      labelMedium: s(base.labelMedium, 12, FontWeight.w600, ls: 0.2),
      labelSmall: s(base.labelSmall?.copyWith(color: muted), 11, FontWeight.w600, ls: 0.4),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      canvasColor: bg,
      fontFamily: family,
      fontFamilyFallback: fallback,
      textTheme: textTheme,
      splashFactory: InkSparkle.splashFactory,
      dividerTheme: DividerThemeData(color: outline, thickness: 1, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        foregroundColor: text,
        titleTextStyle: textTheme.titleLarge,
        systemOverlayStyle: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: surface,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: outline),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: acc.withValues(alpha: dark ? 0.16 : 0.14),
        height: 66,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith(
          (st) => IconThemeData(color: st.contains(WidgetState.selected) ? acc : muted, size: 24),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (st) => textTheme.labelSmall!.copyWith(
            color: st.contains(WidgetState.selected) ? text : muted,
            fontWeight: st.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: acc,
        side: BorderSide(color: outline),
        labelStyle: textTheme.labelMedium,
        secondaryLabelStyle: textTheme.labelMedium!.copyWith(color: onAcc),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        showCheckmark: false,
        padding: const EdgeInsets.symmetric(horizontal: 6),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: text,
        unselectedLabelColor: muted,
        labelStyle: textTheme.titleSmall,
        unselectedLabelStyle: textTheme.titleSmall,
        indicatorColor: acc,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: outline,
        tabAlignment: TabAlignment.start,
        overlayColor: WidgetStateProperty.all(acc.withValues(alpha: 0.08)),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: muted,
        titleTextStyle: textTheme.titleSmall,
        subtitleTextStyle: textTheme.bodySmall,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        minVerticalPadding: 10,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? onAcc : muted),
        trackColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? acc : surfaceHigh),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceHigh,
        hintStyle: textTheme.bodyMedium!.copyWith(color: muted),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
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
        backgroundColor: dark ? surfaceHigh : const Color(0xFF111827),
        contentTextStyle: textTheme.bodyMedium!.copyWith(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: acc),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {TargetPlatform.android: FadeForwardsPageTransitionsBuilder()},
      ),
      extensions: [
        ScoreColors(
          accent: acc,
          onAccent: onAcc,
          live: const Color(0xFFFF3D57),
          win: const Color(0xFF22C55E),
          draw: dark ? const Color(0xFF8B98AE) : const Color(0xFF94A3B8),
          loss: const Color(0xFFEF4444),
          yellowCard: const Color(0xFFFACC15),
          redCard: const Color(0xFFE11D48),
          muted: muted,
          subtle: subtle,
          surface: surface,
          surfaceHigh: surfaceHigh,
          outline: outline,
          background: bg,
        ),
      ],
    );
  }
}
