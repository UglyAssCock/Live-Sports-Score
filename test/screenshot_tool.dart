// Renders screens to PNG for visual review:
//   flutter test test/screenshot_tool.dart --update-goldens
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
    }
    await loader.load();
  }

  await load('Titillium', [for (final w in ['Light', 'Regular', 'SemiBold', 'Bold']) 'assets/fonts/TitilliumWeb-$w.ttf']);
  await load('Rajdhani', [for (final w in ['Medium', 'SemiBold', 'Bold']) 'assets/fonts/Rajdhani-$w.ttf']);
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter-dl/flutter';
  await load('MaterialIcons', ['$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
}

void main() {
  setUpAll(_loadFonts);
  const size = Size(824, 1830);

  Future<void> shot(WidgetTester tester, String name) async {
    await settle(tester, 20);
    debugDisableShadows = false;
    await tester.pump();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('screenshots/$name.png'));
    debugDisableShadows = true;
  }

  for (final dark in [false, true]) {
    final t = dark ? 'dark' : 'light';
    testWidgets('home $t', (tester) async {
      await pumpApp(tester, size: size, dark: dark);
      await shot(tester, 'home_$t');
    });
    testWidgets('match $t', (tester) async {
      await pumpApp(tester, size: size, dark: dark);
      await tester.tap(find.text('North City').first);
      await shot(tester, 'match_$t');
    });
    testWidgets('settings $t', (tester) async {
      await pumpApp(tester, size: size, dark: dark);
      await tester.tap(find.byTooltip('Settings').last);
      await shot(tester, 'settings_$t');
    });
    testWidgets('competitions $t', (tester) async {
      await pumpApp(tester, size: size, dark: dark);
      await tester.tap(find.byTooltip('Competitions').last);
      await shot(tester, 'competitions_$t');
    });
  }
}
