import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models/models.dart';
import '../../features/settings/app_settings.dart';
import '../l10n/strings.dart';

/// Date/time formatting that respects the user's 12/24h choice and locale.
/// All instants are stored in UTC and converted with `toLocal()`, which uses
/// the device zone rules, so daylight-saving changes are handled by the OS.
class Fmt {
  Fmt(this.context, this.settings);

  final BuildContext context;
  final AppSettings settings;

  String get _locale => Localizations.localeOf(context).languageCode;

  bool get use24h => switch (settings.timeFormat) {
    TimeFormatPref.h24 => true,
    TimeFormatPref.h12 => false,
    TimeFormatPref.system => MediaQuery.maybeAlwaysUse24HourFormatOf(context) ?? true,
  };

  String time(DateTime utc) => DateFormat(use24h ? 'HH:mm' : 'h:mm a', _locale).format(utc.toLocal());

  String dayMonth(DateTime d) => DateFormat('d MMM', _locale).format(d.toLocal());

  String weekdayShort(DateTime d) => DateFormat('EEE', _locale).format(d);

  String fullDate(DateTime utc) => DateFormat('EEEE d MMMM y', _locale).format(utc.toLocal());

  String monthYear(DateTime d) => DateFormat('MMMM y', _locale).format(d);

  String shortDate(DateTime utc) => DateFormat('d MMM y', _locale).format(utc.toLocal());

  String dateTime(DateTime utc) => '${fullDate(utc)} · ${time(utc)}';

  /// "Today", "Tomorrow", "Yesterday" or a short date.
  String relativeDay(DateTime localDay) {
    final l = context.l;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(localDay.year, localDay.month, localDay.day);
    final diff = d.difference(today).inDays;
    if (diff == 0) return l('today');
    if (diff == 1) return l('tomorrow');
    if (diff == -1) return l('yesterday');
    return DateFormat('EEE d MMM', _locale).format(d);
  }

  int get firstWeekday => switch (settings.weekStart) {
    WeekStart.monday => DateTime.monday,
    WeekStart.saturday => DateTime.saturday,
    WeekStart.sunday => DateTime.sunday,
  };
}

/// Short status text shown next to/under the score.
String statusLabel(L10n l, MatchStatus s) {
  if (s.phase == MatchPhase.live) {
    if (s.elapsed != null && s.short != 'P') {
      final extra = (s.extra ?? 0) > 0 ? '+${s.extra}' : '';
      return "${s.elapsed}$extra'";
    }
    if (s.short.startsWith('Q')) return s.short;
    if (s.short.startsWith('P') && s.short.length == 2) return s.short;
    if (s.short.startsWith('IN')) return 'Inn ${s.short.substring(2)}';
    if (s.short.startsWith('S') && s.short.length == 2) return 'Set ${s.short.substring(1)}';
    if (s.short == 'OT') return 'OT';
    final k = 'st_${s.short}';
    final v = l(k);
    return v == k ? l('st_LIVE') : v;
  }
  final k = 'st_${s.short}';
  final v = l(k);
  return v == k ? (s.long ?? s.short) : v;
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
