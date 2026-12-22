import 'package:lesswrong_app/l10n/gen/app_localizations.dart';

/// Localized, human-readable timestamps.
extension RelativeTime on AppLocalizations {
  /// Formats [date] as a coarse "time ago" string, e.g. `3 days ago`.
  ///
  /// [now] is injectable so tests do not depend on the wall clock. Future
  /// dates — which the API occasionally returns for scheduled posts — are
  /// reported as [timeAgoJustNow] rather than a negative duration.
  String timeAgo(DateTime date, {DateTime? now}) {
    final difference = (now ?? DateTime.now()).difference(date);

    if (difference.isNegative || difference.inMinutes < 1) {
      return timeAgoJustNow;
    }
    if (difference.inHours < 1) {
      return timeAgoMinutes(difference.inMinutes);
    }
    if (difference.inDays < 1) {
      return timeAgoHours(difference.inHours);
    }
    if (difference.inDays < 30) {
      return timeAgoDays(difference.inDays);
    }
    if (difference.inDays < 365) {
      return timeAgoMonths(difference.inDays ~/ 30);
    }
    return timeAgoYears(difference.inDays ~/ 365);
  }

  /// [timeAgo] for tight spaces, e.g. `3d`.
  String timeAgoShort(DateTime date, {DateTime? now}) {
    final difference = (now ?? DateTime.now()).difference(date);
    return switch (difference) {
      Duration(inMinutes: < 1) => timeShortNow,
      Duration(inHours: < 1) => timeShortMinutes(difference.inMinutes),
      Duration(inDays: < 1) => timeShortHours(difference.inHours),
      Duration(inDays: < 30) => timeShortDays(difference.inDays),
      Duration(inDays: < 365) => timeShortMonths(difference.inDays ~/ 30),
      _ => timeShortYears(difference.inDays ~/ 365),
    };
  }
}
