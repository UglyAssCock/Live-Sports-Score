import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/theme/accents.dart';

enum TimeFormatPref { system, h12, h24 }

enum WeekStart { monday, saturday, sunday }

/// Notification categories the user can toggle individually. The backend
/// tags every push with one of these names (see backend/README.md).
enum NotifType { kickoff, goal, halftime, fulltime, redCard, penalty, reminder, teamNews }

@immutable
class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.accent = Accent.floodlight,
    this.localeCode = 'system',
    this.timeFormat = TimeFormatPref.system,
    this.weekStart = WeekStart.monday,
    this.exitConfirm = true,
    this.onboardingDone = false,
    this.notificationsEnabled = true,
    this.notifTypes = const {
      NotifType.kickoff: true,
      NotifType.goal: true,
      NotifType.halftime: false,
      NotifType.fulltime: true,
      NotifType.redCard: true,
      NotifType.penalty: true,
      NotifType.reminder: true,
      NotifType.teamNews: true,
    },
    this.reminderMinutes = 15,
    this.showCards = true,
    this.compactCards = false,
    this.favouritesFirst = true,
    this.haptics = true,
    this.reduceMotion = false,
    this.premiumUntil,
  });

  final ThemeMode themeMode;
  final Accent accent;

  /// 'system', 'en' or 'ar'
  final String localeCode;
  final TimeFormatPref timeFormat;
  final WeekStart weekStart;
  final bool exitConfirm;
  final bool onboardingDone;
  final bool notificationsEnabled;
  final Map<NotifType, bool> notifTypes;
  final int reminderMinutes;
  final bool showCards;
  final bool compactCards;
  final bool favouritesFirst;
  final bool haptics;
  final bool reduceMotion;

  /// Premium accents unlocked by a rewarded ad until this time.
  final DateTime? premiumUntil;

  bool get premiumActive => premiumUntil != null && premiumUntil!.isAfter(DateTime.now());

  /// The accent actually applied: premium accents fall back when expired.
  Accent get effectiveAccent => accent.premium && !premiumActive ? Accent.floodlight : accent;

  bool notif(NotifType t) => notificationsEnabled && (notifTypes[t] ?? false);

  Locale? get locale => localeCode == 'system' ? null : Locale(localeCode);

  AppSettings copyWith({
    ThemeMode? themeMode,
    Accent? accent,
    String? localeCode,
    TimeFormatPref? timeFormat,
    WeekStart? weekStart,
    bool? exitConfirm,
    bool? onboardingDone,
    bool? notificationsEnabled,
    Map<NotifType, bool>? notifTypes,
    int? reminderMinutes,
    bool? showCards,
    bool? compactCards,
    bool? favouritesFirst,
    bool? haptics,
    bool? reduceMotion,
    DateTime? premiumUntil,
  }) => AppSettings(
    themeMode: themeMode ?? this.themeMode,
    accent: accent ?? this.accent,
    localeCode: localeCode ?? this.localeCode,
    timeFormat: timeFormat ?? this.timeFormat,
    weekStart: weekStart ?? this.weekStart,
    exitConfirm: exitConfirm ?? this.exitConfirm,
    onboardingDone: onboardingDone ?? this.onboardingDone,
    notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
    notifTypes: notifTypes ?? this.notifTypes,
    reminderMinutes: reminderMinutes ?? this.reminderMinutes,
    showCards: showCards ?? this.showCards,
    compactCards: compactCards ?? this.compactCards,
    favouritesFirst: favouritesFirst ?? this.favouritesFirst,
    haptics: haptics ?? this.haptics,
    reduceMotion: reduceMotion ?? this.reduceMotion,
    premiumUntil: premiumUntil ?? this.premiumUntil,
  );

  // ---- persistence -------------------------------------------------------

  static const _p = 'settings.';

  static AppSettings load(SharedPreferences prefs) {
    const d = AppSettings();
    T pick<T extends Enum>(List<T> values, String key, T def) {
      final i = prefs.getInt('$_p$key');
      return i != null && i >= 0 && i < values.length ? values[i] : def;
    }

    final until = prefs.getInt('${_p}premiumUntil');
    return AppSettings(
      themeMode: pick(ThemeMode.values, 'themeMode', d.themeMode),
      accent: pick(Accent.values, 'accent', d.accent),
      localeCode: prefs.getString('${_p}locale') ?? d.localeCode,
      timeFormat: pick(TimeFormatPref.values, 'timeFormat', d.timeFormat),
      weekStart: pick(WeekStart.values, 'weekStart', d.weekStart),
      exitConfirm: prefs.getBool('${_p}exitConfirm') ?? d.exitConfirm,
      onboardingDone: prefs.getBool('${_p}onboardingDone') ?? d.onboardingDone,
      notificationsEnabled: prefs.getBool('${_p}notifications') ?? d.notificationsEnabled,
      notifTypes: {
        for (final t in NotifType.values) t: prefs.getBool('${_p}notif.${t.name}') ?? d.notifTypes[t] ?? false,
      },
      reminderMinutes: prefs.getInt('${_p}reminderMinutes') ?? d.reminderMinutes,
      showCards: prefs.getBool('${_p}showCards') ?? d.showCards,
      compactCards: prefs.getBool('${_p}compactCards') ?? d.compactCards,
      favouritesFirst: prefs.getBool('${_p}favouritesFirst') ?? d.favouritesFirst,
      haptics: prefs.getBool('${_p}haptics') ?? d.haptics,
      reduceMotion: prefs.getBool('${_p}reduceMotion') ?? d.reduceMotion,
      premiumUntil: until == null ? null : DateTime.fromMillisecondsSinceEpoch(until),
    );
  }

  Future<void> save(SharedPreferences prefs) async {
    await Future.wait([
      prefs.setInt('${_p}themeMode', themeMode.index),
      prefs.setInt('${_p}accent', accent.index),
      prefs.setString('${_p}locale', localeCode),
      prefs.setInt('${_p}timeFormat', timeFormat.index),
      prefs.setInt('${_p}weekStart', weekStart.index),
      prefs.setBool('${_p}exitConfirm', exitConfirm),
      prefs.setBool('${_p}onboardingDone', onboardingDone),
      prefs.setBool('${_p}notifications', notificationsEnabled),
      for (final e in notifTypes.entries) prefs.setBool('${_p}notif.${e.key.name}', e.value),
      prefs.setInt('${_p}reminderMinutes', reminderMinutes),
      prefs.setBool('${_p}showCards', showCards),
      prefs.setBool('${_p}compactCards', compactCards),
      prefs.setBool('${_p}favouritesFirst', favouritesFirst),
      prefs.setBool('${_p}haptics', haptics),
      prefs.setBool('${_p}reduceMotion', reduceMotion),
      if (premiumUntil != null) prefs.setInt('${_p}premiumUntil', premiumUntil!.millisecondsSinceEpoch),
    ]);
  }
}

/// Overridden in `main()` with the instance loaded before `runApp`.
final sharedPrefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError('sharedPrefsProvider'));

final settingsProvider = NotifierProvider<SettingsController, AppSettings>(SettingsController.new);

class SettingsController extends Notifier<AppSettings> {
  @override
  AppSettings build() => AppSettings.load(ref.read(sharedPrefsProvider));

  Future<void> update(AppSettings Function(AppSettings s) change) async {
    state = change(state);
    await state.save(ref.read(sharedPrefsProvider));
  }

  Future<void> setNotif(NotifType t, bool on) => update((s) => s.copyWith(notifTypes: {...s.notifTypes, t: on}));
}
