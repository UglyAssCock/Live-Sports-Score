import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/accents.dart';
import '../../app/theme/app_theme.dart';
import '../../core/config/api_key.dart';
import '../../core/config/env.dart';
import '../../core/l10n/strings.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/repositories/providers.dart';
import '../../services/ads_manager.dart';
import '../../services/app_info.dart';
import '../../services/notification_service.dart';
import 'app_settings.dart';

final _cacheSizeProvider = FutureProvider.autoDispose<int>((ref) => ref.watch(databaseProvider).cacheSizeBytes());
final _adsPrivacyProvider = FutureProvider.autoDispose<bool>(
  (ref) => ref.watch(adsManagerProvider).privacyOptionsRequired(),
);

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final s = ref.watch(settingsProvider);
    final ctrl = ref.read(settingsProvider.notifier);
    final info = ref.watch(packageInfoProvider);
    final notif = ref.read(notificationServiceProvider);
    final fmt = Fmt(context, s);

    Widget switchTile(String title, bool value, ValueChanged<bool> onChanged, {IconData? icon, String? subtitle}) =>
        SwitchListTile(
          secondary: icon == null ? null : Icon(icon),
          title: Text(title),
          subtitle: subtitle == null ? null : Text(subtitle),
          value: value,
          onChanged: onChanged,
        );

    final sections = <Widget>[
      // ---------------- Appearance
      if (!Env.hasBackend) ...[
        SectionHeader(l('dataSource')),
        _Group(
          children: [
            ListTile(
              leading: const Icon(Icons.key_rounded),
              title: Text(l('apiKeyTitle')),
              subtitle: Text(ref.watch(apiKeyProvider).isEmpty ? l('apiKeyMissing') : l('apiKeySet')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push('/settings/api-key'),
            ),
          ],
        ),
      ],
      SectionHeader(l('appearance')),
      _Group(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Text(l('theme'), style: context.tt.titleSmall),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: ThemeMode.system,
                  icon: const Icon(Icons.brightness_auto_rounded),
                  label: Text(l('themeSystem')),
                ),
                ButtonSegment(
                  value: ThemeMode.light,
                  icon: const Icon(Icons.light_mode_rounded),
                  label: Text(l('themeLight')),
                ),
                ButtonSegment(
                  value: ThemeMode.dark,
                  icon: const Icon(Icons.dark_mode_rounded),
                  label: Text(l('themeDark')),
                ),
              ],
              selected: {s.themeMode},
              onSelectionChanged: (v) => ctrl.update((x) => x.copyWith(themeMode: v.first)),
            ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Text(l('accentColor'), style: context.tt.titleSmall),
          ),
          _AccentPicker(settings: s),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.translate_rounded),
            title: Text(l('language')),
            trailing: DropdownButton<String>(
              value: s.localeCode,
              underline: const SizedBox(),
              items: [
                DropdownMenuItem(value: 'system', child: Text(l('systemLanguage'))),
                const DropdownMenuItem(value: 'en', child: Text('English')),
                const DropdownMenuItem(value: 'ar', child: Text('العربية')),
              ],
              onChanged: (v) => ctrl.update((x) => x.copyWith(localeCode: v)),
            ),
          ),
          switchTile(
            l('reduceMotion'),
            s.reduceMotion,
            (v) => ctrl.update((x) => x.copyWith(reduceMotion: v)),
            icon: Icons.animation_rounded,
          ),
        ],
      ),

      // ---------------- Notifications
      SectionHeader(l('notifications')),
      _Group(
        children: [
          switchTile(l('notifEnabled'), s.notificationsEnabled, (v) async {
            if (v) await notif.requestPermission();
            await ctrl.update((x) => x.copyWith(notificationsEnabled: v));
          }, icon: Icons.notifications_active_outlined),
          if (!notif.pushAvailable)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(l('notifNoPush'), style: context.tt.bodySmall),
            ),
          for (final t in NotifType.values)
            AnimatedOpacity(
              opacity: s.notificationsEnabled ? 1 : 0.45,
              duration: const Duration(milliseconds: 200),
              child: SwitchListTile(
                dense: true,
                contentPadding: const EdgeInsetsDirectional.only(start: 56, end: 16),
                title: Text(l('notif_${t.name}')),
                value: s.notifTypes[t] ?? false,
                onChanged: s.notificationsEnabled ? (v) => ctrl.setNotif(t, v) : null,
              ),
            ),
          ListTile(
            leading: const Icon(Icons.alarm_rounded),
            title: Text(l('reminderTime')),
            trailing: DropdownButton<int>(
              value: s.reminderMinutes,
              underline: const SizedBox(),
              items: [
                for (final m in const [5, 10, 15, 30, 60])
                  DropdownMenuItem(value: m, child: Text(l('minutesShort', {'n': m}))),
              ],
              onChanged: (v) => ctrl.update((x) => x.copyWith(reminderMinutes: v)),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.subscriptions_outlined),
            title: Text(l('subscriptions')),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push('/notifications'),
          ),
        ],
      ),

      // ---------------- Match display
      SectionHeader(l('matchDisplay')),
      _Group(
        children: [
          switchTile(
            l('showCards'),
            s.showCards,
            (v) => ctrl.update((x) => x.copyWith(showCards: v)),
            icon: Icons.style_outlined,
          ),
          switchTile(
            l('compactCards'),
            s.compactCards,
            (v) => ctrl.update((x) => x.copyWith(compactCards: v)),
            icon: Icons.density_small_rounded,
          ),
          switchTile(
            l('favouritesFirst'),
            s.favouritesFirst,
            (v) => ctrl.update((x) => x.copyWith(favouritesFirst: v)),
            icon: Icons.push_pin_outlined,
          ),
          ListTile(
            leading: const Icon(Icons.schedule_rounded),
            title: Text(l('timeFormat')),
            subtitle: Text(fmt.time(DateTime.now().toUtc())),
            trailing: DropdownButton<TimeFormatPref>(
              value: s.timeFormat,
              underline: const SizedBox(),
              items: [
                DropdownMenuItem(value: TimeFormatPref.system, child: Text(l('system'))),
                DropdownMenuItem(value: TimeFormatPref.h12, child: Text(l('h12'))),
                DropdownMenuItem(value: TimeFormatPref.h24, child: Text(l('h24'))),
              ],
              onChanged: (v) => ctrl.update((x) => x.copyWith(timeFormat: v)),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.calendar_view_week_rounded),
            title: Text(l('weekStart')),
            trailing: DropdownButton<WeekStart>(
              value: s.weekStart,
              underline: const SizedBox(),
              items: [
                DropdownMenuItem(value: WeekStart.monday, child: Text(l('monday'))),
                DropdownMenuItem(value: WeekStart.saturday, child: Text(l('saturday'))),
                DropdownMenuItem(value: WeekStart.sunday, child: Text(l('sunday'))),
              ],
              onChanged: (v) => ctrl.update((x) => x.copyWith(weekStart: v)),
            ),
          ),
        ],
      ),

      // ---------------- Behaviour
      SectionHeader(l('behaviour')),
      _Group(
        children: [
          switchTile(
            l('exitConfirmSetting'),
            s.exitConfirm,
            (v) => ctrl.update((x) => x.copyWith(exitConfirm: v)),
            icon: Icons.exit_to_app_rounded,
          ),
          switchTile(
            l('haptics'),
            s.haptics,
            (v) => ctrl.update((x) => x.copyWith(haptics: v)),
            icon: Icons.vibration_rounded,
          ),
        ],
      ),

      // ---------------- Data
      SectionHeader(l('data')),
      _Group(
        children: [
          ListTile(
            leading: const Icon(Icons.star_outline_rounded),
            title: Text(l('manageFavourites')),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push('/settings/favourites'),
          ),
          ListTile(
            leading: const Icon(Icons.cleaning_services_outlined),
            title: Text(l('clearCache')),
            subtitle: Text(l('cacheSize', {'n': formatBytes(ref.watch(_cacheSizeProvider).value ?? 0)})),
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              await ref.read(repositoryProvider).clearCache();
              ref.invalidate(_cacheSizeProvider);
              messenger.showSnackBar(SnackBar(content: Text(l('cacheCleared'))));
            },
          ),
          ListTile(
            leading: const Icon(Icons.history_toggle_off_rounded),
            title: Text(l('clearSearchHistory')),
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              await ref.read(databaseProvider).clearRecentSearches();
              messenger.showSnackBar(SnackBar(content: Text(l('searchHistoryCleared'))));
            },
          ),
        ],
      ),

      // ---------------- About
      SectionHeader(l('about')),
      _Group(
        children: [
          ListTile(
            leading: const Icon(Icons.star_rate_rounded),
            title: Text(l('rateApp')),
            trailing: const Icon(Icons.open_in_new_rounded, size: 18),
            onTap: () => openPlayStore(info),
          ),
          ListTile(
            leading: const Icon(Icons.info_outline_rounded),
            title: Text(l('aboutApp')),
            subtitle: Text(l('version', {'v': '${info.version} (${info.buildNumber})'})),
            onTap: () => showAboutDialog(
              context: context,
              applicationName: l('appName'),
              applicationVersion: '${info.version} (${info.buildNumber})',
              applicationIcon: Image.asset('assets/images/app_icon.png', width: 48, height: 48),
              applicationLegalese: l('dataSource'),
              children: [Padding(padding: const EdgeInsets.only(top: 12), child: Text(l('aboutBody')))],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: Text(l('privacy')),
            trailing: const Icon(Icons.open_in_new_rounded, size: 18),
            onTap: () => openExternal(Env.privacyPolicyUrl),
          ),
          ListTile(
            leading: const Icon(Icons.gavel_rounded),
            title: Text(l('terms')),
            trailing: const Icon(Icons.open_in_new_rounded, size: 18),
            onTap: () => openExternal(Env.termsUrl),
          ),
          if (ref.watch(_adsPrivacyProvider).value ?? false)
            ListTile(
              leading: const Icon(Icons.ads_click_rounded),
              title: Text(l('adsPrivacy')),
              onTap: () => ref.read(adsManagerProvider).showPrivacyOptions(),
            ),
          ListTile(
            leading: const Icon(Icons.school_outlined),
            title: Text(l('replayTutorial')),
            onTap: () => context.push('/onboarding'),
          ),
          ListTile(
            leading: const Icon(Icons.dataset_outlined),
            title: Text(l('dataSource')),
            subtitle: const Text('api-sports.io'),
            onTap: () => openExternal('https://api-sports.io'),
          ),
        ],
      ),
      const SizedBox(height: 32),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go('/');
      },
      child: Scaffold(
        appBar: AppBar(title: Text(l('settings'))),
        body: ListView(children: [for (final (i, w) in sections.indexed) w.entrance(i, enabled: !s.reduceMotion)]),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Card(
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    ),
  );
}

class _AccentPicker extends ConsumerWidget {
  const _AccentPicker({required this.settings});
  final AppSettings settings;

  Future<void> _unlock(BuildContext context, WidgetRef ref) async {
    final l = context.l;
    final ads = ref.read(adsManagerProvider);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.workspace_premium_rounded, size: 36),
        title: Text(l('premiumAccents')),
        content: Text(l('unlockPremium')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l('next'))),
        ],
      ),
    );
    if (ok != true) return;
    if (!ads.rewardedReady) {
      messenger.showSnackBar(SnackBar(content: Text(l('adNotReady'))));
      // trigger a load for next time
      await ads.showRewarded();
      return;
    }
    final earned = await ads.showRewarded();
    if (earned) {
      await ref
          .read(settingsProvider.notifier)
          .update((s) => s.copyWith(premiumUntil: DateTime.now().add(const Duration(hours: 24))));
      messenger.showSnackBar(SnackBar(content: Text(l('premiumUnlocked'))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = settings;
    final l = context.l;
    final fmt = Fmt(context, s);
    final b = Theme.of(context).brightness;
    Widget swatch(Accent a) {
      final selected = s.effectiveAccent == a;
      final locked = a.premium && !s.premiumActive;
      return Tooltip(
        message: a.label,
        child: Pressable(
          onTap: () {
            if (locked) {
              _unlock(context, ref);
            } else {
              ref.read(settingsProvider.notifier).update((x) => x.copyWith(accent: a));
            }
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            width: 44,
            height: 44,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: selected ? a.forBrightness(b) : Colors.transparent, width: 2.5),
            ),
            child: Container(
              decoration: BoxDecoration(color: a.forBrightness(b), shape: BoxShape.circle),
              child: locked
                  ? const Icon(Icons.lock_rounded, size: 16, color: Colors.white)
                  : (selected
                        ? Icon(
                            Icons.check_rounded,
                            size: 18,
                            color: context.sc.onAccent,
                          ).animate().scaleXY(begin: 0.3, curve: Curves.easeOutBack)
                        : null),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [for (final a in Accent.values.where((a) => !a.premium)) swatch(a)],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Icon(Icons.workspace_premium_rounded, size: 16, color: context.sc.muted),
              const SizedBox(width: 6),
              Text(l('premiumAccents'), style: context.tt.labelMedium),
              const Spacer(),
              if (s.premiumActive)
                Text(l('unlockedUntil', {'t': fmt.time(s.premiumUntil!.toUtc())}), style: context.tt.labelSmall),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [for (final a in Accent.values.where((a) => a.premium)) swatch(a)],
          ),
        ],
      ),
    );
  }
}
