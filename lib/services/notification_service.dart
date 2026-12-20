import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../core/utils/logger.dart';
import '../features/settings/app_settings.dart';

/// Android notification channels. Users can fine-tune each in system settings.
abstract final class Channels {
  static const live = AndroidNotificationChannel(
    'live_events',
    'Goals & cards',
    description: 'Goals, red cards and penalties in matches you follow',
    importance: Importance.high,
  );
  static const status = AndroidNotificationChannel(
    'match_status',
    'Kick-off & results',
    description: 'Kick-off, half-time and full-time of matches you follow',
    importance: Importance.defaultImportance,
  );
  static const reminders = AndroidNotificationChannel(
    'reminders',
    'Match reminders',
    description: 'Reminders before matches you asked to be reminded about',
    importance: Importance.high,
  );
  static const updates = AndroidNotificationChannel(
    'updates',
    'Team & competition updates',
    description: 'Results and news for teams and competitions you follow',
    importance: Importance.low,
  );

  static AndroidNotificationChannel forType(NotifType t) => switch (t) {
    NotifType.goal || NotifType.redCard || NotifType.penalty => live,
    NotifType.kickoff || NotifType.halftime || NotifType.fulltime => status,
    NotifType.reminder => reminders,
    NotifType.teamNews => updates,
  };
}

/// FCM topic names shared with the backend (see backend/src/notify.ts).
abstract final class Topics {
  static String match(int id) => 'fx_$id';
  static String team(int id) => 'team_$id';
  static String league(int id) => 'league_$id';
}

final _local = FlutterLocalNotificationsPlugin();
const _recentKeysPref = 'notif.recentKeys';

/// Stable 31-bit notification id: the same event always replaces itself
/// instead of producing a second notification.
int notificationIdFor(String key) {
  var h = 0x811c9dc5;
  for (final c in key.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0x7fffffff;
  }
  return h;
}

Future<void> _initLocal({void Function(NotificationResponse)? onTap}) async {
  await _local.initialize(
    settings: const InitializationSettings(android: AndroidInitializationSettings('ic_stat_scorvia')),
    onDidReceiveNotificationResponse: onTap,
  );
  final android = _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  for (final c in [Channels.live, Channels.status, Channels.reminders, Channels.updates]) {
    await android?.createNotificationChannel(c);
  }
}

/// Shows a pushed event if the user enabled that category and it has not
/// already been shown (duplicate deliveries are dropped by key).
Future<void> _displayPush(RemoteMessage msg, SharedPreferences prefs) async {
  final data = msg.data;
  final typeName = data['type'] as String?;
  final type = NotifType.values.where((t) => t.name == typeName).firstOrNull;
  if (type == null) return;
  await prefs.reload();
  final settings = AppSettings.load(prefs);
  if (!settings.notif(type)) return;

  final key = (data['key'] as String?) ?? msg.messageId ?? '${data['title']}${data['body']}';
  final recent = prefs.getStringList(_recentKeysPref) ?? <String>[];
  if (recent.contains(key)) return;
  await prefs.setStringList(_recentKeysPref, [...recent.skip(recent.length > 150 ? recent.length - 150 : 0), key]);

  final channel = Channels.forType(type);
  await _local.show(
    id: notificationIdFor(key),
    title: data['title'] as String?,
    body: data['body'] as String?,
    payload: data['route'] as String?,
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        channel.id,
        channel.name,
        channelDescription: channel.description,
        importance: channel.importance,
        priority: channel.importance == Importance.high ? Priority.high : Priority.defaultPriority,
        groupKey: data['group'] as String?,
        category: AndroidNotificationCategory.event,
      ),
    ),
  );
}

/// Background isolate entry point for data messages.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage msg) async {
  try {
    await Firebase.initializeApp();
    await _initLocal();
    await _displayPush(msg, await SharedPreferences.getInstance());
  } catch (e) {
    // Nothing to report to in a background isolate.
  }
}

class NotificationService {
  NotificationService(this._prefs);

  final SharedPreferences _prefs;
  bool pushAvailable = false;

  /// Routes to open from notification taps (consumed by the router).
  final StreamController<String> taps = StreamController.broadcast();
  String? initialRoute;

  bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> init() async {
    if (!_android) return;
    try {
      await _initLocal(
        onTap: (r) {
          if (r.payload != null && r.payload!.isNotEmpty) taps.add(r.payload!);
        },
      );
      final launch = await _local.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) initialRoute = launch?.notificationResponse?.payload;
    } catch (e, st) {
      log.w('Local notifications init failed', e, st);
    }
    await _initPush();
  }

  Future<void> _initPush() async {
    try {
      // Succeeds only when the build includes google-services.json (see README).
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
      FirebaseMessaging.onMessage.listen((m) => _displayPush(m, _prefs));
      FirebaseMessaging.onMessageOpenedApp.listen((m) {
        final r = m.data['route'] as String?;
        if (r != null) taps.add(r);
      });
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      initialRoute ??= initial?.data['route'] as String?;
      pushAvailable = true;
    } catch (e) {
      log.d('Push disabled (Firebase not configured): $e');
      pushAvailable = false;
    }
  }

  /// Android 13+ runtime permission. Returns whether notifications may be shown.
  Future<bool> requestPermission() async {
    if (!_android) return false;
    final android = _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await android?.requestNotificationsPermission() ?? false;
  }

  Future<bool> permissionGranted() async {
    if (!_android) return false;
    final android = _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await android?.areNotificationsEnabled() ?? false;
  }

  // ---- topics ---------------------------------------------------------------

  Future<void> subscribe(String topic) async {
    if (!pushAvailable) return;
    try {
      await FirebaseMessaging.instance.subscribeToTopic(topic);
      final set = {...?_prefs.getStringList('notif.topics'), topic};
      await _prefs.setStringList('notif.topics', set.toList());
    } catch (e) {
      log.w('subscribe $topic failed', e);
    }
  }

  Future<void> unsubscribe(String topic) async {
    if (!pushAvailable) return;
    try {
      await FirebaseMessaging.instance.unsubscribeFromTopic(topic);
      final set = {...?_prefs.getStringList('notif.topics')}..remove(topic);
      await _prefs.setStringList('notif.topics', set.toList());
    } catch (e) {
      log.w('unsubscribe $topic failed', e);
    }
  }

  // ---- reminders ------------------------------------------------------------

  static String _reminderKey(int matchId) => 'reminder_$matchId';

  bool hasReminder(int matchId) => _prefs.containsKey('notif.${_reminderKey(matchId)}');

  /// Schedules a local reminder [minutesBefore] kick-off. Uses inexact alarms,
  /// so no exact-alarm permission is required.
  Future<bool> scheduleReminder({
    required int matchId,
    required DateTime kickoffUtc,
    required int minutesBefore,
    required String title,
    required String body,
    required String route,
  }) async {
    if (!_android) return false;
    final at = kickoffUtc.subtract(Duration(minutes: minutesBefore));
    if (at.isBefore(DateTime.now().toUtc())) return false;
    final key = _reminderKey(matchId);
    try {
      await _local.zonedSchedule(
        id: notificationIdFor(key),
        scheduledDate: tz.TZDateTime.from(at, tz.local),
        title: title,
        body: body,
        payload: route,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            Channels.reminders.id,
            Channels.reminders.name,
            channelDescription: Channels.reminders.description,
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
      );
      await _prefs.setString('notif.$key', jsonEncode({'at': at.millisecondsSinceEpoch}));
      return true;
    } catch (e, st) {
      log.w('Reminder scheduling failed', e, st);
      return false;
    }
  }

  Future<void> cancelReminder(int matchId) async {
    final key = _reminderKey(matchId);
    try {
      await _local.cancel(id: notificationIdFor(key));
    } catch (_) {}
    await _prefs.remove('notif.$key');
  }
}

final notificationServiceProvider = Provider<NotificationService>(
  (ref) => NotificationService(ref.watch(sharedPrefsProvider)),
);
