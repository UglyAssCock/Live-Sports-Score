import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/api_key.dart';
import '../../core/l10n/strings.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/widgets/common.dart';
import '../../services/app_info.dart';

/// Lets the user paste their own API-Sports key. The key is stored only on
/// this device and sent only to api-sports.io.
class ApiKeyScreen extends ConsumerStatefulWidget {
  const ApiKeyScreen({super.key});

  @override
  ConsumerState<ApiKeyScreen> createState() => _ApiKeyScreenState();
}

class _ApiKeyScreenState extends ConsumerState<ApiKeyScreen> {
  late final _controller = TextEditingController(text: ref.read(apiKeyProvider));
  bool _obscure = true;
  bool _busy = false;
  String? _result;
  bool _ok = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _testAndSave() async {
    final l = context.l;
    final key = _controller.text.trim();
    if (key.isEmpty) return;
    setState(() {
      _busy = true;
      _result = null;
    });
    try {
      // `/status` reports the account and does not count against the quota.
      final r = await ApiClient(baseUrl: '', apiKey: key).get('football', '/status');
      final status = r.isEmpty ? const {} : r.first as Map;
      final plan = (status['subscription'] as Map?)?['plan'];
      final req = status['requests'] as Map?;
      await ref.read(apiKeyProvider.notifier).set(key);
      setState(() {
        _ok = true;
        _result = l('apiKeyOk', {
          'plan': '${plan ?? '?'}',
          'used': '${req?['current'] ?? '?'}',
          'limit': '${req?['limit_day'] ?? '?'}',
        });
      });
    } on AppException catch (e) {
      setState(() {
        _ok = false;
        _result = e.kind == AppErrorKind.unauthorized || e.kind == AppErrorKind.provider
            ? l('apiKeyInvalid')
            : errorMessage(l, e);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final saved = ref.watch(apiKeyProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l('apiKeyTitle'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(l('apiKeyIntro'), style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 20),
          TextField(
            controller: _controller,
            obscureText: _obscure,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: l('apiKeyLabel'),
              prefixIcon: const Icon(Icons.key_rounded),
              suffixIcon: IconButton(
                tooltip: l('apiKeyShow'),
                icon: Icon(_obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
            onSubmitted: (_) => _testAndSave(),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy ? null : _testAndSave,
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.check_rounded),
            label: Text(l('apiKeySave')),
          ),
          if (_result != null) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(
                  _ok ? Icons.check_circle_rounded : Icons.error_rounded,
                  color: _ok ? Colors.green : Theme.of(context).colorScheme.error,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(_result!)),
              ],
            ),
          ],
          if (saved.isNotEmpty) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () async {
                await ref.read(apiKeyProvider.notifier).set('');
                _controller.clear();
                setState(() => _result = null);
              },
              icon: const Icon(Icons.delete_outline_rounded),
              label: Text(l('apiKeyRemove')),
            ),
          ],
          const SizedBox(height: 28),
          Text(l('apiKeyHowTitle'), style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Text(l('apiKeyHow')),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => openExternal('https://www.api-football.com'),
            icon: const Icon(Icons.open_in_new_rounded),
            label: Text(l('apiKeyGet')),
          ),
          const SizedBox(height: 20),
          Text(l('apiKeyPrivacy'), style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}
