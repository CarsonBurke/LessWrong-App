import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/app_error_view.dart';
import 'package:lesswrong_app/widgets/retry_when_online.dart';
import 'package:material_ui/material_ui.dart';

/// Says that what is on screen could not be refreshed.
class StaleNotice extends StatelessWidget {
  const StaleNotice({
    required this.error,
    required this.onRetry,
    this.onReconnect,
    this.cachedAt,
    super.key,
  });

  final ApiException error;
  final DateTime? cachedAt;
  final VoidCallback onRetry;

  /// What to do by itself once the connection is back, if not [onRetry].
  final VoidCallback? onReconnect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cachedAt = this.cachedAt;
    return RetryWhenOnline(
      error: error,
      onRetry: onReconnect ?? onRetry,
      child: Material(
        color: theme.colorScheme.surfaceContainerHigh,
        child: InkWell(
          onTap: onRetry,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
            child: Row(
              children: [
                Icon(
                  Icons.cloud_off_outlined,
                  size: 16,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    cachedAt == null || error is! NetworkException
                        ? error.localizedMessage(context.l10n)
                        : context.l10n.offlineCopy(
                            context.l10n.timeAgo(cachedAt),
                          ),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                Text(
                  context.l10n.retry,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
