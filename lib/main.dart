import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_10y.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'app/app.dart';
import 'core/utils/logger.dart';
import 'data/db/app_database.dart';
import 'data/repositories/providers.dart';
import 'features/settings/app_settings.dart';
import 'services/app_info.dart';
import 'services/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  // Time zone: kick-off times are UTC and converted with the device rules
  // (DST-aware); the IANA name is also sent to the API for day boundaries.
  tzdata.initializeTimeZones();
  var zone = 'UTC';
  try {
    zone = (await FlutterTimezone.getLocalTimezone()).identifier;
    tz.setLocalLocation(tz.getLocation(zone));
  } catch (e) {
    log.w('Time zone lookup failed, using UTC', e);
  }

  final results = await Future.wait([SharedPreferences.getInstance(), PackageInfo.fromPlatform()]);
  final prefs = results[0] as SharedPreferences;
  final info = results[1] as PackageInfo;

  final db = AppDatabase();
  // Drop very old cache rows in the background.
  db.pruneCache(const Duration(days: 14)).ignore();

  final notifications = NotificationService(prefs);
  await notifications.init();

  runApp(
    ProviderScope(
      // Repositories handle retries/back-off themselves.
      retry: (_, _) => null,
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        packageInfoProvider.overrideWithValue(info),
        databaseProvider.overrideWithValue(db),
        timezoneProvider.overrideWithValue(zone),
        notificationServiceProvider.overrideWithValue(notifications),
      ],
      child: const ScorviaApp(),
    ),
  );
}
