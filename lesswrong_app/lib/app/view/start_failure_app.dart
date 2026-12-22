import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Stands in for the app when what is kept on the device cannot be opened:
/// storage may be full, or the database damaged.
class StartFailureApp extends StatelessWidget {
  const StartFailureApp({
    required this.onRetry,
    required this.onErase,
    super.key,
  });

  final AsyncCallback onRetry;

  /// Starts over with nothing kept on the device.
  final AsyncCallback onErase;

  @override
  Widget build(BuildContext context) => MaterialApp(
    onGenerateTitle: (context) => context.l10n.appTitle,
    debugShowCheckedModeBanner: false,
    theme: AppTheme.build(AppPalette.light),
    darkTheme: AppTheme.build(AppPalette.dark),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: Builder(
      builder: (context) {
        final l10n = context.l10n;
        return Scaffold(
          body: SafeArea(
            child: AppEmptyView(
              icon: Icons.sd_card_alert_outlined,
              title: l10n.startFailedTitle,
              message: l10n.startFailedMessage,
              action: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FilledButton(
                    onPressed: () => unawaited(onRetry()),
                    child: Text(l10n.retry),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextButton(
                    onPressed: () async {
                      final isSure = await confirm(
                        context,
                        title: l10n.startEraseTitle,
                        message: l10n.startEraseMessage,
                        action: l10n.startErase,
                      );
                      if (isSure) await onErase();
                    },
                    child: Text(l10n.startErase),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}
