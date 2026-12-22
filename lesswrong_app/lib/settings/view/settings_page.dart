import 'dart:async';

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/navigation/open_link.dart';
import 'package:lesswrong_app/settings/widgets/appearance_sheet.dart';
import 'package:lesswrong_app/storage/storage.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Everything adjustable, or the way to it.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  static final Uri _source = Uri.parse(
    'https://github.com/CarsonBurke/LessWrong-App',
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isSignedIn = context.watchAccountId() != null;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settings)),
      body: ReadableWidth(
        child: ListView(
          padding: EdgeInsets.only(
            bottom: MediaQuery.paddingOf(context).bottom + AppSpacing.xxl,
          ),
          children: [
            SectionHeader(l10n.appearance),
            const AppearanceControls(),
            const SizedBox(height: AppSpacing.lg),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.tune_rounded),
              title: Text(l10n.settingsFeed),
              subtitle: Text(l10n.settingsFeedHint),
              onTap: () => context.push('/settings/feed'),
            ),
            if (isSignedIn) ...[
              ListTile(
                leading: const Icon(Icons.notifications_none_rounded),
                title: Text(l10n.inboxNotifications),
                subtitle: Text(l10n.settingsNotificationsHint),
                onTap: () => context.push('/settings/notifications'),
              ),
              ListTile(
                leading: const Icon(Icons.how_to_reg_outlined),
                title: Text(l10n.following),
                subtitle: Text(l10n.subscriptionsHint),
                onTap: () => context.push('/settings/subscriptions'),
              ),
              ListTile(
                leading: const Icon(Icons.manage_accounts_outlined),
                title: Text(l10n.settingsAccount),
                subtitle: Text(l10n.settingsAccountHint),
                onTap: () => openSitePage(
                  context,
                  ApiConfig.baseUri.resolve('/account'),
                ),
              ),
            ],
            const _CacheTile(),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.code_rounded),
              title: Text(l10n.settingsSource),
              onTap: () => openInBrowser(context, _source),
            ),
            ListTile(
              leading: const Icon(Icons.info_outline_rounded),
              title: Text(l10n.settingsLicences),
              onTap: () => unawaited(_showLicences(context)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showLicences(BuildContext context) async {
    final info = await PackageInfo.fromPlatform();
    if (!context.mounted) return;
    showLicensePage(
      context: context,
      applicationName: context.l10n.appTitle,
      applicationVersion: '${info.version} (${info.buildNumber})',
    );
  }
}

/// How much is kept for reading offline, and a way to be rid of it.
class _CacheTile extends StatefulWidget {
  const _CacheTile();

  @override
  State<_CacheTile> createState() => _CacheTileState();
}

class _CacheTileState extends State<_CacheTile> {
  final DocumentCache _cache = getIt<DocumentCache>();
  int? _bytes;

  @override
  void initState() {
    super.initState();
    unawaited(_measure());
  }

  Future<void> _measure() async {
    final bytes = await _cache.size();
    if (mounted) setState(() => _bytes = bytes);
  }

  Future<void> _clear() async {
    await _cache.clear();
    HapticFeedback.lightImpact().ignore();
    await _measure();
    if (mounted) context.showMessage(context.l10n.cacheCleared);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final bytes = _bytes;
    return ListTile(
      leading: const Icon(Icons.storage_rounded),
      title: Text(l10n.cacheClear),
      subtitle: bytes == null
          ? null
          : Text(l10n.cacheSize((bytes / (1024 * 1024)).toStringAsFixed(1))),
      onTap: _clear,
    );
  }
}
