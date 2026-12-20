import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/app_settings.dart';

const _prefKey = 'data.apiSportsKey';

/// The user's own API-Sports key. Stored only on this device (never in the
/// APK); used when the build has no proxy (`API_BASE_URL`).
final apiKeyProvider = NotifierProvider<ApiKeyController, String>(ApiKeyController.new);

class ApiKeyController extends Notifier<String> {
  @override
  String build() => ref.watch(sharedPrefsProvider).getString(_prefKey) ?? '';

  Future<void> set(String key) async {
    final v = key.trim();
    final prefs = ref.read(sharedPrefsProvider);
    if (v.isEmpty) {
      await prefs.remove(_prefKey);
    } else {
      await prefs.setString(_prefKey, v);
    }
    state = v;
  }
}
