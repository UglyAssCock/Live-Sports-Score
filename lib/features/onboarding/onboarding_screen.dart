import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../core/l10n/strings.dart';
import '../../core/widgets/common.dart';
import '../../services/notification_service.dart';
import '../settings/app_settings.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pages = PageController();
  int _index = 0;
  static const _count = 5;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await ref.read(settingsProvider.notifier).update((s) => s.copyWith(onboardingDone: true));
    await ref.read(notificationServiceProvider).requestPermission();
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final sc = context.sc;
    final pages = [
      (l('ob1t'), l('ob1b'), const _LiveIllustration()),
      (l('ob2t'), l('ob2b'), const _FollowIllustration()),
      (l('ob3t'), l('ob3b'), const _AlertIllustration()),
      (l('ob4t'), l('ob4b'), const _TableIllustration()),
      (l('ob5t'), l('ob5b'), const _StatsIllustration()),
    ];
    final last = _index == _count - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
              child: Row(
                children: [
                  Image.asset('assets/images/logo_mark.png', width: 28, height: 28, color: sc.accent),
                  const SizedBox(width: 8),
                  const Text(
                    'SCORVIA',
                    style: TextStyle(
                      fontFamily: AppTheme.scoreFont,
                      fontWeight: FontWeight.w800,
                      fontSize: 20,
                      letterSpacing: 1.4,
                    ),
                  ),
                  const Spacer(),
                  AnimatedOpacity(
                    opacity: last ? 0 : 1,
                    duration: const Duration(milliseconds: 200),
                    child: TextButton(onPressed: last ? null : _finish, child: Text(l('skip'))),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pages,
                itemCount: _count,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (context, i) {
                  final (title, body, art) = pages[i];
                  return AnimatedBuilder(
                    animation: _pages,
                    builder: (context, child) {
                      var delta = 0.0;
                      if (_pages.hasClients && _pages.position.haveDimensions) delta = (_pages.page ?? 0) - i;
                      return Opacity(
                        opacity: (1 - delta.abs() * 0.8).clamp(0.0, 1.0),
                        child: Transform.translate(offset: Offset(delta * -60, 0), child: child),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: Column(
                        children: [
                          const Spacer(),
                          SizedBox(height: 260, child: Center(child: art)),
                          const SizedBox(height: 36),
                          Text(title, textAlign: TextAlign.center, style: context.tt.headlineMedium)
                              .animate(key: ValueKey('t$i$_index'))
                              .fadeIn(duration: 350.ms)
                              .slideY(begin: 0.2, curve: Curves.easeOutCubic),
                          const SizedBox(height: 12),
                          Text(
                                body,
                                textAlign: TextAlign.center,
                                style: context.tt.bodyLarge!.copyWith(color: sc.muted),
                              )
                              .animate(key: ValueKey('b$i$_index'), delay: 80.ms)
                              .fadeIn(duration: 350.ms)
                              .slideY(begin: 0.2, curve: Curves.easeOutCubic),
                          const Spacer(flex: 2),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
              child: Row(
                children: [
                  Row(
                    children: [
                      for (var i = 0; i < _count; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          margin: const EdgeInsetsDirectional.only(end: 6),
                          width: i == _index ? 22 : 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: i == _index ? sc.accent : sc.outline,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                    ],
                  ),
                  const Spacer(),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(132, 50),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: last
                        ? _finish
                        : () =>
                              _pages.nextPage(duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child: Text(last ? l('getStarted') : l('next'), key: ValueKey(last)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Illustrations (pure widgets, no network)
// ---------------------------------------------------------------------------

class _Frame extends StatelessWidget {
  const _Frame({required this.child}) : width = 280;
  final Widget child;
  final double width;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: context.sc.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: context.sc.outline),
      boxShadow: [
        BoxShadow(color: context.sc.accent.withValues(alpha: 0.12), blurRadius: 40, offset: const Offset(0, 16)),
      ],
    ),
    child: child,
  ).animate().fadeIn(duration: 400.ms).scaleXY(begin: 0.9, curve: Curves.easeOutBack, duration: 500.ms);
}

class _Crest extends StatelessWidget {
  const _Crest(this.color, {this.size = 40});
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Icon(Icons.shield_rounded, size: size, color: color);
}

class _LiveIllustration extends StatefulWidget {
  const _LiveIllustration();
  @override
  State<_LiveIllustration> createState() => _LiveIllustrationState();
}

class _LiveIllustrationState extends State<_LiveIllustration> {
  int _home = 0;
  int _minute = 63;

  @override
  void initState() {
    super.initState();
    _tick();
  }

  Future<void> _tick() async {
    while (mounted) {
      await Future<void>.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() {
        _minute = _minute >= 90 ? 63 : _minute + 9;
        if (_minute == 72) _home = (_home + 1) % 4;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sc = context.sc;
    final style = TextStyle(fontFamily: AppTheme.scoreFont, fontSize: 52, fontWeight: FontWeight.w800, color: sc.live);
    return _Frame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const LiveDot(),
              const SizedBox(width: 4),
              Text(
                "$_minute'",
                style: context.tt.titleSmall!.copyWith(color: sc.live, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _Crest(sc.accent),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 500),
                transitionBuilder: (c, a) => ScaleTransition(
                  scale: Tween(begin: 1.8, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.elasticOut)),
                  child: FadeTransition(opacity: a, child: c),
                ),
                child: Text('$_home', key: ValueKey(_home), style: style),
              ),
              Text('-', style: style.copyWith(color: sc.subtle)),
              Text('1', style: style),
              const _Crest(Color(0xFF60A5FA)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(Icons.sports_soccer, size: 16, color: sc.muted),
              const SizedBox(width: 6),
              Expanded(
                child: Container(
                  height: 8,
                  decoration: BoxDecoration(color: sc.surfaceHigh, borderRadius: BorderRadius.circular(4)),
                ),
              ),
              const SizedBox(width: 10),
              Container(width: 8, height: 11, color: sc.redCard),
            ],
          ),
        ],
      ),
    );
  }
}

class _FollowIllustration extends StatelessWidget {
  const _FollowIllustration();
  @override
  Widget build(BuildContext context) {
    final sc = context.sc;
    Widget row(Color c, double w, int i) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          _Crest(c, size: 30),
          const SizedBox(width: 12),
          Container(
            width: w,
            height: 10,
            decoration: BoxDecoration(color: sc.surfaceHigh, borderRadius: BorderRadius.circular(5)),
          ),
          const Spacer(),
          const Icon(Icons.star_rounded, color: Color(0xFFFFC53D))
              .animate(
                delay: (300 + i * 250).ms,
                onPlay: (c) => c.repeat(reverse: true, period: 2400.ms),
              )
              .scaleXY(begin: 0.6, end: 1.2, duration: 400.ms, curve: Curves.easeOutBack),
        ],
      ),
    ).animate(delay: (i * 120).ms).fadeIn().slideX(begin: 0.2, curve: Curves.easeOutCubic);
    return _Frame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [row(sc.accent, 120, 0), row(const Color(0xFF60A5FA), 90, 1), row(const Color(0xFFF97316), 140, 2)],
      ),
    );
  }
}

class _AlertIllustration extends StatelessWidget {
  const _AlertIllustration();
  @override
  Widget build(BuildContext context) {
    final sc = context.sc;
    Widget notif(String text, IconData icon, int i) => Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: sc.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: sc.outline),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: sc.accent, borderRadius: BorderRadius.circular(9)),
            child: Icon(icon, color: sc.onAccent, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: context.tt.titleSmall)),
        ],
      ),
    ).animate(delay: (400 + i * 500).ms).fadeIn(duration: 300.ms).slideY(begin: -0.6, curve: Curves.easeOutBack);
    return SizedBox(
      width: 290,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.notifications_active_rounded,
            size: 56,
            color: sc.accent,
          ).animate(onPlay: (c) => c.repeat(period: 2200.ms)).shake(hz: 5, rotation: 0.12, duration: 600.ms),
          const SizedBox(height: 18),
          notif("GOAL! 1 - 0  ·  67'", Icons.sports_soccer, 0),
          notif('Full-time  ·  2 - 1', Icons.flag_rounded, 1),
        ],
      ),
    );
  }
}

class _TableIllustration extends StatelessWidget {
  const _TableIllustration();
  @override
  Widget build(BuildContext context) {
    final sc = context.sc;
    final zones = [
      const Color(0xFF3B82F6),
      const Color(0xFF3B82F6),
      const Color(0xFFF59E0B),
      Colors.transparent,
      const Color(0xFFEF4444),
    ];
    final points = [52, 49, 44, 37, 18];
    return _Frame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 5; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Container(width: 3, height: 20, color: zones[i]),
                  const SizedBox(width: 8),
                  Text(
                    '${i + 1}',
                    style: TextStyle(fontFamily: AppTheme.scoreFont, fontWeight: FontWeight.w700, color: sc.muted),
                  ),
                  const SizedBox(width: 10),
                  const _Crest(Color(0xFF94A3B8), size: 20),
                  const SizedBox(width: 8),
                  Container(
                    width: 90.0 - i * 8,
                    height: 9,
                    decoration: BoxDecoration(color: sc.surfaceHigh, borderRadius: BorderRadius.circular(5)),
                  ),
                  const Spacer(),
                  Text(
                    '${points[i]}',
                    style: const TextStyle(fontFamily: AppTheme.scoreFont, fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                ],
              ),
            ).animate(delay: (i * 110).ms).fadeIn(duration: 250.ms).slideX(begin: -0.15, curve: Curves.easeOutCubic),
        ],
      ),
    );
  }
}

class _StatsIllustration extends StatelessWidget {
  const _StatsIllustration();
  @override
  Widget build(BuildContext context) {
    final sc = context.sc;
    final rows = [(0.62, '62%', '38%'), (0.7, '14', '6'), (0.55, '1.84', '1.21'), (0.4, '4', '6')];
    return _Frame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, r) in rows.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      Text(
                        r.$2,
                        style: const TextStyle(fontFamily: AppTheme.scoreFont, fontWeight: FontWeight.w700),
                      ),
                      const Spacer(),
                      Text(
                        r.$3,
                        style: const TextStyle(fontFamily: AppTheme.scoreFont, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: r.$1),
                    duration: Duration(milliseconds: 800 + i * 150),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, _) => Row(
                      children: [
                        Expanded(
                          flex: (v * 100).round().clamp(1, 99),
                          child: Container(
                            height: 6,
                            decoration: BoxDecoration(color: sc.accent, borderRadius: BorderRadius.circular(3)),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          flex: (100 - v * 100).round().clamp(1, 99),
                          child: Container(
                            height: 6,
                            decoration: BoxDecoration(
                              color: const Color(0xFF60A5FA),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
