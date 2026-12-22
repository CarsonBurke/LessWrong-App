import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/widgets/app_empty_view.dart';
import 'package:lesswrong_app/widgets/retry_when_online.dart';
import 'package:material_ui/material_ui.dart';

/// Full-page error state with whatever can be done about it.
///
/// Takes the typed [ApiException] rather than a message so that every call
/// site phrases the same failure the same way.
class AppErrorView extends StatelessWidget {
  const AppErrorView({required this.error, this.onRetry, super.key});

  final ApiException error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isSignInNeeded = error is NotSignedInException;
    return RetryWhenOnline(
      error: error,
      onRetry: onRetry,
      child: AppEmptyView(
        icon: switch (error) {
          NetworkException() => Icons.cloud_off_outlined,
          NotSignedInException() => Icons.lock_outline_rounded,
          NotFoundException() => Icons.search_off_rounded,
          _ => Icons.error_outline_rounded,
        },
        title: switch (error) {
          NetworkException() => l10n.errorOfflineTitle,
          NotSignedInException() => l10n.signInNeeded,
          NotFoundException() => l10n.errorNotFoundTitle,
          _ => l10n.errorTitle,
        },
        message: isSignInNeeded ? null : error.localizedMessage(l10n),
        action: isSignInNeeded
            ? FilledButton(
                onPressed: () => context.push('/sign-in'),
                child: Text(l10n.signIn),
              )
            : error.isRetryable && onRetry != null
            ? OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(l10n.retry),
              )
            : null,
      ),
    );
  }
}

/// Maps API failures onto text a reader can act on.
extension LocalizedApiException on ApiException {
  String localizedMessage(AppLocalizations l10n) => switch (this) {
    NetworkException(mayHaveArrived: true) => l10n.errorUnconfirmed,
    NetworkException() => l10n.errorNetwork,
    ServerException() => l10n.errorServer,
    ThrottledException() => l10n.errorThrottled,
    // Written by the site for its users, and more specific than we could be.
    RequestRejectedException(:final message) => message,
    NotSignedInException() => l10n.signInNeeded,
    NotFoundException() => l10n.errorNotFound,
    MalformedResponseException() => l10n.errorUnknown,
  };
}
