import 'package:flutter/material.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/post/repository/post_repository_exception.dart';
import 'package:lesswrong_app/theme/theme.dart';

/// Full-page error state with an optional retry action.
///
/// Takes the typed [PostRepositoryException] rather than a message so that
/// every call site phrases the same failure the same way.
class AppErrorView extends StatelessWidget {
  const AppErrorView({required this.error, this.onRetry, super.key});

  final PostRepositoryException error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: 40,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              l10n.errorTitle,
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              error.localizedMessage(l10n),
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: AppSpacing.xl),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(l10n.retry),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Maps repository failures onto text a reader can act on.
extension PostRepositoryExceptionX on PostRepositoryException {
  String localizedMessage(AppLocalizations l10n) => switch (this) {
    NetworkException() => l10n.errorNetwork,
    ServerException() => l10n.errorServer,
    BlockedException() => l10n.errorServer,
    MalformedResponseException() => l10n.errorUnknown,
  };
}
