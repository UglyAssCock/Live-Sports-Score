import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../core/l10n/strings.dart';
import '../../core/widgets/common.dart';
import '../../data/models/models.dart';
import '../../data/repositories/providers.dart';
import '../../services/notification_service.dart';
import '../favourites/favourites_controller.dart';
import 'app_settings.dart';

final _permissionProvider = FutureProvider.autoDispose<bool>(
  (ref) => ref.watch(notificationServiceProvider).permissionGranted(),
);

/// Shows what the user is subscribed to and lets them unsubscribe.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final favs = ref.watch(favouritesProvider).value ?? const [];
    final subs = favs.where((f) => f.type != FavType.player.name).toList();
    final settings = ref.watch(settingsProvider);
    final granted = ref.watch(_permissionProvider).value ?? true;
    final notif = ref.read(notificationServiceProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l('notifications')),
        actions: [
          IconButton(
            tooltip: l('openSettings'),
            onPressed: () => context.go('/settings'),
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
      ),
      body: ListView(
        children: [
          if (!granted || !settings.notificationsEnabled)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Card(
                child: ListTile(
                  leading: Icon(Icons.notifications_off_outlined, color: context.sc.loss),
                  title: Text(l('notifPermissionDenied')),
                  trailing: FilledButton.tonal(
                    onPressed: () async {
                      await notif.requestPermission();
                      await ref.read(settingsProvider.notifier).update((s) => s.copyWith(notificationsEnabled: true));
                      ref.invalidate(_permissionProvider);
                    },
                    child: Text(l('notifEnabled')),
                  ),
                ),
              ),
            ),
          if (!notif.pushAvailable)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(l('notifNoPush'), style: context.tt.bodySmall),
            ),
          SectionHeader(l('subscriptions')),
          if (subs.isEmpty)
            SizedBox(
              height: 360,
              child: EmptyState(icon: Icons.notifications_none_rounded, title: l('noSubscriptions')),
            )
          else
            for (final (i, f) in subs.indexed)
              SwitchListTile(
                secondary: f.type == FavType.team.name
                    ? TeamLogo(f.imageUrl, size: 30)
                    : NetImage(f.imageUrl, size: 30, fallback: Icons.emoji_events_outlined),
                title: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  [
                    switch (FavType.values.byName(f.type)) {
                      FavType.match => l('favMatches'),
                      FavType.team => l('favTeams'),
                      FavType.league => l('favCompetitions'),
                      FavType.player => l('favPlayers'),
                    },
                    if (f.sport != Sport.football.proxyPath) l.sport(Sport.fromPath(f.sport)),
                  ].join(' · '),
                ),
                value: true,
                onChanged: (_) => ref.read(favouritesControllerProvider).remove(f),
              ).entrance(i),
        ],
      ),
    );
  }
}
