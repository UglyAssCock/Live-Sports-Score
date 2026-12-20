import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// Loaded once in main().
final packageInfoProvider = Provider<PackageInfo>((ref) => throw UnimplementedError('packageInfoProvider'));

/// Play Store listing built from the real application id of this build.
String playStoreUrl(PackageInfo info) => 'https://play.google.com/store/apps/details?id=${info.packageName}';

Future<void> openPlayStore(PackageInfo info) async {
  final market = Uri.parse('market://details?id=${info.packageName}');
  if (await canLaunchUrl(market) && await launchUrl(market, mode: LaunchMode.externalApplication)) return;
  await launchUrl(Uri.parse(playStoreUrl(info)), mode: LaunchMode.externalApplication);
}

Future<void> openExternal(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

Future<void> shareText(String text, PackageInfo info) =>
    SharePlus.instance.share(ShareParams(text: '$text\n${playStoreUrl(info)}'));
