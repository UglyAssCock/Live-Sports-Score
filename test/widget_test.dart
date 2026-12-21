import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scorvia/core/network/api_exception.dart';
import 'package:scorvia/features/home/home_screen.dart';
import 'package:scorvia/features/onboarding/onboarding_screen.dart';

import 'helpers.dart';

void main() {
  testWidgets('home shows matches grouped by competition', (tester) async {
    await pumpApp(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.textContaining('Premier League'), findsWidgets);
    expect(find.textContaining('La Liga'), findsWidgets);
    expect(find.text('North City'), findsWidgets);
    expect(find.text('East Rovers'), findsWidgets);
  });

  testWidgets('live filter keeps only live matches', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Live 1'));
    await settle(tester);
    expect(find.text('North City'), findsWidgets);
    expect(find.text('East Rovers'), findsNothing);
    expect(find.text('Harbour FC'), findsNothing);
  });

  testWidgets('selecting another day requests that day', (tester) async {
    final app = await pumpApp(tester);
    final before = app.repo.requestedDays.length;
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    await tester.tap(
      find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'Tomorrow ${tomorrow.day}'),
    );
    await settle(tester);
    expect(app.repo.requestedDays.length, greaterThan(before));
    final today = DateTime.now();
    final last = app.repo.requestedDays.last;
    expect(
      DateTime(last.year, last.month, last.day).difference(DateTime(today.year, today.month, today.day)).inDays,
      1,
    );
  });

  testWidgets('bottom navigation switches tabs', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Settings').last);
    await settle(tester);
    expect(find.text('Dark'), findsOneWidget);
    await tester.tap(find.byTooltip('Competitions').last);
    await settle(tester);
    expect(find.textContaining('Premier League'), findsWidgets);
    await tester.tap(find.byTooltip('Home').last);
    await settle(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('theme can be switched to dark', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Settings').last);
    await settle(tester);
    await tester.tap(find.text('Dark'));
    await settle(tester);
    final ctx = tester.element(find.text('Dark'));
    expect(Theme.of(ctx).brightness, Brightness.dark);
  });

  testWidgets('back on home asks for exit confirmation', (tester) async {
    await pumpApp(tester);
    await tester.binding.handlePopRoute();
    await settle(tester, 5);
    expect(find.text('Do you want to exit the app?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester, 5);
    expect(find.text('Do you want to exit the app?'), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('no exit dialog when the setting is off', (tester) async {
    await pumpApp(tester, exitConfirm: false);
    await tester.binding.handlePopRoute();
    await settle(tester, 5);
    expect(find.text('Do you want to exit the app?'), findsNothing);
  });

  testWidgets('onboarding can be skipped', (tester) async {
    final app = await pumpApp(tester, onboardingDone: false);
    expect(find.byType(OnboardingScreen), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await settle(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(app.prefs.getBool('settings.onboardingDone'), isTrue);
  });

  testWidgets('offline error shows retry', (tester) async {
    await pumpApp(tester, repo: FakeRepository(fail: const AppException(AppErrorKind.offline)));
    expect(find.text('Try again'), findsWidgets);
  });

  testWidgets('match centre opens from home', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('North City').first);
    await settle(tester, 20);
    expect(find.text('A. Striker'), findsWidgets);
  });

  for (final size in const [Size(320, 640), Size(411, 891), Size(800, 1280)]) {
    testWidgets('renders without overflow at ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      await pumpApp(tester, size: size);
      expect(tester.takeException(), isNull);
      expect(find.text('North City'), findsWidgets);
    });
  }
}
